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

    /// The part's energy, 0 to 1.
    var energy: Float

    /// The part at `position` of `plan`, or with neither, from the director's `live`
    /// intensity.
    init(plan: SongPlan?, position: Double?, live: Float) {
        guard let plan, let position else {
            energy = live
            return
        }
        let section = plan.map.sections[plan.map.section(at: position)]
        let drums: Float =
            plan.usualDrums.map { usual in
                let strength = plan.map.layers?.drums?.strength(at: position) ?? usual
                return TrackCharacter.smooth(strength / usual, Self.drumsRange)
            } ?? 1
        energy = section.intensity * drums
    }

    /// The share of the track's `hardness` this part is played with.
    func hardness(of hardness: Float) -> Float {
        hardness * TrackCharacter.smooth(energy, Self.drivenRange)
    }

    /// The drums' usual strength in `map`, its upper quartile; nil with no drums layer or one
    /// usually under `leastUsualDrums`.
    static func usualDrums(in map: SongMap) -> Float? {
        guard let drums = map.layers?.drums else { return nil }
        let seconds = SoundLayers.secondCount(durationSeconds: map.durationSeconds)
        let sorted = (0..<seconds).map { drums.strength(at: Double($0)) }.sorted()
        let usual = sorted[min(Int(Double(sorted.count) * usualShare), sorted.count - 1)]
        return usual >= leastUsualDrums ? usual : nil
    }
}
