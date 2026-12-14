import Foundation
import simd

/// What the music gives the audio-reactive shapes (ADR 0260, wave 2) beyond the phase, twist,
/// pump and spin: the nova's shell, the flows' speed, the streams' share, the low band, the
/// live bands, the sub-flocks' centers and the fountain's jets (ADR 0283). `ShapeDrive` owns
/// one and steps it each frame; the frame it gives is all zero while no wave-2 shape that reads
/// it is in the mix (rule 2), though its own state goes on, so a shape coming in finds it eased.
package struct ShapeMusic {
    /// What the shader reads: `extra` x the nova's shell, 0 to 1, y the flows' speed in R a
    /// second, z the streams' share of the held particles, w the low band, eased; the 16 bands,
    /// eased; the six sub-flocks' centers in R, w their radius; and the fountain's jets: x how
    /// far they have grown, 0 to 1, y the seconds since the last kick, z the showing's balance
    /// (`FountainJets.Draw`), and its other forces; and the jets' body before the panel's levers
    /// (`FountainJets.Body`, ADR 0290): x the entrainment, y the girth less 1, z the churn, w the
    /// billow; and x the kink, y the bend, z the bend's way, w the kink's waves.
    package struct Frame: Equatable {
        package var extra = SIMD4<Float>.zero
        package var bands = SIMD16<Float>.zero
        package var centers = [SIMD4<Float>](repeating: .zero, count: SubFlocks.slots)
        package var jets = SIMD3<Float>.zero
        package var jetShape = SIMD4<Float>.zero
        package var jetBody = SIMD4<Float>.zero
        package var jetBend = SIMD4<Float>.zero
        /// The attractor's flow (ADR 0303, `LorenzForm.offsets`): x ρ less 28, y σ less 10.
        package var attractor = SIMD2<Float>.zero
        /// The nova's body (ADR 0350, `NovaForm.offsets`): x its core and y its lobes' reach
        /// over their rest less 1, z its lobing less its rest's; w the burst's throw, 1 as a
        /// burst starts, falling to 0 as its shell reaches full.
        package var novaBody = SIMD4<Float>.zero

        package init() {}
    }

    /// The bands' rise and fall, in seconds.
    static let bandRise: Float = 0.08
    static let bandFall: Float = 0.25
    /// The nova's rise to its full shell, its fall back to rest, and its shell at rest.
    static let novaRise: Float = 0.35
    static let novaFall: Float = 1.6
    package static let novaRest: Float = 0.1
    /// The beats a nova waits after the last, a bar, and the drive under which none starts.
    static let novaBeats: Float = 4
    static let novaDrive: Float = 0.2
    /// The streams' share at no onsets and its growth to `streamOnsets` onsets a second,
    /// eased over `streamSeconds`.
    static let streamShare: Float = 0.3
    static let streamOnsets: Float = 6
    static let streamSeconds: Float = 2
    /// The flows' speeds in R a second: the attractor's at no intensity and the intensity's
    /// addition, the rain's at no drive and the drive's.
    static let attractorSpeed: Float = 0.15
    static let attractorPerIntensity: Float = 0.6
    package static let rainSpeed: Float = 0.4
    package static let rainPerDrive: Float = 0.8
    /// The fountain's jets (ADR 0283): how long their growth takes to come within 1/e of
    /// whole while the fountain shows, and to fall that far once it doesn't; and the longest a
    /// kick is counted from, past which its knot has long left the frame.
    static let jetGrowSeconds: Float = 6
    static let jetFadeSeconds: Float = 3
    static let kickSecondsCap: Float = 60

    private(set) var bands = SIMD16<Float>.zero
    private(set) var low: Float = 0
    private(set) var nova = ShapeMusic.novaRest
    /// Seconds since the last nova started, and the shell it started from.
    private var sinceNova = Float.infinity
    private var novaFrom = ShapeMusic.novaRest
    private(set) var streams = ShapeMusic.streamShare
    private(set) var speed = ShapeMusic.rainSpeed
    private(set) var subFlocks: SubFlocks
    private(set) var jetGrowth: Float = 0
    /// Seconds since the last kick.
    private var sinceKick = ShapeMusic.kickSecondsCap
    /// The fountain's showings' forces, and whether it showed in the last frame.
    private(set) var fountainJets: FountainJets
    private var fountainShown = false
    /// The attractor's showings' flow, and whether it showed in the last frame.
    var lorenz: LorenzForm
    private var attractorShown = false
    /// The nova's showings' body, and whether it showed in the last frame.
    var novaForm: NovaForm
    private var novaShown = false

    init(seed: UInt32 = 1) {
        subFlocks = SubFlocks(seed: seed)
        fountainJets = FountainJets(seed: seed)
        lorenz = LorenzForm(seed: seed)
        novaForm = NovaForm(seed: seed)
    }

    /// A new track: the sub-flocks' loop reseeds once none shows, as a shape's variant does,
    /// and the fountain's next showing draws from the new seed; nothing else resets, since what
    /// shows would jump.
    mutating func reseed(_ seed: UInt32, showing: Bool) {
        fountainJets.reseed(seed)
        lorenz.reseed(seed)
        novaForm.reseed(seed)
        guard !showing else { return }
        subFlocks = SubFlocks(seed: seed)
    }

    /// The nova's shell `seconds` after one started from `from`: out to 1 in `novaRise`,
    /// slowing, then back to rest, quickening, and at rest after. It falls over `novaFall`,
    /// or within the `novaBeats` of a `beat` seconds long if they are shorter, so a kick a
    /// bar on finds it at rest and the next burst swings the whole shell.
    static func shell(_ seconds: Float, from: Float, beat: Float) -> Float {
        if seconds < novaRise {
            let x = 1 - seconds / novaRise
            return from + (1 - from) * (1 - x * x)
        }
        let fall = max(min(novaFall, novaBeats * beat - novaRise), novaRise)
        let x = min((seconds - novaRise) / fall, 1)
        return 1 - (1 - novaRest) * x * x
    }

    /// The throw of a burst `seconds` after it started (ADR 0350): 1 at its start, falling to 0
    /// as its shell reaches full, quickly at first, so the kick's moment throws hardest.
    static func novaThrow(_ seconds: Float) -> Float {
        guard seconds < novaRise else { return 0 }
        let x = 1 - seconds / novaRise
        return x * x
    }

    /// The nova's body and its burst's throw now (`Frame.novaBody`).
    var novaBody: SIMD4<Float> { SIMD4(novaForm.offsets, Self.novaThrow(sinceNova)) }

    /// Steps a frame of `moment` with `mix` shown.
    mutating func advance(_ moment: ShapeDrive.Moment, mix: ShapeMix) -> Frame {
        let dt = moment.dt
        let kinds = [mix.first, mix.second].filter { $0.weight > 0 }.map(\.kind)
        let beat = moment.isLocked ? moment.beatSeconds : 0.5
        if dt > 0 {
            let rising = moment.bands - bands
            let share = SongCues.share(dt, Self.bandRise)
            let falling = SongCues.share(dt, Self.bandFall)
            for band in 0..<16 {
                bands[band] += rising[band] * (rising[band] > 0 ? share : falling)
            }
            low = Orbs.lowMean(bands)
            sinceNova += dt
            // A nova starts on a kick, and only as the shape's own motion, never an event's
            // slot (rule 3): not within a bar of the last, nor on a burst, a comet or a
            // gather, nor in quiet music (rule 8).
            if kinds.contains(.nova), moment.kicked, moment.drive > Self.novaDrive,
                !moment.busy, sinceNova >= Self.novaBeats * beat
            {
                (sinceNova, novaFrom) = (0, nova)
            }
            nova = Self.shell(sinceNova, from: novaFrom, beat: beat)
            let onsets = min(max(moment.onsetRate / Self.streamOnsets, 0), 1)
            streams +=
                (Self.streamShare + (1 - Self.streamShare) * onsets - streams)
                * SongCues.share(dt, Self.streamSeconds)
            // The flows share one speed: the attractor's while it is the first flow shown,
            // the stronger slot first, else the streams'.
            let flow = kinds.first { $0 == .attractor || $0 == .fountain }
            let aim =
                flow == .attractor
                ? Self.attractorSpeed + Self.attractorPerIntensity * moment.intensity
                : Self.rainSpeed + Self.rainPerDrive * moment.drive
            speed += (aim - speed) * SongCues.share(dt, ShapeDrive.rateSeconds)
            // The jets grow out of the disc over seconds and thin as the fountain leaves.
            let fountain = kinds.contains(.fountain)
            jetGrowth +=
                ((fountain ? 1 : 0) - jetGrowth)
                * SongCues.share(dt, fountain ? Self.jetGrowSeconds : Self.jetFadeSeconds)
            sinceKick = min(sinceKick + dt, Self.kickSecondsCap)
            if moment.kicked { sinceKick = 0 }
            // Each showing draws its jets' forces as the fountain comes in.
            if fountain, !fountainShown { fountainJets.draw() }
            fountainShown = fountain
            if fountain { fountainJets.advance(dt: dt) }
            // And the attractor its flow.
            let attractor = kinds.contains(.attractor)
            if attractor, !attractorShown { lorenz.draw() }
            attractorShown = attractor
            lorenz.advance(dt: dt, intensity: moment.intensity, build: moment.build)
            // And the nova its body.
            let novaShows = kinds.contains(.nova)
            if novaShows, !novaShown { novaForm.draw() }
            novaShown = novaShows
            novaForm.advance(dt: dt, intensity: moment.intensity, calm: moment.calm, bass: low)
        }
        subFlocks.advance(
            dt: dt, drive: moment.drive, busy: moment.arrangement, barBegan: moment.barBegan)
        var frame = Frame()
        if kinds.contains(.nova) {
            frame.extra.x = nova
            frame.novaBody = novaBody
        }
        if kinds.contains(.attractor) || kinds.contains(.fountain) { frame.extra.y = speed }
        if kinds.contains(.attractor) { frame.attractor = lorenz.offsets }
        if kinds.contains(.fountain) {
            frame.extra.z = streams
            frame.jets = SIMD3(jetGrowth, sinceKick, fountainJets.drawn.balance)
            frame.jetShape = fountainJets.drawn.shape
            let body = fountainJets.body
            frame.jetBody = SIMD4(body.entrain, body.girth - 1, body.churn, body.billow)
            frame.jetBend = SIMD4(body.kink, body.bend, body.bendWay, body.waves)
        }
        if kinds.contains(.waveTerrain) { frame.extra.w = low }
        // Cymatics' modes are weighted by the bands (ADR 0332).
        if kinds.contains(.landscape) || kinds.contains(.waveTerrain) || kinds.contains(.cymatics) {
            frame.bands = bands
        }
        if kinds.contains(.subFlocks) { frame.centers = subFlocks.centers }
        return frame
    }
}
