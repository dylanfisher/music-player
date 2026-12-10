import Analysis
import simd

/// What the music's harmony, timbre and arrangement do to the color (ADR 0258): the key's hue
/// and the chord's bend (`KeyHue`), how warm or cool the sound is, and which layers are in
/// (`ElementLayers`). `step` gives a `Frame` each step; the director pulls its base hue by it
/// and the renderer hands the rest to the shaders and the trails' fade. Values in, values out.
struct Colorist {
    /// What a step gives the renderer.
    struct Frame: Equatable {
        /// The key's hue, and how far the base hue is pulled to it, 0 to 1.
        var keyHue: Float = 0
        var keyPull: Float = 0
        /// How far, in turns, the palettes' hue bends toward the chord's.
        var chordBend: Float = 0
        /// How warm the sound is, 0 (cool, bright and thin) to 1 (warm and dark), and how far
        /// the base hue is pulled to the hue of that warmth.
        var warmth: Float = 1
        var warmthPull: Float = 0
        /// What the saturation is multiplied by: a kick on its own holds nearly one hue.
        var richness: Float = 1
        /// The share of particles recolored for each element that is in beyond the kick: the
        /// hats, the bass, the synths and mids.
        var accents = SIMD3<Float>.zero

        /// No harmony, a warm sound, every layer's color.
        static let neutral = Frame()

        /// `hue` pulled toward the key's, then toward the warmth's.
        func pulled(_ hue: Float) -> Float {
            let keyed = KeyHue.pull(hue, toward: keyHue, share: keyPull)
            return KeyHue.pull(keyed, toward: Colorist.hue(warmth: warmth), share: warmthPull)
        }
    }

    /// The hues a warm and a cool sound lean to: orange and blue.
    static let warmHue: Float = 0.06
    static let coolHue: Float = 0.6
    /// The centroid, as a share of the bands, from which a sound is fully warm and under
    /// which it is fully cool.
    static let centroids: ClosedRange<Float> = 0.25...0.65
    static let warmthSeconds: Float = 3
    /// How far a key's mode moves the warmth, major up and minor down.
    static let modeWarmth: Float = 0.15
    /// How far the key and the timbre pull the base hue at the most, and the chord bends the
    /// palettes' hue.
    static let keyReach: Float = 0.5
    static let warmthReach: Float = 0.35
    static let chordReach: Float = 0.25
    /// The share of particles each element recolors at the most, and how much of the saturation
    /// a kick on its own loses.
    static let accentShare: Float = 0.12
    static let bareKickMono: Float = 0.85
    /// Each element's hue, in turns from the palette's hue: the hats, the bass, the synths.
    static let accentHues = SIMD3<Float>(0.5, -0.12, 0.33)

    private(set) var key = KeyHue()
    private(set) var layers = ElementLayers()
    /// 0 (cool) to 1 (warm), eased.
    private(set) var warmth: Float = 0.5
    /// Seconds of sound heard, from which the pulls come in over `rampSeconds`, so a track
    /// starts from the panel's hue.
    private var heardFor: Float = 0
    static let rampSeconds: Float = 8

    /// The hue of a sound with `warmth`.
    static func hue(warmth: Float) -> Float {
        KeyHue.glide(coolHue, toward: warmHue, share: min(max(warmth, 0), 1))
    }

    /// How warm `bands` sound, 0 to 1: by the energy's centroid across them, the lower the
    /// warmer.
    static func warmth(of bands: SIMD16<Float>) -> Float? {
        var total: Float = 0
        var weighted: Float = 0
        for index in 0..<16 {
            total += bands[index]
            weighted += bands[index] * Float(index)
        }
        guard total > 1e-4 else { return nil }
        let centroid = weighted / total / 15
        return 1
            - min(
                max(
                    (centroid - centroids.lowerBound)
                        / (centroids.upperBound - centroids.lowerBound), 0), 1)
    }

    /// Hears a frame of `dt` with `features` and gives the color's frame, `keyColor`,
    /// `timbreColor` and `elementColor` being the panel's values.
    mutating func step(
        _ features: LiveFeatures, dt: Float, keyColor: Float, timbreColor: Float,
        elementColor: Float
    ) -> Frame {
        key.step(features, dt: dt)
        layers.step(features, dt: dt)
        if features.isTapped, let heard = Self.warmth(of: features.bands) {
            warmth += (heard - warmth) * SongCues.share(dt, Self.warmthSeconds)
            heardFor += dt
        }
        let ramp = min(heardFor / Self.rampSeconds, 1)
        var frame = Frame()
        frame.keyHue = key.hue
        frame.keyPull = Self.keyReach * keyColor * key.confidence * ramp
        frame.chordBend =
            Self.chordReach * keyColor * key.confidence * key.chordConfidence
            * KeyHue.wrapped(key.chordHue - key.hue)
        let mode: Float = key.tonic == nil ? 0 : (key.isMinor ? -1 : 1)
        frame.warmth = min(max(warmth + Self.modeWarmth * mode * key.confidence, 0), 1)
        frame.warmthPull = Self.warmthReach * timbreColor * ramp
        // Only a track with a kick is layered: music without one keeps its own color.
        let kick = layers.presence.x
        let others = min(layers.presence.y + layers.presence.z + layers.presence.w, 1)
        frame.richness = 1 - Self.bareKickMono * elementColor * kick * (1 - others)
        frame.accents =
            Self.accentShare * elementColor * kick
            * SIMD3(layers.presence.y, layers.presence.z, layers.presence.w)
        return frame
    }
}
