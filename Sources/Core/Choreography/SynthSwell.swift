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
            let ease = SongCues.share(dt, Self.heldSeconds)
            (swell, climb) = (swell - swell * ease, climb - climb * ease)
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

/// Swell Answer (ADR 0468): a synth swell (`SynthSwell`) gathers the flock as it rises and
/// lets it loose as it falls, by one signed `order`, 1 gathered to -1 loose, so the two never
/// act at once and the turn at the peak passes through 0 with no step. The rise follows the
/// swell's level; the fall, read from the tone's slope (`SynthSwell.climb`), so a held tone
/// isn't one, loosens the body by how far the swell has come down from its peak, then eases
/// back to rest over `restSeconds`.
/// - Gathering: the alignment rises and the noise falls, so the motion orders into streams; the
///   flow's scale broadens; the orbs draw the body in a little; the edge and the focal band
///   harden; and the hue drifts from cool to hot on the timbre's wheel as the swell climbs.
/// - Loosening: the noise rises and the alignment falls past rest, the orbs let go, the body
///   spreads a little and its edge softens.
/// The saturation and a little light follow the level. The light, the white edge, the flow's
/// scale and the hue are the acid rise's too: the larger of the two leads each (rule 12,
/// `AcidRise.apply`). Each is a directed value the swell scales (rule 7), forces, light and
/// colour only (rule 17). At Swell Answer 0 nothing changes. Values in, values out.
struct SwellAnswer {
    /// At a whole swell: the saturation's rise.
    static let saturation: Float = 0.15
    /// Wholly gathered: the orbs' pull's gain, the alignment's, the share of the noise taken
    /// off, the octaves the flow's scale broadens by, how far the hue goes to the swell's, the
    /// share of the edge's softness taken off, the focal band's gain and how far its width
    /// goes toward its sharp width.
    static let attraction: Float = 0.3
    static let alignment: Float = 1.5
    static let calming: Float = 0.4
    static let broader: Float = 0.6
    static let hueReach: Float = 0.6
    static let harden: Float = 0.7
    static let focal: Float = 0.3
    static let sharpen: Float = 0.5
    /// Wholly loose: the shares of the orbs' pull and of the alignment let go, the noise and
    /// the spread added, how far the edge goes to wholly soft and the focal band to its soft
    /// width.
    static let slacken: Float = 0.4
    static let unaligned: Float = 0.5
    static let stirring: Float = 0.5
    static let widen: Float = 0.12
    static let soften: Float = 0.5
    static let blur: Float = 0.5
    /// The tone's fall a second that is wholly a fall, about half a pad's steepest.
    static let wholeFall: Float = 0.02
    /// The seconds the turn from gathering to loosening eases over, so a wavering tone doesn't
    /// flap between them.
    static let turnSeconds: Float = 1
    /// The seconds the body loosens over behind the fall, and comes back to rest over.
    static let looseSeconds: Float = 0.5
    static let restSeconds: Float = 4
    /// The seconds the channels shared with the acid rise change hands over.
    static let handoverSeconds: Float = 1

    private(set) var reading = SynthSwell()
    /// The answer now, Swell Answer times the swell's level.
    private(set) var share: Float = 0
    /// How far the body is gathered and loose now, each 0 to Swell Answer.
    private(set) var gathered: Float = 0
    private(set) var loosened: Float = 0
    /// How far the tone is falling now, 0 to 1, eased.
    private var falling: Float = 0
    /// The share the swell last peaked at, held through its fall.
    private var peak: Float = 0
    /// Who leads the channels shared with the acid rise, 0 the acid to 1 the swell, eased.
    private(set) var lead: Float = 0

    /// The body's order now, 1 gathered to -1 loose.
    var order: Float { gathered - loosened }
    /// The weights the acid rise's and the swell's answers take on a shared channel they move
    /// opposite ways: one shrinks to nothing before the other grows.
    var weights: (acid: Float, swell: Float) { (max(1 - 2 * lead, 0), max(2 * lead - 1, 0)) }

    /// Steps `dt` under Swell Answer `lever`, beside an acid rise at `acid`.
    mutating func step(_ features: LiveFeatures, lever: Float, acid: Float = 0, dt: Float) {
        reading.step(features, dt: dt)
        share = lever * reading.level
        falling +=
            (TrackCharacter.smooth(-reading.climb, 0...Self.wholeFall) - falling)
            * SongCues.share(dt, Self.turnSeconds)
        gathered = share * (1 - falling)
        peak = max(peak - peak * (1 - falling) * SongCues.share(dt, Self.restSeconds), share)
        if lever == 0 { peak = 0 }
        let loose = falling * (peak - share)
        loosened +=
            (loose - loosened)
            * SongCues.share(dt, loose > loosened ? Self.looseSeconds : Self.restSeconds)
        if max(loosened, loose) < 1e-4 { loosened = 0 }
        let leads: Float = share > acid ? 1 : 0
        lead += (leads - lead) * SongCues.share(dt, Self.handoverSeconds)
        if lead < 1e-4 && leads == 0 { lead = 0 }
    }

    /// Answers on `direction` by the order and the share, the flock's motion given way by
    /// `giveWay`, the share of it a build or a takeover holds; sets the marker. The light, white
    /// edge, flow's scale and hue go through `AcidRise.apply`.
    func apply(to direction: inout Direction, giveWay: Float = 0) {
        direction.swell = share
        guard share > 0 || loosened > 0 else { return }
        direction.saturation = min(
            direction.saturation + Self.saturation * share,
            Float(Tune.saturation.range.upperBound))
        let order = order
        let (gather, loose) = (max(order, 0), max(-order, 0))
        direction.body.softness *= 1 - Self.harden * gather
        direction.body.softness += (1 - direction.body.softness) * Self.soften * loose
        let open = 1 - min(max(giveWay, 0), 1)
        let (drawn, freed) = (gather * open, loose * open)
        direction.orbAttraction = MomentAnswer.scaled(
            direction.orbAttraction, 1 + Self.attraction * drawn - Self.slacken * freed,
            in: .orbAttraction)
        direction.spread = min(direction.spread + Self.widen * freed, 1)
        direction.swarm.alignment *= 1 + Self.alignment * drawn - Self.unaligned * freed
        // Under Flock Order the steer pass reads the swarm's noise, else the directed value.
        let noise = 1 - Self.calming * drawn + Self.stirring * freed
        direction.swarm.noise *= noise
        direction.swarmJitter = MomentAnswer.scaled(
            direction.swarmJitter, noise, in: .swarmJitter)
    }

    /// `frame`, the focal band's, stronger and narrower as the body gathers and wider as it
    /// loosens.
    func sharpened(_ frame: FocalShell.Frame) -> FocalShell.Frame {
        let order = order
        guard order != 0 else { return frame }
        var frame = frame
        if order > 0 {
            frame.strength = min(frame.strength * (1 + Self.focal * order), 1)
            frame.width += (FocalShell.sharpWidth - frame.width) * Self.sharpen * order
        } else {
            frame.width += (FocalShell.softWidth - frame.width) * Self.blur * -order
        }
        return frame
    }
}
