import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What a piano's notes do to the form (ADR 0441): a draw of two kinds a look, from the kinds
/// that suit its formation, out of a stream of its own.
@Suite(.largeStack) struct PianoFormTests {
    /// A director over 60 s of a piece of notes seven a second (`PianoKeysTests.notes`), its
    /// direction each frame, at Piano Answers `answers`.
    static func directions(answers: Double, seed: UInt32 = 7) -> [Direction] {
        var director = Director(seed: seed)
        var base = TuningValues()
        base[.pianoAnswers] = answers
        let played = PianoKeysTests.notes(seconds: 60)
        return (0..<(60 * 60)).map { frame in
            director.step(
                features: PianoKeysTests.features(Double(frame) / 60, played), occupancy: nil,
                dt: 1.0 / 60, base: base)
        }
    }

    /// The draw is the director's alone to make but moves none of its other draws: with
    /// Piano Answers at 1 every frame's direction is the one at 0 but for the lanes, and at 0
    /// the lanes are every one a glint, the direction before ADR 0441. At 1 the lanes take
    /// kinds over the run, more than one and not only the glint. Mutations: the draw from the
    /// director's own stream (`random` in place of the salted one: the looks move); the lanes
    /// written at 0 (they are not the glints').
    @Test func theAnswersMoveNoOtherDrawAndTheLeverAt0IsTheGlints() {
        let started = Date()
        let on = Self.directions(answers: 1)
        let off = Self.directions(answers: 0)
        var kinds: Set<Float> = []
        for (frame, (answered, glinted)) in zip(on, off).enumerated() {
            #expect(glinted.pianoLanes == .glints, "frame \(frame)'s lanes at 0")
            var same = answered
            same.pianoLanes = glinted.pianoLanes
            if same != glinted {
                Issue.record("frame \(frame) moved by the answers")
                break
            }
            for lane in 0..<4 where answered.pianoLanes.ages[lane] < 1 {
                kinds.insert(answered.pianoLanes.kinds[lane])
            }
        }
        #expect(kinds.contains { $0 > 0 } && kinds.count >= 2, "kinds struck: \(kinds.sorted())")
        #expect(Date().timeIntervalSince(started) < 60)
    }

    /// Over 200 seeds of each formation, a look's draw takes two different kinds, both among
    /// those that suit it: a surface never runs, only the helix runs, nothing but a press or a
    /// glint comes on a free look, and a surface never glints; across seeds each suited kind
    /// comes. Mutation: `kinds(for:)` giving every kind to every formation (a sphere runs, the
    /// field swells).
    @Test func aFormationOnlyGetsTheKindsThatSuitIt() {
        for formation in Formation.allCases {
            let suited = Set(PianoForm.kinds(for: formation))
            var seen: Set<PianoForm.Kind> = []
            for seed in 0..<200 {
                var form = PianoForm()
                form.follow(seed: UInt32(seed), changes: 1, formation: formation)
                let draw = form.draw
                #expect(draw.first != draw.second, "\(formation) drew \(draw)")
                #expect(suited.contains(draw.first) && suited.contains(draw.second))
                seen.formUnion([draw.first, draw.second])
            }
            #expect(seen == suited, "\(formation) drew \(seen)")
            #expect(suited.contains(.run) == (formation == .helix), "\(formation)")
        }
        for surface in [Formation.sphere, .torus, .shells, .sheets, .cymatics] {
            #expect(!PianoForm.kinds(for: surface).contains(.glint))
        }
        for free in [Formation.field, .ribbons, .vortex, .galaxy, .cells] {
            #expect(Set(PianoForm.kinds(for: free)) == [.press, .glint], "\(free)")
        }
    }

    /// The draw comes from its own stream: the same seed and changes draw the same, a change
    /// of look draws again, and a draw holds between changes. Mutation: a draw on every
    /// follow (the draw moves with no change of look).
    @Test func theDrawFollowsTheLookFromItsOwnStream() {
        func draws(seed: UInt32) -> [PianoForm.Draw] {
            var form = PianoForm()
            return (1...12).flatMap { changes in
                (0..<3).map { _ in
                    form.follow(seed: seed, changes: changes, formation: .sphere)
                    return form.draw
                }
            }
        }
        let first = draws(seed: 3)
        #expect(first == draws(seed: 3))
        #expect(first != draws(seed: 4))
        for look in 0..<12 {
            #expect(
                first[3 * look] == first[3 * look + 1] && first[3 * look] == first[3 * look + 2])
        }
        #expect(Set(first.map { "\($0)" }).count >= 4, "\(Set(first.map { "\($0)" }))")
    }

    /// A look's notes take its two kinds in turn, `every` notes each, so a phrase doesn't
    /// stamp one kind; a new note moves the lanes down with their kinds and ages, and a note
    /// struck again on the newest key renews the newest lane alone. Mutations: every note the
    /// first kind (no turn); the lanes not moved down for a new key.
    @Test func aLooksNotesTakeItsTwoKindsInTurn() {
        var form = PianoForm()
        form.pinned = PianoForm.Draw(first: .swell, second: .punch, every: 2)
        form.follow(seed: 1, changes: 1, formation: .sphere)
        var kinds: [Float] = []
        for note in 1...6 {
            form.step(strikes: note, key: Float(60 + note), dt: 0.1, lever: 1)
            kinds.append(form.kinds.x)
        }
        #expect(kinds == [1, 1, 2, 2, 1, 1], "\(kinds)")
        #expect(form.kinds == SIMD4(1, 1, 2, 2), "\(form.kinds)")
        #expect(abs(form.ages.y - 0.1) < 1e-5 && abs(form.ages.w - 0.3) < 1e-5, "\(form.ages)")
        form.step(strikes: 7, key: 66, dt: 0.1, lever: 1)
        #expect(form.kinds == SIMD4(2, 1, 2, 2) && form.ages.x == 0, "\(form.kinds)")
        #expect(abs(form.ages.y - 0.2) < 1e-5, "\(form.ages)")
        form.step(strikes: 7, key: 66, dt: 0.1, lever: 0)
        #expect(form.kinds == .zero)
    }

    /// On the cells a chord, a soft note and a loud note on its own pulse the branches; on
    /// every other formation no note pulses, and each character asks for what it did before.
    /// Mutation: the pulse in `characterKinds` for every formation fails the sphere's.
    @Test func aCellularLooksNotesPulseItsBranches() {
        let cells = PianoForm.characterKinds(for: .cells)
        #expect(cells.contains(.pulse))
        for (strength, gap, chord) in [(0.5, 1, true), (0.1, 1, false), (0.9, 1, false)]
            as [(Float, Float, Bool)]
        {
            #expect(
                PianoForm.kind(strength: strength, gap: gap, chord: chord, suited: cells)
                    == .pulse)
        }
        #expect(PianoForm.kind(strength: 0.5, gap: 1, chord: false, suited: cells) == nil)
        for formation in Formation.allCases where formation != .cells {
            let suited = PianoForm.characterKinds(for: formation)
            #expect(!suited.contains(.pulse), "\(formation)")
        }
        let sphere = PianoForm.characterKinds(for: .sphere)
        #expect(PianoForm.kind(strength: 0.5, gap: 1, chord: true, suited: sphere) == .swell)
        #expect(PianoForm.kind(strength: 0.9, gap: 1, chord: false, suited: sphere) == .punch)
        let field = PianoForm.characterKinds(for: .field)
        #expect(PianoForm.kind(strength: 0.9, gap: 1, chord: false, suited: field) == .glint)
    }
}
