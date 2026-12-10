import Analysis
import Foundation
import simd

/// A piano's struck notes as glints in the flock (ADR 0253, ADR 0266): each of the analysis's
/// last four notes lights and gently pushes the particles around a place on the frame, low keys
/// left and high keys right, each key at its own height, as bright as the note was struck and
/// fading as it decays. They come in only once the analysis has held the track piano-like for
/// `enterSeconds`, and go once it hasn't for `leaveSeconds`, easing over `fadeSeconds`, and lift
/// smoothly during loud or solo-piano phrases. Values in, values out.
struct PianoKeys {
    /// The piano confidence over which the track counts as piano-like, and under which it
    /// doesn't.
    static let sure: Float = 0.5
    static let unsure: Float = 0.3
    static let enterSeconds: Float = 2
    static let leaveSeconds: Float = 2
    static let fadeSeconds: Float = 1
    static let liftSeconds: Float = 1.5
    /// Peak extra glint multiplier during loud or solo piano passages.
    static let maxLift: Float = 1.8
    /// How far across the frame the lowest and highest keys sit, as a share of its half
    /// width, and how far up or down a key sits at most, of its half height.
    static let across: Float = 0.85
    static let height: Float = 0.45

    /// How far the glints are in, 0 to 1, eased.
    private(set) var weight: Float = 0
    /// Dynamic brightness lift during loud or solo piano passages, 1 to `maxLift`, eased.
    private(set) var lift: Float = 1
    private var on = false
    private var sureFor: Float = 0
    private var unsureFor: Float = 0

    /// Where a key's glint sits, each from -1 to 1 across and up the frame: by pitch across,
    /// and up by a fixed scramble of the key, so a key always glints in one place.
    static func place(of key: Float) -> SIMD2<Float> {
        let range = LiveFeatures.noteKeys
        let share =
            (key - Float(range.lowerBound)) / Float(range.upperBound - range.lowerBound)
        // The golden angle spreads neighboring keys far apart in height.
        return SIMD2(across * (2 * min(max(share, 0), 1) - 1), height * sin(key * 2.399963))
    }

    /// The glints for a frame of `dt` with `features`, at `amount`, Piano Notes' value: four
    /// of x, y, from -1 to 1 across and up the frame, and light, 0 for none, then 0.
    mutating func step(_ features: LiveFeatures, dt: Float, amount: Float) -> SIMD16<Float> {
        sureFor = features.piano >= Self.sure ? sureFor + dt : 0
        unsureFor = features.piano < Self.unsure ? unsureFor + dt : 0
        if !on && sureFor >= Self.enterSeconds { on = true }
        if on && unsureFor >= Self.leaveSeconds { on = false }
        let target: Float = on && amount > 0 ? 1 : 0
        weight += (target - weight) * SongCues.share(dt, Self.fadeSeconds)
        // Lift piano glints further on loud passages or sparse solo-piano phrases, easing back.
        let loudLift = TrackCharacter.smooth(features.level, 0.5...0.9)
        let soloLift =
            on && features.piano >= 0.7 && features.onsets.x < 0.25 ? Float(1) : Float(0)
        let liftTarget = 1 + (Self.maxLift - 1) * max(loudLift, soloLift)
        lift += (liftTarget - lift) * SongCues.share(dt, Self.liftSeconds)
        var glints = SIMD16<Float>.zero
        guard weight > 0.001, features.isTapped else { return glints }
        for lane in 0..<4 {
            let strength = features.notes[2 * lane + 1]
            guard strength > 0 else { continue }
            let place = Self.place(of: features.notes[2 * lane])
            glints[4 * lane] = place.x
            glints[4 * lane + 1] = place.y
            // Squared, so a soft note is a faint glint and a hard one stands out.
            glints[4 * lane + 2] = amount * weight * lift * strength * strength
        }
        return glints
    }
}

extension FlockRenderer {
    /// How far from the line of sight through a note its glint reaches, in world units, and
    /// how hard it pushes the particles away from that line at its full light, in u/s²: a
    /// soft push, so the flock parts a little around it.
    static let noteReach: Float = 0.12
    static let notePush: Float = 0.9
    /// A glint's light at full strength, on the light a particle has: the steer pass makes
    /// a particle `1 + glint` times as bright.
    static let noteLight: Float = 24

    /// The way the camera looks, unit length: from the eye through the flock's center.
    static func lookWay(_ viewProjection: simd_float4x4) -> SIMD3<Float> {
        let unproject = viewProjection.inverse
        let near = unproject * SIMD4<Float>(0, 0, 0, 1)
        let far = unproject * SIMD4<Float>(0, 0, 1, 1)
        let way = SIMD3(far.x, far.y, far.z) / far.w - SIMD3(near.x, near.y, near.z) / near.w
        return simd_normalize(way)
    }

    /// The glints' places in the world: each on the plane through the flock's center that
    /// faces the camera, where the frame's `x` and `y` fall on it, so a key glints in the
    /// same place on the frame wherever the camera is.
    static func notes(_ glints: SIMD16<Float>, viewProjection: simd_float4x4) -> (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    ) {
        let center = viewProjection * SIMD4<Float>(0, 0, 0, 1)
        let depth = center.z / center.w
        let unproject = viewProjection.inverse
        func note(_ lane: Int) -> SIMD4<Float> {
            guard glints[4 * lane + 2] > 0 else { return .zero }
            let world = unproject * SIMD4(glints[4 * lane], glints[4 * lane + 1], depth, 1)
            return SIMD4(
                world.x / world.w, world.y / world.w, world.z / world.w,
                noteLight * glints[4 * lane + 2])
        }
        return (note(0), note(1), note(2), note(3))
    }
}
