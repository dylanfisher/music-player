import Analysis
import simd

/// What the music's harmony, timbre and arrangement do to the color (ADR 0258): the key's hue
/// and the chord's bend (`KeyHue`), how warm or cool the sound is, and which layers are in
/// (`ElementLayers`). `step` gives a `Frame` each step; the director pulls its base hue by it
/// and the renderer hands the rest to the shaders and the trails' fade. Values in, values out.
package struct Colorist {
    /// What a step gives the renderer.
    package struct Frame: Equatable {
        /// The key's hue, and how far the base hue is pulled to it, 0 to 1.
        var keyHue: Float = 0
        var keyPull: Float = 0
        /// How far, in turns, the palettes' hue bends toward the chord's.
        package var chordBend: Float = 0
        /// How warm the sound is, 0 (cool, bright and thin) to 1 (warm and dark), and how far
        /// the base hue is pulled to the hue of that warmth.
        package var warmth: Float = 1
        var warmthPull: Float = 0
        /// The hues a cool and a warm sound lean to: blue and orange, or the scheme's ends.
        var coolHue = Colorist.coolHue
        var warmHue = Colorist.warmHue
        /// What the saturation is multiplied by: a kick on its own holds nearly one hue.
        package var richness: Float = 1
        /// The share of particles recolored for each element that is in beyond the kick: the
        /// hats, the bass, the synths and mids.
        package var accents = SIMD3<Float>.zero

        /// No harmony, a warm sound, every layer's color.
        package static let neutral = Frame()

        /// `hue` pulled toward the key's, then toward the warmth's.
        func pulled(_ hue: Float) -> Float {
            let keyed = KeyHue.pull(hue, toward: keyHue, share: keyPull)
            return KeyHue.pull(keyed, toward: self.hue(warmth: warmth), share: warmthPull)
        }

        /// The hue of a sound with `warmth`.
        func hue(warmth: Float) -> Float {
            KeyHue.glide(coolHue, toward: warmHue, share: min(max(warmth, 0), 1))
        }

        /// `share` of the way from `self` to `other`, the hues around the wheel.
        package func mixed(toward other: Frame, share: Float) -> Frame {
            func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
            var frame = Frame()
            frame.keyHue = KeyHue.glide(keyHue, toward: other.keyHue, share: share)
            frame.keyPull = mix(keyPull, other.keyPull)
            frame.chordBend = mix(chordBend, other.chordBend)
            frame.warmth = mix(warmth, other.warmth)
            frame.warmthPull = mix(warmthPull, other.warmthPull)
            frame.richness = mix(richness, other.richness)
            frame.accents = simd_mix(accents, other.accents, SIMD3(repeating: share))
            return frame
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
    /// The chord's reach where the map is sure of it: the live ear's is about 2 degrees of hue, too
    /// little to see turn on time.
    static let mappedChordReach: Float = 1
    /// The share of particles each element recolors at the most, and how much of the saturation
    /// a kick on its own loses.
    static let accentShare: Float = 0.12
    static let bareKickMono: Float = 0.85
    /// Each element's hue, in turns from the palette's hue: the hats, the bass, the synths.
    package static let accentHues = SIMD3<Float>(0.5, -0.12, 0.33)

    package internal(set) var key = KeyHue()
    package private(set) var layers = ElementLayers()
    /// The kick layer the color follows: the layers' kick, gated by the track's calm.
    package private(set) var kick: Float = 0
    /// 0 (cool) to 1 (warm), eased.
    package private(set) var warmth: Float = 0.5
    /// Seconds of sound heard, from which the pulls come in over `rampSeconds`, so a track
    /// starts from the panel's hue.
    private var heardFor: Float = 0
    static let rampSeconds: Float = 8
    /// How far the pulls have come in, 0 to 1.
    var ramp: Float { min(heardFor / Self.rampSeconds, 1) }
    /// After a restart the frames cross over from the last one shown to the new ones over
    /// this many seconds, so a seek or a change of track moves no color in one frame.
    static let restartSeconds: Float = 1
    private var shown = Frame()
    private var restartedFrom: Frame?
    private var sinceRestart: Float = 0

    /// A seek or a change of track: what was heard of the key and the layers says nothing of
    /// what comes, so they are measured again, while the warmth and the layers' presence ease
    /// on and the frames cross over from the last one shown.
    mutating func restart() {
        key = KeyHue()
        heardFor = 0
        layers.restart()
        restartedFrom = shown
        sinceRestart = 0
    }

    /// The chord's bend from the key's hue, in turns: by the sine of the gap, like
    /// `KeyHue.pull`, so a chord across the wheel bends nothing and the sign never flips
    /// there.
    static func bend(_ chordHue: Float, from keyHue: Float) -> Float {
        sin(2 * .pi * (chordHue - keyHue)) / (2 * .pi)
    }

    /// The hue of a sound with `warmth`.
    static func hue(warmth: Float) -> Float {
        KeyHue.glide(coolHue, toward: warmHue, share: min(max(warmth, 0), 1))
    }

    /// How warm `bands` sound, 0 to 1: by the energy's centroid across them, the lower the
    /// warmer.
    package static func warmth(of bands: SIMD16<Float>) -> Float? {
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

    /// Hears a frame of `dt` with `features` of a track of `calm` and gives the color's frame,
    /// `keyColor`, `timbreColor` and `elementColor` being the panel's values.
    package mutating func step(
        _ features: LiveFeatures, dt: Float, calm: Float, keyColor: Float, timbreColor: Float,
        elementColor: Float
    ) -> Frame {
        key.step(features, dt: dt)
        layers.step(features, dt: dt)
        if features.isTapped, let heard = Self.warmth(of: features.bands) {
            warmth += (heard - warmth) * SongCues.share(dt, Self.warmthSeconds)
            heardFor += dt
        }
        var frame = Frame()
        frame.keyHue = key.hue
        frame.keyPull = Self.keyReach * keyColor * key.confidence * ramp
        let chordReach =
            Self.chordReach + (Self.mappedChordReach - Self.chordReach) * key.mappedShare
        frame.chordBend =
            chordReach * keyColor * key.confidence * key.chordConfidence
            * Self.bend(key.chordHue, from: key.hue)
        let mode: Float = key.tonic == nil ? 0 : 1 - 2 * key.minorness
        frame.warmth = min(max(warmth + Self.modeWarmth * mode * key.confidence, 0), 1)
        frame.warmthPull = Self.warmthReach * timbreColor * ramp
        // Only a track with a kick is layered: music without one keeps its own color, and so
        // does calm music, whose timpani and basses the low onsets also count as a kick.
        kick = layers.presence.x * (1 - TrackCharacter.smooth(calm, Ambience.calmRange))
        let others = min(layers.presence.y + layers.presence.z + layers.presence.w, 1)
        frame.richness = 1 - Self.bareKickMono * elementColor * kick * (1 - others)
        frame.accents =
            Self.accentShare * elementColor * kick
            * SIMD3(layers.presence.y, layers.presence.z, layers.presence.w)
        if let from = restartedFrom {
            sinceRestart += dt
            let x = min(sinceRestart / Self.restartSeconds, 1)
            frame = from.mixed(toward: frame, share: x * x * (3 - 2 * x))
            if x >= 1 { restartedFrom = nil }
        }
        shown = frame
        return frame
    }
}
