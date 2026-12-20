import Foundation

/// The populations (ADR 0457): the three species (ADR 0259) as the map's bass, voice and
/// drums (ADR 0279). Species 0 is the bass's, 1 the voice's and 2 the drums', the order of the
/// band groups (lows, mids, highs) whose level each species' force already follows. From which
/// layers play, the director sets how hard each species is drawn to each one's density, a row
/// a species over the old chase matrix's by the share, what each species' hits are multiplied
/// by and its light. The drums' population chases the bass's, which flees it, while both play,
/// and scatters when the bass drops out; the voice's gathers apart while the voice sings, and
/// melts into the others while it doesn't; a population whose layer is gone loosens, dims and
/// is drawn back into the playing ones. Each playing population is drawn to a place of its
/// own (`Places`).
package enum Populations {
    /// What the renderer reads on a step.
    package struct Frame: Equatable, Sendable {
        /// How far the rows, hits and light replace the species' own: the lever while the map
        /// has layers, given way to a held shape; 0 for the species as before.
        package var share: Float = 0
        /// The species' weight the populations ask, under which the director's own stays.
        package var weight: Float = 0
        /// Each species' row: how hard it is drawn to the bass's, the voice's and the drums'
        /// density, its own included; negative flees.
        package var bass = SIMD3<Float>.zero
        package var voice = SIMD3<Float>.zero
        package var drums = SIMD3<Float>.zero
        /// What each species' hits (the kick's and the snare's pushes and glow) and light are
        /// multiplied by, bass, voice and drums.
        package var hits = SIMD3<Float>(repeating: 1)
        package var light = SIMD3<Float>(repeating: 1)
        /// Each population's centre in world units, and how hard it is drawn there, bass,
        /// voice and drums (`Places`); pulls 0 for none.
        package var bassAt = SIMD3<Float>.zero
        package var voiceAt = SIMD3<Float>.zero
        package var drumsAt = SIMD3<Float>.zero
        package var pulls = SIMD3<Float>.zero

        package static let none = Frame()
    }

    /// Each layer's presence, bass, voice and drums, eased over `easeSeconds`; `known` once
    /// the map has given layers at a position.
    struct Presence {
        var value = SIMD3<Float>.zero
        var known = false
        var places = Places()

        mutating func step(_ presence: LayerEvents.Presence?, dt: Float) {
            guard let presence else {
                known = false
                return
            }
            known = true
            func on(_ part: Bool?) -> Float { part == true ? 1 : 0 }
            let aim = SIMD3(on(presence.bass), on(presence.voice), on(presence.drums))
            value += (aim - value) * SongCues.share(max(dt, 0), Populations.easeSeconds)
            places.step(value, dt: dt)
        }
    }

    /// How fast a layer's coming or going shows: a couple of beats.
    static let easeSeconds: Float = 1.5
    /// A population's pull to its own while its layer plays, and its push from it while not.
    static let gather: Float = 1.2
    static let loosen: Float = 0.4
    /// The drums' chase of the bass, the bass's flight from the drums, the drums' scatter
    /// with the bass gone, the voice's distance from the others while it sings, theirs from
    /// it, and its pull to them while it doesn't. The chase is the centres' (`Places`) more
    /// than the densities': at the first step's 1.5 the drums' population climbed into the
    /// bass's and the two never parted.
    static let chase: Float = 0.3
    static let flee: Float = 1
    static let scatter: Float = 0.8
    static let apart: Float = 1
    static let room: Float = 0.5
    static let melt: Float = 0.6
    /// The species' weight at a share of 1 with a layer playing, over Species Life's range.
    static let weight: Float = 1.5
    /// Each species' share of the hits' glow with the drums playing: the drums' own the most.
    /// The others' stay near half or over, and a silent one's light at `gone`, as lower ones
    /// cost the frame its lit share.
    static let hitShares = SIMD3<Float>(0.7, 0.5, 1.6)
    /// A population's light with its layer gone and playing.
    static let gone: Float = 0.7
    static let playing: Float = 1.2

    /// The frame at Populations `lever` for `presence`, given way by `held`.
    static func frame(lever: Float, presence: Presence, held: Float) -> Frame {
        let share = min(max(lever, 0), 1) * (1 - min(max(held, 0), 1))
        guard share > 0, presence.known else { return .none }
        let (b, v, d) = (presence.value.x, presence.value.y, presence.value.z)
        func own(_ p: Float) -> Float { gather * p - loosen * (1 - p) }
        let melted = melt * (1 - v) - apart * v
        var frame = Frame(share: share)
        frame.weight = share * weight * (0.5 + 0.5 * max(b, v, d))
        frame.bass = SIMD3(own(b), -room * v, -flee * d * b)
        frame.voice = SIMD3(melted, own(v), melted)
        frame.drums = SIMD3(chase * b * d, -room * v, own(d) - scatter * (1 - b) * d)
        let hits = SIMD3<Float>(repeating: 1) + (hitShares - 1) * d
        frame.hits = 1 + share * (hits - 1)
        frame.light = 1 + share * (gone + (playing - gone) * presence.value - 1)
        frame.bassAt = presence.places.bass
        frame.voiceAt = presence.places.voice
        frame.drumsAt = presence.places.drums
        let others = SIMD3(max(v, d), max(b, d), max(b, v))
        frame.pulls = share * pull * (presence.value + rejoin * (1 - presence.value) * others)
        return frame
    }
}

extension Director {
    /// The populations on `direction` from the panel's Populations and the layers' presence,
    /// given way to a takeover, a macro-event or a drop's move but not to a field form, which
    /// held the flock so often the populations were rarely seen (ADR 0457); none
    /// where the GPU may not run the species. Out of line, so the step's frame stays small.
    @inline(never)
    mutating func stepPopulations(_ direction: inout Direction, base: TuningValues) {
        let held = max(
            direction.look.shape.takeover, direction.macro.weight, dropMoves.closing)
        direction.populations =
            speciesAllowed
            ? Populations.frame(
                lever: base.float(.populations), presence: layers.population, held: held)
            : .none
    }
}
