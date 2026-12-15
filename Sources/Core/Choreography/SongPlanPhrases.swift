import Analysis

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
        /// The grid's beat of the first phrase downbeat at or after its first beat.
        let firstBeat: Int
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
            beatsPerPhrase = Self.bars * bars.beatsPerBar
            firstBeat = bars.beat(ofBar: bars.phraseFirstBar % Self.bars)
            downbeat = bars.downbeatConfidence
            halfTime = min(max(bars.halfTimeFeel, 0), 1)
        }

        /// A phrase's length in seconds.
        package var seconds: Double { Double(beatsPerPhrase) * grid.beatSeconds }

        /// The phrase `seconds` is in, counted from the first; nil before the first phrase
        /// downbeat and past the grid's last beat, where nothing says where a bar starts.
        package func index(at seconds: Double) -> Int? {
            let beat = (seconds - grid.firstSeconds) / grid.beatSeconds - Double(firstBeat)
            guard beat >= 0, seconds <= grid.seconds(ofBeat: grid.count - 1) else { return nil }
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

        /// Whether a phrase downbeat lies after `from` and at or before `to`.
        func began(from: Double, to: Double) -> Bool {
            guard let now = index(at: to) else { return false }
            return index(at: from).map { now > $0 } ?? true
        }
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
