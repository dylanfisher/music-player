import Analysis

extension SongPlan {
    /// What built up to a drop (99v-a): the breakdown or build before it, or a rest at its
    /// start, the music stopping before it hits; and how long, in seconds. A drop's moves read
    /// it: a drop with none gets no takeover.
    struct BuildUp: Equatable {
        enum Kind: Equatable {
            case breakdown
            case build
            case rest
        }

        var kind: Kind
        var seconds: Double

        /// The build-up to `drop` from the section `before` it, or else from the rest `stop`
        /// or the map's rest before the drop; nil with none.
        init?(before: SongSection?, drop: SongSection, stop: DeepMap.Moment?) {
            if let before, [.breakdown, .build].contains(before.kind) {
                kind = before.kind == .build ? .build : .breakdown
                seconds = before.endSeconds - before.startSeconds
            } else if let stop, let end = stop.endSeconds {
                kind = .rest
                seconds = end - stop.seconds
            } else if let rest = drop.preDropRestSeconds {
                kind = .rest
                seconds = rest
            } else {
                return nil
            }
        }
    }

    /// The deep map's stop the drop starting at `seconds` hits out of (`DeepMap.rest(at:)`).
    static func stop(at seconds: Double, in deep: DeepMap?) -> DeepMap.Moment? {
        deep?.rest(at: seconds)
    }

    /// When the drop `section` of `map` fires: where the music comes back after its rest, or
    /// else where its intensity steps up (`stepSeconds(into:map:)`), or else its first beat.
    package static func dropSeconds(of section: SongSection, map: SongMap) -> Double {
        let at = beatOnOrAfter(section.startSeconds, in: map.beats)
        if let stop = stop(at: at, in: map.deep) { return returns(after: stop, map: map) }
        return stepSeconds(into: section, map: map).map { min($0, at) } ?? at
    }

    /// How far before a section's start its step is looked for, the least rise from the
    /// lowest frame there to the section's intensity for there to be a step, the least share
    /// of that rise the averaged intensity makes over its averaging window around the step, and
    /// the most it makes over the window before: a step averaged makes all of it in its window
    /// and none before, a build rising over bars some in each.
    static let stepSearchSeconds = 4.0
    static let leastStep: Float = 0.1
    static let stepShare: Float = 0.6
    static let flatShare: Float = 0.25

    /// Where the music steps up into `section`: the first frame in the `stepSearchSeconds`
    /// before its start, inside the section before it, after the lowest there, past halfway from that to the section's
    /// intensity, at the beat of the map's grid nearest it; nil with no such step. The map's
    /// intensity is averaged over `IntensityMix.smoothingSeconds`, so a step ramps over that
    /// long centred on it, and the sections put a boundary at the end of the ramp, a beat or
    /// two late (Arabon "Alegria" at 0:43).
    static func stepSeconds(into section: SongSection, map: SongMap) -> Double? {
        let frame = 1 / SongMap.framesPerSecond
        let start = section.startSeconds
        // A short section before is a part of its own: its own step is not this one's.
        let before = map.sections.last { $0.startSeconds < start }?.startSeconds ?? 0
        let times = stride(from: max(start - stepSearchSeconds, before), to: start, by: frame)
            .map { $0 }
        let values = times.map { map.frame(at: $0).intensity }
        guard let lowest = values.min(), section.intensity - lowest >= leastStep,
            let low = values.lastIndex(of: lowest),
            let first = values[low...].firstIndex(where: {
                $0 >= (lowest + section.intensity) / 2
            })
        else { return nil }
        let half = Double(IntensityMix.smoothingSeconds) / 2
        func intensity(_ seconds: Double) -> Float {
            map.frame(at: times[first] + seconds).intensity
        }
        let step = section.intensity - lowest
        guard intensity(half) - intensity(-half) >= stepShare * step,
            intensity(-half) - intensity(-2 * half) <= flatShare * step
        else { return nil }
        guard let grid = map.beats else { return times[first] }
        return grid.seconds(ofBeat: grid.nearestBeat(to: times[first]))
    }

    /// Where the music comes back after `stop`: the beat of the bars' grid, or else the felt
    /// grid, nearest its end, within a quarter of a beat; else its end.
    static func returns(after stop: DeepMap.Moment, map: SongMap) -> Double {
        let end = stop.endSeconds ?? stop.seconds
        guard let grid = map.deep?.bars?.grid ?? map.beats else { return end }
        let beat = grid.seconds(ofBeat: grid.nearestBeat(to: end))
        return abs(beat - end) <= grid.beatSeconds / 4 ? beat : end
    }

    /// How far a drop no part or rest leads into must rise, from the quietest point since the
    /// music was last nearly as intense, and how many bars into the track it must come, to
    /// count as built up to. Across the corpus's drops without one, those a listener hears
    /// built up to rise from 0.77 and the dub's kick coming in rises 0.70; the beats that
    /// enter a hip-hop track come within 4 bars, the earliest of the rest at 8.9 (ADR 0249).
    static let leastRise: Float = 0.75
    static let leastBars = 6.0

    /// Whether `drop`, after `buildUp`, may take the picture over: only one something built
    /// up to, on a track whose bar is sure (the meter, not where the bar starts). The map's
    /// breakdown, build or rest before it is enough; else its own rise must be large and come
    /// a few bars in, since the map can label the quiet before a drop part of an intro or a
    /// main part. A hip-hop, rock or jazz entrance the map reads as a drop has neither.
    /// Before the deep map is made (`deep` nil, a first play's first seconds) nothing says
    /// either way, so every drop may, as before the deep map was read.
    static func takesOver(after buildUp: BuildUp?, drop: SongSection, deep: DeepMap?) -> Bool {
        guard let deep else { return true }
        guard let bars = deep.bars, bars.meterConfidence >= Phrases.leastMeter else {
            return false
        }
        let bar = bars.grid.beatSeconds * Double(bars.beatsPerBar)
        return buildUp != nil
            || (drop.rise >= leastRise && drop.startSeconds >= leastBars * bar)
    }
}
