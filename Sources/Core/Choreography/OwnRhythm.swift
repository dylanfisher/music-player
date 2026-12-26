import Analysis

/// A section's own rhythm in its pulse (plan item 35 C, ADR 0634): `RhythmAnswer` pulses where the
/// map holds a kick, a snare, a tom or a clap, each as its sound is heard, so the pulse has the
/// break's figure and its swing. A place of the rhythm's fixed pattern stands in only where nothing
/// was struck within `reach` of it. Values in, values out.
struct OwnRhythm {
    /// The beats on either side of a pattern's place in which a hit is there in its stead.
    static let reach = 0.5
    /// How far from the beat it falls on, in beats, a hit still is that beat's: half time pulses on
    /// no other, and one struck early opens the bar it leads into.
    static let near = 0.25
    /// The drums that make a rhythm; the hats run through it.
    static let drums: Set<DeepMap.Hits.Drum> = [.kick, .snare, .tom, .clap]

    /// Where in the song the sound was at the last step.
    private var last: Double?

    /// What a step of the pulse reads of the song: the section's `feel`, the pulse's `period` in
    /// beats, the `bars` it counts in, the map's `hits` and where in the song the sound `heard` is,
    /// nil while that isn't known.
    struct Moment {
        var feel: RhythmAnswer.Feel
        var period: Int
        var bars: DeepMap.Bars
        var hits: DeepMap.Hits?
        var heard: Double?
    }

    /// The weight of this step's pulse, nil for none, where the fixed pattern's is `place`, under
    /// Own Rhythm `lever`: at 0 the pattern's.
    mutating func weight(place: Float?, _ moment: Moment, lever: Float) -> Float? {
        defer { last = moment.heard }
        guard lever > 0, let hits = moment.hits, let heard = moment.heard else { return place }
        let grid = moment.bars.grid
        let start = grid.seconds(ofBeat: moment.bars.firstDownbeat)
        func pulses(_ hit: DeepMap.Hits.Hit) -> Bool {
            Self.drums.contains(hit.drum) && hit.isHeard
                && Self.opens(
                    moment.feel.rhythm, period: moment.period,
                    at: (hit.seconds - start) / grid.beatSeconds)
        }
        var weight = place
        if let place {
            let reach = Self.reach * grid.beatSeconds
            let isThere = hits.from(heard - reach, to: heard + reach).contains(where: pulses)
            weight = isThere ? place * (1 - lever) : place
        }
        guard let last, heard > last, heard - last <= RhythmAnswer.seekSeconds else {
            return weight
        }
        for hit in hits.from(last, to: heard) where pulses(hit) {
            weight = max(weight ?? 0, lever * Self.weight(of: hit))
        }
        return weight
    }

    /// A hit's weight by its strength, between an off-grid place's and an on-beat one's.
    static func weight(of hit: DeepMap.Hits.Hit) -> Float {
        RhythmAnswer.offGridShare + (1 - RhythmAnswer.offGridShare) * hit.strength
    }

    /// Whether `rhythm`, with a pulse every `period` beats, pulses on a hit `beats` from the first
    /// downbeat: half time on every second period alone, a pattern in each bar that starts one.
    static func opens(
        _ rhythm: DeepMap.SectionReading.Rhythm, period: Int, at beats: Double
    ) -> Bool {
        guard rhythm != .halfTime else {
            let every = Double(2 * max(period, 1))
            return abs(beats - (beats / every).rounded() * every) <= near
        }
        let barBeats = Double(Director.barBeats)
        let bar = Int(((beats + near) / barBeats).rounded(.down))
        return bar.isMultiple(of: max(period / Director.barBeats, 1))
    }
}
