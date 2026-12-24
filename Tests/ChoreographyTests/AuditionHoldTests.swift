import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// What the audition's mode holds of the director (ADR 0449), on a hand-built map with
/// sections and two drops: no change of look of its own and no macro-event or field takeover,
/// while bursts and kicks land; leaving hands it back.
@Suite(.largeStack) struct AuditionHoldTests {
    typealias Part = SongPlanTests.Part
    static let fps = SongPlanTests.fps

    /// A minute of hard music in six sections: a breakdown into a drop, twice.
    static let sections = SongPlanTests.map(
        duration: 60,
        [
            Part(start: 0, kind: .main, intensity: 0.7),
            Part(start: 10, kind: .breakdown, intensity: 0.3),
            Part(start: 20, kind: .drop, intensity: 0.95, dropRank: 1),
            Part(start: 30, kind: .main, intensity: 0.6),
            Part(start: 40, kind: .breakdown, intensity: 0.3),
            Part(start: 50, kind: .drop, intensity: 0.9, dropRank: 2),
        ])

    /// What the director did from the audition's start, or 2 s with none, to its leave or the
    /// end: its changes of look, the looks once a key's ease and any palette change running
    /// had landed, the bursts and kicks started, and the macro-events and field
    /// takeovers it started but a drop's own move; and its changes of look from 4 s after a
    /// leave to the end.
    struct Played {
        var changes = 0
        var looks: Set<String> = []
        var bursts = 0
        var kicks = 0
        var takeovers: [String] = []
        var changesAfter = 0
        /// The director's look when the mode began.
        var entryLook = ""
    }

    static let entered = 2.0

    /// The panel's values with macro-events and field takeovers at their most, so the director
    /// off starts some.
    static var base: TuningValues {
        var base = TuningValues.dropMoves
        base[.macroEvents] = 1
        base[.fieldTakeovers] = 2
        return base
    }
    /// How long after a key or a leave the look has landed.
    static let settle = 4.0

    /// `sections` played with `seed` to the end, the mode entered at 2 s by `entry` when
    /// `audition` and left at `leave` by A.
    static func play(
        seed: UInt32, audition auditions: Bool, entry: LookAudition.Press = .rollMajor,
        leave: Double? = nil
    ) -> Played {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(sections)
        var audition = LookAudition()
        var played = Played()
        var (atEntry, afterLeave) = (0, 0)
        let dt = Float(1 / fps)
        let end = leave ?? 60
        for index in 0..<Int(60 * fps) {
            let time = Double(index) / fps
            if index == Int(Self.entered * fps) {
                if auditions {
                    _ = audition.press(
                        entry, base: Self.base, look: director.lookStatus.look, seed: seed)
                }
                atEntry = director.looks.changes
                played.entryLook = director.looks.look.description
            }
            if index == Int(end * fps) { played.changes = director.looks.changes - atEntry }
            if let leave, index == Int(leave * fps) {
                _ = audition.press(
                    .toggle, base: Self.base, look: director.lookStatus.look, seed: seed)
            }
            if let leave, index == Int((leave + Self.settle) * fps) {
                afterLeave = director.looks.changes
            }
            let values = audition.values(
                over: Self.base, dt: dt, beatSeconds: director.clock.beatSeconds)
            director.audition(audition)
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: dt, base: values,
                position: time)
            guard time >= Self.entered, time < end else { continue }
            if time >= Self.entered + Self.settle {
                played.looks.insert(director.looks.look.description)
            }
            if direction.burst > 0 { played.bursts += 1 }
            if direction.kickWave > 0 { played.kicks += 1 }
        }
        if leave == nil { played.changes = director.looks.changes - atEntry }
        played.changesAfter = leave == nil ? 0 : director.looks.changes - afterLeave
        played.takeovers = director.log.lines.filter { line in
            line.contains("field takeover:")
                || line.contains("macro-event:") && !line.contains("for the drop")
                    && !line.contains("let go")
        }
        return played
    }

    /// In the mode the director makes no change of look over a minute of sections and drops,
    /// and starts no macro-event or field takeover but a drop's own move, where the same seed
    /// off changes the look at the sections and starts field takeovers; bursts and kicks land
    /// in the mode as off. Fails if a change of look of the director's own runs
    /// in the mode (`changeLook` not asking the mode), or a field takeover starts in it.
    @Test(arguments: 1...3 as ClosedRange<UInt32>)
    func theModeHoldsTheLookAndHitsStillLand(seed: UInt32) {
        let off = Self.play(seed: seed, audition: false)
        let on = Self.play(seed: seed, audition: true)
        #expect(off.changes >= 3, "seed \(seed): \(off.changes) changes off")
        #expect(off.looks.count >= 2)
        #expect(on.changes == 0, "seed \(seed): \(on.changes) changes in the mode")
        #expect(on.looks.count == 1, "\(on.looks)")
        #expect(!off.takeovers.isEmpty, "seed \(seed): no takeover off")
        #expect(on.takeovers.isEmpty, "\(on.takeovers)")
        #expect(on.bursts > 0, "seed \(seed): no burst in the mode")
        #expect(on.kicks > off.kicks / 2, "seed \(seed): kicks \(on.kicks) of \(off.kicks)")
    }

    /// Leaving hands the director back: after the leave's ease its sections change the look
    /// again. Fails if the director stays held after L.
    @Test func leavingHandsTheDirectorBack() {
        let played = Self.play(seed: 2, audition: true, leave: 25)
        #expect(played.changes == 0)
        #expect(played.changesAfter >= 1, "\(played.changesAfter) changes after the leave")
    }

    /// A turns the mode on holding the director's look as it is, with no roll: over the
    /// sections and drops after, the look is the one on screen when A was pressed. Fails if A
    /// rolls a look as it turns the mode on.
    @Test func aHoldsTheDirectorsLookWithNoRoll() {
        for seed in 1...2 as ClosedRange<UInt32> {
            let played = Self.play(seed: seed, audition: true, entry: .toggle)
            #expect(played.changes == 0)
            #expect(played.looks == [played.entryLook], "seed \(seed): \(played.looks)")
        }
    }
}
