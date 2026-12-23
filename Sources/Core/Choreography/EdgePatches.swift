import Analysis
import Foundation

/// A hit's edge push in patches (ADR 0491, plan entry 4). The owner, round 7, at Shackleton
/// 1:55, where each kick threw the whole outline out to a ragged edge: "it might make sense in
/// quick bursts on a fast song, like a techno track, but here it would look better if only
/// some parts of the form was responding that way, and the jagged explosions could have
/// varying degrees of intensity". The renderer scales the kick's and the shocks' push by a mask
/// of soft patches over the directions from the form's centre (`EdgePatchShaders`); this sets
/// the share of the directions they cover and the seed they are drawn from. The share is a
/// third, eased up to the whole outline for one bar now and then where the part is hard, as
/// the camera's tier reads it, and the beat is fast. The seed is drawn again on each kick
/// heard, or on each beat with none, so each hit takes other patches. While an acid line leads
/// (`AcidRise`), its resonance opening widens the patches toward `roughShare`, so the kicks throw
/// a rougher edge, and they narrow again as it closes; a bar's whole outline is wider and leads
/// (rule 12). Values in, values out; draws from a stream of the track's seed.
package struct EdgePatches {
    /// The share of the edge's directions a hit pushes on most music.
    package static let share: Float = 1.0 / 3
    /// The share at an acid line's whole rise: past a third the mask between the patches rises
    /// too, so this stays well short of the whole outline.
    static let roughShare: Float = 0.6
    /// The longest beat, in seconds, on which a hard part may take the whole outline: 125 BPM.
    static let fastBeat: Float = 0.48
    /// The chance, at each bar's start in a hard, fast part, that the bar takes the whole
    /// outline; never two bars in a row.
    static let burstChance: Float = 0.3
    /// The seconds the share takes to rise to the whole outline, and to fall back.
    static let riseSeconds: Float = 0.4
    static let fallSeconds: Float = 1.5
    /// A kick within this many seconds of the last draw is the same hit read again.
    static let drawGap: Float = 0.12

    /// The share of the edge's directions a hit pushes now, and the seed of its patches.
    private(set) var share = Self.share
    private(set) var seed: UInt32 = 0
    private(set) var bursting = false
    private var tier = CameraTier.medium
    private var random = SeededRandom(seed: 1)
    private var trackSeed: UInt32?
    private var lastBeat: Int?
    private var sinceDraw = Float.infinity

    /// Steps `dt` at the clock's `beats` counted, a beat `beat` long, `kick` true when a kick
    /// sounds now, on the part's `hardness` and the music's `calm`, both 0 to 1, an acid line
    /// risen to `acid`, 0 to 1, for the track of `seed`.
    mutating func step(
        kick: Bool, beats: Int, hardness: Float, calm: Float, acid: Float = 0, seed: UInt32,
        beat: Float, dt: Float
    ) {
        if seed != trackSeed {
            random = SeededRandom(seed: seed ^ 0x0491_ED6E)
            (trackSeed, lastBeat, bursting) = (seed, nil, false)
            draw()
        }
        tier = tier.next(hardness: hardness, calm: calm)
        sinceDraw += dt
        if beats != lastBeat {
            if beats % Director.barBeats == 0 {
                let fast = tier == .hard && beat <= Self.fastBeat
                bursting = fast && !bursting && random.next() < Self.burstChance
            }
            if sinceDraw >= 0.75 * beat { draw() }
            lastBeat = beats
        }
        if kick && sinceDraw >= Self.drawGap { draw() }
        let rough = Self.share + (Self.roughShare - Self.share) * min(max(acid, 0), 1)
        let target = bursting ? 1 : rough
        share += min(
            max(target - share, -dt * (1 - Self.share) / Self.fallSeconds),
            dt * (1 - Self.share) / Self.riseSeconds)
    }

    private mutating func draw() {
        seed = UInt32(random.next() * 16_777_216)
        sinceDraw = 0
    }
}

extension Director {
    /// Steps the edge's patches (`EdgePatches`) on the kick `features` hears, the acid line's
    /// rise, given way to a synth swell as its flow is, and the part at the map's `position`,
    /// nil with none, and gives `direction` their share and seed. At
    /// Edge Patches 0 nothing steps and `direction` keeps 0 for both. Out of line, so `step`'s
    /// frame stays small.
    @inline(never) mutating func stepEdgePatches(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        guard base.float(.edgePatches) > 0 else { return }
        let kick = features.isTapped && features.drums.kick >= DrumReading.heard
        let hardness = partHardness(at: position)
        edgePatches.step(
            kick: kick, beats: clock.beats, hardness: hardness, calm: shown.calm,
            acid: acidRise.rise * synthSwell.weights.acid, seed: trackSeed, beat: clock.beatSeconds,
            dt: dt)
        direction.edgePatches = edgePatches.share
        direction.edgePatchSeed = edgePatches.seed
    }
}
