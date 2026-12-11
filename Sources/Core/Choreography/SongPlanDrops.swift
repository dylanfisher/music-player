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

    /// How near a drop's first beat a stop must start, and how sure it must be, for the drop
    /// to fire where the music comes back.
    static let stopReach = 4.0
    static let leastStop: Float = 0.5

    /// The deep map's stop that starts within `stopReach` of a drop's first beat `at` and ends
    /// after it, sure from `leastStop`: the rest the drop hits out of. A drop's boundary can
    /// fall before its rest (ADR 0274), as Chubrub's does, 1.75 s before a 2.5 s rest.
    static func stop(at seconds: Double, in deep: DeepMap?) -> DeepMap.Moment? {
        deep?.moments.first { moment in
            moment.kind == .stop && moment.confidence >= leastStop
                && abs(moment.seconds - seconds) <= stopReach
                && (moment.endSeconds ?? 0) > seconds
        }
    }

    /// When the drop `section` of `map` fires: where the music comes back after its rest, or
    /// else its first beat.
    package static func dropSeconds(of section: SongSection, map: SongMap) -> Double {
        let at = beatOnOrAfter(section.startSeconds, in: map.beats)
        return stop(at: at, in: map.deep).map { returns(after: $0, map: map) } ?? at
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
