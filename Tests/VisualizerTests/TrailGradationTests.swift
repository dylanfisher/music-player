import Foundation
import Testing

@testable import Visualizer

/// The slow trails' gradation and the variety between calm tracks (ADR 0257).
@Suite struct TrailGradationTests {
    static let seeds: [UInt32] = Array(1...200)

    static func frames(calm: Float, _ base: TuningValues = TuningValues()) -> [TrailGradation.Frame]
    {
        seeds.map { TrailGradation(seed: $0).frame(calm: calm, wander: 0, base: base) }
    }

    /// Some calm tracks get no trails and most get full ones; some fast tracks get thin ones,
    /// never as thick as a calm track's, and most get none.
    @Test func calmTracksSometimesHaveNoTrailsAndFastOnesSometimesDo() {
        let calm = Self.frames(calm: 0.9)
        let none = calm.filter { $0.weight < 0.02 }.count
        let full = calm.filter { $0.weight > 0.95 }.count
        #expect(none >= 10 && none <= 80, "\(none) of 200 calm tracks have no trails")
        #expect(full >= 80, "\(full) of 200 calm tracks have full trails")
        let fast = Self.frames(calm: 0.05)
        let some = fast.filter { $0.weight > 0.3 }.count
        #expect(some >= 20 && some <= 100, "\(some) of 200 fast tracks have trails")
        #expect(fast.allSatisfy { $0.share <= 0.6 }, "a fast track's trails stay thin")
        #expect(fast.filter { $0.weight > 0.3 }.allSatisfy { $0.endSpeed > 1 })
        #expect(calm.map(\.share).max()! > fast.map(\.share).max()!)
    }

    /// The level moves smoothly with the calm, and a track's appetite takes over a new one's
    /// slowly.
    @Test func theLevelFollowsTheCalmAndTheSeedSmoothly() {
        let base = TuningValues()
        for seed: UInt32 in [3, 9, 27] {
            let gradation = TrailGradation(seed: seed)
            let levels = stride(from: Float(0), through: 1, by: 0.01).map {
                gradation.level(calm: $0, wander: 0, base: base)
            }
            #expect(zip(levels, levels.dropFirst()).allSatisfy { abs($1 - $0) < 0.06 })
        }
        var gradation = TrailGradation(seed: 1)
        let before = gradation.level(calm: 0.9, wander: 0, base: base)
        gradation.reseed(2)
        gradation.step(dt: 0.1)
        let after = gradation.level(calm: 0.9, wander: 0, base: base)
        #expect(abs(after - before) < 0.02)
    }

    /// At no variety every value is the panel's, which is the old split; the bias moves the
    /// level for every track.
    @Test func noVarietyIsTheOldSplitAndTheBiasMovesTheLevel() {
        var old = TuningValues()
        old[.trailVariety] = 0
        for frame in Self.frames(calm: 0.9, old) + Self.frames(calm: 0.05, old) {
            #expect(
                frame.weight == 1 && frame.share == 1 && frame.seconds == 1
                    && frame.endSpeed == 1 && frame.fade == 1 && frame.dark == 1)
        }
        func bare(_ bias: Double, calm: Float) -> Int {
            var values = TuningValues()
            values[.trailBias] = bias
            return Self.frames(calm: calm, values).filter { $0.weight < 0.02 }.count
        }
        #expect(bare(-1, calm: 0.9) > bare(0, calm: 0.9) + 40)
        #expect(bare(1, calm: 0.9) == 0)
        #expect(bare(-1, calm: 0.05) >= bare(0, calm: 0.05))
        #expect(bare(1, calm: 0.05) < bare(0, calm: 0.05) - 40)
    }

    /// The ambience carries the gradation: a calm track whose seed wants none lays none, a fast
    /// one whose seed wants some lays some at a higher end speed.
    @Test func theAmbienceLaysTheGradedTrails() {
        let base = TuningValues()
        func trail(seed: UInt32, calm: Float, speed: Float) -> Ambience.Frame {
            var ambience = Ambience(seed: seed)
            var frame = Ambience.Frame()
            for _ in 0..<(300 * 2) {
                frame = ambience.step(dt: 0.5, calm: calm, topSpeed: speed, lit: 0.4, base: base)
            }
            return frame
        }
        let bare = Self.seeds.first {
            TrailGradation(seed: $0).frame(calm: 0.9, wander: 0, base: base).weight < 0.02
        }!
        let thick = Self.seeds.first {
            TrailGradation(seed: $0).frame(calm: 0.05, wander: 0, base: base).weight > 0.8
        }!
        #expect(trail(seed: bare, calm: 0.9, speed: 0.08).trail < 0.05)
        let fast = trail(seed: thick, calm: 0.05, speed: 0.6)
        #expect(fast.trail > 0.1 && fast.trailEndScale > 2, "\(fast.trail) \(fast.trailEndScale)")
    }

    /// Calm tracks differ in push, pull, spread, pace and the looseness of their formations;
    /// with no variety they don't, and a change of track eases over its seconds.
    @Test func calmTracksDifferInTheirPushPullSpreadAndPace() {
        let drawn = TrailGradationTests.seeds.map { AmbientVariety.draw($0) }
        #expect(Set(drawn.map { Int($0.push * 20) }).count >= 8)
        #expect(drawn.map(\.pull).max()! > 1.2 && drawn.map(\.pull).min()! < 0.85)
        #expect(drawn.map(\.spread).max()! > 0.2 && drawn.map(\.spread).min()! < 0)
        #expect(drawn.map(\.pace).max()! > 1.2 && drawn.map(\.pace).min()! < 0.85)
        var flat = TuningValues()
        flat[.ambientVariety] = 0
        var ambience = Ambience(seed: 9)
        var frame = Ambience.Frame()
        for _ in 0..<600 {
            frame = ambience.step(dt: 0.5, calm: 0.9, topSpeed: 0.08, lit: 0.4, base: flat)
        }
        #expect(abs(frame.spread) < 1e-4 && abs(frame.pace - 1) < 1e-4)
        var other = Ambience(seed: 9)
        for _ in 0..<600 {
            frame = other.step(dt: 0.5, calm: 0.9, topSpeed: 0.08, lit: 0.4, base: TuningValues())
        }
        #expect(frame.spread != 0 || frame.pace != 1)
        // Music that isn't calm gets none of it.
        var restless = Ambience(seed: 9)
        for _ in 0..<600 {
            frame = restless.step(dt: 0.5, calm: 0, topSpeed: 0.5, lit: 0.4, base: TuningValues())
        }
        #expect(frame.spread == 0 && frame.pace == 1)
    }

    /// The track's push and pull leave music that isn't calm and has no takeover alone, and
    /// act on a calm one.
    @Test func varietyActsOnlyWhereTheHazeDoes() {
        func settled(calm: Float, variety: Double) -> Ambience.Frame {
            var base = TuningValues()
            base[.ambientVariety] = variety
            var ambience = Ambience(seed: 9)
            var frame = Ambience.Frame()
            for _ in 0..<600 {
                frame = ambience.step(dt: 0.5, calm: calm, topSpeed: 0.3, lit: 0.9, base: base)
            }
            return frame
        }
        let fast = (settled(calm: 0, variety: 1), settled(calm: 0, variety: 0))
        #expect(fast.0.formationPull == fast.1.formationPull && fast.0.bank == fast.1.bank)
        let calm = (settled(calm: 0.9, variety: 1), settled(calm: 0.9, variety: 0))
        #expect(calm.0.formationPull != calm.1.formationPull && calm.0.bank != calm.1.bank)
    }

    /// A loose track weighs loose formations over tight ones for calm music, a tight one the
    /// other way, and neither changes music that isn't calm.
    @Test func looseTracksWeighLooseFormations() {
        var loose = AmbientVariety(seed: 1)
        var tight = AmbientVariety(seed: 1)
        let looseSeed = TrailGradationTests.seeds.first { AmbientVariety.draw($0).looseness > 0.9 }!
        let tightSeed = TrailGradationTests.seeds.first { AmbientVariety.draw($0).looseness < 0.1 }!
        loose.reseed(looseSeed)
        tight.reseed(tightSeed)
        for _ in 0..<200 {
            loose.step(dt: 1, amount: 1)
            tight.step(dt: 1, amount: 1)
        }
        #expect(loose.weight(.field, calm: 0.9) > 1.4 && loose.weight(.rings, calm: 0.9) < 0.6)
        #expect(tight.weight(.field, calm: 0.9) < 0.6 && tight.weight(.rings, calm: 0.9) > 1.4)
        #expect(loose.weight(.field, calm: 0.1) == 1 && tight.weight(.rings, calm: 0.1) == 1)
    }

    /// The panel's markers show the trail values the director gives: the panel's times the
    /// track's grade, kept on the slider, and the panel's own with no director frame yet.
    @MainActor @Test func theTrailRowsShowTheEffectiveValues() throws {
        let base = TuningValues()
        var direction = Direction(base: base)
        for tune in [Tune.slowTrails, .slowTrailSeconds, .trailSpeed, .tailFade, .darkTrails] {
            #expect(direction.value(of: tune) == base.float(tune), "\(tune.rawValue)")
        }
        direction.ambience.trailShare = 0.25
        direction.ambience.trailSeconds = 2
        direction.ambience.trailEndScale = 3
        direction.ambience.tailFadeScale = 0.5
        direction.ambience.darkShare = 7
        #expect(direction.value(of: .slowTrails) == 0.25)
        #expect(direction.value(of: .slowTrailSeconds) == 2)
        #expect(direction.value(of: .trailSpeed) == 3 * base.float(.trailSpeed))
        #expect(direction.value(of: .tailFade) == 0.5 * base.float(.tailFade))
        #expect(direction.value(of: .darkTrails) == 1, "kept on its slider")
        let live = try #require(TuningPanelModel.live(.trailSpeed, in: direction))
        #expect(live.value == Double(3 * base.float(.trailSpeed)))
    }
}
