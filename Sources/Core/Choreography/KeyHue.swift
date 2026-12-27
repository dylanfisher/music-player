import Analysis
import Foundation

/// The music's key and chord as a hue (ADR 0258), from the analysis's 12 pitch classes: a slow
/// average, matched against the Krumhansl-Kessler major and minor profiles, gives the key; a
/// fast one, matched against the 24 triads, the chord, with the one the song's map holds as far as
/// it is sure (`MapChords`). Each tonic is a hue on the circle of fifths, so keys a fifth apart,
/// which sound close, are close in color; a minor key takes the hue of its relative major's tonic,
/// so relative keys share one. Values in, values out.
package struct KeyHue {
    static let keySeconds: Float = 12
    static let chordSeconds: Float = 1.2
    /// How fast the hues glide to a new key or chord, and the confidence follows.
    static let keyGlideSeconds: Float = 4
    static let chordGlideSeconds: Float = 0.8
    /// The chord's glide where the map is sure of it: it starts as the chord sounds, so it needs to
    /// be no slower than reads as a turn and not a jump.
    static let mappedGlideSeconds: Float = 0.25
    static let confidenceSeconds: Float = 2
    /// The correlation from which a key counts as found, and at which it is sure.
    package static let found: ClosedRange<Float> = 0.45...0.8
    static let major: [Float] = [
        6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88,
    ]
    package static let minor: [Float] = [
        6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17,
    ]

    /// The tonic found, 0 for C to 11 for B, and whether it is minor.
    package private(set) var tonic: Int?
    package private(set) var isMinor = false
    /// 0 (major) to 1 (minor), eased over `confidenceSeconds`, since relative keys flip
    /// often.
    private(set) var minorness: Float = 0
    /// 0 to 1, eased: how sure the key is.
    package private(set) var confidence: Float = 0
    /// The key's hue and the chord's root hue, 0 to 1 around the wheel, eased.
    private(set) var hue: Float = 0
    private(set) var chordHue: Float = 0
    /// 0 to 1, eased: how clearly one chord stands out.
    private(set) var chordConfidence: Float = 0
    /// The chord the map holds for what sounds now (`MapChords`); nil leaves it to the live ear.
    var mapped: MapChords.Heard?
    /// How far the map's chord has the hue, 0 to 1, eased: how sure it is, less what a note leads.
    private(set) var mappedShare: Float = 0
    private var slow = SIMD16<Float>.zero
    private var fast = SIMD16<Float>.zero

    /// The hue of a key's tonic on the circle of fifths: a minor key's is its relative major's.
    static func hue(tonic: Int, isMinor: Bool) -> Float {
        PitchMap.hue(ofClass: (tonic + (isMinor ? 3 : 0)) % 12)
    }

    /// The Pearson correlation of `classes` with `profile` turned to start at `tonic`.
    static func correlation(_ classes: SIMD16<Float>, _ profile: [Float], tonic: Int) -> Float {
        var meanClass: Float = 0
        var meanProfile: Float = 0
        for index in 0..<12 {
            meanClass += classes[index]
            meanProfile += profile[index]
        }
        meanClass /= 12
        meanProfile /= 12
        var both: Float = 0
        var classSpread: Float = 0
        var profileSpread: Float = 0
        for index in 0..<12 {
            let a = classes[(index + tonic) % 12] - meanClass
            let b = profile[index] - meanProfile
            both += a * b
            classSpread += a * a
            profileSpread += b * b
        }
        let spread = (classSpread * profileSpread).squareRoot()
        return spread > 1e-9 ? both / spread : 0
    }

    /// The key `classes` fit best, its correlation, and nil for none heard.
    package static func key(of classes: SIMD16<Float>) -> (tonic: Int, isMinor: Bool, fit: Float)? {
        var best: (tonic: Int, isMinor: Bool, fit: Float)?
        for tonic in 0..<12 {
            let majorFit = correlation(classes, major, tonic: tonic)
            if majorFit > (best?.fit ?? 0) { best = (tonic, false, majorFit) }
            let minorFit = correlation(classes, minor, tonic: tonic)
            if minorFit > (best?.fit ?? 0) { best = (tonic, true, minorFit) }
        }
        return best
    }

    /// The root of the triad `classes` hold most, whether it is minor, and how far it stands
    /// over the mean triad, 0 to 1.
    package static func chord(of classes: SIMD16<Float>) -> (
        root: Int, isMinor: Bool, standing: Float
    )? {
        var total: Float = 0
        var best = (root: 0, isMinor: false, sum: Float(0))
        var sums: Float = 0
        for root in 0..<12 {
            total += classes[root]
            let fifth = classes[(root + 7) % 12]
            let third = max(classes[(root + 4) % 12], classes[(root + 3) % 12])
            let sum = classes[root] + fifth + third
            sums += sum
            if sum > best.sum {
                best = (root, classes[(root + 3) % 12] > classes[(root + 4) % 12], sum)
            }
        }
        guard total > 0 else { return nil }
        let mean = sums / 12
        let ratio = best.sum / max(mean, 1e-6)
        return (best.root, best.isMinor, min(max((ratio - 1.2) / 1.0, 0), 1))
    }

    /// Hears a frame of `dt` with `features`.
    package mutating func step(_ features: LiveFeatures, dt: Float) {
        let sureOf = features.isTapped ? mapped.map { $0.sure * $0.free } ?? 0 : 0
        mappedShare += (sureOf - mappedShare) * SongCues.share(dt, Self.confidenceSeconds)
        guard features.isTapped else {
            confidence -= confidence * SongCues.share(dt, Self.confidenceSeconds)
            chordConfidence -= chordConfidence * SongCues.share(dt, Self.confidenceSeconds)
            return
        }
        slow += (features.pitchClasses - slow) * SongCues.share(dt, Self.keySeconds)
        fast += (features.pitchClasses - fast) * SongCues.share(dt, Self.chordSeconds)
        var sure: Float = 0
        if let found = Self.key(of: slow) {
            tonic = found.tonic
            isMinor = found.isMinor
            let x =
                (found.fit - Self.found.lowerBound)
                / (Self.found.upperBound - Self.found.lowerBound)
            sure = min(max(x, 0), 1)
            hue = Self.glide(
                hue, toward: Self.hue(tonic: found.tonic, isMinor: found.isMinor),
                share: SongCues.share(dt, Self.keyGlideSeconds) * max(sure, 0.1))
        }
        confidence += (sure - confidence) * SongCues.share(dt, Self.confidenceSeconds)
        minorness += ((isMinor ? 1 : 0) - minorness) * SongCues.share(dt, Self.confidenceSeconds)
        var standing: Float = 0
        var (classes, glideSeconds) = (fast, Self.chordGlideSeconds)
        if let mapped, mapped.sure > 0 {
            // The pitch classes are mixed and not the hues, so what comes out is always a chord's.
            classes += (mapped.classes - classes) * mapped.sure
            glideSeconds += (Self.mappedGlideSeconds - glideSeconds) * mapped.sure
        }
        if let chord = Self.chord(of: classes) {
            chordHue = Self.glide(
                chordHue, toward: Self.hue(tonic: chord.root, isMinor: chord.isMinor),
                share: SongCues.share(dt, glideSeconds))
            standing = chord.standing
        }
        chordConfidence += (standing - chordConfidence) * SongCues.share(dt, Self.confidenceSeconds)
    }

    /// `from` moved `share` of the way to `to` around the wheel, the shorter way.
    static func glide(_ from: Float, toward to: Float, share: Float) -> Float {
        let moved = from + wrapped(to - from) * share
        return moved - moved.rounded(.down)
    }

    /// `from` pulled `share` of the way toward `to`, by the sine of the gap, so the pull is
    /// strongest a quarter of the wheel off and nil opposite, and never jumps where the
    /// shorter way around the wheel changes.
    package static func pull(_ from: Float, toward to: Float, share: Float) -> Float {
        let moved = from + share * sin(2 * .pi * (to - from)) / (2 * .pi)
        return moved - moved.rounded(.down)
    }

    /// A difference of hues, -0.5 to 0.5: the way round the wheel that is shorter.
    static func wrapped(_ gap: Float) -> Float { gap - gap.rounded() }
}
