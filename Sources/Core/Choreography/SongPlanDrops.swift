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

        init(kind: Kind, seconds: Double) { (self.kind, self.seconds) = (kind, seconds) }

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
    /// else on its first beat, which the map puts where the music steps (ADR 0527).
    package static func dropSeconds(of section: SongSection, map: SongMap) -> Double {
        let at = beatOnOrAfter(section.startSeconds, in: map.beat)
        if let stop = stop(at: at, in: map.deep) { return returns(after: stop, map: map) }
        return at
    }

    /// Where the music comes back after `stop`: the beat of the bars' grid, or else the felt
    /// grid, nearest its end, within a quarter of a beat; else its end.
    static func returns(after stop: DeepMap.Moment, map: SongMap) -> Double {
        let end = stop.endSeconds ?? stop.seconds
        guard let grid = map.beat.bars(at: end)?.grid ?? map.beat.grid(at: end) else { return end }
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
    /// up to, on a track whose `bars` there are sure (the meter, not where they start). The map's
    /// breakdown, build or rest before it is enough; else its own rise must be large and come
    /// a few bars in, since the map can label the quiet before a drop part of an intro or a
    /// main part. A hip-hop, rock or jazz entrance the map reads as a drop has neither.
    /// Before the deep map is made (`deep` nil, a first play's first seconds) nothing says
    /// either way, so every drop may, as before the deep map was read.
    static func takesOver(
        after buildUp: BuildUp?, drop: SongSection, deep: DeepMap?, bars: DeepMap.Bars?
    ) -> Bool {
        guard deep != nil else { return true }
        guard let bars, bars.meterConfidence >= Phrases.leastMeter else {
            return false
        }
        let bar = bars.grid.beatSeconds * Double(bars.beatsPerBar)
        return buildUp != nil
            || (drop.rise >= leastRise && drop.startSeconds >= leastBars * bar)
    }
}
