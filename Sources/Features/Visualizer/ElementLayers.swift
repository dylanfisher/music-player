import Analysis

/// The musical layers that are sounding (ADR 0258), for color that follows an arrangement as
/// minimal techno builds one: a kick, hats and other percussion, a bass, and synths and mids.
/// Each is found from what the live analysis already measures: the low onsets, the hi-hat
/// tracker's rate, how high the low bands' floor stays between kicks, and the synth tracker's
/// motif and acid sweep or a held melodic note. A layer is in once it has been heard for
/// `enterSeconds` and out once it has been gone for `leaveSeconds`, and its presence eases, so
/// one hit or a gap doesn't flicker the color. Values in, values out.
struct ElementLayers {
    /// 0 to 1, eased: the kick, the hats, the bass, the synths and mids.
    private(set) var presence = SIMD4<Float>.zero

    static let enterSeconds: Float = 1.5
    static let leaveSeconds: Float = 4
    static let easeSeconds: Float = 1
    /// The kicks within `kickWindow` seconds that make a kick layer.
    static let kickWindow: Float = 2.5
    static let kicksNeeded = 3
    /// The low onset that counts as a kick, risen to from under `kickReset`.
    static let kickLevel: Float = 0.6
    static let kickReset: Float = 0.3
    /// The hi-hat rate, in hits a second, from which the hats are a layer.
    static let hatRate: Float = 2
    /// The low bands' mean, and the floor it keeps between kicks, from which a bass sounds.
    static let bassLevel: Float = 0.5
    static let bassFloor: Float = 0.4
    /// How fast the floor rises to the low bands; it falls at once.
    static let floorSeconds: Float = 0.6
    /// The motif's or the acid sweep's confidence, or the melody's, from which the synths and
    /// mids are a layer.
    static let synthLevel: Float = 0.5

    private var kickTimes: [Float] = []
    private var clock: Float = 0
    private var kickHigh = false
    private var lowFloor: Float = 0
    private var heard = SIMD4<Float>.zero
    private var gone = SIMD4<Float>.zero
    private var isIn = SIMD4<Float>.zero

    /// The low band group's mean energy.
    static func low(_ bands: SIMD16<Float>) -> Float {
        var total: Float = 0
        for index in Orbs.groups[0] { total += bands[index] }
        return total / Float(Orbs.groups[0].count)
    }

    /// Hears a frame of `dt` with `features`.
    mutating func step(_ features: LiveFeatures, dt: Float) {
        guard features.isTapped, dt > 0 else {
            presence -= presence * SongCues.share(max(dt, 0), Self.leaveSeconds)
            return
        }
        clock += dt
        let onset = features.onsets.x
        if onset >= Self.kickLevel, !kickHigh {
            kickHigh = true
            kickTimes.append(clock)
        } else if onset < Self.kickReset {
            kickHigh = false
        }
        kickTimes.removeAll { clock - $0 > Self.kickWindow }
        let low = Self.low(features.bands)
        lowFloor =
            low < lowFloor
            ? low : lowFloor + (low - lowFloor) * SongCues.share(dt, Self.floorSeconds)
        let melody = Melody.standing(features.pitchClasses).confidence
        let active = [
            kickTimes.count >= Self.kicksNeeded,
            features.accents.hiHatRate >= Self.hatRate,
            low >= Self.bassLevel && lowFloor >= Self.bassFloor,
            max(features.synth.motifConfidence, features.synth.acidResonance, melody)
                >= Self.synthLevel,
        ]
        for index in 0..<4 {
            if active[index] {
                heard[index] += dt
                gone[index] = 0
                if heard[index] >= Self.enterSeconds { isIn[index] = 1 }
            } else {
                gone[index] += dt
                heard[index] = 0
                if gone[index] >= Self.leaveSeconds { isIn[index] = 0 }
            }
        }
        presence += (isIn - presence) * SongCues.share(dt, Self.easeSeconds)
    }
}
