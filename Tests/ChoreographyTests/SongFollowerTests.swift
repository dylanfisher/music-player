import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Playback

/// The song's map and the played position as the visualizer gets them from the app
/// (ADR 0249).
@Suite struct SongFollowerTests {
    @Test func thePositionRunsOnWhilePlayingAndHoldsWhilePaused() {
        var position = PlayPosition()
        #expect(position.seconds(at: 0) == nil)
        position.report(10, playing: true, at: 0)
        #expect(abs(position.seconds(at: 0.1)! - 10.1) < 1e-9)
        // A stalled report runs on no further than a second.
        #expect(abs(position.seconds(at: 5)! - 11) < 1e-9)
        // Paused, it holds at once: nothing runs on from the reports' difference.
        var paused = PlayPosition()
        paused.report(10, playing: true, at: 0)
        paused.report(10.25, playing: false, at: 0.25)
        #expect(paused.seconds(at: 2) == 10.25)
        // A seek while paused jumps and runs nowhere.
        paused.report(40, playing: false, at: 2.25)
        #expect(paused.seconds(at: 3) == 40)
        #expect(paused.seeks == 1)
        paused.report(nil, playing: false, at: 4)
        #expect(paused.seconds(at: 4) == nil)
    }

    /// Reports 30 ms either side of the truth four times a second: the position never steps
    /// back, stays within the noise, and counts no seek; a real jump is one.
    @Test func noisyReportsNeverStepTheBackPosition() {
        var position = PlayPosition()
        var random = SeededRandom(seed: 7)
        var last = -Double.infinity
        for frame in 0..<(120 * 60) {
            let now = Double(frame) / 120
            if frame % 30 == 0 {
                position.report(
                    now + Double(random.next() * 0.06 - 0.03), playing: true, at: now)
            }
            let seconds = position.seconds(at: now)!
            #expect(seconds >= last, "stepped back at \(now)")
            #expect(abs(seconds - now) < 0.08, "\(seconds) at \(now)")
            last = seconds
        }
        #expect(position.seeks == 0)
        position.report(30, playing: true, at: 60)
        #expect(position.seeks == 1 && position.seconds(at: 60) == 30)
    }

    /// A main-thread stall of two seconds holds the position a second short; the next report,
    /// where playback really is, is taken up as playing on, not a seek, and a jump past the
    /// stall still is one.
    @Test func aReportAfterAStallIsNoSeek() {
        var position = PlayPosition()
        position.report(10, playing: true, at: 0)
        #expect(abs(position.seconds(at: 0.25)! - 10.25) < 1e-9)
        position.report(12.25, playing: true, at: 2.25)
        #expect(position.seeks == 0)
        #expect(abs(position.seconds(at: 2.25)! - 12.25) < 1e-9)
        position.report(40, playing: true, at: 5)
        #expect(position.seeks == 1)
    }

    /// Reports four times a second that reach the position 30 ms or 350 ms after they were
    /// taken, while it's asked 120 times a second, as on the frames' queue (ADR 0278): the
    /// position keeps to where playback is and counts no seek.
    @Test func lateReportsNeitherHoldThePositionBackNorSeek() {
        for delay in [0.03, 0.35] {
            var position = PlayPosition()
            var waiting: [Double] = []
            var worst = 0.0
            for frame in 0..<(120 * 5) {
                let now = Double(frame) / 120
                if frame % 30 == 0 { waiting.append(now) }
                while let taken = waiting.first, taken + delay <= now {
                    waiting.removeFirst()
                    position.report(taken, playing: true, at: taken)
                }
                guard let seconds = position.seconds(at: now) else { continue }
                worst = max(worst, abs(seconds - now))
            }
            #expect(worst < 0.002, "\(worst) s off with reports \(delay) s late")
            #expect(position.seeks == 0, "with reports \(delay) s late")
        }
    }

    /// A report of another file, as at a gapless change before the app says the next track
    /// started, is dropped; the same file as another item starts the track over, and asks
    /// again for a map that failed.
    @MainActor @Test func anotherFilesPositionIsDroppedAndAReplayRestarts() async {
        var asked = 0
        let follower = SongFollower(
            source: SongSource(
                map: { _, _ in
                    asked += 1
                    throw Failure()
                }, position: { nil }), clock: { 0 })
        var restarts = 0
        var failures = 0
        follower.restarted = { restarts += 1 }
        follower.failed = { _ in failures += 1 }
        follower.follow(path: "/a.flac")
        await Self.settle { failures == 1 }
        let a = URL(fileURLWithPath: "/a.flac")
        follower.take(PlayedPosition(seconds: 5, item: 1, url: a, isPlaying: true))
        #expect(follower.position(at: 0)?.seconds == 5)
        follower.take(
            PlayedPosition(
                seconds: 0.1, item: 2, url: URL(fileURLWithPath: "/b.flac"), isPlaying: true))
        #expect(follower.position(at: 0)?.seconds == 5)
        #expect(restarts == 0)
        follower.take(PlayedPosition(seconds: 0.2, item: 3, url: a, isPlaying: true))
        #expect(restarts == 1)
        #expect(follower.position(at: 0)?.seconds == 0.2)
        await Self.settle { failures == 2 }
        #expect(asked == 2)
    }

    /// The panel shows how long the map of the track playing took (ADR 0418): the follower
    /// asks the source for the times of the path it follows, and none with nothing playing.
    @MainActor @Test func theTimesShownAreThoseOfTheTrackPlaying() {
        var timings = SongMapTimings(fileBytes: 41_200_000)
        timings.readSeconds = 38.25
        timings.firstSeconds = 40.5
        let follower = SongFollower(
            source: SongSource(
                map: { _, _ in
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                    throw Failure()
                },
                position: { nil }, timings: { $0 == "/a.flac" ? timings : nil }),
            clock: { 0 })
        #expect(follower.timings == nil)
        follower.follow(path: "/a.flac")
        #expect(follower.timings == timings)
        let readouts = TuningReadouts(
            nominalSeconds: 1.0 / 120, particles: 1, headroom: 1, timestep: .fixed,
            stepSeconds: 1.0 / 120, features: .untapped, analysisTimings: follower.timings,
            gpuName: "", system: "")
        #expect(readouts.lines.last == "  41.2 MB, reads 38.2 s, first part at 40.5 s")
        follower.follow(path: "/b.flac")
        #expect(follower.timings == nil)
        follower.follow(path: nil)
    }

    struct Failure: Error, CustomStringConvertible {
        var description: String { "unreadable" }
    }

    /// Waits, a bounded number of turns, for `done`.
    @MainActor static func settle(_ done: () -> Bool) async {
        for _ in 0..<1000 where !done() { await Task.yield() }
    }

    /// A map arrives in two parts (ADR 0274): the director hears the first part as soon as it
    /// is made, and the whole map, with its deep map, when it follows.
    @MainActor @Test func theFirstPartIsHeardThenTheDeepMap() async throws {
        let first = SongPlanTests.dropMap
        let whole = Self.deepened(first)
        let follower = SongFollower(
            source: SongSource(
                map: { [whole] _, hand in
                    hand(first)
                    try await Task.sleep(nanoseconds: 100_000_000)
                    return whole
                }, position: { nil }), clock: { 0 })
        var mapped: [SongMap] = []
        follower.mapped = { mapped.append($0) }
        follower.follow(path: "/a.flac")
        for _ in 0..<200 where follower.map == nil {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(mapped == [first] && follower.map == first)
        for _ in 0..<400 where follower.map?.deep == nil {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(follower.map == whole)
        #expect(mapped == [first, whole])
    }

    /// `map` cut to its first `seconds`, as a partial map (ADR 0427).
    static func partial(_ seconds: Double) -> SongMap {
        var map = SongPlanTests.map(
            duration: seconds, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9)])
        map.partial = true
        return map
    }

    /// Partial maps come before the first part while the file is fetched (ADR 0427): the
    /// director hears each longer than the last, then the first part and the whole; a
    /// shorter partial, or one after the track's whole map, is dropped. Fails if `took` drops
    /// a second partial (as before, a first part after a first part was no news) or takes a
    /// partial after the whole map.
    @MainActor @Test func partialMapsAreHeardAsTheyGrowThenTheWhole() async throws {
        let first = SongPlanTests.dropMap
        let whole = Self.deepened(first)
        let follower = SongFollower(
            source: SongSource(
                map: { [whole] _, hand in
                    for seconds in [30.0, 60, 45, 90] { hand(Self.partial(seconds)) }
                    hand(first)
                    hand(Self.partial(100))
                    try await Task.sleep(nanoseconds: 50_000_000)
                    return whole
                }, position: { nil }), clock: { 0 })
        var mapped: [SongMap] = []
        follower.mapped = { mapped.append($0) }
        follower.follow(path: "/a.flac")
        for _ in 0..<400 where follower.map?.deep == nil {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        await Self.settle { false }
        #expect(mapped.map(\.durationSeconds) == [30, 60, 90, 120, 120])
        #expect(mapped.map(\.partial) == [true, true, true, false, false])
        #expect(follower.map == whole)
    }

    /// The map with its sound layers isn't replaced by the same deep map without them handed
    /// on late (ADR 0279).
    @MainActor @Test func aMapWithoutLayersDoesntReplaceOneWithThem() async throws {
        let deep = Self.deepened(SongPlanTests.dropMap)
        var whole = deep
        whole.layers = SoundLayers(
            voice: SoundLayers.Layer(
                reader: .soundAnalysis,
                strength: Data(
                    count: SoundLayers.secondCount(durationSeconds: deep.durationSeconds)),
                present: []))
        let follower = SongFollower(
            source: SongSource(
                map: { [whole] _, hand in
                    Task {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        hand(deep)
                    }
                    return whole
                }, position: { nil }), clock: { 0 })
        follower.follow(path: "/a.flac")
        try await Task.sleep(nanoseconds: 150_000_000)
        #expect(follower.map == whole)
    }

    /// `layered` hears the first map with sound layers of the track playing (ADR 0279): after
    /// `mapped` when the whole comes at once, as from the store; once, after the deep map,
    /// when they come later; never for a track no longer playing. Fails if `took` doesn't call
    /// `layered`, calls it before `mapped`, or calls it for each map with layers
    /// (`self.map?.layers == nil` to `true`).
    @MainActor @Test func layeredHearsTheFirstMapWithLayersOfTheTrackPlaying() async throws {
        let deep = Self.deepened(SongPlanTests.dropMap)
        var whole = deep
        whole.layers = SoundLayers(
            voice: SoundLayers.Layer(
                reader: .soundAnalysis,
                strength: Data(
                    count: SoundLayers.secondCount(durationSeconds: deep.durationSeconds)),
                present: []))
        let follower = SongFollower(
            source: SongSource(
                map: { [whole] path, hand in
                    switch path {
                    case "stored": return whole
                    case "slow":
                        // Handed on after the track has changed.
                        Task {
                            try? await Task.sleep(nanoseconds: 50_000_000)
                            hand(whole)
                        }
                        try await Task.sleep(nanoseconds: 10_000_000_000)
                        return whole
                    default:
                        hand(deep)
                        try await Task.sleep(nanoseconds: 20_000_000)
                        hand(whole)
                        return whole
                    }
                }, position: { nil }), clock: { 0 })
        var heard: [String] = []
        follower.mapped = { heard.append($0.layers == nil ? "mapped" : "mapped with layers") }
        follower.layered = { heard.append($0 == whole ? "layered" : "layered another") }
        follower.follow(path: "stored")
        await Self.settle { heard.count == 2 }
        #expect(heard == ["mapped with layers", "layered"])
        heard = []
        follower.follow(path: "handed")
        for _ in 0..<100 where heard.count < 2 { try await Task.sleep(nanoseconds: 5_000_000) }
        await Self.settle { false }
        #expect(heard == ["mapped", "layered"])
        heard = []
        follower.follow(path: "slow")
        follower.follow(path: nil)
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(heard.isEmpty)
    }

    /// `map` with a deep map of its sections and nothing else.
    static func deepened(_ map: SongMap) -> SongMap {
        var whole = map
        let first = map
        whole.deep = DeepMap(
            bars: nil, tempoSpans: [], keys: [], chordChangesPerBar: 0, chordConfidence: 0,
            chroma: Data(), dissonance: Data(), sections: first.sections,
            readings: first.sections.map { _ in
                DeepMap.SectionReading(
                    letter: 0, prime: false, letterConfidence: 0, rhythm: .noPulse, swing: 0,
                    rhythmConfidence: 0, fakeDrop: nil)
            }, refrain: nil, refrainConfidence: 0, pulses: [], reverbSeconds: 0,
            reverbConfidence: 0, grain: 0, grainConfidence: 0, moments: [], loudnessRangeDB: 0,
            arc: .other, arcConfidence: 0, peakSeconds: 0, units: [], surprise: Data(),
            head: DeepMap.Edge(level: 0, bands: Array(repeating: 0, count: 16), silent: true),
            tail: DeepMap.Edge(level: 0, bands: Array(repeating: 0, count: 16), silent: true))
        return whole
    }

    @MainActor @Test func aMapForATrackNoLongerPlayingIsDroppedAndAFailureIsSaid() async {
        let map = SongPlanTests.dropMap
        let follower = SongFollower(
            source: SongSource(
                map: { path, _ in
                    switch path {
                    case "slow":
                        try await Task.sleep(nanoseconds: 10_000_000_000)
                        return map
                    case "bad": throw Failure()
                    default: return map
                    }
                }, position: { nil }), clock: { 0 })
        var mapped: [SongMap] = []
        var failures: [String] = []
        follower.mapped = { mapped.append($0) }
        follower.failed = { failures.append($0) }
        follower.follow(path: "slow")
        follower.follow(path: "fast")
        await Self.settle { !mapped.isEmpty }
        #expect(mapped.count == 1 && follower.map == map)
        follower.follow(path: "bad")
        #expect(follower.map == nil)
        await Self.settle { !failures.isEmpty }
        #expect(failures == ["no map of the track: unreadable"], "\(failures)")
        #expect(mapped.count == 1)
    }
}

/// Maps ahead (ADR 0420): a stand-in source whose queue the test sets, whose maps of the paths
/// in `held` wait until released or cancelled, and which records the asks in order, the
/// cancels, and the most maps at once.
@MainActor final class AheadSource {
    var queue: [String] = []
    var held: Set<String> = []
    private(set) var asked: [String] = []
    private(set) var cancelled: [String] = []
    private(set) var running = 0
    private(set) var mostAtOnce = 0

    var source: SongSource {
        SongSource(
            map: { [self] path, _ in try await map(path) }, position: { nil },
            upcoming: { [self] count in Array(queue.prefix(count)) })
    }

    func release(_ path: String) { held.remove(path) }

    private func map(_ path: String) async throws -> SongMap {
        asked.append(path)
        running += 1
        mostAtOnce = max(mostAtOnce, running)
        defer { running -= 1 }
        do {
            for _ in 0..<6000 where held.contains(path) {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
        } catch {
            cancelled.append(path)
            throw error
        }
        return SongFollowerTests.deepened(SongPlanTests.dropMap)
    }
}

extension SongFollowerTests {
    /// Waits, up to 10 s of real time, for `done`: the maps ahead run on tasks of their own.
    @MainActor static func waitFor(_ done: () -> Bool) async throws {
        for _ in 0..<1000 where !done() { try await Task.sleep(nanoseconds: 10_000_000) }
    }

    /// Once the track playing is mapped, the next two in the queue are mapped, in order, one at
    /// a time, and no third. Fails if the cap isn't kept, if two run at once, or if a map
    /// ahead starts before the track playing has its map.
    @MainActor @Test func theNextTwoTracksAreMappedAheadOneAtATime() async throws {
        let stand = AheadSource()
        stand.queue = ["/b.flac", "/c.flac", "/d.flac"]
        stand.held = ["/a.flac", "/b.flac"]
        let follower = SongFollower(source: stand.source, clock: { 0 })
        follower.follow(path: "/a.flac")
        try await Self.waitFor { stand.asked == ["/a.flac"] }
        // Nothing ahead while the track playing has no map.
        for _ in 0..<20 { await Task.yield() }
        #expect(stand.asked == ["/a.flac"])
        stand.release("/a.flac")
        try await Self.waitFor { stand.asked == ["/a.flac", "/b.flac"] }
        #expect(follower.mappingAhead == "/b.flac")
        stand.release("/b.flac")
        try await Self.waitFor { follower.mappingAhead == nil && stand.running == 0 }
        #expect(stand.asked == ["/a.flac", "/b.flac", "/c.flac"])
        #expect(stand.mostAtOnce == 1)
        follower.follow(path: nil)
    }

    /// A queue change that takes away the track being mapped ahead stops its map and maps
    /// what comes now; a change of track stops the maps ahead.
    @MainActor @Test func aQueueChangeDropsWhatNoLongerComes() async throws {
        let stand = AheadSource()
        stand.queue = ["/b.flac", "/c.flac"]
        stand.held = ["/b.flac", "/d.flac"]
        let follower = SongFollower(source: stand.source, clock: { 0 })
        follower.follow(path: "/a.flac")
        try await Self.waitFor { follower.mappingAhead == "/b.flac" }
        stand.queue = ["/d.flac", "/c.flac"]
        // The queue is asked again with the position's poll.
        var now = 0.0
        try await Self.waitFor {
            now += SongFollower.pollSeconds
            _ = follower.position(at: now)
            // b's map hears its cancel on a turn of its own.
            return follower.mappingAhead == "/d.flac" && !stand.cancelled.isEmpty
        }
        #expect(stand.cancelled == ["/b.flac"])
        stand.queue = []
        follower.follow(path: "/e.flac")
        try await Self.waitFor { stand.cancelled.count == 2 }
        #expect(stand.cancelled == ["/b.flac", "/d.flac"])
        #expect(follower.mappingAhead == nil)
        follower.follow(path: nil)
    }
}

extension SongFollowerTests {
    /// The track being mapped ahead that starts playing keeps its map ahead going, which the
    /// mapper joins with the new ask (ADR 0421); the loop ahead ends once it is done.
    @MainActor @Test func theTrackMappedAheadThatPlaysKeepsItsMap() async throws {
        let stand = AheadSource()
        stand.queue = ["/b.flac", "/c.flac"]
        stand.held = ["/b.flac"]
        let follower = SongFollower(source: stand.source, clock: { 0 })
        follower.follow(path: "/a.flac")
        try await Self.waitFor { follower.mappingAhead == "/b.flac" }
        stand.queue = ["/c.flac"]
        follower.follow(path: "/b.flac")
        try await Self.waitFor { stand.asked.count == 3 }
        #expect(stand.asked == ["/a.flac", "/b.flac", "/b.flac"])
        stand.release("/b.flac")
        try await Self.waitFor { stand.asked.count == 4 && stand.running == 0 }
        #expect(stand.cancelled.isEmpty)
        // Ahead of b now, from the queue as it is, and the old loop added nothing.
        #expect(stand.asked == ["/a.flac", "/b.flac", "/b.flac", "/c.flac"])
        follower.follow(path: nil)
    }
}

extension SongFollowerTests {
    /// After a change of the analysis (ADR 0436): the older revision's map, with its layers, is
    /// heard first; this revision's partial maps and first part are dropped while it stands;
    /// this revision's deep map replaces it, and its layers are heard when they come. An older
    /// map after this revision's whole map is dropped. Fails if `took` drops this revision's
    /// deep map after the older map (the stale branch dropped: a map without layers after one
    /// with them), or takes a partial map after the older map.
    @MainActor @Test func anOlderMapStandsUntilThisRevisionsDeepMap() async throws {
        let deep = Self.deepened(SongPlanTests.dropMap)
        var layered = deep
        layered.layers = SoundLayers(
            voice: SoundLayers.Layer(
                reader: .soundAnalysis,
                strength: Data(
                    count: SoundLayers.secondCount(durationSeconds: deep.durationSeconds)),
                present: []))
        var older = layered
        older.stale = true
        let follower = SongFollower(
            source: SongSource(
                map: { [deep, layered] _, hand in
                    hand(older)
                    hand(Self.partial(30))
                    hand(SongPlanTests.dropMap)
                    hand(deep)
                    hand(layered)
                    hand(older)
                    try await Task.sleep(nanoseconds: 20_000_000)
                    return layered
                }, position: { nil }), clock: { 0 })
        var heard: [String] = []
        follower.mapped = { heard.append($0.stale ? "older" : $0 == deep ? "deep" : "other") }
        follower.layered = { heard.append($0.stale ? "older's layers" : "layers") }
        follower.follow(path: "/a.flac")
        for _ in 0..<400 where follower.map != layered {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        await Self.settle { false }
        #expect(heard == ["older", "older's layers", "deep", "layers"])
        #expect(follower.map == layered)
    }
}
