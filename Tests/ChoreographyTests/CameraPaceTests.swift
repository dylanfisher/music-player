import Foundation
import Testing

@testable import Choreography

/// The least an ordinary eased camera move lasts (ADR 0446).
@Suite struct CameraPaceTests {
    static let dt: Float = 1 / 120
    static let beat: Float = 60 / 139.5

    /// The cuts over `seconds` of music this hard and calm at 139.5 BPM, a section every 32
    /// beats and a phrase every 16, `formation` shown, at Camera Pace `pace`: each step's
    /// frame and whether a tween ran, and the length of each tween started, with whether a
    /// sequence ran then. With `drops`, a drop every 64 beats is prepared for over its last 16.
    static func run(
        seed: UInt32, hardness: Float, calm: Float, formation: Formation, pace: Float,
        seconds: Float = 120, drops: Bool = false
    ) -> (frames: [CameraCuts.Frame], tweens: [(seconds: Float, inSequence: Bool)]) {
        var cuts = CameraCuts(seed: seed)
        var (frames, tweens) = ([CameraCuts.Frame](), [(seconds: Float, inSequence: Bool)]())
        var (time, beats) = (Float(0), 0)
        var last: CameraCuts.Tween?
        for _ in 0..<Int(seconds / dt) {
            time += dt
            let phase = time / beat - (time / beat).rounded(.down)
            let began = Int((time / beat).rounded(.down)) > beats
            if began { beats += 1 }
            let due = ShotMove.fires(timeToBeat: (1 - phase) * beat, dt: dt)
            var moment = CameraCuts.Moment(
                beatBegan: began, barLine: began && beats % 4 == 0,
                downbeat: began && beats % 16 == 0, sectionStart: began && beats % 32 == 0,
                hardness: hardness, calm: calm, formation: formation, beatDue: due,
                barDue: due && (beats + 1) % 4 == 0, timeToBeat: (1 - phase) * beat,
                beatSeconds: beat, turnCeiling: 2.5, rollCeiling: 0.06, pace: pace, beats: beats)
            if drops {
                let into = (time / beat).truncatingRemainder(dividingBy: 64) - 48
                moment.toPreparation = max(-into, 0) * beat
                moment.preparation = max(into, 0) / 16
            }
            frames.append(cuts.step(dt: dt, moment: moment, rate: 1))
            if let tween = cuts.tween, tween.elapsed <= dt, tween != last {
                tweens.append((tween.duration, cuts.activeSequence != nil))
            }
            last = cuts.tween
        }
        return (frames, tweens)
    }

    /// On medium music a phrase's rotation and a section's turn last at least the pace, near
    /// enough that they still arrive on a beat: at 6 s none is shorter than 6 s less half a
    /// beat, where at 0 the 8-beat rotations last 3.4 s and the turns under a second.
    /// Mutations: `startRotation`'s `paced` not passed by the medium tier, fails; the gentle
    /// tween not lengthened, fails on the older looks (no views, so section turns).
    @Test func anOrdinaryMoveLastsThePace() {
        for formation in [Formation.torus, .director] {
            for seed in UInt32(1)...4 {
                let paced = Self.run(
                    seed: seed, hardness: 0.45, calm: 0.1, formation: formation, pace: 6)
                let ordinary = paced.tweens.filter { !$0.inSequence }.map(\.seconds)
                #expect(!ordinary.isEmpty, "\(formation) seed \(seed) made no move")
                #expect(
                    ordinary.allSatisfy { $0 >= 6 - 0.5 * Self.beat },
                    "\(formation) seed \(seed): \(ordinary)")
                let own = Self.run(
                    seed: seed, hardness: 0.45, calm: 0.1, formation: formation, pace: 0)
                #expect(own.tweens.contains { $0.seconds < 4 }, "\(formation) seed \(seed)")
            }
        }
    }

    /// A paced move is at rest by the start of a drop's preparation, or doesn't start: over
    /// medium music with a drop every 64 beats none runs in the 16 beats before one, though a
    /// phrase's downbeat falls on their first, and none is cut under the pace, where at a pace
    /// of 0 the rotations run into them. Mutation: `fitted` returning the length given fails.
    @Test func aPacedMoveEndsBeforeADropsPreparation() {
        for formation in [Formation.torus, .director] {
            var ran = 0
            for seed in UInt32(1)...4 {
                func prepared(_ frames: [CameraCuts.Frame]) -> Int {
                    zip(frames, frames.dropFirst()).enumerated().filter { index, pair in
                        let beats = (Float(index) * Self.dt / Self.beat)
                            .truncatingRemainder(dividingBy: 64)
                        return beats > 48.1 && beats < 63.9 && !pair.1.cut
                            && abs(pair.1.angle - pair.0.angle) > 1e-5
                    }.count
                }
                let paced = Self.run(
                    seed: seed, hardness: 0.45, calm: 0.1, formation: formation, pace: 6,
                    drops: true)
                #expect(prepared(paced.frames) == 0, "\(formation) seed \(seed)")
                #expect(!paced.tweens.isEmpty, "\(formation) seed \(seed) made no move")
                #expect(paced.tweens.allSatisfy { $0.seconds >= 6 - 0.51 * Self.beat })
                ran += prepared(
                    Self.run(
                        seed: seed, hardness: 0.45, calm: 0.1, formation: formation, pace: 0,
                        drops: true
                    ).frames)
            }
            #expect(ran > 0, "\(formation): the case is not here")
        }
    }

    /// No pace makes a move longer than `CameraPace.most` and a beat, by which it arrives.
    @Test func aMoveLastsTenSecondsAtMost() {
        #expect(CameraPace.lengthened(2, pace: 30) == CameraPace.most)
        #expect(CameraPace.lengthened(12, pace: 4) == 12)
        #expect(CameraPace.lengthened(0.5, pace: 0) == 0.5)
        let paced = Self.run(
            seed: 2, hardness: 0.45, calm: 0.1, formation: .director, pace: 10, seconds: 60)
        #expect(paced.tweens.allSatisfy { $0.seconds <= CameraPace.most + Self.beat })
    }

    /// Hard music's sequences keep their beat-locked steps whatever the pace: up to the first
    /// sequence's end, the frames at a pace of 8 are those at 0, its eased steps among them.
    /// Mutation: every rotation paced (`startRotation`'s `paced` true for a pattern's steps
    /// too), fails.
    @Test func theBeatsMovesKeepTheirLength() {
        var checked = 0
        for seed in UInt32(1)...12 {
            let own = Self.run(
                seed: seed, hardness: 0.9, calm: 0.1, formation: .torus, pace: 0, seconds: 60)
            guard let first = own.tweens.first(where: { $0.inSequence }) else { continue }
            let paced = Self.run(
                seed: seed, hardness: 0.9, calm: 0.1, formation: .torus, pace: 8, seconds: 60)
            let firstOrdinary = own.tweens.firstIndex { !$0.inSequence } ?? own.tweens.count
            #expect(
                Array(paced.tweens.prefix(firstOrdinary)).map(\.seconds)
                    == Array(own.tweens.prefix(firstOrdinary)).map(\.seconds),
                "seed \(seed), first eased step \(first.seconds) s")
            checked += 1
        }
        #expect(checked >= 3, "only \(checked) seeds ran an eased step")
    }

    /// The director directs the pace (rule 7): over 5 minutes, a calm track's stays longer
    /// than a hard one's ever is, and the panel's 0 is 0 on both, so the moves keep their own
    /// lengths. Mutation: the row's calm and hard factors swapped, fails.
    @Test func theDirectorLengthensItOnCalmMusic() {
        func paces(calm: Float, hardness: Float, panel: Double) -> ClosedRange<Float> {
            var base = TuningValues()
            base[.cameraPace] = panel
            var orchestrator = ParameterOrchestrator(seed: 3)
            var (low, high) = (Float.infinity, -Float.infinity)
            for index in 0..<(300 * 30) {
                let values = orchestrator.step(
                    base: base,
                    moment: ParameterOrchestrator.Moment(
                        dt: 1.0 / 30, driftRate: 1, fade: 1, depth: base.float(.driftDepth),
                        calm: calm, hardness: hardness, drive: 0.5, isBreakdown: false,
                        build: 0, sectionKind: nil))
                guard index >= 60 * 30 else { continue }
                (low, high) = (min(low, values.cameraPace), max(high, values.cameraPace))
            }
            return low...high
        }
        let calm = paces(calm: 0.9, hardness: 0.1, panel: 4)
        let hard = paces(calm: 0.05, hardness: 0.9, panel: 4)
        #expect(calm.lowerBound > hard.upperBound, "calm \(calm), hard \(hard)")
        #expect(calm.lowerBound >= 5 && hard.upperBound <= 4.5, "calm \(calm), hard \(hard)")
        #expect(paces(calm: 0.9, hardness: 0.1, panel: 0) == 0...0)
        #expect(paces(calm: 0.05, hardness: 0.9, panel: 0) == 0...0)
    }
}
