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
