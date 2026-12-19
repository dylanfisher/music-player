import Foundation
import simd

/// Each piano note's answer shaped by the note itself (ADR 0450): its kind by its character,
/// its place on the frame spread in two dimensions, and its size by how hard it was struck.
/// The owner, 2026-12-17, late, on ADR 0441's answers: "still seems like it is a consistent
/// linear line of punches". Each note's place was its key's on `PitchMap`'s diagonal, so a
/// phrase marched along one line; its kind came from the look's turn, whatever the note; and
/// its size took 0.7 to 1 of the glint's by its strength, so every answer was the same short
/// push of about one size.
extension PianoForm {
    /// Two notes this close are one chord, answered as one gesture.
    static let chordSeconds: Float = 0.035
    /// A note struck under `softBelow` is soft; one struck at `loudFrom` or more, with no note
    /// for `aloneSeconds` before it, is a loud note on its own.
    static let softBelow: Float = 0.25
    static let loudFrom: Float = 0.7
    static let aloneSeconds: Float = 0.35
    /// A note's place is its diagonal place with each of x and y drawn on its own, from the
    /// whole of it to `across` the other way: a phrase spreads over the form, not along a
    /// line, and low keys still lean lower and to the left. Inside the box the diagonal place
    /// spans from the frame's middle, which the body reached before: a free draw of 0.4 of
    /// the half width put a high key's answer off a small body into the dark.
    static let across: Float = 0.3
    /// The least half box a key near the middle draws in, so its notes spread too.
    static let leastBox = SIMD2<Float>(0.12, 0.08)
    /// How far a chord's later notes sit from its first, so their answers merge into one
    /// larger shape.
    static let chordSpread: Float = 0.05
    /// An answer's size by its note's strength: from `sizes.lowerBound` for the faintest to
    /// its top for the strongest, in place of the glint's 0.7 to 1. Wider downward only: a
    /// punch half again as strong as a full one threw its plume past where its pull back
    /// reaches, and the plume stayed out.
    static let sizes: ClosedRange<Float> = 0.4...1.05
    /// The places' stream's salt, apart from the draw of kinds.
    static let placeSalt: UInt32 = 0x0450_51A3

    /// The formations whose notes pulse their branches: the owner, 2026-12-17, on Perälä's
    /// cells, "the branches of this cellurlar shape could get pulsed or pushed or light up".
    static let branching: Set<Formation> = [.cells]

    /// The kinds a note's character may ask for on `formation`: the look's own (`kinds(for:)`)
    /// and the swell on every formation, and the pulse on a branching one. On the free looks
    /// the look's own are the press and the glint, so without the swell nearly every note
    /// there was a press.
    static func characterKinds(for formation: Formation) -> [Kind] {
        let own = kinds(for: formation)
        let swelling = own.contains(.swell) ? own : own + [.swell]
        return branching.contains(formation) ? swelling + [.pulse] : swelling
    }

    /// The kind `strength`, the seconds since the last note, `gap`, and whether it came with
    /// others, `chord`, ask for among `suited`; nil for the look's turn. A chord and a soft
    /// note swell, a chord larger; a loud note on its own punches, or on a free look glints.
    /// Where the branches pulse, each of the three pulses them, its size by the note's.
    static func kind(strength: Float, gap: Float, chord: Bool, suited: [Kind]) -> Kind? {
        func first(_ wanted: [Kind]) -> Kind? { wanted.first(where: suited.contains) }
        if chord { return first([.pulse, .swell, .press, .run]) }
        if strength < softBelow { return first([.pulse, .swell, .glint, .press]) }
        if strength >= loudFrom && gap >= aloneSeconds {
            return first([.pulse, .punch, .run, .glint])
        }
        return nil
    }

    /// The lanes for a frame: `keys` and `struck` are each lane's key and the strength it was
    /// struck at (`PianoKeys.laneKeys`, `laneStruck`), the newest first; `strikes` the notes
    /// struck so far; `lever` Piano Answers. A held draw (`pinned`) takes the look's turn
    /// for every note, at its place on the diagonal and its glint's size, as ADR 0441's
    /// measures of each kind read it.
    mutating func answer(
        keys: SIMD4<Float>, struck: SIMD4<Float>, strikes: Int, dt: Float, lever: Float
    ) {
        let isNew = strikes != lastStruckCount
        var fresh = 0
        if isNew {
            while fresh < 4, struck[fresh] > 0,
                !(0..<4).contains(where: { lastKeys[$0] == keys[fresh] })
            {
                fresh += 1
            }
        }
        let gap = sinceStrike
        let chord = isNew && (fresh >= 2 || gap < Self.chordSeconds)
        let chosen =
            isNew && pinned == nil
            ? Self.kind(
                strength: struck[0], gap: gap, chord: chord,
                suited: Self.characterKinds(for: formation))
            : nil
        step(
            strikes: strikes, key: keys[0], dt: dt, lever: lever, chosen: chosen,
            shift: max(fresh, 1))
        sinceStrike = isNew ? 0 : sinceStrike + dt
        if isNew {
            let anchor = chord ? chordPlace ?? drawPlace(of: keys[0]) : drawPlace(of: keys[0])
            chordPlace = anchor
            for lane in 0..<max(fresh, 1) {
                let jitter =
                    lane == 0 && !(chord && fresh < 2)
                    ? SIMD2<Float>.zero
                    : Self.chordSpread
                        * SIMD2(2 * placeRandom.next() - 1, 2 * placeRandom.next() - 1)
                places[Int(keys[lane].rounded())] = anchor + jitter
            }
        }
        lastKeys = keys
        lastStruckCount = strikes
        offsets = .zero
        scales = SIMD4(repeating: 1)
        guard lever > 0, pinned == nil else { return }
        for lane in 0..<4 where struck[lane] > 0 {
            let diagonal = PitchMap.place(of: keys[lane])
            let place = places[Int(keys[lane].rounded())] ?? diagonal
            offsets[2 * lane] = place.x - diagonal.x
            offsets[2 * lane + 1] = place.y - diagonal.y
            let strength = min(struck[lane], 1)
            let glint =
                PianoKeys.sizes.lowerBound
                + (PianoKeys.sizes.upperBound - PianoKeys.sizes.lowerBound) * strength
            scales[lane] =
                (Self.sizes.lowerBound + (Self.sizes.upperBound - Self.sizes.lowerBound)
                    * strength)
                / glint
        }
    }

    /// A new place for a note of `key`: part of its place on the diagonal and a draw.
    private mutating func drawPlace(of key: Float) -> SIMD2<Float> {
        let diagonal = PitchMap.place(of: key)
        let draw = SIMD2(placeRandom.next(), placeRandom.next())
        let box = simd_max(simd_abs(diagonal), Self.leastBox)
        let toward = SIMD2<Float>(diagonal.x < 0 ? -1 : 1, diagonal.y < 0 ? -1 : 1)
        return toward * box * (1 - (1 + Self.across) * draw)
    }
}

extension PianoForm.Lanes {
    /// `glints` with each lane moved by its offset and its light scaled, held within
    /// `edge` of the frame's edges; the glints as they are when the lanes are the glints'.
    package func placed(_ glints: SIMD16<Float>, edge: Float = 0.92) -> SIMD16<Float> {
        guard offsets != .zero || scales != SIMD4(repeating: 1) else { return glints }
        var moved = glints
        for lane in 0..<4 where glints[4 * lane + 2] > 0 {
            moved[4 * lane] = min(max(glints[4 * lane] + offsets[2 * lane], -edge), edge)
            moved[4 * lane + 1] = min(
                max(glints[4 * lane + 1] + offsets[2 * lane + 1], -edge), edge)
            moved[4 * lane + 2] = glints[4 * lane + 2] * scales[lane]
        }
        return moved
    }
}
