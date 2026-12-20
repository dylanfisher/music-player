import Analysis
import Foundation

/// A synth swell (ADR 0468): a slow rise and fall, over about 2 to 16 s, of the sustained
/// sound's level and brightness, read from the live features alone, so it needs no map and
/// stores nothing in one. The tone is the mid and high bands' mean level and the bands'
/// centroid, half each, followed over `heldSeconds` so a drum's hits average out. The swell
/// climbs by `gain` times each rise of the followed tone and falls with each fall, and eases
/// back to 0 over `leakSeconds` while the tone holds, so a steady passage, loud or quiet,
/// reads none. A climb steeper than a swell's, a quarter-second follower of the tone rising
/// faster than `steepRate`, is an entrance, a kick or a riser's (ADR 0325): the swell takes
/// no rise from it for `steepHoldSeconds`. Values in, values out.
struct SynthSwell {
    /// The first band of the mid and high bands, 213 Hz (`LiveFeatures.bands`).
    static let firstMidBand = 5
    /// The seconds the tone and its slope are followed over.
    static let heldSeconds: Float = 1
    static let quickSeconds: Float = 0.25
    /// How far the swell climbs for a rise of 1 in the tone.
    static let gain: Float = 6
    /// The seconds a held tone's swell eases back to 0 over.
    static let leakSeconds: Float = 10
    /// The quick follower's rise a second too steep for a swell, about five times a pad's
    /// steepest, and the seconds after it that no rise counts.
    static let steepRate: Float = 0.3
    static let steepHoldSeconds: Float = 3
    /// The swell under which nothing answers: a kick pattern's ripple stays under it.
    static let deadBand: Float = 0.1

    /// The tone followed, the quick follower and the slope of the held one per second; nil
    /// until the first tapped frame seeds them.
    private(set) var held: Float?
    private var quick: Float = 0
    private(set) var climb: Float = 0
    private var sinceSteep = Self.steepHoldSeconds
    /// The swell, 0 to 1, before the dead band.
    private(set) var swell: Float = 0

    /// The swell, 0 to 1, past the dead band.
    var level: Float { max(swell - Self.deadBand, 0) / (1 - Self.deadBand) }
    /// Whether the swell is rising now.
    var rising: Bool { climb > 0 && level > 0 }

    /// The tone of `features`, 0 to 1: the mid and high bands' mean level and the bands'
    /// centroid, as a share of the way to the top band, half each.
    static func tone(_ features: LiveFeatures) -> Float {
        var mid: Float = 0
        var total: Float = 0
        var moment: Float = 0
        for band in 0..<16 {
            let value = features.bands[band]
            if band >= firstMidBand { mid += value }
            total += value
            moment += Float(band) * value
        }
        let centroid = total > 0 ? moment / total / 15 : 0
        return 0.5 * mid / Float(16 - firstMidBand) + 0.5 * centroid
    }

    mutating func step(_ features: LiveFeatures, dt: Float) {
        guard dt > 0 else { return }
        guard features.isTapped else {
            swell -= swell * SongCues.share(dt, Self.heldSeconds)
            return
        }
        let tone = Self.tone(features)
        guard let last = held else {
            (held, quick) = (tone, tone)
            return
        }
        let now = last + (tone - last) * SongCues.share(dt, Self.heldSeconds)
        let quickNow = quick + (tone - quick) * SongCues.share(dt, Self.quickSeconds)
        sinceSteep = (quickNow - quick) / dt > Self.steepRate ? 0 : sinceSteep + dt
        quick = quickNow
        climb += ((now - last) / dt - climb) * SongCues.share(dt, Self.heldSeconds)
        held = now
        let counted = now < last || sinceSteep >= Self.steepHoldSeconds ? now - last : 0
        swell = min(max(swell + Self.gain * counted - swell * dt / Self.leakSeconds, 0), 1)
    }
}

/// Swell Answer (ADR 0468): while a synth swell (`SynthSwell`) rises the flock brightens,
/// saturates, its white edge and focal band harden and the orbs draw the body in a little; as
/// it falls they loosen. Each is a directed value the swell scales (rule 7), light and forces
/// only (rule 17). The light and white edge are the acid rise's too: the larger of the two
/// leads them (rule 12, `AcidRise.apply`). At Swell Answer 0 nothing changes.
struct SwellAnswer {
    /// At a whole swell: the saturation's rise, the orbs' pull's gain, the focal band's gain
    /// and how far its width goes toward its sharp width.
    static let saturation: Float = 0.15
    static let attraction: Float = 0.3
    static let focal: Float = 0.3
    static let sharpen: Float = 0.5

    private(set) var reading = SynthSwell()
    /// The answer now, Swell Answer times the swell's level.
    private(set) var share: Float = 0

    mutating func step(_ features: LiveFeatures, lever: Float, dt: Float) {
        reading.step(features, dt: dt)
        share = lever * reading.level
    }

    /// Saturates `direction` and draws its body in by the share; sets the marker. The light and
    /// white edge go through `AcidRise.apply`.
    func apply(to direction: inout Direction) {
        direction.swell = share
        guard share > 0 else { return }
        direction.saturation = Self.kept(
            direction.saturation + Self.saturation * share, in: .saturation)
        direction.orbAttraction = Self.kept(
            direction.orbAttraction * (1 + Self.attraction * share), in: .orbAttraction)
    }

    /// `frame`, the focal band's, stronger and narrower by the share.
    func sharpened(_ frame: FocalShell.Frame) -> FocalShell.Frame {
        guard share > 0 else { return frame }
        var frame = frame
        frame.strength = min(frame.strength * (1 + Self.focal * share), 1)
        frame.width += (FocalShell.sharpWidth - frame.width) * Self.sharpen * share
        return frame
    }

    private static func kept(_ value: Float, in tune: Tune) -> Float {
        min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }
}
