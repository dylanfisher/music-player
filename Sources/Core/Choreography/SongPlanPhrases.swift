import Analysis

extension SongPlan {
    /// The beat count each of `beat`'s spans starts at. A span that goes on from the one before
    /// goes on with its count. One after a gap or a change of tempo counts on as if its beat had
    /// run through the gap, moved up to the next count that starts a phrase of `phraseBeats` on
    /// the `top` event, else on the span's own phrase or, where only the bar is sure, a bar on
    /// its downbeat. A plan made again `following` one whose count stood at a beat there keeps
    /// that count, as with a grid, so nothing counted in beats jumps.
    static func counts(
        of beat: TrackBeat, phraseBeats: Int, top: Double?, following: (at: Double, beat: Double)?
    ) -> [Int] {
        guard let spans = beat.spans else { return [] }
        var counts: [Int] = []
        // Where the last span ended and its count there.
        var (end, count) = (0.0, 0)
        for (index, span) in spans.spans.enumerated() {
            if !spans.continues(index) {
                count += max(Int(((span.firstSeconds - end) / span.beatSeconds).rounded()), 0)
                if let (anchor, multiple) = anchor(
                    from: index, spans: spans, phraseBeats: phraseBeats, top: top)
                {
                    let past = (count + anchor) % multiple
                    if past != 0 { count += multiple - past }
                }
            }
            counts.append(count)
            count += span.count
            end = span.firstSeconds + Double(span.count) * span.beatSeconds
        }
        guard let following, let index = spans.index(at: following.at) else { return counts }
        let span = spans.spans[index]
        let now = (following.at - span.firstSeconds) / span.beatSeconds + Double(counts[index])
        let moved = Int((following.beat - now).rounded())
        return counts.map { count in
            // A count under 0 is a grid not begun, so an earlier span keeps its phrase over 0.
            var count = count + moved
            while count < 0 { count += phraseBeats }
            return count
        }
    }

    /// The offset of `grid`'s beats after `old`: its own, or after a plan on spans, as the map of
    /// more of a track can have a grid, the one that keeps the count where that plan stood.
    static func offset(of grid: BeatGrid?, phraseBeats: Int, following old: SongPlan) -> Int {
        guard let grid, old.beat.spans != nil, let position = old.position,
            let counted = old.beat(at: position)
        else { return old.beatOffset }
        let beat = (position - grid.firstSeconds) / grid.beatSeconds
        var offset = Int((counted - beat).rounded())
        while offset < 0 { offset += phraseBeats }
        return offset
    }

    /// The beat, from the first of the run of spans that starts at `first`, that a phrase or a
    /// bar starts on, and of how many beats that is; nil where nothing says.
    private static func anchor(
        from first: Int, spans: BeatSpans, phraseBeats: Int, top: Double?
    ) -> (beat: Int, multiple: Int)? {
        var before = 0
        var sure: (Int, Int)?
        for index in first..<spans.spans.count {
            guard index == first || spans.continues(index) else { break }
            let span = spans.spans[index]
            if let top, spans.index(at: top) == index {
                let beat = Int(((top - span.firstSeconds) / span.beatSeconds).rounded())
                return (max(before + beat, 0), phraseBeats)
            }
            if sure == nil, let phrases = Phrases(spans.bars(index)) {
                sure =
                    phrases.beatsPerPhrase % phraseBeats == 0
                    ? (before + phrases.firstBeat, phraseBeats)
                    : (before + phrases.firstBeat, phrases.beatsPerPhrase / Phrases.bars)
            }
            before += span.count
        }
        return sure
    }
}

extension SongPlan {
    /// The phrases the director follows where the deep map's bars are sure (ADR 0274, 99v-a):
    /// every `bars` bars on the bars' grid, phased from the deep map's first phrase. The
    /// director's own count of beats goes on for its bars, its sections and the beat's moves.
    package struct Phrases: Equatable {
        /// A phrase's length in bars, whatever the deep map's phrase is: 16 and 32 are common
        /// on dance tracks, and their downbeats are among these.
        package static let bars = 8
        /// The meter's and the downbeat's least confidences. The meter's is a threshold on
        /// power, not calibrated, so the downbeat's is the one that says where a bar starts.
        static let leastMeter: Float = 0.5
        static let leastDownbeat: Float = 0.3

        let grid: BeatGrid
        /// The grid's beat of the first phrase downbeat at or after its first beat; before it
        /// on a span whose count of phrases goes on from the span before.
        private(set) var firstBeat: Int
        /// The beat of the grid the phrases stand to: its last, or a span's end, where the next
        /// span's first beat may fall.
        private(set) var lastBeat: Int
        let beatsPerPhrase: Int
        /// How sure the bar's downbeat is, and how much its snare falls on its third beat
        /// (half time), for the backbeat (`backbeat(at:beatSeconds:stride:)`).
        let downbeat: Float
        let halfTime: Float

        /// The phrases of `bars`, nil where they aren't sure.
        init?(_ bars: DeepMap.Bars?) {
            guard let bars, bars.meterConfidence >= Self.leastMeter,
                bars.downbeatConfidence >= Self.leastDownbeat
            else { return nil }
            grid = bars.grid
            lastBeat = grid.count - 1
            beatsPerPhrase = Self.bars * bars.beatsPerBar
            firstBeat = bars.beat(ofBar: bars.phraseFirstBar % Self.bars)
            downbeat = bars.downbeatConfidence
            halfTime = min(max(bars.halfTimeFeel, 0), 1)
        }

        /// A phrase's length in seconds.
        package var seconds: Double { Double(beatsPerPhrase) * grid.beatSeconds }

        /// The phrase `seconds` is in, counted from the first; nil before the first phrase
        /// downbeat and past `lastBeat`, where nothing says where a bar starts.
        package func index(at seconds: Double) -> Int? {
            let beat = (seconds - grid.firstSeconds) / grid.beatSeconds - Double(firstBeat)
            guard beat >= 0, seconds <= grid.seconds(ofBeat: lastBeat) else { return nil }
            return Int(beat / Double(beatsPerPhrase))
        }

        /// Where the backbeat stands at `seconds`: the bar's beat nearest it, counted in the
        /// clock's beats of `beatSeconds` folded by `stride` from the bar's downbeat, and how sure
        /// the bar's even beats are its backbeat. A bar of four of those beats is the bar, its
        /// half-time snare on the third beat, not on 2 and 4. A bar of two is half the felt
        /// one, as drum and bass's bars on its tempo grid are to the felt grid the director
        /// follows: the snare on its third beat of the tempo grid is the felt backbeat. Nil for
        /// another length (another meter, or a grid the bars' doesn't divide), a beat off the
        /// fold, or where nothing says where a bar starts.
        func backbeat(
            at seconds: Double, beatSeconds: Float, stride: Int
        ) -> (beat: Int, confidence: Float)? {
            let beat = Double(beatSeconds) * Double(stride)
            let length = self.seconds / Double(Self.bars) / beat
            guard let bar = [4, 2].first(where: { abs(length - Double($0)) < 0.1 * Double($0) }),
                let phrase = index(at: seconds)
            else { return nil }
            let clock = Int(((seconds - start(of: phrase)) / Double(beatSeconds)).rounded())
            guard clock % stride == 0 else { return nil }
            return (clock / stride % bar, bar == 4 ? downbeat * (1 - halfTime) : downbeat)
        }

        /// The seconds of phrase `index`'s downbeat.
        package func start(of index: Int) -> Double {
            grid.seconds(ofBeat: firstBeat + index * beatsPerPhrase)
        }

        /// Every phrase downbeat on the grid.
        package var starts: [Double] {
            let first = max(-firstBeat, 0)
            return stride(
                from: firstBeat + (first + beatsPerPhrase - 1) / beatsPerPhrase * beatsPerPhrase,
                to: grid.count, by: beatsPerPhrase
            ).map(grid.seconds(ofBeat:))
        }

        /// The phrases of `beat`: the track's on the bars of its grid, or each span's whose bars
        /// are sure, counted on from the span before; none where no bars are sure.
        static func every(of beat: TrackBeat) -> [Phrases] {
            var next = 0
            return beat.everyBars.compactMap { bars in
                guard var phrases = Phrases(bars) else { return nil }
                phrases.firstBeat -= next * phrases.beatsPerPhrase
                next =
                    (phrases.index(at: phrases.grid.seconds(ofBeat: bars.grid.count - 1)) ?? -1)
                    + 1
                if beat.spans != nil { phrases.lastBeat = bars.grid.count }
                return phrases
            }
        }

        /// Whether a phrase downbeat lies after `from` and at or before `to`.
        func began(from: Double, to: Double) -> Bool {
            guard let now = index(at: to) else { return false }
            return index(at: from).map { now > $0 } ?? true
        }
    }

    /// The phrases at `seconds`: the track's own all through, a span's only while it plays; nil
    /// where the director counts its own, and with no position on a track of spans.
    package func phrases(at seconds: Double?) -> Phrases? {
        guard beat.spans != nil, beat.bars == nil else { return everyPhrases.first }
        guard let seconds, let grid = beat.grid(at: seconds) else { return nil }
        return everyPhrases.first { $0.grid.firstSeconds == grid.firstSeconds }
    }

    /// How far a section's look moves to the deep map's change of letter, and how sure the
    /// letter must be.
    static let snapSeconds = 4.0
    static let leastLetter: Float = 0.5

    /// Each section's look time, from its beat-aligned start in `starts`: the nearest change
    /// of letter in `deep` within `snapSeconds`, sure from `leastLetter`, else the start. The
    /// deep map's boundary is the bar the change falls in (ADR 0274).
    static func looks(at starts: [Double], deep: DeepMap?) -> [Double] {
        guard let deep else { return starts }
        let changes = deep.sections.indices.dropFirst().filter { index in
            let (before, after) = (deep.readings[index - 1], deep.readings[index])
            return (before.letter != after.letter || before.prime != after.prime)
                && after.letterConfidence >= leastLetter
        }.map { deep.sections[$0].startSeconds }
        return starts.enumerated().map { index, start in
            guard index > 0,
                let near = changes.min(by: { abs($0 - start) < abs($1 - start) }),
                abs(near - start) <= snapSeconds
            else { return start }
            return near
        }
    }
}
