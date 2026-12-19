import Analysis
import Foundation
import Playback

/// Where the app gets a song's map and the played position (ADR 0249): the visualizer reads no
/// file itself. `map` maps the file at a path, from the cache or by reading it once, handing
/// the map's first part to its second argument as soon as it is made, before the deep map
/// (ADR 0274); `position` is where playback is, with the item and file it belongs to and
/// whether it plays, nil with nothing loaded; `timings` is how long the map of a path took, as
/// far as it has come, nil for one not asked for lately (ADR 0418); `upcoming` is the paths of
/// the tracks that play next, at most so many, in order (ADR 0420).
public struct SongSource {
    public var map:
        @MainActor (String, _ first: @escaping @Sendable (SongMap) -> Void) async throws
            -> SongMap
    public var position: @MainActor () async -> PlayedPosition?
    package var timings: @MainActor (String) -> SongMapTimings?
    package var upcoming: @MainActor (Int) async -> [String]

    package init(
        map:
            @escaping @MainActor (String, _ first: @escaping @Sendable (SongMap) -> Void)
            async throws -> SongMap,
        position: @escaping @MainActor () async -> PlayedPosition?,
        timings: @escaping @MainActor (String) -> SongMapTimings? = { _ in nil },
        upcoming: @escaping @MainActor (Int) async -> [String] = { _ in [] }
    ) {
        self.map = map
        self.position = position
        self.timings = timings
        self.upcoming = upcoming
    }
}

/// The played position between the app's reports of it, which come four times a second and
/// can each be tens of milliseconds off. It runs on at the clock's pace while the app says
/// playback plays, and holds while it's paused; a report near where it has run to is caught up
/// with gradually, the position running at most `catchUp` faster or slower than the clock, so
/// it never steps back; a report further off is a seek, jumped to and counted in `seeks`. It
/// never runs on more than `longestRun` past the last report, so a stalled one can't carry it
/// far; a report after a stall that lands within the time the stall held it back is taken
/// up at once, not counted as a seek. The playing rate is taken as 1. A report can arrive after
/// the position has answered for a later time, as on the frames' queue (ADR 0278): it is
/// carried forward to that time before it is compared, so a late report neither holds the
/// position back nor counts as a seek.
package struct PlayPosition {
    static let seekSeconds = 0.3
    static let catchUp = 0.5
    static let longestRun = 1.0

    private var value: Double?
    private var at = 0.0
    private var behind = 0.0
    /// Whether the last report said playback plays.
    private(set) var playing = false
    private var reportedAt = 0.0
    /// How many reports were seeks since the first.
    private(set) var seeks = 0

    package init() {}

    /// The app reported `seconds`, playing or paused, at `reported`; nil, nothing loaded.
    mutating func report(_ seconds: Double?, playing: Bool, at reported: Double) {
        guard var seconds else {
            value = nil
            behind = 0
            self.playing = false
            return
        }
        let now = max(reported, at)
        if playing { seconds += now - reported }
        // A main-thread stall past `longestRun` held the position while playback went on.
        let stalled = playing ? max(reported - reportedAt - Self.longestRun, 0) : 0
        let ran = self.seconds(at: now)
        if let ran, abs(seconds - ran) <= Self.seekSeconds {
            behind = seconds - ran
        } else {
            let caughtUp = ran.map { seconds > $0 && seconds - $0 <= stalled + Self.seekSeconds }
            if value != nil, caughtUp != true { seeks += 1 }
            value = seconds
            at = now
            behind = 0
        }
        self.playing = playing
        reportedAt = reported
    }

    /// The position at `now`, nil before a report or with nothing loaded. `now` only moves
    /// forward.
    mutating func seconds(at now: Double) -> Double? {
        guard var value else { return nil }
        let until = min(now, reportedAt + Self.longestRun)
        let dt = max(until - at, 0)
        at = max(at, now)
        if playing {
            let step = min(max(behind, -Self.catchUp * dt), Self.catchUp * dt)
            value += dt + step
            behind -= step
        }
        self.value = value
        return value
    }
}

/// The played position as the director takes it: the seconds into the track, how many
/// seeks there have been, so the director knows a jump from playing on, and whether the app
/// last said playback plays.
package struct SongPosition: Equatable {
    package var seconds: Double
    package var seeks: Int
    package var playing = true
}

/// Fetches the map of each track the visualizer hears of, in a task cancelled when the track
/// changes, and asks for the played position every `pollSeconds`. What comes back for a track
/// no longer playing is dropped, and so is a position of another file, as at a gapless change
/// before the app says the next track started. The same file played again, another item, is a
/// new start: `restarted` hears of it, and a map that failed is asked for again.
///
/// A map arrives in two parts (ADR 0274): its first part, then the whole with its deep map.
/// `mapped` hears the first to arrive, and the whole again where the first had no deep map,
/// since the plan reads the deep map's bars, stops and build-ups; the director plans again
/// from where the track has played. `map` is the whole once it is ready. The sound layers
/// come last, with the whole (ADR 0279): `layered` hears the first map with them, after
/// `mapped` where the same map is news to both, as when the whole comes from the store.
/// While a file on a network volume is fetched, partial maps of the audio decoded so far come
/// before the first part, each longer than the last (ADR 0427), and `mapped` hears each.
/// After a change of the analysis, the file's map of an older revision comes first, and
/// `mapped` hears it, then this revision's once its deep map is made (ADR 0436).
///
/// Once the map of the track playing is whole, with its layers, the maps of the next
/// `mappedAhead` tracks in the queue are made, one at a time, so a track is mapped before it
/// plays (ADR 0420). A change of track stops that, but for the map of the track that now
/// plays (ADR 0421); a change of the queue that takes away the track being mapped ahead stops
/// its map and goes on with the queue as it is.
@MainActor
package final class SongFollower {
    static let pollSeconds = 0.25
    /// The tracks after the one playing that are mapped ahead, at most.
    static let mappedAhead = 2

    private let source: SongSource
    private let clock: () -> Double
    private var path: String?
    /// The item the position's reports are of, nil until the first.
    private var item: Int?
    private var task: Task<Void, Never>?
    /// Maps the tracks ahead, once the track playing is mapped.
    private var ahead: Task<Void, Never>?
    /// The track whose map is being made ahead, nil when none is.
    private(set) var mappingAhead: String?
    /// Whether the queue is being asked whether `mappingAhead` still comes.
    private var askingQueue = false
    private var polling = false
    private var lastPoll = -Double.infinity
    private var position = PlayPosition()
    /// Counts the tracks followed, so a position asked for under the last one is dropped.
    private var generation = 0
    /// The map of the track playing, once its first part is ready, and whole once the deep map
    /// is.
    package private(set) var map: SongMap?
    /// Hears the map of the track playing once its first part is ready, and again once its deep
    /// map is; `failed` hears why there is none.
    package var mapped: (SongMap) -> Void = { _ in }
    /// Hears the map of the track playing once it has its sound layers.
    package var layered: (SongMap) -> Void = { _ in }
    package var failed: (String) -> Void = { _ in }
    /// Hears that the track playing started again as another item.
    package var restarted: () -> Void = {}
    /// Hears each report the position takes, in order, so another `PlayPosition` fed them
    /// runs the same (ADR 0278).
    package var reported: (PlayReport) -> Void = { _ in }

    /// `clock` gives seconds on a steady clock, the one the frames are drawn by.
    package init(source: SongSource, clock: @escaping () -> Double) {
        self.source = source
        self.clock = clock
    }

    /// How long the map of the track playing took, as far as it has come (ADR 0418).
    package var timings: SongMapTimings? { path.flatMap { source.timings($0) } }

    /// The track playing now: a new path cancels the last map and starts this one's.
    package func follow(path: String?) {
        guard path != self.path else { return }
        self.path = path
        startOver()
        map = nil
        // The track mapped ahead that now plays keeps its map going: the new ask joins it
        // (ADR 0421), and its loop ends once it is done.
        stopMappingAhead(keepingMapOf: path)
        fetchMap()
    }

    private func startOver() {
        generation += 1
        item = nil
        report(PlayReport(seconds: nil, playing: false, at: clock()))
    }

    private func fetchMap() {
        task?.cancel()
        task = nil
        guard let path else { return }
        let source = source
        let first: @Sendable (SongMap) -> Void = { [weak self] map in
            Task { @MainActor in self?.took(map, of: path) }
        }
        task = Task { [weak self] in
            do {
                let map = try await source.map(path, first)
                self?.took(map, of: path)
                self?.mapAhead(after: path)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.path == path else { return }
                self.task = nil
                self.failed("no map of the track: \(error)")
            }
        }
    }

    /// Takes `map`, of the file at `path`, a partial map, a first part or the whole, telling
    /// `mapped` of the first to arrive, of each partial map longer than the last (ADR 0427),
    /// of a first part after partial ones and of a deep map after a first part without one,
    /// and `layered` of the first with sound layers; a partial map after a longer one or after
    /// a map of the whole track, and a first part after the whole, are dropped, as is a map
    /// without sound layers after one with them (ADR 0279). A map of an older revision
    /// (`SongMap.stale`, ADR 0436) is taken before any but a partial map, and stands until this
    /// revision's map has its deep map, which `mapped` hears, and `layered` too if it has its
    /// layers; the partial maps and first part before that are dropped.
    private func took(_ map: SongMap, of path: String) {
        guard self.path == path else { return }
        if let had = self.map, had.stale || map.stale {
            guard had.stale ? !map.stale && !map.partial && map.deep != nil : had.partial
            else { return }
            self.map = map
            mapped(map)
            if map.layers != nil { layered(map) }
            return
        }
        guard map.deep != nil || self.map?.deep == nil,
            map.layers != nil || self.map?.layers == nil
        else { return }
        if map.partial, let had = self.map,
            !had.partial || had.durationSeconds >= map.durationSeconds
        {
            return
        }
        let news =
            self.map == nil || map.deep != nil && self.map?.deep == nil
            || self.map?.partial == true
        let layers = map.layers != nil && self.map?.layers == nil
        self.map = map
        if news { mapped(map) }
        if layers { layered(map) }
    }

    /// Whether playback played at the last report of it.
    package var isPlaying: Bool { position.playing }

    /// Maps the tracks coming after `playing`, one at a time, while it plays: as the queue
    /// stands before each, the first not yet tried, up to `mappedAhead`.
    private func mapAhead(after playing: String) {
        guard path == playing else { return }
        stopMappingAhead()
        let source = source
        ahead = Task(priority: .utility) { [weak self] in
            var tried: Set<String> = [playing]
            while !Task.isCancelled {
                let coming = await source.upcoming(Self.mappedAhead)
                guard let next = self?.next(after: playing, in: coming, tried: tried) else {
                    return
                }
                tried.insert(next)
                // try?: a map that fails was logged where it was asked for, and a cancel ends
                // the loop at its condition; the next track is tried either way.
                _ = try? await source.map(next) { _ in }
            }
        }
    }

    /// The first of `coming` not in `tried`, which is then the track mapped ahead; nil, and
    /// none mapped ahead, once the track playing isn't `playing` or the loop was stopped.
    private func next(after playing: String, in coming: [String], tried: Set<String>)
        -> String?
    {
        guard path == playing, !Task.isCancelled else { return nil }
        mappingAhead = coming.first { !tried.contains($0) }
        return mappingAhead
    }

    private func stopMappingAhead(keepingMapOf kept: String? = nil) {
        if mappingAhead == nil || mappingAhead != kept { ahead?.cancel() }
        ahead = nil
        mappingAhead = nil
    }

    /// Asks the queue whether the track being mapped ahead still comes, and when it doesn't,
    /// stops its map and maps ahead again from the queue as it is.
    private func checkAhead() {
        guard let mapping = mappingAhead, !askingQueue, let playing = path else { return }
        askingQueue = true
        let source = source
        Task { [weak self] in
            let coming = await source.upcoming(Self.mappedAhead)
            guard let self else { return }
            self.askingQueue = false
            guard self.mappingAhead == mapping, self.path == playing, !coming.contains(mapping)
            else { return }
            self.mapAhead(after: playing)
        }
    }

    /// The played position at `now`, asking the app again when it's due.
    package func position(at now: Double) -> SongPosition? {
        if !polling, now - lastPoll >= Self.pollSeconds {
            polling = true
            lastPoll = now
            let source = source
            let asked = generation
            Task { [weak self] in
                let reported = await source.position()
                guard let self else { return }
                self.polling = false
                guard self.generation == asked else { return }
                self.take(reported)
                self.checkAhead()
            }
        }
        return position.position(at: now)
    }

    /// Takes a report of the position, dropping one of another file.
    func take(_ reported: PlayedPosition?) {
        guard let reported else {
            report(PlayReport(seconds: nil, playing: false, at: clock()))
            return
        }
        guard reported.url.path == path else { return }
        if let item, reported.item != item {
            startOver()
            restarted()
            if map == nil, task == nil { fetchMap() }
        }
        item = reported.item
        report(PlayReport(seconds: reported.seconds, playing: reported.isPlaying, at: clock()))
    }

    private func report(_ report: PlayReport) {
        position.take(report)
        reported(report)
    }
}

/// A report of the played position, at `at` on the frames' clock; nil seconds, nothing loaded.
package struct PlayReport: Sendable, Equatable {
    package var seconds: Double?
    package var playing: Bool
    package var at: Double
}

extension PlayPosition {
    package mutating func take(_ report: PlayReport) {
        self.report(report.seconds, playing: report.playing, at: report.at)
    }

    /// The position at `now` as the director takes it, nil before a report or with nothing
    /// loaded.
    package mutating func position(at now: Double) -> SongPosition? {
        seconds(at: now).map { SongPosition(seconds: $0, seeks: seeks, playing: playing) }
    }
}
