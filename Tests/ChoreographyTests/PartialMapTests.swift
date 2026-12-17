import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director planning from partial maps (ADR 0427): maps of the audio decoded so far while
/// the file is fetched, each longer than the last, then the whole.
@Suite(.largeStack) struct PartialMapTests {
    static let fps = DirectorTests.fps

    /// `SongPlanTests.dropMap` cut to its first `seconds`, as a partial map.
    static func partial(_ seconds: Double) -> SongMap {
        let parts = [
            SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
            SongPlanTests.Part(start: 60, kind: .breakdown, intensity: 0.15),
            SongPlanTests.Part(start: 80, kind: .drop, intensity: 0.95, dropRank: 1),
        ].filter { $0.start < seconds }
        var map = SongPlanTests.map(duration: seconds, parts)
        map.partial = true
        return map
    }

    struct Run {
        var planning: [Bool] = []
        var bursts: [Double] = []
        /// The beat clock's phase step each frame past the step its tempo makes.
        var phaseJumps: [Float] = []
        var lines: [String] = []
    }

    /// The director over `SongPlanTests.lull` for `seconds`, handed each of `maps` at its time,
    /// playing at the time.
    static func run(seconds: Double, maps: [(at: Double, map: SongMap)]) -> Run {
        var director = Director()
        director.startTrack(nil, seed: 1)
        var shaping = AudioShaping()
        var run = Run()
        var phase = director.clock.phase
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            for handed in maps where Int(handed.at * fps) == index { director.useMap(handed.map) }
            let features = shaping.features(
                live: SongPlanTests.lull(time), mode: .live,
                smoothingSeconds: TuningValues()[.audioSmoothing], dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: TuningValues(),
                position: time)
            run.planning.append(director.wasPlanning)
            if direction.burst > 0 { run.bursts.append(time) }
            let step = director.clock.phase - phase - Float(1 / fps) / director.clock.beatSeconds
            run.phaseJumps.append(abs(step - step.rounded()))
            phase = director.clock.phase
        }
        run.lines = director.log.lines
        return run
    }

    static func frame(_ seconds: Double) -> Int { Int(seconds * fps) }

    /// A partial map is planned from up to `partialMarginSeconds` before its end and the
    /// director is the live one past that; a longer map planned from again joins the music
    /// as a map arriving mid-song does, the beat clock handing over rather than jumping, and
    /// fires the drop it now covers. Fails if `covers` isn't asked (planning past the margin)
    /// or the plan doesn't `rejoin` (the clock jumps to the grid at once).
    @Test func aPartialMapIsPlannedFromOnlyWhereItCovers() {
        // The longer map's grid is half a beat later, as a grid read from more audio can be.
        var longer = Self.partial(120)
        longer.beats = BeatGrid(
            firstSeconds: SongPlanTests.beat / 2, beatSeconds: SongPlanTests.beat,
            count: Int(119 / SongPlanTests.beat), confidence: 0.8)
        let run = Self.run(seconds: 84, maps: [(0, Self.partial(70)), (70, longer)])
        #expect(run.planning[Self.frame(5)...Self.frame(59.9)].allSatisfy { $0 })
        #expect(run.planning[Self.frame(60.1)...Self.frame(69.9)].allSatisfy { !$0 })
        #expect(run.planning[Self.frame(70.1)...].allSatisfy { $0 })
        #expect(run.lines.contains { $0.contains("live, past the map so far") })
        #expect(run.lines.contains { $0.contains("map so far, to 120 s") })
        let rejoined = run.phaseJumps[Self.frame(70)...Self.frame(71)].max() ?? 0
        #expect(rejoined < 0.1, "the phase stepped \(rejoined) of a beat")
        #expect(run.bursts.filter { $0 >= 79 && $0 < 82 }.count >= 1)
        #expect(run.bursts.allSatisfy { $0 >= 79 }, "bursts \(run.bursts)")
    }

    /// A partial map has no ending to wind down to: it ends where the decode had come to.
    /// Fails if `Score.ending(of:)` reads a partial map's last section as an outro's fade.
    @Test func aPartialMapHasNoEnding() {
        var map = SongPlanTests.map(
            duration: 60,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                SongPlanTests.Part(start: 40, kind: .outro, intensity: 0.05),
            ])
        #expect(Score.ending(of: map) != .cut)
        map.partial = true
        #expect(Score.ending(of: map) == .cut)
    }
}
