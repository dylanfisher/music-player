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

        /// The phrases of `bars`, nil where they aren't sure.
        init?(_ bars: DeepMap.Bars?) {
            guard let bars, bars.meterConfidence >= Self.leastMeter,
                bars.downbeatConfidence >= Self.leastDownbeat
            else { return nil }
            grid = bars.grid
            beatsPerPhrase = Self.bars * bars.beatsPerBar
            firstBeat = bars.beat(ofBar: bars.phraseFirstBar % Self.bars)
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
