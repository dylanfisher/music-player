import Analysis
import Foundation

/// The part playing now, read apart from the whole track's character (ADR 0458). The owner,
/// on round 5's hard cuts in Gravitational Arch's quiet 197 s intro: the harder camera "once
/// the kick drum kicks in". The part's energy is its map section's intensity, held down while
/// the drums' layer is well under its usual strength, so a main part that the mix already
/// reads as intense counts once the kick is in; with no map, the director's own intensity
/// over its last 3 s. The camera's tier reads it; the rest of the director reads the part's
/// traits (`PartTraits`, ADR 0461), whose section shifts are made here. Values in, values out.
struct PartReading {
    /// The energy under which the part counts as none of the track's hardness, and over which
    /// as all of it.
    static let drivenRange: ClosedRange<Float> = 0.3...0.65
    /// The drums' strength, as a share of their usual, under which the part counts as without
    /// them, and over which as with them. Their usual is the track's upper quartile; a track
    /// whose usual is under `leastUsualDrums` has too little drums to read the part by.
    static let drumsRange: ClosedRange<Float> = 0.3...0.7
    static let leastUsualDrums: Float = 0.1
    static let usualShare = 0.75

    /// The drums' strength over the part, past `drumsLead`'s margin over the voice's and the
    /// bass's, under which the drums aren't the most present thing in it, and over which they
    /// are (ADR 0482).
    static let drumsLead: ClosedRange<Float> = 0...0.2

    /// The part's energy, 0 to 1.
    var energy: Float
    /// How far the drums sound at their usual strength, 0 to 1: 1 with no map or no drums
    /// layer to tell.
    private(set) var drums: Float = 1

    /// The part at `position` of `plan`, or with neither, from the director's `live`
    /// intensity.
    init(plan: SongPlan?, position: Double?, live: Float) {
        guard let plan, let position else {
            energy = live
            return
        }
        let section = plan.map.sections[plan.map.section(at: position)]
        drums =
            plan.usualDrums.map { usual in
                let strength = plan.map.layers?.drums?.strength(at: position) ?? usual
                return TrackCharacter.smooth(strength / usual, Self.drumsRange)
            } ?? 1
        let heard = section.intensity * drums
        energy = heard + plan.fierce.lift(at: position, lever: plan.fierceLever) * (1 - heard)
    }

    /// How far the drums are the most present thing at `position` of `plan`, 0 to 1: at their
    /// usual strength and over the voice's and the bass's by `drumsLead`. 0 with no map or no
    /// drums layer to tell.
    static func drumsLead(plan: SongPlan?, position: Double?) -> Float {
        guard let plan, let position, let usual = plan.usualDrums,
            let layers = plan.map.layers, let drums = layers.drums
        else { return 0 }
        let strength = drums.strength(at: position)
        let others = [layers.voice, layers.bass].compactMap { $0?.strength(at: position) }
        return TrackCharacter.smooth(strength / usual, drumsRange)
            * TrackCharacter.smooth(strength - (others.max() ?? 0), drumsLead)
    }

    /// How loud the part at `position` of `plan` is absolutely, 0 to 1, by the map's frame
    /// there, so a loud part's ending doesn't linger as the 3 s mix does; with neither, the
    /// director's `live` loudness (`Intensity.loudness`).
    static func loudness(plan: SongPlan?, position: Double?, live: Float) -> Float {
        guard let plan, let position else { return live }
        let frame = plan.map.frame(at: position)
        return IntensityMix.absolute(
            IntensityMix.mix(level: frame.level, low: frame.low, onsetRate: frame.onsetRate))
    }

    /// The share of the track's `hardness` this part is played with.
    func hardness(of hardness: Float) -> Float {
        hardness * TrackCharacter.smooth(energy, Self.drivenRange)
    }

    /// The drums' usual strength in `map`, its upper quartile; nil with no drums layer or one
    /// usually under `leastUsualDrums`.
    static func usualDrums(in map: SongMap) -> Float? {
        let usual = map.layers?.drums.map { usual($0, over: map.durationSeconds) }
        return usual.flatMap { $0 >= leastUsualDrums ? $0 : nil }
    }

    /// The usual strength of `layer` in a track `durationSeconds` long, its upper quartile.
    static func usual(_ layer: SoundLayers.Layer, over durationSeconds: Double) -> Float {
        let seconds = SoundLayers.secondCount(durationSeconds: durationSeconds)
        let sorted = (0..<seconds).map { layer.strength(at: Double($0)) }.sorted()
        return sorted[min(Int(Double(sorted.count) * usualShare), sorted.count - 1)]
    }
}
