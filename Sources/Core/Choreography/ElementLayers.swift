import Analysis

/// The musical layers that are sounding (ADR 0258), for color that follows an arrangement as
/// minimal techno builds one: a kick, hats and other percussion, a bass, and synths and mids.
/// Each is found from what the live analysis already measures: the low onsets, the hi-hat
/// tracker's rate, how high the low bands' floor stays between kicks, and the synth tracker's
/// motif and acid sweep or the melody tracker's tune, which gives a drone or a held chord no
/// confidence (ADR 0261). A layer is in once it has been heard for
/// `enterSeconds` and out once it has been gone for `leaveSeconds`, and its presence eases, so
/// one hit or a gap doesn't flicker the color. Values in, values out.
package struct ElementLayers {
    /// 0 to 1, eased: the kick, the hats, the bass, the synths and mids.
    private(set) var presence = SIMD4<Float>.zero

    static let enterSeconds: Float = 1.5
    static let leaveSeconds: Float = 4
    static let easeSeconds: Float = 1
    /// The kicks within `kickWindow` seconds that make a kick layer. A kick is a low onset
    /// as the director and the shocks count one (`FlockEvents.isOnset`): on a real track the
    /// low pulse, with a bass under it, never falls far between kicks.
    static let kickWindow: Float = 2.5
    static let kicksNeeded = 3
    /// The hi-hat rate, in hits a second, from which the hats are a layer: under the 2 a
    /// second of offbeat hats at 120 BPM, which measured 2.0 on the tenth of PCB's "Delay
    /// Offset" with hats, so offbeat hats count down to 105 BPM.
    static let hatRate: Float = 1.75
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
    private var lastLow: Float = 0
    private var lowFloor: Float = 0
    private var heard = SIMD4<Float>.zero
    private var gone = SIMD4<Float>.zero
    private var isIn = SIMD4<Float>.zero

    /// The low band group's mean energy.
    package static func low(_ bands: SIMD16<Float>) -> Float {
        var total: Float = 0
        for index in Orbs.groups[0] { total += bands[index] }
        return total / Float(Orbs.groups[0].count)
    }

    /// A seek or a change of track: the kicks and the seconds each layer has been heard or
    /// gone are counted again. Which layers are in, and their presence, stay, so a layer
    /// still sounding never drops out and one that has gone leaves after `leaveSeconds`.
    mutating func restart() {
        kickTimes.removeAll(keepingCapacity: true)
        heard = .zero
        gone = .zero
    }

    /// Hears a frame of `dt` with `features`.
    package mutating func step(_ features: LiveFeatures, dt: Float) {
        guard features.isTapped, dt > 0 else {
            presence -= presence * SongCues.share(max(dt, 0), Self.leaveSeconds)
            return
        }
        clock += dt
        if FlockEvents.isOnset(features.onsets.x, after: lastLow) { kickTimes.append(clock) }
        lastLow = features.onsets.x
        kickTimes.removeAll { clock - $0 > Self.kickWindow }
        let low = Self.low(features.bands)
        lowFloor =
            low < lowFloor
            ? low : lowFloor + (low - lowFloor) * SongCues.share(dt, Self.floorSeconds)
        // A mask, not an array, so a frame allocates nothing.
        let active = SIMD4<Float>(
            kickTimes.count >= Self.kicksNeeded ? 1 : 0,
            features.accents.hiHatRate >= Self.hatRate ? 1 : 0,
            low >= Self.bassLevel && lowFloor >= Self.bassFloor ? 1 : 0,
            max(
                features.synth.motifConfidence, features.synth.acidResonance,
                features.melody.confidence)
                >= Self.synthLevel ? 1 : 0)
        for index in 0..<4 {
            if active[index] > 0 {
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
