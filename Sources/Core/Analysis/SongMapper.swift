import Accelerate
import Foundation
import HALOutput
import Log
import Metadata

private let logger = moduleLogger()

/// Maps songs behind their cache (ADR 0249): the map of a file, from `SongMapStore` when it
/// holds one for the file as its size and modification time describe it, or else read from
/// the file once, which it only reads, on a task of its own at utility priority, cancelled with
/// the task that awaits it. The system frameworks read the file's sound layers (ADR 0279) on
/// a task of their own beside that read, one file at a time. A file on a network volume is
/// fetched once into a scratch copy, which the map and the layers' readers read (ADR 0419).
public final class SongMapper: Sendable {
    /// Reads a file into its map, as `mapFile` does; a stand-in for tests. It hears the fetch
    /// of a scratch copy, nil for a file read where it is, and its last argument hears the
    /// seconds inside the reads and inside the analysis.
    typealias Mapping =
        @Sendable (
            URL, ScratchFetch?, (Double) -> Void, (SongMap) -> Void, (Double, Double) -> Void
        ) throws -> SongMap

    private let store: SongMapStore
    private let scratch: ScratchCopies
    private let readers: LayerReaders
    private let mapping: Mapping
    /// Seconds on a steady clock, which times each map (ADR 0418).
    private let clock: @Sendable () -> Double
    /// The layers' readers take turns, so the last track's reader has stopped before the next
    /// track's starts: two at once would each take a core.
    private let turns = Turns()
    private let timed = TimingsRecord()
    private let flights = MapFlights()
    /// The priority of each map's task and of every step of it: utility, under playback and
    /// the UI. A step's task doesn't take on the priority of the task that awaits it.
    private let priority: TaskPriority

    /// A mapper whose layers come from this Mac's frameworks, which copies a file on a network
    /// volume into `scratchDirectory` to map it, listing each copy in `copies` while it
    /// exists, for playback to read (ADR 0431).
    public convenience init(
        store: SongMapStore, scratchDirectory: URL, copies: LocalCopies? = nil
    ) {
        self.init(
            store: store, scratch: ScratchCopies(directory: scratchDirectory, listed: copies),
            readers: .system)
    }

    package convenience init(
        store: SongMapStore, scratch: ScratchCopies, readers: LayerReaders,
        clock: @escaping @Sendable () -> Double = steadySeconds
    ) {
        self.init(
            store: store, scratch: scratch, readers: readers, clock: clock,
            mapping: {
                try mapFile(
                    at: $0, fetch: $1, clock: clock, progress: $2, first: $3, spent: $4)
            })
    }

    init(
        store: SongMapStore, scratch: ScratchCopies, readers: LayerReaders,
        clock: @escaping @Sendable () -> Double = steadySeconds,
        priority: TaskPriority = .utility, mapping: @escaping Mapping
    ) {
        self.store = store
        self.scratch = scratch
        self.readers = readers
        self.clock = clock
        self.priority = priority
        self.mapping = mapping
    }

    /// Removes, on a task of its own, the scratch copies a run that quit while it mapped left
    /// behind (ADR 0419).
    public func sweepScratchInBackground() {
        scratch.sweepInBackground()
    }

    /// How long the last ask for the map of the file at `path` took, as far as it has come,
    /// nil for a file not asked for lately (ADR 0418).
    package func timings(of path: String) -> SongMapTimings? {
        timed.timings(of: path)
    }

    /// The map of the file at `path`. `progress` hears the share read, or fetched for a file
    /// on a network volume, and 1 for a map found in the store. `first` hears, for a file
    /// fetched from a network volume, partial maps of the audio decoded so far while it is
    /// fetched (ADR 0427), then the map without
    /// its deep map as soon as it is made, before the deep map (ADR 0274), then the map with
    /// its deep map before its sound layers, which can take longer (ADR 0279), or a stored map
    /// once. The map is stored when its deep map is made and again once its layers are read;
    /// a stored map whose layers weren't read, as when the track was skipped, has only its
    /// layers read. A reader that fails is logged, and the map stored as failed, so it isn't
    /// read again at this revision. Throws what reading the file throws; nothing is stored
    /// then. How long each step took is logged at the end, and `timings(of:)` has it as it
    /// goes (ADR 0418). Asks for a file while its map is made wait for that one map, and a
    /// cancelled ask whose map has fetched its file can let it run on to its store
    /// (`MapFlights`, ADR 0421). With no map of this revision stored, `first` hears the
    /// file's map of an older revision first, marked stale, where the store has one; the ask
    /// returns only this revision's map (ADR 0436).
    public func map(
        of path: String, progress: @escaping @Sendable (Double) -> Void = { _ in },
        first: @escaping @Sendable (SongMap) -> Void = { _ in }
    ) async throws -> SongMap {
        try await signposted(.songMap) {
            let started = clock()
            do {
                let map = try await joined(path, progress: progress, first: first)
                let line = timed.timings(of: path)?.line ?? "no times"
                logger.info("mapped \(path): \(line, privacy: .public)")
                return map
            } catch {
                let line = timed.timings(of: path)?.line ?? "no times"
                let how = error is CancellationError ? "was stopped" : "failed"
                let after = how + String(format: " after %.1f s: ", clock() - started) + line
                logger.info("map of \(path) \(after, privacy: .public)")
                throw error
            }
        }
    }

    /// Straggling maps running now (ADR 0421).
    var stragglerCount: Int { flights.stragglerCount }

    /// The asks waiting for a map being made.
    var waitingAsks: Int { flights.waitingCount }

    /// The map from the store when it is whole, else the map being made, joined or started.
    private func joined(
        _ path: String, progress: @escaping @Sendable (Double) -> Void,
        first: @escaping @Sendable (SongMap) -> Void
    ) async throws -> SongMap {
        var lookedOlder = false
        while true {
            let stamp = try await offMain(priority: priority) { try fileStamp(path) }
            let kept = await offMain(
                priority: priority, { self.store.map(path: path, stamp: stamp) })
            if let kept, kept.layers != nil || kept.layersFailed {
                timed.start(path, SongMapTimings(fileBytes: stamp.sizeBytes))
                timed.update(path) { $0.cached = true }
                progress(1)
                first(kept)
                return kept
            }
            // A map of an older revision is something to plan from while this one's is made
            // (ADR 0436); the ask still waits for this revision's.
            if kept == nil, !lookedOlder {
                lookedOlder = true
                if let older = await offMain(
                    priority: priority, { self.store.olderMap(path: path, stamp: stamp) })
                {
                    first(older)
                }
            }
            let joined = flights.join(
                path: path, stamp: stamp, progress: progress, first: first
            ) { flight in
                Task.detached(priority: self.priority) {
                    let result: Result<SongMap, any Error>
                    do {
                        result = .success(try await self.timedMap(path, stamp: stamp, flight))
                    } catch {
                        result = .failure(error)
                    }
                    self.flights.land(flight, path: path, stamp: stamp, result)
                }
            }
            switch joined {
            case .started(let flight, let id), .joined(let flight, let id):
                return try await flight.wait(id)
            case .ending(let flight):
                // A skipped map running on to its store: the next look finds it there.
                await flight.ended()
                try Task.checkCancellation()
            }
        }
    }

    private func timedMap(_ path: String, stamp: FileStamp, _ flight: MapFlights.Flight)
        async throws -> SongMap
    {
        let file = URL(fileURLWithPath: path, isDirectory: false)
        let clock = clock
        let timed = timed
        let started = clock()
        timed.start(path, SongMapTimings(fileBytes: stamp.sizeBytes))
        let fetched: @Sendable (Double) -> Void = { seconds in
            timed.update(path) { $0.fetchSeconds = seconds }
            flight.fetchEnded()
        }
        let progress: @Sendable (Double) -> Void = { flight.progress($0) }
        let unheard: @Sendable (Double) -> Void = { _ in }
        if let kept = await offMain(
            priority: priority, { self.store.map(path: path, stamp: stamp) })
        {
            timed.update(path) { $0.cached = true }
            _ = flight.deepMapStored()
            progress(1)
            flight.hand(kept)
            guard kept.layers == nil, !kept.layersFailed else { return kept }
            return try await scratch.reading(
                file, clock: clock, progress: unheard, fetched: fetched
            ) { local, fetch in
                if fetch == nil { flight.fetchEnded() }
                // The layers' readers read the copy whole.
                try await fetch?.whole()
                let reading: Result<LayerReaders.Reading, any Error>
                do {
                    reading = .success(try await self.read(local))
                } catch {
                    reading = .failure(error)
                }
                return try await self.withLayers(
                    kept, reading: reading, path: path, stamp: stamp, started: started)
            }
        }
        return try await scratch.reading(
            file, clock: clock, progress: progress, fetched: fetched
        ) { local, fetch in
            if fetch == nil { flight.fetchEnded() }
            return try await self.mapped(
                local, fetch: fetch, path: path, stamp: stamp, started: started,
                progress: fetch != nil ? unheard : progress, flight: flight)
        }
    }

    /// The map of `local`, the bytes of the file at `path` as `stamp` describes it, or a copy
    /// of them that `fetch` fills, with its layers, stored under `path`. The map is decoded as
    /// the copy's bytes arrive; the layers' readers wait for it whole (ADR 0427). A map that
    /// straggles ends at its store.
    private func mapped(
        _ local: URL, fetch: ScratchFetch?, path: String, stamp: FileStamp, started: Double,
        progress: @escaping @Sendable (Double) -> Void, flight: MapFlights.Flight
    ) async throws -> SongMap {
        let clock = clock
        let timed = timed
        let mapping = mapping
        let reading = Task {
            try await fetch?.whole()
            return try await self.read(local)
        }
        flight.layers { reading.cancel() }
        do {
            return try await withTaskCancellationHandler {
                let firstPart: @Sendable (SongMap) -> Void = { map in
                    timed.update(path) {
                        if map.partial {
                            $0.firstPartialSeconds = $0.firstPartialSeconds ?? clock() - started
                        } else {
                            $0.firstSeconds = $0.firstSeconds ?? clock() - started
                        }
                    }
                    flight.hand(map)
                }
                let map = try await offMain(priority: priority) {
                    try mapping(local, fetch, progress, firstPart) { reading, analysis in
                        timed.update(path) {
                            $0.readSeconds = reading
                            $0.analysisSeconds = analysis
                        }
                    }
                }
                // The map is stored for the file as its stamp describes it, which only a whole
                // copy has been checked against.
                try await fetch?.whole()
                // Marked before the store, so a skip that sees the map stored stops the layers
                // and waits for them, as one after the store always did; the store is made
                // either way.
                let goesOn = flight.deepMapStored()
                await offMain(priority: priority) {
                    // Another ask for the file may have stored it whole meanwhile.
                    guard let kept = self.store.map(path: path, stamp: stamp),
                        kept.layers != nil || kept.layersFailed
                    else { return self.store.store(map, path: path, stamp: stamp) }
                }
                timed.update(path) { $0.wholeSeconds = clock() - started }
                guard goesOn else { throw CancellationError() }
                flight.hand(map)
                return try await withLayers(
                    map, reading: await reading.result, path: path, stamp: stamp,
                    started: started)
            } onCancel: {
                reading.cancel()
            }
        } catch {
            // The copy is removed once this returns, so the readers stop first.
            reading.cancel()
            _ = await reading.result
            throw error
        }
    }

    /// How many readers wait for their turn.
    var waitingReaders: Int {
        get async { await turns.waitingCount }
    }

    private func read(_ file: URL) async throws -> LayerReaders.Reading {
        let readers = readers
        let clock = clock
        return try await turns.take { try await readers.read(file, clock: clock) }
    }

    /// `map` with the layers `reading` gives, or marked as failed, stored again.
    private func withLayers(
        _ map: SongMap, reading: Result<LayerReaders.Reading, any Error>,
        path: String, stamp: FileStamp, started: Double
    ) async throws -> SongMap {
        var map = map
        do {
            let layers = try reading.get()
            timed.update(path) {
                $0.instrumentsSeconds = layers.instrumentsSeconds
                $0.soundsSeconds = layers.soundsSeconds
            }
            try Task.checkCancellation()
            let durationSeconds = map.durationSeconds
            map.layers = try await offMain(priority: priority) {
                try layers.layers(durationSeconds: durationSeconds)
            }
            map.sounds = try await offMain(priority: priority) {
                try layers.names(durationSeconds: durationSeconds)
            }
            let mapped = map
            map.beatSpans = try await offMain(priority: priority) {
                try BeatSpans.preferring(layers.beatSpans(on: mapped), over: mapped.beatSpans)
            }
        } catch {
            // A reader stopped by the cancel throws what its framework throws then.
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            logger.error("couldn't read the sound layers of \(path): \(error)")
            map.layersFailed = true
        }
        await offMain(priority: priority) { [map] in self.store.store(map, path: path, stamp: stamp)
        }
        timed.update(path) { $0.doneSeconds = self.clock() - started }
        return map
    }
}

/// The times of the last `kept` files asked for, the latest ask's of each. `all` is guarded
/// by `lock`.
private final class TimingsRecord: @unchecked Sendable {
    /// More than the tracks mapped at once: the one playing, the ones ahead and one skipped.
    static let kept = 8

    private let lock = NSLock()
    private var all: [(path: String, timings: SongMapTimings)] = []

    /// Starts the times of a new ask for `path`.
    func start(_ path: String, _ timings: SongMapTimings) {
        lock.withLock {
            all.removeAll { $0.path == path }
            all.append((path, timings))
            if all.count > Self.kept { all.removeFirst() }
        }
    }

    func update(_ path: String, _ change: (inout SongMapTimings) -> Void) {
        lock.withLock {
            guard let index = all.lastIndex(where: { $0.path == path }) else { return }
            change(&all[index].timings)
        }
    }

    func timings(of path: String) -> SongMapTimings? {
        lock.withLock { all.last { $0.path == path }?.timings }
    }
}

/// Runs `limit` bodies at a time, in the order they ask. A task cancelled while it waits leaves
/// the queue at once, and one cancelled as its turn comes hands the turn on without running.
actor Turns {
    private let limit: Int
    private var running = 0
    private var waiting: [(id: UUID, turn: CheckedContinuation<Void, any Error>)] = []

    /// How many wait for a turn.
    var waitingCount: Int { waiting.count }

    init(limit: Int = 1) {
        self.limit = limit
    }

    func take<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T {
        if running == limit {
            let id = UUID()
            try await withTaskCancellationHandler {
                try await queue(id)
            } onCancel: {
                Task { await self.leave(id) }
            }
        } else {
            running += 1
        }
        defer {
            if waiting.isEmpty { running -= 1 } else { waiting.removeFirst().turn.resume() }
        }
        try Task.checkCancellation()
        return try await body()
    }

    private func queue(_ id: UUID) async throws {
        try await withCheckedThrowingContinuation {
            (turn: CheckedContinuation<Void, any Error>) in
            if Task.isCancelled {
                turn.resume(throwing: CancellationError())
            } else {
                waiting.append((id, turn))
            }
        }
    }

    private func leave(_ id: UUID) {
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: index).turn.resume(throwing: CancellationError())
    }
}

/// The share of its stated length a file must decode to be mapped: a decoder that stops early
/// would leave a map that ends before the song does.
private let shortestRead = 0.98

/// Decodes the file at `url` on the path the file analysis takes, mixes and decimates it as
/// the tap does, and maps it. Reads from the calling thread; `latency` makes every read wait
/// as on a network volume. With `fetch`, `url` is a scratch copy being fetched: each read
/// waits for its bytes, and while the copy isn't whole `first` hears partial maps of the
/// audio decoded so far (`PartialMaps`, ADR 0427). Throws `CancellationError` at the next read once the task is
/// cancelled, `AnalysisError.dsd` for a DSD file, `.nonFiniteSample` for a float sample that
/// isn't a number, `.noAudio` for a file with none and `.shortRead` for one that decodes to
/// under 98% of its stated length. `progress` hears the share read, at
/// most every hundredth, and `first` the map before its deep map is made. `spent` hears the
/// seconds on `clock` inside the decoder's reads and inside the analysis of what they gave,
/// before the first part is made (ADR 0418).
package func mapFile(
    at url: URL, latency: FileLatency? = nil, fetch: ScratchFetch? = nil,
    clock: () -> Double = steadySeconds,
    progress: (Double) -> Void = { _ in }, first: (SongMap) -> Void = { _ in },
    spent: (_ readSeconds: Double, _ analysisSeconds: Double) -> Void = { _, _ in }
) throws -> SongMap {
    guard !dsdFileExtensions.contains(url.pathExtension.lowercased()) else {
        throw AnalysisError.dsd
    }
    let decoder =
        try fetch.map { fetch in
            try FileDecoder(url: url, sizeBytes: fetch.sizeBytes) { fetch.available(through: $0) }
        } ?? FileDecoder(url: url, latency: latency)
    let channels = Int(decoder.fileFormat.mChannelsPerFrame)
    let rateHz = decoder.fileFormat.mSampleRate
    guard let decimator = TapDecimator(floatChannels: channels, sampleRateHz: rateHz) else {
        throw AnalysisError.noAudio
    }
    try decoder.setOutputFormat(clientFormat(rateHz: rateHz, channels: channels, integer: false))
    let builder = SongMapBuilder(
        rateHz: decimator.outputRateHz, startSeconds: Double(decimator.delayFrames) / rateHz)
    let samples = analysisReadFrames * channels
    let chunk = UnsafeMutablePointer<Float>.allocate(capacity: samples)
    defer { chunk.deallocate() }
    var framesRead: Int64 = 0
    var reported = -1
    var readSeconds = 0.0
    var analysisSeconds = 0.0
    var partials = PartialMaps(startedAt: clock())
    while true {
        try Task.checkCancellation()
        let reading = clock()
        let got = try readHop(decoder, into: chunk, frames: analysisReadFrames)
        let read = clock()
        readSeconds += read - reading
        guard got > 0 else { break }
        var sum: Float = 0
        vDSP_sve(chunk, 1, &sum, vDSP_Length(got * channels))
        guard sum.isFinite else { throw AnalysisError.nonFiniteSample }
        decimator.add(chunk, frames: got, at: UInt64(framesRead)) { mono, _ in builder.add(mono) }
        analysisSeconds += clock() - read
        framesRead += Int64(got)
        if let fetch, !fetch.isWhole {
            let decoded = Double(framesRead) / rateHz
            partials.hand(
                decodedSeconds: decoded, clock: clock,
                make: { builder.finish(durationSeconds: decoded, partial: true) }, first)
        }
        if decoder.lengthFrames > 0 {
            let share = Int(100 * framesRead / decoder.lengthFrames)
            if share > reported {
                reported = share
                progress(min(1, Double(share) / 100))
            }
        }
    }
    guard framesRead > 0 else { throw AnalysisError.noAudio }
    if decoder.lengthFrames > 0, Double(framesRead) < shortestRead * Double(decoder.lengthFrames) {
        throw AnalysisError.shortRead(read: framesRead, stated: decoder.lengthFrames)
    }
    spent(readSeconds, analysisSeconds)
    return builder.finish(durationSeconds: Double(framesRead) / rateHz, first: first)
}

/// When the decode of a copy being fetched hands on a partial map (ADR 0427): the first once
/// `firstSeconds` of audio are decoded, enough for a beat and the kind of music, an early sketch
/// (ADR 0529) the director plans a few seconds from, then each
/// `stepSeconds` of audio more, but never sooner than `gapSeconds` after the last, nor than
/// `costShare` times what the last took to make, so the partial maps take at most a
/// twentieth of the decode's thread however long the track, and the director plans again at
/// most every few seconds.
struct PartialMaps {
    static let firstSeconds = 16.0
    static let stepSeconds = 10.0
    static let gapSeconds = 5.0
    static let costShare = 20.0

    private var nextSeconds = firstSeconds
    private var notBefore: Double

    init(startedAt: Double) {
        notBefore = startedAt
    }

    /// Hands `first` the partial map `make` makes of the `decodedSeconds` of audio decoded so
    /// far, when one is due.
    mutating func hand(
        decodedSeconds: Double, clock: () -> Double, make: () -> SongMap,
        _ first: (SongMap) -> Void
    ) {
        let now = clock()
        guard decodedSeconds >= nextSeconds, now >= notBefore else { return }
        first(make())
        let took = clock() - now
        nextSeconds = decodedSeconds + Self.stepSeconds
        notBefore = now + max(Self.gapSeconds, Self.costShare * took)
    }
}
