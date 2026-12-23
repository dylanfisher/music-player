import Foundation
import StrictKeys

/// A steady beat over part of a song: `count` beats `beatSeconds` apart from `firstSeconds`,
/// fitted to the low onsets of the whole track (ADR 0249). One tempo for the track, as dance
/// music has; music whose beat drifts or changes fits badly and gets no grid, but spans
/// (`BeatTracker`).
package struct BeatGrid: Sendable, Equatable, Codable {
    /// The tempos a beat can be, as `BeatClock` folds them: 70 to 180 BPM.
    package static let shortestBeat = 60.0 / 180
    package static let longestBeat = 60.0 / 70
    /// How near, in beats, an onset lands to the grid to be on a beat, and to a quarter of one
    /// to be on a part of it, as `BeatClock` counts them.
    package static let matchShare = 0.12
    package static let partShare = 0.04
    /// The share of onsets that land on a beat or a part of one by chance.
    static let chanceShare = 2 * matchShare + 3 * 2 * partShare
    /// Under this confidence, or with fewer onsets on the beat, there is no grid.
    static let minimumConfidence: Float = 0.3
    static let minimumOnBeat = 16
    /// The windows the tempo is first judged in, short enough that a tempo a step off doesn't
    /// drift off the beat within one, and how far apart they start.
    static let windowSeconds = 8.0
    static let windowStepSeconds = 4.0
    static let tempoStepBPM = 0.25
    /// A faster tempo whose windows score this share of the best, and whose added beats (the
    /// ones between the best's) hold peaks (`addedShare` as many as the best's own beats, at least `addedStrength` as
    /// strong), is the beat, and the best its half: a bass note between kicks fills the
    /// double's beats, but a kick is not what it is.
    static let fasterShare = 0.85
    static let addedStrength: Float = 0.6
    static let addedShare = 0.85
    /// A grid at half the best tempo that scores this share of it, as one with notes between
    /// its beats does, is the beat unless those notes are as strong as its own.
    static let slowerShare = 0.6
    /// Dance music sits in this range, so a tempo outside it gives way to its half or double
    /// inside it when that scores this share of it.
    static let usualBPM = 90.0...140.0
    static let usualShare = 0.9
    /// A window that fixes the phase has at least this many peaks.
    static let anchorPeaks = 8
    /// A peak of the low flux that can be a beat: at least the flux of a fifth of the scale's
    /// rise in one band, as an onset needs, and this many times the mean flux over
    /// `meanSeconds` on either side.
    static let leastPeakFlux = LiveAnalyzer.minimumFlux
    static let peakOverMean: Float = 2
    static let meanSeconds = 4.0

    package var firstSeconds: Double
    package var beatSeconds: Double
    package var count: Int
    /// From 0 for onsets that land on the grid no more often than by chance to 1 for all of them.
    package var confidence: Float

    package var bpm: Double { 60 / beatSeconds }

    package func seconds(ofBeat index: Int) -> Double { firstSeconds + Double(index) * beatSeconds }

    /// The grid without its beats after `seconds`; nil when none is left.
    func ending(by seconds: Double) -> BeatGrid? {
        var grid = self
        grid.count = min(count, Int(((seconds - firstSeconds) / beatSeconds).rounded(.down)) + 1)
        return grid.count > 0 ? grid : nil
    }

    /// Whether `seconds` is on a beat of the grid's, before its first and past its last too.
    func isOnBeat(_ seconds: Double) -> Bool {
        let place = (seconds - firstSeconds) / beatSeconds
        return abs(place - place.rounded()) < Self.matchShare
    }

    /// The beat nearest `seconds`, within the grid.
    package func nearestBeat(to seconds: Double) -> Int {
        min(max(Int(((seconds - firstSeconds) / beatSeconds).rounded()), 0), count - 1)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case firstSeconds, beatSeconds, count, confidence
    }

    init(firstSeconds: Double, beatSeconds: Double, count: Int, confidence: Float) {
        self.firstSeconds = firstSeconds
        self.beatSeconds = beatSeconds
        self.count = count
        self.confidence = confidence
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        firstSeconds = try container.decode(Double.self, forKey: .firstSeconds)
        beatSeconds = try container.decode(Double.self, forKey: .beatSeconds)
        count = try container.decode(Int.self, forKey: .count)
        confidence = try container.decode(Float.self, forKey: .confidence)
        guard firstSeconds.isFinite, firstSeconds >= 0,
            beatSeconds >= Self.shortestBeat * 0.9, beatSeconds <= Self.longestBeat * 1.1,
            count >= 2, (0...1).contains(confidence)
        else { throw invalidMap(decoder, "a beat grid out of range") }
    }

    /// What `find` reads of a track's beat.
    struct Found: Equatable {
        /// The low band's grid, the pulse the director follows (ADR 0249): nil where the low
        /// band keeps no steady beat.
        var felt: BeatGrid?
        /// The grid at the track's tempo (ADR 0274): the felt grid, its double where the mids
        /// say so, or where there is no felt grid the low and mid peaks' together; nil when
        /// none keeps a steady beat.
        var tempo: BeatGrid?
        /// How sure the snares, in the mids or the highs, are that the tempo is twice the felt
        /// grid's, 0 to 1.
        var doubledByMids: Float
        /// How sure the mid and high peaks are that `tempo`'s beats aren't in the music, 0 to
        /// 1: a compound meter's 8ths on two thirds of its beats, too fast to be the grid.
        var offGrid: Float = 0
    }

    /// The grids of the low and mid bands' flux, one value a hop `hopSeconds` apart from
    /// `firstSeconds`. The felt grid's beats are the low flux's peaks (`peaks`). The live
    /// onsets don't serve: under a hard kick a bass line or rumble fires them between the
    /// beats, and the threshold they adapt to can miss the kick itself.
    ///
    /// The mids settle the tempo's half and double time (ADR 0274): a drum and bass kick falls
    /// on 1 and the "and" of 2, so the low band alone keeps half the tempo, while its snare on
    /// 2 and 4 falls halfway between the low band's beats. Where the felt grid's double is in
    /// range and the snare's peaks, in the mids or the highs, fill the places halfway between
    /// its beats, as a backbeat does, the tempo is the double. Where the mid and high peaks
    /// fall on two thirds of its beats, as a 6/8's 8ths do on the dotted 8th its once-a-bar
    /// kick gives the low band, the tempo is the 8th (`thirds`). Where the low band keeps no grid, as a 2-step's kick
    /// that skips beats 2 and 4 doesn't, the low and mid peaks together are fitted.
    static func find(
        lowFlux: [Float], midFlux: [Float], highFlux: [Float], firstSeconds: Double,
        hopSeconds: Double
    ) -> Found {
        let low = peaks(lowFlux, firstSeconds: firstSeconds, hopSeconds: hopSeconds)
        let mid = peaks(midFlux, firstSeconds: firstSeconds, hopSeconds: hopSeconds)
        if low.times.count >= minimumOnBeat,
            let beat = tempo(of: low.times, strengths: low.strengths),
            let grid = fitted(low.times, beatSeconds: beat.seconds, anchor: beat.anchor)
        {
            let snares = own(mid, against: low)
            let high = peaks(highFlux, firstSeconds: firstSeconds, hopSeconds: hopSeconds)
            let doubled = doubling(
                low: low, kicks: own(low, against: mid), mids: snares,
                highs: own(high, against: low), grid: grid)
            if doubled.confidence >= doublingConfidence,
                let faster = fitted(
                    (low.times + snares.times).sorted(),
                    beatSeconds: grid.beatSeconds / 2, anchor: doubled.anchor)
            {
                return Found(felt: grid, tempo: faster, doubledByMids: doubled.confidence)
            }
            let hits = own(high, against: low)
            let compound = thirds(of: snares, hits, grid: grid)
            if compound.confidence >= compoundConfidence,
                let eighths = fitted(
                    (low.times + snares.times + hits.times).sorted(),
                    beatSeconds: grid.beatSeconds * 2 / 3, anchor: compound.anchor)
            {
                return Found(felt: grid, tempo: eighths, doubledByMids: doubled.confidence)
            }
            return Found(
                felt: grid, tempo: grid, doubledByMids: doubled.confidence,
                offGrid: compound.confidence)
        }
        let both = zip(low.times + mid.times, low.strengths + mid.strengths).sorted { $0.0 < $1.0 }
        let times = both.map(\.0)
        guard times.count >= minimumOnBeat,
            let beat = tempo(of: times, strengths: both.map(\.1)),
            let grid = fitted(times, beatSeconds: beat.seconds, anchor: beat.anchor)
        else { return Found(felt: nil, tempo: nil, doubledByMids: 0) }
        return Found(felt: nil, tempo: grid, doubledByMids: 0)
    }

    /// The doubling's confidence from which the grid takes it.
    static let doublingConfidence: Float = 0.5
    /// The share of a grid's beats with a snare's peak halfway to the next, and the weight of
    /// those peaks against that of the peaks on the beats, summed, that go from no evidence of
    /// a double to sure evidence. A backbeat stands over what falls on the beats; offbeat
    /// chords or keys on every 8th don't. Sums, not means: hats on every 8th add soft peaks
    /// to both places, which pull a mean on the beats up toward the snares' own.
    static let halfwayCoverage: ClosedRange<Float> = 0.35...0.75
    static let halfwayStrength: ClosedRange<Float> = 1.2...2
    /// A snare on 2 and 4 of the grid itself, under a kick on 1 and 3, puts the mid or high
    /// weight on the beats on every other beat, and the kick takes the hats on the others
    /// with it, so the sum on the beats is half the backbeat's: an open hat on every offbeat
    /// stands over that sum as a drum and bass snare does. Where the louder of each two beats
    /// holds less kick than the other, by a share that goes from no evidence of a backbeat to
    /// sure evidence (`kickGap`), the weight halfway must also stand over twice the louder
    /// beats' (`halfwayOverBackbeat`). A drum and bass kick on 1 and 3 of the double falls on
    /// every beat alike (ADR 0364).
    static let kickGap: ClosedRange<Float> = 0.05...0.15
    static let halfwayOverBackbeat: ClosedRange<Float> = 1...1.3
    /// The share of the low peaks' weight a quarter of a beat off the grid's beats, the kick on
    /// the "and" of 2 of the doubled bar, that goes from no evidence of a double to sure
    /// evidence.
    static let quarterKicks: ClosedRange<Float> = 0.1...0.3

    /// The windows, in beats of the felt grid, the doubling is judged in, and how far apart
    /// they start.
    static let doublingWindowBeats = 32
    static let doublingStepBeats = 16

    /// How sure the snares are that the beat is twice `grid`'s, and where the faster beats
    /// fall: `midsDouble`'s reading in windows of the grid, the lower median of the windows'
    /// confidences and the surest window's start. A DJ mix runs one track into the next, whose drums sit
    /// otherwise on the grid until the first fades, and a fold of the whole grid blurs both,
    /// so most windows must say so.
    static func doubling(
        low: (times: [Double], strengths: [Float]), kicks: (times: [Double], strengths: [Float]),
        mids: (times: [Double], strengths: [Float]), highs: (times: [Double], strengths: [Float]),
        grid: BeatGrid
    ) -> (confidence: Float, anchor: Double) {
        var readings: [(confidence: Float, anchor: Double)] = []
        var first = 0
        repeat {
            var window = grid
            window.firstSeconds = grid.seconds(ofBeat: first)
            window.count = min(doublingWindowBeats, grid.count - first)
            readings.append(
                midsDouble(low: low, kicks: kicks, mids: mids, highs: highs, grid: window))
            first += doublingStepBeats
        } while first + doublingWindowBeats <= grid.count
        let sorted = readings.map(\.confidence).sorted()
        let surest = readings.max { $0.confidence < $1.confidence }!
        return (sorted[(sorted.count - 1) / 2], surest.anchor)
    }

    /// The parts of a beat the low peaks are folded into, to find where in `grid`'s beat the
    /// faster beat starts, and the share of the strongest part's weight a part needs to be tried.
    static let foldParts = 8
    static let triedPart = 0.5

    /// How sure the snares are that the beat is twice `grid`'s, and where the faster beats
    /// fall: 0 when its double is past the fastest tempo, or when the places halfway between
    /// its beats hold few of the mid or high peaks (less the kick's), or none that outweigh
    /// those on the beats, as a backbeat of the double would, or those on the beats the kick
    /// leaves, as a backbeat of `grid` would. Timing alone can't tell a snare on 2 and 4 of
    /// the double from a reggae skank or a stab on every offbeat, which are mids:
    /// a reading of the mids also needs a kick a quarter of a beat off, on the double's "and"
    /// of 2. A snare's crack is in the highs, where a chord's notes aren't, so a reading of the
    /// highs needs no such kick, as under a drum and bass kick on 1 and 3. The low band's grid
    /// can sit on any of its kicks, as on the "and" of 2, so each part of the beat the low
    /// peaks gather on is tried as the beat.
    static func midsDouble(
        low: (times: [Double], strengths: [Float]), kicks: (times: [Double], strengths: [Float]),
        mids: (times: [Double], strengths: [Float]), highs: (times: [Double], strengths: [Float]),
        grid: BeatGrid
    ) -> (confidence: Float, anchor: Double) {
        guard grid.beatSeconds / 2 >= shortestBeat * 0.98, grid.count >= minimumOnBeat else {
            return (0, grid.firstSeconds)
        }
        let last = grid.seconds(ofBeat: grid.count - 1)
        func phase(_ time: Double) -> Double {
            let beats = (time - grid.firstSeconds) / grid.beatSeconds
            return beats - beats.rounded(.down)
        }
        func folded(_ peaks: (times: [Double], strengths: [Float])) -> [Double] {
            var fold = [Double](repeating: 0, count: foldParts)
            for (time, strength) in zip(peaks.times, peaks.strengths)
            where time >= grid.firstSeconds && time <= last {
                fold[Int((phase(time) * Double(foldParts)).rounded()) % foldParts] += Double(
                    strength)
            }
            return fold
        }
        let lowFold = folded(low)
        let kickFold = folded(kicks)
        let strongest = lowFold.max() ?? 0
        var best: (confidence: Float, anchor: Double) = (0, grid.firstSeconds)
        for part in 0..<foldParts where strongest > 0 && lowFold[part] >= triedPart * strongest {
            // A beat holds more kick than the place halfway to the next, where a backbeat's
            // snare falls: otherwise the start is a hip-hop beat's offbeat, and its kicks on
            // the beat would read as a drum and bass snare's place.
            guard kickFold[part] >= kickFold[(part + foldParts / 2) % foldParts] else { continue }
            let start = Double(part) / Double(foldParts)
            var quarter = 0.0
            var lowTotal = 0.0
            for (index, weight) in lowFold.enumerated() {
                var offset = Double(index) / Double(foldParts) - start
                if offset < 0 { offset += 1 }
                lowTotal += weight
                if abs(offset - 0.25) < matchShare || abs(offset - 0.75) < matchShare {
                    quarter += weight
                }
            }
            let kicked = SongCharacter.smooth(Float(quarter / max(lowTotal, 1e-9)), quarterKicks)
            // The beat a time falls nearest, counted from `start`, and how far past it.
            func place(_ time: Double) -> (beat: Int, offset: Double) {
                let beats = (time - grid.firstSeconds) / grid.beatSeconds - start
                return (Int(beats.rounded()), beats - beats.rounded(.down))
            }
            var kickAlternate: [Float] = [0, 0]
            for (time, strength) in zip(kicks.times, kicks.strengths)
            where time >= grid.firstSeconds && time <= last {
                let (beat, offset) = place(time)
                if min(offset, 1 - offset) < matchShare { kickAlternate[beat & 1] += strength }
            }
            var confidence: Float = 0
            for (hits, needsKicks) in [(mids, true), (highs, false)] {
                var onAlternate: [Float] = [0, 0]
                var halfway: Float = 0
                var count = 0
                for (time, strength) in zip(hits.times, hits.strengths)
                where time >= grid.firstSeconds && time <= last {
                    let (beat, offset) = place(time)
                    if min(offset, 1 - offset) < matchShare {
                        onAlternate[beat & 1] += strength
                    } else if abs(offset - 0.5) < matchShare {
                        halfway += strength
                        count += 1
                    }
                }
                func over(_ on: Float, _ range: ClosedRange<Float>) -> Float {
                    let ratio = on > 0 ? halfway / on : (halfway > 0 ? range.upperBound : 0)
                    return SongCharacter.smooth(ratio, range)
                }
                let louder = onAlternate[1] > onAlternate[0] ? 1 : 0
                let others = kickAlternate[1 - louder]
                let gap = others > 0 ? 1 - kickAlternate[louder] / others : 0
                let backbeat = SongCharacter.smooth(gap, kickGap)
                let coverage = Float(count) / Float(grid.count)
                let band =
                    SongCharacter.smooth(coverage, halfwayCoverage)
                    * over(onAlternate[0] + onAlternate[1], halfwayStrength)
                    * (1 - backbeat * (1 - over(2 * onAlternate[louder], halfwayOverBackbeat)))
                    * (needsKicks ? kicked : 1)
                confidence = max(confidence, band)
            }
            if confidence > best.confidence {
                best = (confidence, grid.firstSeconds + start * grid.beatSeconds)
            }
        }
        return best
    }

    /// The share of the mid and high peaks' weight on a compound meter's 8ths against the
    /// other places that goes from no evidence of it to sure evidence, the confidence from
    /// which the grid takes its two-thirds, and how near a place, in beats of the low band's
    /// grid, a peak is placed there.
    static let thirdsShare: ClosedRange<Float> = 0.6...0.9
    static let compoundConfidence: Float = 0.5
    static let thirdsReach = 0.06

    /// How sure the mid and high peaks are that the beat is two thirds of `grid`'s, and a beat
    /// of `grid` on that faster beat. A 6/8 whose kick falls once a bar leaves the low band a
    /// grid at a dotted 8th, four to the bar, that isn't in the music (ADR 0274): over every
    /// two of that grid's beats its 8ths fall on 0, 2/3 and 4/3, and none on the second beat.
    /// Each peak is placed at the nearest third or straight 16th of the two beats, within
    /// `thirdsReach`: the weight on 2/3 and 4/3 counts for, on any other place but the first
    /// against, the second beat among them. A shuffle's swung 8ths fall on 2/3 and 5/3 and its
    /// second beat is played, so it scores a third; a triplet on every third of a beat, two
    /// fifths. Both pairs of beats are tried, and the better is taken.
    static func thirds(
        of mids: (times: [Double], strengths: [Float]),
        _ highs: (times: [Double], strengths: [Float]), grid: BeatGrid
    ) -> (confidence: Float, anchor: Double) {
        let last = grid.seconds(ofBeat: grid.count - 1)
        var best: (confidence: Float, anchor: Double) = (0, grid.firstSeconds)
        for first in 0..<2 {
            let anchor = grid.seconds(ofBeat: first)
            var onThirds: Float = 0
            var straight: Float = 0
            var placed = 0
            for (time, strength) in zip(mids.times + highs.times, mids.strengths + highs.strengths)
            where time >= grid.firstSeconds && time <= last {
                // The place in the two beats from `anchor`, 0 to 2.
                var beats = ((time - anchor) / grid.beatSeconds).truncatingRemainder(dividingBy: 2)
                if beats < 0 { beats += 2 }
                let third = (beats * 3).rounded() / 3
                let sixteenth = (beats * 4).rounded() / 4
                let place = abs(beats - third) < abs(beats - sixteenth) ? third : sixteenth
                guard abs(beats - place) < thirdsReach, place > 1e-9, place < 2 - 1e-9 else {
                    continue
                }
                placed += 1
                if abs(place - 2.0 / 3) < 1e-9 || abs(place - 4.0 / 3) < 1e-9 {
                    onThirds += strength
                } else {
                    straight += strength
                }
            }
            guard placed >= minimumOnBeat, onThirds + straight > 0 else { continue }
            let confidence = SongCharacter.smooth(onThirds / (onThirds + straight), thirdsShare)
            if confidence > best.confidence { best = (confidence, anchor) }
        }
        return best
    }

    /// A peak in one group with a peak of the other this much stronger within
    /// `togetherSeconds` is the other drum's: a kick's click reaches the mids, a snare's body
    /// the lows.
    static let otherStronger: Float = 1.5
    static let togetherSeconds = 0.03

    /// `peaks` less those `other`'s peaks within `togetherSeconds` are `otherStronger` than:
    /// the snares among the mid peaks, against the low ones, or the kicks among the low.
    static func own(
        _ peaks: (times: [Double], strengths: [Float]),
        against other: (times: [Double], strengths: [Float])
    ) -> (times: [Double], strengths: [Float]) {
        var kept: (times: [Double], strengths: [Float]) = ([], [])
        var cursor = 0
        for (time, strength) in zip(peaks.times, peaks.strengths) {
            while cursor < other.times.count, other.times[cursor] < time - togetherSeconds {
                cursor += 1
            }
            var index = cursor
            var theirs = false
            while index < other.times.count, other.times[index] <= time + togetherSeconds {
                if other.strengths[index] >= otherStronger * strength { theirs = true }
                index += 1
            }
            if !theirs {
                kept.times.append(time)
                kept.strengths.append(strength)
            }
        }
        return kept
    }

    /// The peaks of `flux` that can be beats: each the largest within half the shortest beat,
    /// at least `leastPeakFlux` and `peakOverMean` times the mean around it.
    /// `reachSeconds` is how far a peak is the largest, shorter for hits closer than beats.
    static func peaks(
        _ flux: [Float], firstSeconds: Double, hopSeconds: Double,
        reachSeconds: Double = shortestBeat / 2
    ) -> (times: [Double], strengths: [Float]) {
        let reach = max(1, Int(reachSeconds / hopSeconds))
        let meanReach = Int(meanSeconds / hopSeconds)
        let means = centeredMean(flux, radius: meanReach)
        var peaks: [Double] = []
        var strengths: [Float] = []
        for index in flux.indices where flux[index] >= leastPeakFlux {
            guard flux[index] >= peakOverMean * means[index] else { continue }
            let window = max(0, index - reach)...min(flux.count - 1, index + reach)
            // The first of equal values wins, so a flat top is one peak.
            if window.allSatisfy({
                flux[$0] < flux[index] || (flux[$0] == flux[index] && $0 >= index)
            }) {
                peaks.append(firstSeconds + Double(index) * hopSeconds)
                strengths.append(flux[index])
            }
        }
        return (peaks, strengths)
    }

    /// The tempo of `onsets` alone, as the grid's search finds it, and how well it fills
    /// their windows, 0 to 1: the tempo over a stretch of a track.
    static func localTempo(_ onsets: [Double], strengths: [Float]) -> (bpm: Double, score: Float)? {
        guard onsets.count >= 4, let beat = tempo(of: onsets, strengths: strengths) else {
            return nil
        }
        let seconds = onsets[onsets.count - 1] - onsets[0] + beat.seconds
        return (
            60 / beat.seconds,
            Float(filled(onsets[...], beatSeconds: beat.seconds, seconds: seconds).share)
        )
    }

    /// The beat length whose grid the most windows' onsets fill, and an onset on its beat.
    private static func tempo(of onsets: [Double], strengths: [Float]) -> (
        seconds: Double, anchor: Double
    )? {
        let candidates = stride(from: 70.0, through: 180.0, by: tempoStepBPM).map { 60 / $0 }
        var totals = [Double](repeating: 0, count: candidates.count)
        var windows: [ArraySlice<Double>] = []
        var start = onsets[0]
        var first = 0
        while start <= onsets[onsets.count - 1] {
            while first < onsets.count && onsets[first] < start { first += 1 }
            var end = first
            while end < onsets.count && onsets[end] < start + windowSeconds { end += 1 }
            if end - first >= 4 { windows.append(onsets[first..<end]) }
            start += windowStepSeconds
        }
        guard !windows.isEmpty else { return nil }
        for (index, beat) in candidates.enumerated() {
            for window in windows {
                totals[index] += filled(window, beatSeconds: beat).share
            }
        }
        var best = totals.indices.max { totals[$0] < totals[$1] }!
        func nearest(to beat: Double) -> Int? {
            candidates.indices.filter { abs(candidates[$0] - beat) < 0.03 * beat }
                .max { totals[$0] < totals[$1] }
        }
        func bestWindow(_ beat: Double) -> (share: Double, anchor: Double)? {
            let enough = windows.filter { $0.count >= anchorPeaks }
            return (enough.isEmpty ? windows : enough).map { filled($0, beatSeconds: beat) }
                .max { $0.share < $1.share }
        }
        // A grid whose double scores best because notes between its beats fill that double.
        while let slower = nearest(to: candidates[best] * 2),
            totals[slower] >= slowerShare * totals[best],
            let anchor = bestWindow(candidates[slower])?.anchor,
            !addsBeats(onsets, strengths, beatSeconds: candidates[slower], anchor: anchor)
        {
            best = slower
        }
        while let faster = nearest(to: candidates[best] / 2),
            totals[faster] >= fasterShare * totals[best],
            let anchor = bestWindow(candidates[best])?.anchor,
            addsBeats(onsets, strengths, beatSeconds: candidates[best], anchor: anchor)
        {
            best = faster
        }
        if !usualBPM.contains(60 / candidates[best]) {
            for neighbor in [nearest(to: candidates[best] / 2), nearest(to: candidates[best] * 2)] {
                if let neighbor, usualBPM.contains(60 / candidates[neighbor]),
                    totals[neighbor] >= usualShare * totals[best]
                {
                    best = neighbor
                    break
                }
            }
        }
        let beat = candidates[best]
        guard let window = bestWindow(beat) else { return nil }
        return (beat, window.anchor)
    }

    /// Whether the peaks between the beats of a grid `beatSeconds` apart through `anchor` are
    /// as strong as those on them, so that grid's double is the beat and not its half.
    private static func addsBeats(
        _ onsets: [Double], _ strengths: [Float], beatSeconds: Double, anchor: Double
    ) -> Bool {
        var on: [Float] = []
        var between: [Float] = []
        for (onset, strength) in zip(onsets, strengths) {
            var phase = ((onset - anchor) / beatSeconds).truncatingRemainder(dividingBy: 1)
            if phase < 0 { phase += 1 }
            if min(phase, 1 - phase) < matchShare {
                on.append(strength)
            } else if abs(phase - 0.5) < matchShare {
                between.append(strength)
            }
        }
        guard !on.isEmpty, Double(between.count) >= addedShare * Double(on.count) else {
            return false
        }
        let mean = { (values: [Float]) in values.reduce(0, +) / Float(values.count) }
        return mean(between) >= addedStrength * mean(on)
    }

    /// How well a grid at the phase that fills most fits `window`'s peaks: the geometric mean
    /// of the share of its beats that have a peak and the share of the peaks on it, so neither
    /// a slow grid that random peaks fill nor a fast one with empty beats scores well; and a
    /// peak at that phase.
    private static func filled(
        _ window: ArraySlice<Double>, beatSeconds: Double, seconds: Double = windowSeconds
    ) -> (share: Double, anchor: Double) {
        let bins = 50
        let reach = Int((matchShare * Double(bins) / 2).rounded())
        var histogram = [Int](repeating: 0, count: bins)
        var phases: [Int] = []
        phases.reserveCapacity(window.count)
        for onset in window {
            let phase = onset.truncatingRemainder(dividingBy: beatSeconds) / beatSeconds
            let bin = min(Int(phase * Double(bins)), bins - 1)
            histogram[bin] += 1
            phases.append(bin)
        }
        var bestHits = 0
        var bestBin = 0
        for bin in 0..<bins {
            var hits = 0
            for offset in -reach...reach { hits += histogram[(bin + offset + bins) % bins] }
            if hits > bestHits { (bestHits, bestBin) = (hits, bin) }
        }
        let anchor = zip(window, phases).min {
            circularDistance($0.1, bestBin, bins) < circularDistance($1.1, bestBin, bins)
        }!.0
        let beats = seconds / beatSeconds
        let filled = min(1, Double(bestHits) / beats)
        let onGrid = Double(bestHits) / Double(window.count)
        return ((filled * onGrid).squareRoot(), anchor)
    }

    private static func circularDistance(_ a: Int, _ b: Int, _ bins: Int) -> Int {
        let distance = abs(a - b) % bins
        return min(distance, bins - distance)
    }

    /// The grid fitted to every onset on its beat, found outward from `anchor`, so the tempo's
    /// error is corrected before it adds up to a beat; nil when too few onsets fit.
    private static func fitted(_ onsets: [Double], beatSeconds: Double, anchor: Double)
        -> BeatGrid?
    {
        var line = LineFit(beatSeconds: beatSeconds, anchor: anchor)
        for onset in onsets.sorted(by: { abs($0 - anchor) < abs($1 - anchor) }) {
            let (beat, offset) = line.nearest(onset)
            if abs(offset) < matchShare * line.beatSeconds { line.add(beat: beat, seconds: onset) }
        }
        guard line.matched >= minimumOnBeat else { return nil }
        let beat = line.beatSeconds
        guard beat >= shortestBeat * 0.98, beat <= longestBeat * 1.02 else { return nil }
        var fitting = 0
        var heard = 0
        let first = line.seconds(of: line.lowestBeat)
        let last = line.seconds(of: line.highestBeat)
        for onset in onsets where onset >= first - matchShare * beat {
            guard onset <= last + matchShare * beat else { break }
            heard += 1
            let offset = abs(line.nearest(onset).offset)
            let part = beat / 4
            let partOffset = abs(offset - (offset / part).rounded() * part)
            if offset < matchShare * beat || partOffset < partShare * beat { fitting += 1 }
        }
        let share = Double(fitting) / Double(max(heard, 1))
        let confidence = Float(min(max((share - chanceShare) / (1 - chanceShare), 0), 1))
        guard confidence >= minimumConfidence else { return nil }
        return BeatGrid(
            firstSeconds: first, beatSeconds: beat,
            count: line.highestBeat - line.lowestBeat + 1, confidence: confidence)
    }
}

/// A least-squares line through onsets numbered by their beat, starting from a guess.
private struct LineFit {
    private let guessBeat: Double
    private let anchor: Double
    private var n = 0.0
    private var sumBeat = 0.0
    private var sumSeconds = 0.0
    private var sumBeatSquared = 0.0
    private var sumBeatSeconds = 0.0
    private(set) var lowestBeat = Int.max
    private(set) var highestBeat = Int.min
    var matched: Int { Int(n) }

    init(beatSeconds: Double, anchor: Double) {
        guessBeat = beatSeconds
        self.anchor = anchor
    }

    /// The fitted line, once two beats apart pin it, else the guess.
    private var line: (beat: Double, zero: Double) {
        let spread = n * sumBeatSquared - sumBeat * sumBeat
        guard n >= 4, highestBeat - lowestBeat >= 2, spread > 0 else { return (guessBeat, anchor) }
        let beat = (n * sumBeatSeconds - sumBeat * sumSeconds) / spread
        return (beat, (sumSeconds - beat * sumBeat) / n)
    }

    var beatSeconds: Double { line.beat }

    func seconds(of beat: Int) -> Double { line.zero + Double(beat) * line.beat }

    /// The beat nearest `seconds`, and how far `seconds` is past it.
    func nearest(_ seconds: Double) -> (beat: Int, offset: Double) {
        let (beat, zero) = line
        let index = Int(((seconds - zero) / beat).rounded())
        return (index, seconds - (zero + Double(index) * beat))
    }

    mutating func add(beat: Int, seconds: Double) {
        let k = Double(beat)
        n += 1
        sumBeat += k
        sumSeconds += seconds
        sumBeatSquared += k * k
        sumBeatSeconds += k * seconds
        lowestBeat = min(lowestBeat, beat)
        highestBeat = max(highestBeat, beat)
    }
}
