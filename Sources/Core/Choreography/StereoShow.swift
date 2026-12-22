import Analysis
import simd

/// The stereo image shown in light, colour and where the hits start (ADR 0444), where the
/// sides' force (ADR 0322) moved the flock: a panned hit lights its side of the body, a wide
/// mix gives the two sides a small turn of hue each way, and a hat's, a snare's or a piano
/// note's answer starts on the side its band is panned to. Each is a directed value, the
/// music's amount times a panel lever, 0 the picture without it to the bit. No force here:
/// the light and the hue are drawn, and the hits keep their own forces, weighted by side.
struct StereoShow: Equatable, Sendable {
    /// A band group's pan under this lights nothing and biases no hit: most of the corpus's
    /// groups sit within it on average (its survey, ADR 0444), so a centred mix shows nothing.
    static let deadPan: Float = 0.15
    /// The side's light at a hard-panned onset of 1, at the lever's 1: the glow the steer pass
    /// adds to the particle's light, as the snare's throw adds its own (whole at 1).
    static let light: Float = 3
    /// How fast the side's light rises to an onset and falls after it: the onsets fall over
    /// 0.15 s, and a light that jumps in a frame is a strobe (rule 4).
    static let lightRise: Float = 0.03
    static let lightFall: Float = 0.12
    /// The light a sound sweeping from side to side carries with it, at the end of its swing
    /// (ADR 0506): a third of a hit's, as it lasts.
    static let sweepLight: Float = 1
    /// The width under which the sides keep one hue, and over which they are turned the most:
    /// a usual master reads 0.1 to 0.15 (ADR 0322).
    static let toneWidths: ClosedRange<Float> = 0.15...0.45
    /// The hue's turn each way at the widest, in radians, at the lever's 1.
    static let toneTurn: Float = 0.35
    static let toneSeconds: Float = 2
    /// How fast the hits' side follows the pan.
    static let hitSeconds: Float = 0.25
    /// The share of a hit's strength its far side gives to its near side at a pan of 1, at
    /// most `hitMost`; and how far a note's place moves across the frame at a pan of 1, as a
    /// share of the frame's half width, its place held within `pianoEdge`.
    static let hitBias: Float = 1.6
    static let hitMost: Float = 0.85
    static let pianoShift: Float = 0.5
    static let pianoEdge: Float = 0.92

    /// The light on the left side and the right, eased.
    private(set) var light = SIMD2<Float>.zero
    /// The sides' hue turn, signed, right warmer: 0 for one hue.
    private(set) var tone: Float = 0
    /// Each band group's pan as the hits read it, past `deadPan`, eased, times the lever.
    private(set) var hitPan = SIMD3<Float>.zero

    init() {}

    /// A group's pan past `deadPan`, rescaled so a hard pan is still 1.
    static func panned(_ pan: SIMD3<Float>) -> SIMD3<Float> {
        let past = simd_max(abs(pan) - deadPan, .zero) / (1 - deadPan)
        return SIMD3(
            pan.x < 0 ? -past.x : past.x, pan.y < 0 ? -past.y : past.y,
            pan.z < 0 ? -past.z : past.z)
    }

    /// Eases toward `features`' image, scaled by `fade`, the track's start, and each lever.
    mutating func step(
        _ features: LiveFeatures, fade: Float, lightLever: Float, toneLever: Float,
        hitsLever: Float, dt: Float
    ) {
        let heard = features.isTapped ? fade : 0
        let pan = Self.panned(features.stereo.pan)
        let onsets = features.onsets * heard * lightLever * Self.light
        let target =
            SIMD2((onsets * simd_max(-pan, .zero)).sum(), (onsets * simd_max(pan, .zero)).sum())
            + Self.swept(features.stereo) * heard * lightLever * Self.sweepLight
        for side in 0..<2 {
            let rise = target[side] > light[side]
            light[side] +=
                (target[side] - light[side])
                * SongCues.share(dt, rise ? Self.lightRise : Self.lightFall)
        }
        let wide = TrackCharacter.smooth(features.stereo.width, Self.toneWidths)
        tone +=
            (wide * heard * toneLever * Self.toneTurn - tone)
            * SongCues.share(dt, Self.toneSeconds)
        hitPan +=
            (pan * heard * hitsLever - hitPan)
            * StereoVisuals.follow(features.stereo, seconds: Self.hitSeconds, dt: dt)
    }

    /// How far the sweep surest in `stereo` is to the left and to the right now, 0 to 1 of its
    /// swing.
    static func swept(_ stereo: StereoFeatures) -> SIMD2<Float> {
        let sweep =
            stereo.midSweep.confidence >= stereo.highSweep.confidence
            ? stereo.midSweep : stereo.highSweep
        guard sweep.confidence > 0 else { return .zero }
        let place = min(max(sweep.offset / sweep.depth, -1), 1) * sweep.confidence
        return SIMD2(max(-place, 0), max(place, 0))
    }

    /// What a hat's share and a snare's throw lean to their band's side by, -`hitMost` to
    /// `hitMost`, signed along the camera's right: the hat by the high group, the snare by
    /// the mid and high groups together.
    var hitSides: SIMD2<Float> {
        let hat = hitPan.z * Self.hitBias
        let snare = (hitPan.y + hitPan.z) / 2 * Self.hitBias
        return simd_clamp(
            SIMD2(hat, snare), SIMD2(repeating: -Self.hitMost), SIMD2(repeating: Self.hitMost))
    }

    /// `glints`, the piano's four places and lights, each place moved across the frame toward
    /// the side the mid group is panned to, held inside `pianoEdge`.
    func shifted(_ glints: SIMD16<Float>) -> SIMD16<Float> {
        guard hitPan.y != 0 else { return glints }
        var moved = glints
        for lane in 0..<4 where glints[4 * lane + 2] > 0 {
            moved[4 * lane] = min(
                max(glints[4 * lane] + hitPan.y * Self.pianoShift, -Self.pianoEdge),
                Self.pianoEdge)
        }
        return moved
    }
}
