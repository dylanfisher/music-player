import Analysis
import Foundation

/// The voice's figure (99w4b, ADR 0321): while the voice detector is sure of a voice, a share
/// of the particles gathers in a loose cloud of its own inside the flock, at the height
/// `PitchMap` gives the voice's pitch, swelling with its syllables and shimmering with its
/// vibrato; in the gaps between phrases it disperses. It comes on once the confidence has held
/// over `onConfidence` for `onSeconds` and goes off once it has held under `offConfidence` for
/// `offSeconds`, so a flicker neither starts nor ends it, and its weight eases in and out. The
/// particles move by a force in the steer pass (rule 17); the cloud has no edge (organic, not
/// drawn). Where the track's stored map names its sounds, the detector is gated by them (99w3b,
/// ADR 0324): a second in which no voice label of `SoundLabels.voice` scores
/// `SoundLabels.heardScore` is heard as no voice, whatever the detector says, so a saxophone's
/// or a lead synth's vibrato doesn't bring the figure on. With `VoiceHold.onTheMix`, inside a
/// stretch the map's voice layer calls present the thresholds are `presentOnConfidence` and
/// `presentOffConfidence` (ADR 0481), so a voice the map is sure of holds. Where the map has a
/// voice layer, the layer alone decides when the figure is on, and the detector only shapes it
/// (ADR 0485). Values in, values out.
package struct VoiceFigure: Equatable, Sendable {
    static let onConfidence: Float = 0.6
    static let onSeconds: Float = 0.5
    static let offConfidence: Float = 0.35
    static let presentOnConfidence: Float = 0.3
    static let presentOffConfidence: Float = 0.12
    static let offSeconds: Float = 1
    static let inSeconds: Float = 1
    static let outSeconds: Float = 1.5
    /// The weight under which the figure is gone, so the steer pass skips it again.
    static let gone: Float = 1e-3
    /// How long the point takes to circle once, how far out it circles and how far a pitch at
    /// either end of `PitchMap`'s range lifts or lowers it, in the flock's radii.
    static let turnSeconds: Float = 30
    static let reach: Float = 0.3
    static let rise: Float = 0.6
    /// How fast the height follows the pitch, and the swell and shimmer their cues.
    static let pitchSeconds: Float = 0.3
    static let cueSeconds: Float = 0.15

    /// Whether a voice is sure, by the holds above or the map's voice layer.
    package private(set) var isOn = false
    /// How long the confidence has stood past the threshold that would change `isOn`.
    private var crossed: Float = 0
    /// The figure's weight, 0 to 1, eased toward 1 while on and the track has faded in.
    private(set) var weight: Float = 0
    /// The point's height in the flock's radii, held while no pitch is tracked.
    private(set) var height: Float = 0
    /// The syllables' swell and the vibrato's shimmer, each 0 to 1, eased.
    private(set) var swell: Float = 0
    private(set) var shimmer: Float = 0

    package init() {}

    /// Eases toward `vocal`, heard only while the tap runs and, with `named`, the stored
    /// map's highest voice score at this second, only where it names a voice; scaled by
    /// `fade`, the track's start. `present` lowers the thresholds: the map's voice layer calls
    /// this second present and `VoiceHold.onTheMix` is on. `layer`, the map's voice layer's
    /// presence as its events hold it, decides instead where the map has one (ADR 0485): the
    /// detector's confidence and the names are then not read.
    package mutating func step(
        _ vocal: VocalFeatures, heard: Bool, named: Float? = nil, present: Bool = false,
        layer: Bool? = nil, fade: Float, dt: Float
    ) {
        if let layer {
            (isOn, crossed) = (layer, 0)
        } else {
            let gated = named.map { $0 >= SoundLabels.heardScore } ?? true
            let sure = heard && gated ? vocal.confidence : 0
            let crossing =
                isOn
                ? sure < (present ? Self.presentOffConfidence : Self.offConfidence)
                : sure > (present ? Self.presentOnConfidence : Self.onConfidence)
            crossed = crossing ? crossed + dt : 0
            if crossed >= (isOn ? Self.offSeconds : Self.onSeconds) {
                isOn.toggle()
                crossed = 0
            }
        }
        let goal: Float = isOn ? fade : 0
        weight +=
            (goal - weight) * SongCues.share(dt, goal > weight ? Self.inSeconds : Self.outSeconds)
        if goal == 0, weight < Self.gone { weight = 0 }
        // Where the map says someone sings, the band's own cues are the voice's (ADR 0599).
        let open = layer == true ? vocal.open : nil
        let pitchHz = open.map { $0.pitchHz > 0 ? $0.pitchHz : vocal.pitchHz } ?? vocal.pitchHz
        if heard, pitchHz > 0 {
            let side = PitchMap.side(of: PitchMap.key(ofFrequency: pitchHz))
            height += (Self.rise * side - height) * SongCues.share(dt, Self.pitchSeconds)
        }
        let cues =
            heard
            ? SIMD2(
                max(vocal.syllable, open?.syllable ?? 0), max(vocal.vibrato, open?.vibrato ?? 0))
            : .zero
        let eased =
            SIMD2(swell, shimmer) + (cues - SIMD2(swell, shimmer))
            * SongCues.share(dt, Self.cueSeconds)
        (swell, shimmer) = (eased.x, eased.y)
    }

    /// The figure's point, `seconds` into the track, in the flock's radii, and its weight in w.
    func target(seconds: Float) -> SIMD4<Float> {
        guard weight > 0 else { return .zero }
        let angle = 2 * Float.pi * (seconds / Self.turnSeconds).truncatingRemainder(dividingBy: 1)
        return SIMD4(Self.reach * cos(angle), height, -Self.reach * sin(angle), weight)
    }
}

extension Director {
    /// Steps the voice's figure, gated by the stored map's sound names at `position`, the
    /// seconds heard, while the director plans from the map, its thresholds lowered where the
    /// map's voice layer is present (ADR 0481), and puts it on `direction`. Where the map has a
    /// voice layer, its presence as `LayerEvents` holds it, over the populations' gaps, turns
    /// the figure on and off instead (ADR 0485). Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepVoice(
        _ direction: inout Direction, features: LiveFeatures, at position: Double?, fade: Float,
        dt: Float
    ) {
        let named = position.flatMap { at in
            plan?.map.sounds.map { names in
                SoundLabels.voice.map { names.score($0, at: at) }.max() ?? 0
            }
        }
        let present =
            VoiceHold.onTheMix
            && position.map { at in plan?.map.layers?.voice?.isPresent(at: at) ?? false } ?? false
        let layer = position.flatMap { at in layers.events?.presence(at: at).voice }
        voice.step(
            features.vocal, heard: features.isTapped, named: named, present: present, layer: layer,
            fade: fade, dt: dt)
        sung.step(
            position == nil ? nil : plan?.map.layers?.voice, at: position, isOn: voice.isOn,
            band: features.isTapped ? features.vocal.open.band : 0, dt: dt)
        direction.voice = voice.target(seconds: trackSeconds)
        direction.voiceShape = SIMD2(voice.swell, voice.shimmer)
    }
}
