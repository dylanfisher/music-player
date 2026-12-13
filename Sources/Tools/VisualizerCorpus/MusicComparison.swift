import Analysis
import Choreography
import Foundation

/// One track's Music Understanding results against its deep map (99v0c2, ADR 0274): the tempo
/// and the beats against `BeatGrid`, the bars and their downbeats against the deep map's
/// bars, the section boundaries against the deep map's and the owner's marks, and the vocal
/// activity against `SoundAnalysis`'s voice labels.
struct MusicComparison: Equatable {
    /// How near, in seconds, a beat or a bar's start lands to another to be the same: MIREX's
    /// beat tolerance.
    static let beatTolerance = 0.07
    /// Tempo ratios within this share of a whole ratio count as that ratio.
    static let ratioTolerance = 0.04
    /// The fewest beats a grid has to count as one.
    static let leastBeats = 16

    var id: String
    var durationSeconds: Double
    /// `BeatGrid`'s tempo, the deep map's bars' tempo, and Music Understanding's.
    var ourBPM: Double?
    var deepBPM: Double?
    var theirBPM: Double?
    /// Their tempo over the deep map's, or over `BeatGrid`'s without bars.
    var ratio: Double?
    /// The share of their beats within `beatTolerance` of one of the deep map's grid's beats,
    /// that grid's beats split in two when the ratio is 2; and the median signed distance,
    /// theirs less ours, in seconds.
    var beatHits: Double?
    var beatOffset: Double?
    /// The share of beats falling anywhere that would hit: the tolerance either side over the
    /// step the hits are counted against.
    var beatChance: Double?
    /// Their bar's length over the deep map's.
    var barRatio: Double?
    /// The share of their bars' starts on a beat of the deep map's grid, and of those, the
    /// share on its downbeat; the most common beat of our bar theirs start on, 0 the downbeat.
    var barsOnBeat: Double?
    var downbeatAgreement: Double?
    var commonOffset: Int?
    /// The share of on-beat starts that would land on the downbeat by chance: one over the
    /// deep map's beats per bar.
    var downbeatChance: Double?
    /// The deep map's bar, in seconds, the unit a boundary hit is within; 2 s with no bars.
    var barSeconds: Double
    /// Section boundaries (the starts after the first): theirs, the deep map's, theirs with
    /// one of ours within a bar, and ours with one of theirs.
    var theirBoundaries: [Double]
    var ourBoundaries: [Double]
    var theirsHit: Int
    var oursHit: Int
    /// The owner's marks, and those with one of their boundaries, and with one of ours,
    /// within a bar.
    var marks: Int
    var marksNearTheirs: Int
    var marksNearOurs: Int
    /// The share of the track within a bar of their boundaries, and of ours: the share of
    /// marks each would have near if the marks fell anywhere.
    var chanceNearTheirs = 0.0
    var chanceNearOurs = 0.0
    /// Each instrument's share of the track's seconds inside its ranges.
    var instrumentShares: [String: Double]
    /// `SoundAnalysis`'s voice share (any voice label over 0.3); of the seconds it hears a
    /// voice in, the share Music Understanding calls vocal; and of the seconds Music
    /// Understanding calls vocal, the share `SoundAnalysis` hears a voice in. Nil before an
    /// understanding run's labels, or with no seconds to take a share of.
    var soundVoiceShare: Double?
    var voiceCalledVocal: Double?
    var vocalHeardAsVoice: Double?
    var facts: MusicReading.RunFacts
    /// The analyses it gave no result for.
    var missing: [String]
    /// Its beats as a candidate grid.
    var candidate: BeatCandidate
    /// The map's reading by kind, with no tags, as the corpus has none, and the kinds the
    /// manifest expects (99v0d).
    var reading: TrackReading?
    var expectedReading: [TrackReading.Kind] = []

    var ourGrid: Bool { ourBPM != nil }
    var theirGrid: Bool { theirBPM != nil }

    /// `reading` against `map`, `marks` and `sounds`.
    static func make(
        id: String, reading: MusicReading, facts: MusicReading.RunFacts, map: SongMap?,
        marks: [Double], sounds: SoundScores?
    ) -> MusicComparison {
        let grid = map?.beats
        let bars = map?.deep?.bars
        let theirBPM = reading.gridBPM(leastBeats: leastBeats)
        let reference = bars?.grid ?? grid
        let ratio = theirBPM.flatMap { theirs in reference.map { theirs / $0.bpm } }
        let barSeconds = bars.map { $0.grid.beatSeconds * Double($0.beatsPerBar) } ?? 2
        var comparison = MusicComparison(
            id: id, durationSeconds: facts.durationSeconds, ourBPM: grid?.bpm,
            deepBPM: bars?.grid.bpm, theirBPM: theirBPM, ratio: ratio, barSeconds: barSeconds,
            theirBoundaries: Array(reading.sections.dropFirst().map(\.start)),
            ourBoundaries: Array(map?.deep?.sections.dropFirst().map(\.startSeconds) ?? []),
            theirsHit: 0, oursHit: 0, marks: marks.count, marksNearTheirs: 0, marksNearOurs: 0,
            instrumentShares: reading.instrumentShares(durationSeconds: facts.durationSeconds),
            facts: facts, missing: reading.missing,
            candidate: BeatCandidate.make(reading: reading, map: map),
            reading: map.map { TrackReading(map: $0, families: []) })
        if let reference, let ratio, theirBPM != nil {
            if let (hits, offset, chance) = beatHits(reading.beats, reference, ratio: ratio) {
                (comparison.beatHits, comparison.beatOffset, comparison.beatChance) =
                    (hits, offset, chance)
            }
        }
        if let bars, let theirBar = reading.medianBarSeconds {
            comparison.barRatio = barSeconds / theirBar
            (comparison.barsOnBeat, comparison.downbeatAgreement, comparison.commonOffset) =
                downbeats(reading.bars, bars)
            comparison.downbeatChance = 1 / Double(bars.beatsPerBar)
        }
        func near(_ a: [Double], _ b: [Double]) -> Int {
            a.filter { x in b.contains { abs($0 - x) <= barSeconds } }.count
        }
        comparison.theirsHit = near(comparison.theirBoundaries, comparison.ourBoundaries)
        comparison.oursHit = near(comparison.ourBoundaries, comparison.theirBoundaries)
        comparison.marksNearTheirs = near(marks, comparison.theirBoundaries)
        comparison.marksNearOurs = near(marks, comparison.ourBoundaries)
        comparison.chanceNearTheirs = coverage(
            comparison.theirBoundaries, within: barSeconds, duration: facts.durationSeconds)
        comparison.chanceNearOurs = coverage(
            comparison.ourBoundaries, within: barSeconds, duration: facts.durationSeconds)
        if let sounds {
            (
                comparison.soundVoiceShare, comparison.voiceCalledVocal,
                comparison.vocalHeardAsVoice
            ) =
                voice(sounds, vocal: reading.instrument(MusicReading.vocal)?.ranges ?? [])
        }
        return comparison
    }

    /// `ratio` as a whole ratio's name (1, 2, 1/2, 3/2, 2/3), or nil for none.
    static func ratioName(_ ratio: Double) -> String? {
        let known: [(Double, String)] = [
            (1, "1"), (2, "2"), (0.5, "1/2"), (1.5, "3/2"), (2 / 3, "2/3"),
        ]
        return known.first { abs(ratio / $0.0 - 1) <= ratioTolerance }?.1
    }

    /// The share of `beats` within `beatTolerance` of `grid`'s beats, at twice the grid's
    /// tempo when `ratio` is 2 and the grid as it is otherwise, and the median of each beat's
    /// signed distance to the nearest, in seconds: a lag of one against the other shows there;
    /// and the share a beat falling anywhere would hit.
    static func beatHits(_ beats: [Double], _ grid: BeatGrid, ratio: Double)
        -> (Double, Double, Double)?
    {
        let inside = beats.filter {
            $0 >= grid.firstSeconds - beatTolerance
                && $0 <= grid.seconds(ofBeat: grid.count - 1) + beatTolerance
        }
        guard !inside.isEmpty else { return nil }
        // At half our tempo their beats fall on every other of ours, so the grid as it is.
        let step = ratioName(ratio) == "2" ? grid.beatSeconds / 2 : grid.beatSeconds
        let distances = inside.map { beat in
            let phase = (beat - grid.firstSeconds) / step
            return (phase - phase.rounded()) * step
        }
        let hits = distances.filter { abs($0) <= beatTolerance }.count
        return (
            Double(hits) / Double(inside.count), MusicReading.median(distances)!,
            min(1, 2 * beatTolerance / step)
        )
    }

    /// The share of `duration` within `within` of one of `times`: the share of marks a set of
    /// boundaries would have near by chance.
    static func coverage(_ times: [Double], within: Double, duration: Double) -> Double {
        guard duration > 0 else { return 0 }
        var covered = 0.0
        var reached = 0.0
        for time in times.sorted() {
            let from = max(time - within, reached, 0)
            let to = min(time + within, duration)
            if to > from { covered += to - from }
            reached = max(reached, to)
        }
        return covered / duration
    }

    /// Of `starts` inside the bars' grid: the share on one of its beats, the share of those on
    /// its downbeat, and the beat of the bar most of them start on.
    static func downbeats(_ starts: [Double], _ bars: DeepMap.Bars) -> (Double?, Double?, Int?) {
        let grid = bars.grid
        var onBeat = 0
        var offsets = [Int](repeating: 0, count: bars.beatsPerBar)
        var inside = 0
        for start in starts
        where start >= grid.firstSeconds - beatTolerance
            && start <= grid.seconds(ofBeat: grid.count - 1) + beatTolerance
        {
            inside += 1
            let beat = grid.nearestBeat(to: start)
            guard abs(grid.seconds(ofBeat: beat) - start) <= beatTolerance else { continue }
            onBeat += 1
            let offset =
                ((beat - bars.firstDownbeat) % bars.beatsPerBar + bars.beatsPerBar)
                % bars.beatsPerBar
            offsets[offset] += 1
        }
        guard inside > 0 else { return (nil, nil, nil) }
        guard onBeat > 0 else { return (0, nil, nil) }
        let common = offsets.indices.max { offsets[$0] < offsets[$1] }!
        return (
            Double(onBeat) / Double(inside), Double(offsets[0]) / Double(onBeat), common
        )
    }

    /// `SoundAnalysis`'s voice share, any of its voice labels over the lower threshold; of
    /// those seconds, the share inside one of the `vocal` ranges at the second's middle; and of
    /// the seconds inside one, the share it hears a voice in.
    static func voice(_ sounds: SoundScores, vocal: [MusicReading.Span])
        -> (Double?, Double?, Double?)
    {
        let labels = SoundScores.voice.compactMap { sounds.labels.firstIndex(of: $0) }
        guard sounds.count > 0, !labels.isEmpty else { return (nil, nil, nil) }
        let voiced = (0..<sounds.count).filter { second in
            labels.contains { sounds.score(second, $0) >= SoundScores.thresholds[0] }
        }
        func isVocal(_ second: Int) -> Bool {
            vocal.contains { $0.start <= Double(second) + 0.5 && Double(second) + 0.5 < $0.end }
        }
        let vocalSeconds = (0..<sounds.count).filter(isVocal).count
        let both = voiced.filter(isVocal).count
        return (
            Double(voiced.count) / Double(sounds.count),
            voiced.isEmpty ? nil : Double(both) / Double(voiced.count),
            vocalSeconds == 0 ? nil : Double(both) / Double(vocalSeconds)
        )
    }
}
