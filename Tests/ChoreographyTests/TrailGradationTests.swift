import Foundation
import Testing

@testable import Choreography

/// The slow trails' gradation and the variety between calm tracks (ADR 0257).
@Suite struct TrailGradationTests {
    static let seeds: [UInt32] = Array(1...200)

    static func frames(
        calm: Float, _ base: TuningValues = TuningValues(), gestural: Float? = nil
    ) -> [TrailGradation.Frame] {
        seeds.map {
            TrailGradation(seed: $0).frame(
                calm: calm, wander: 0, base: base, gestural: gestural)
        }
    }

    /// Some calm tracks get no trails and most get full ones; high-energy driving music keeps
    /// trails near zero so it never blurs, while slow or gestural passages bring controlled
    /// trails back in.
    @Test func calmTracksSometimesHaveNoTrailsAndHighEnergyStaysCrisp() {
        #expect(Tune.darkTrails.defaultValue == 0)
        let calm = Self.frames(calm: 0.9)
        let none = calm.filter { $0.weight < 0.02 }.count
        let full = calm.filter { $0.weight > 0.95 }.count
        #expect(none >= 10 && none <= 80, "\(none) of 200 calm tracks have no trails")
        #expect(full >= 80, "\(full) of 200 calm tracks have full trails")
        let driving = Self.frames(calm: 0.05, gestural: 0)
        let drivingZero = driving.filter { $0.weight < 0.01 }.count
        #expect(drivingZero >= 120, "\(drivingZero) of 200 driving tracks have zero trails")
        #expect(driving.allSatisfy { $0.weight <= 0.15 && $0.share <= 0.2 && $0.seconds <= 0.3 })
        let gestural = Self.frames(calm: 0.05, gestural: 1)
        let some = gestural.filter { $0.weight > 0.3 }.count
        #expect(some >= 20 && some <= 120, "\(some) of 200 gestural passages have trails")
        #expect(gestural.allSatisfy { $0.share <= 0.6 }, "gestural trails stay thinner than calm")
        #expect(gestural.filter { $0.weight > 0.3 }.allSatisfy { $0.endSpeed > 1 })
        #expect(calm.map(\.share).max()! > gestural.map(\.share).max()!)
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
            // The lean runs from driving music's -0.35 to the calm's 0.8 across the calm gate
            // (0.45 to 0.7), so where the gate is steepest a step of 0.01 moves the level by
            // up to 0.069 (0.067 at these seeds).
            #expect(zip(levels, levels.dropFirst()).allSatisfy { abs($1 - $0) < 0.075 })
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

    /// The ambience carries the gradation: a calm track whose seed wants none lays none, a
    /// driving fast track stays minimal with zero dark trails, and entering a gestural/breakdown
    /// passage eases trails in smoothly and drops them again when driving energy returns.
    @Test func theAmbienceLaysTheGradedTrails() {
        let base = TuningValues()
        func run(
            seed: UInt32, calm: Float, speed: Float, moment: TrailGradation.Moment,
            seconds: Int = 30
        ) -> Ambience.Frame {
            var ambience = Ambience(seed: seed)
            var frame = Ambience.Frame()
            for _ in 0..<(seconds * 2) {
                frame = ambience.step(
                    dt: 0.5, calm: calm, topSpeed: speed, lit: 0.4, base: base,
                    trailMoment: moment)
            }
            return frame
        }
        let bare = Self.seeds.first {
            TrailGradation(seed: $0).frame(calm: 0.9, wander: 0, base: base).weight < 0.02
        }!
        let gesturalSeed = Self.seeds.first {
            TrailGradation(seed: $0).frame(calm: 0.05, wander: 0, base: base, gestural: 1).weight
                > 0.8
        }!
        let bareCalm = run(
            seed: bare, calm: 0.9, speed: 0.08, moment: TrailGradation.Moment(calm: 0.9),
            seconds: 120)
        #expect(bareCalm.trail < 0.05 && bareCalm.darkShare == 0)
        var ambience = Ambience(seed: gesturalSeed)
        var frame = Ambience.Frame()
        let driving = TrailGradation.Moment(calm: 0.05, drive: 0.85)
        for _ in 0..<20 {
            frame = ambience.step(
                dt: 0.5, calm: 0.05, topSpeed: 0.6, lit: 0.4, base: base, trailMoment: driving)
        }
        #expect(frame.trail < 0.08, "driving energy stays crisp: \(frame.trail)")
        #expect(frame.darkShare == 0)
        let breakdown = TrailGradation.Moment(calm: 0.05, drive: 0.2, isBreakdown: true)
        for _ in 0..<20 {
            frame = ambience.step(
                dt: 0.5, calm: 0.05, topSpeed: 0.6, lit: 0.4, base: base, trailMoment: breakdown)
        }
        #expect(
            frame.trail > 0.1 && frame.trailEndScale > 2, "\(frame.trail) \(frame.trailEndScale)")
        for _ in 0..<20 {
            frame = ambience.step(
                dt: 0.5, calm: 0.05, topSpeed: 0.6, lit: 0.4, base: base, trailMoment: driving)
        }
        #expect(frame.trail < 0.08, "driving return clears trails swiftly: \(frame.trail)")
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

    /// The slow trails' light and the spread between the shortest and longest are panel
    /// values the director scales, and their rows' markers show what the trails use.
    @Test func theTrailsLightAndSpreadArePanelValues() {
        func settled(_ values: TuningValues) -> Ambience.Frame {
            var ambience = Ambience(seed: 4)
            var frame = Ambience.Frame()
            for _ in 0..<200 {
                frame = ambience.step(dt: 0.5, calm: 1, topSpeed: 0.01, lit: 0.5, base: values)
            }
            return frame
        }
        var base = TuningValues()
        base[.trailVariety] = 0
        let usual = settled(base)
        #expect(usual.trail > 0.1 && usual.trailSpread > 0.1)
        var changed = base
        changed[.slowTrailLight] = 2 * Tune.slowTrailLight.defaultValue
        changed[.slowTrailSpread] = 2 * Tune.slowTrailSpread.defaultValue
        let doubled = settled(changed)
        #expect(abs(doubled.trail / usual.trail - 2) < 1e-3)
        #expect(abs(doubled.trailSpread / usual.trailSpread - 2) < 1e-3)
        var direction = Direction(base: changed)
        #expect(direction.value(of: .slowTrailLight) == changed.float(.slowTrailLight))
        #expect(direction.value(of: .slowTrailSpread) == changed.float(.slowTrailSpread))
        direction.ambience = usual
        #expect(direction.value(of: .slowTrailLight) == usual.trail)
        #expect(direction.value(of: .slowTrailSpread) == usual.trailSpread)
    }
}
