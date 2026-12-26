import Foundation
import simd

/// How the piano's notes act on the form (ADR 0441): each note's answer is a kind, a force on
/// the particles of the form near the note's place, drawn with each look from the kinds that
/// suit its formation. The owner, 2026-12-17, on the glints: "a series of punch outs drawn
/// across a linear line"; asked for "more rounded sphere push", "the branches of this
/// cellurlar shape could get pulsed or pushed or light up", "pushing and forcing in different
/// directions" on "the sides of a shape". A new draw comes with each change of look, from a
/// stream of its own, so the director's other draws keep their order; a look's notes take its
/// two kinds in turn, `every` notes each, so a phrase does not repeat one stamp. Piano Answers
/// at 0 gives every note the glint, as before.
package struct PianoForm {
    /// What a note does to the form, as the steer pass's code for it.
    package enum Kind: Int, CaseIterable, Sendable {
        /// The glint (ADR 0253): lights, and pushes off, what lies near the line of sight.
        case glint = 0
        /// A rounded swell of the surface along its own normal, which rises and settles.
        case swell
        /// A punch outward along the normal that throws a small plume, which falls back.
        case punch
        /// A pulse that runs from the place along the form's own way, lighting its front.
        case run
        /// A press on the form's side from the side of the frame its key sits on.
        case press
        /// A ring out from the place over a cellular form's branches, lighting them and
        /// swelling them out and back as it passes: the branches pulse, no row of holes.
        case pulse
    }

    /// One look's answers.
    package struct Draw: Equatable, Sendable {
        var first = Kind.glint
        var second = Kind.glint
        /// How many notes in a row take one kind before the other: 0 holds `first`.
        var every = 0

        /// The glints, before ADR 0441.
        package static let glints = Draw()

        /// The kind of the look's `note`th note, counted from 0.
        func kind(ofNote note: Int) -> Kind {
            every == 0 || (note / every) % 2 == 0 ? first : second
        }
    }

    /// The kinds that read on a formation's structure and keep its sharp edges and dark (ADR
    /// 0441's pairs: a kind whose lit edge fell past the noise on a formation is not drawn
    /// there). A closed or sheet-like surface swells, is punched and is pressed; the helix's
    /// strands carry a run and are pressed; on the other strand forms and the free looks only
    /// the press kept the edges, so the glint is their other kind.
    static func kinds(for formation: Formation) -> [Kind] {
        switch formation {
        case .sphere, .torus, .nova, .mobius, .tunnel, .sheets, .mirror, .waveTerrain,
            .landscape, .cymatics, .fountain, .shells, .takeover:
            [.swell, .punch, .press]
        case .helix:
            [.run, .press]
        case .torusKnot, .galaxy, .attractor, .lattice, .columns, .rings, .subFlocks, .cells,
            .field, .director, .ribbons, .vortex:
            [.press, .glint]
        }
    }

    /// How often a look alternates its two kinds: every note, every second note, or never.
    static let everies: [(Int, Float)] = [(1, 0.4), (2, 0.3), (0, 0.3)]
    /// The stream's own salt, apart from the director's, so drawing it moves no other pick.
    static let salt: UInt32 = 0x0441_9A0F

    private(set) var draw = Draw.glints
    /// Set by a test or a measure to hold one draw whatever the look.
    var pinned: Draw?
    private var random = SeededRandom(seed: 1)
    private(set) var seed: UInt32?
    private var changes: Int?
    /// The look's notes so far.
    private var notes = 0
    /// Each of the four lanes' kind and the seconds since its note was struck, the lanes as
    /// `PianoKeys` holds them, the newest first.
    private(set) var kinds = SIMD4<Float>.zero
    private(set) var ages = SIMD4<Float>(repeating: 10)
    private var lastStrikes = 0
    private var lastKey: Float?
    /// What `answer` shapes each note by (`PianoFormNotes.swift`): the look's formation, the
    /// seconds since the last note, the keys of the frame before, a stream of its own for the
    /// places, each key's place on the frame as its last note drew it, and the place a chord's
    /// notes gather at.
    var formation = Formation.sphere
    var sinceStrike = Float.infinity
    var lastStruckCount = 0
    var lastKeys = SIMD4<Float>.zero
    var placeRandom = SeededRandom(seed: 1)
    var places: [Int: SIMD2<Float>] = [:]
    /// While a piano leads alone: the stream that turns a punch into a swell or a press, and how
    /// large each key's last note may be, less in a fast run.
    var leadRandom = SeededRandom(seed: 1)
    var paces: [Int: Float] = [:]
    /// How far the piano leads (`NoteLead`), at Piano Answers.
    var lead: Float = 0
    var chordPlace: SIMD2<Float>?
    /// The strengths of the notes of the last gesture by key, and what a chord's newest
    /// key is answered at in place of its own.
    var gesture: [Int: Float] = [:]
    var chords: [Int: Float] = [:]
    /// Each lane's move on the frame from its key's place on `PitchMap`'s diagonal, x and y,
    /// and what its light and push are multiplied by.
    var offsets = SIMD8<Float>.zero
    var scales = SIMD4<Float>(repeating: 1)

    /// Follows the director: a new `seed` starts the stream over from it; a new count of
    /// `changes` of look draws again, from the kinds that suit `formation`.
    mutating func follow(seed: UInt32, changes: Int, formation: Formation) {
        self.formation = formation
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
            placeRandom = SeededRandom(seed: seed ^ Self.placeSalt)
            leadRandom = SeededRandom(seed: seed ^ Self.leadSalt)
            places.removeAll()
            paces.removeAll()
            gesture.removeAll()
            chords.removeAll()
            self.changes = nil
        }
        if let pinned {
            draw = pinned
        } else if changes != self.changes {
            draw = Self.draw(&random, kinds: Self.kinds(for: formation))
            notes = 0
        }
        self.changes = changes
    }

    /// A draw from `random` among `kinds`: two of them, and how often they alternate.
    static func draw(_ random: inout SeededRandom, kinds: [Kind]) -> Draw {
        let first = random.pick(from: kinds, avoiding: nil)
        let second = random.pick(from: kinds, avoiding: first)
        var pick = random.next()
        var every = everies[everies.count - 1].0
        for (each, weight) in everies {
            if pick < weight {
                every = each
                break
            }
            pick -= weight
        }
        return Draw(first: first, second: second, every: every)
    }

    /// The lanes for a frame of `dt`: `strikes`, `PianoKeys.strikes`' count so far, says
    /// whether a note was struck this frame, and `key` the newest lane's key, whether the
    /// lanes moved down for it (a new key) or the newest was struck again. `lever` is Piano
    /// Answers: at 0 every lane is the glint. `chosen`, the kind the note's own character asks
    /// for, stands in for the look's turn; `shift` is how many new keys came with the note, a
    /// chord's, each lane of which takes the same kind.
    mutating func step(
        strikes: Int, key: Float, dt: Float, lever: Float, chosen: Kind? = nil, shift: Int = 1
    ) {
        ages += dt
        if strikes != lastStrikes {
            let kind = Float((chosen ?? draw.kind(ofNote: notes)).rawValue)
            notes += 1
            if lastKey != key {
                for _ in 0..<min(max(shift, 1), 4) {
                    kinds = SIMD4(kind, kinds.x, kinds.y, kinds.z)
                    ages = SIMD4(0, ages.x, ages.y, ages.z)
                }
            } else {
                kinds.x = kind
                ages.x = 0
            }
            lastStrikes = strikes
        }
        lastKey = key
        if lever <= 0 { kinds = .zero }
    }

    /// The lanes as the renderer takes them: each lane's kind and the seconds since its note,
    /// 0 to `PianoForm.oldest`.
    package struct Lanes: Equatable, Sendable {
        package var kinds = SIMD4<Float>.zero
        package var ages = SIMD4<Float>(repeating: PianoForm.oldest)
        /// Each lane's move on the frame, x and y, and the factor on its light, both from the
        /// note's character (`PianoForm.answer`): none for the glints.
        package var offsets = SIMD8<Float>.zero
        package var scales = SIMD4<Float>(repeating: 1)
        /// How far the piano is all the music has (`NoteLead`), which the answers' push, reach
        /// and light grow by.
        package var lead: Float = 0

        /// Every lane a glint: the direction before ADR 0441.
        package static let glints = Lanes()
    }

    /// The age past which no kind acts but by its light, which fades with the note.
    package static let oldest: Float = 2

    var lanes: Lanes {
        Lanes(
            kinds: kinds, ages: simd_min(ages, SIMD4(repeating: Self.oldest)), offsets: offsets,
            scales: scales, lead: lead)
    }
}
