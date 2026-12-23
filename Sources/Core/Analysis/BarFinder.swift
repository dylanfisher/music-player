import Foundation

/// Bars, downbeats and phrases on a beat grid, and the tempo over a track (ADR 0274).
///
/// The meter is the fold (3, 4 or 6 beats) under which the beats' accents differ most from one
/// place in the bar to another: the kick, the snare, the chord changing and the bands changing.
/// The downbeat is the place where the kick, the chords and the bands change most and the snare
/// least, since a backbeat's snare is on 2 and 4, and where the music's content changes from
/// one bar to the next: a part enters, a chord or a bass note turns. The phrase is the number
/// of bars whose starts hold the largest changes of the bars' content.
enum BarFinder {
    static let meters = [4, 3, 6]
    /// What a meter's fold must score against 4's to be taken over it: most music is in 4.
    static let meterPrior: [Int: Float] = [4: 1, 3: 0.85, 6: 0.75]
    /// The least spread of the accents over the bar's places, summed over the four accents in
    /// standard deviations squared, that says which meter it is.
    static let leastMeterSpread: Float = 0.05
    static let phraseLengths = [4, 8, 16, 32]
    /// The t statistic from which a length's bars change more than chance, and how much more a
    /// longer length's bars must change, in standard deviations, to be the phrase instead.
    static let surePhraseT: Float = 2
    static let longerPhraseGain: Float = 1.5
    /// How near a beat, as a share of one, its kick and snare are read.
    static let accentReach = 0.1
    /// How much the bar's change, the peaks of the content's change from the bar before a beat
    /// to the bar after it, counts toward the downbeat: as much as the kick, the accent that
    /// marks the one best, since a part entering or leaving marks it at least as well.
    static let barChangeWeight: Float = 1
    /// Bars in a window whose downbeat is judged alone, to see the whole track agree.
    static let agreementBars = 16
    /// The fewest peaks of the bar's change in a window for it to vote there: one turn could
    /// be a fill or a stray, and two are what a window of 16 bars holds with a part entering or
    /// leaving every 8. Where no window has as many, the bar's change says nothing.
    static let leastWindowTurns = 2
    /// The windows the tempo over the track is judged in, and how far apart they start.
    static let tempoWindowSeconds = 16.0
    static let tempoStepSeconds = 8.0
    /// Neighboring windows whose tempos are this near are one span; spans this far apart are
    /// a change of tempo.
    static let sameTempo = 0.02
    static let tempoChange = 0.04
    /// A change of tempo is read only between spans at least this sure.
    static let sureSpan: Float = 0.5

    /// One value for each beat: its kick, snare, chord change and band change, and
    /// its pitch classes (scaled to length 1) and bands.
    struct Accents {
        var kick: [Float]
        var snare: [Float]
        var chordChange: [Float]
        var bandChange: [Float]
        var chroma: [[Float]]
        var bands: [[Float]]
    }

    static func accents(_ grid: BeatGrid, _ input: DeepMapInput, frameSeconds: Double)
        -> Accents
    {
        accents(input, count: grid.count, frameSeconds: frameSeconds) {
            (grid.seconds(ofBeat: $0), grid.beatSeconds)
        }
    }

    /// The accents of `beats`, each lasting to the next, the last as long as the one before.
    static func accents(_ beats: [Double], _ input: DeepMapInput, frameSeconds: Double)
        -> Accents
    {
        accents(input, count: beats.count, frameSeconds: frameSeconds) { beat in
            let from = min(beat, beats.count - 2)
            return (beats[beat], beats[from + 1] - beats[from])
        }
    }

    private static func accents(
        _ input: DeepMapInput, count: Int, frameSeconds: Double,
        beat place: (Int) -> (seconds: Double, length: Double)
    ) -> Accents {
        let frames = input.chroma.count / 12
        var accents = Accents(
            kick: [], snare: [], chordChange: [], bandChange: [], chroma: [], bands: [])
        var lastBands = [Float](repeating: 0, count: LiveAnalyzer.bandCount)
        for beat in 0..<count {
            let (seconds, length) = place(beat)
            let reach = accentReach * length
            accents.kick.append(input.peak(input.lowFlux, near: seconds, reach: reach))
            accents.snare.append(input.peak(input.midFlux, near: seconds, reach: reach))
            let first = min(frames - 1, max(0, Int(seconds / frameSeconds)))
            let end = min(frames, max(first + 1, Int((seconds + length) / frameSeconds)))
            var chroma = [Float](repeating: 0, count: 12)
            var bands = [Float](repeating: 0, count: LiveAnalyzer.bandCount)
            for frame in first..<end {
                for pitch in 0..<12 { chroma[pitch] += input.chroma[frame * 12 + pitch] }
                for band in bands.indices {
                    bands[band] += input.bands[frame * LiveAnalyzer.bandCount + band]
                }
            }
            let count = Float(end - first)
            chroma = chroma.map { $0 / count }
            bands = bands.map { $0 / count }
            let unit = DeepMath.normalized(chroma)
            let change = accents.chroma.last.map { 1 - DeepMath.dot($0, unit) } ?? 0
            accents.chordChange.append(max(0, change))
            let bandChange =
                beat == 0
                ? 0
                : zip(bands, lastBands).reduce(Float(0)) {
                    $0 + abs($1.0 - $1.1)
                } / Float(bands.count)
            accents.bandChange.append(bandChange)
            accents.chroma.append(unit)
            accents.bands.append(bands)
            lastBands = bands
        }
        return accents
    }

    /// The bars of `grid`, or nil for a grid too short to hold two phrases' worth of
    /// evidence. `doubledByMids` is the grid's own evidence for its tempo, `offGrid` how sure
    /// the music is that the grid's beats aren't its own.
    static func bars(
        _ grid: BeatGrid, _ accents: Accents, doubledByMids: Float, offGrid: Float = 0
    ) -> DeepMap.Bars? {
        guard grid.count >= 16 else { return nil }
        let z = [
            standardized(accents.kick), standardized(accents.snare),
            standardized(accents.chordChange), standardized(accents.bandChange),
        ]
        // The kick and the chords mark a downbeat, the snare a backbeat; the bands change on
        // any drum, so they weigh least.
        let weights: [Float] = [1, -1, 0.75, 0.25]
        // Each fold's spread, summed over the accents, less what a fold of noise would leave,
        // which grows with the places in the bar: the meters' and their common divisors'.
        var folds: [Int: Float] = [1: 0]
        for fold in Set(meters.flatMap { a in meters.map { gcd(a, $0) } }) where fold > 1 {
            folds[fold] = z.reduce(Float(0)) {
                $0 + foldSpread($1, meter: fold) - Float(fold - 1) / Float(grid.count)
            }
        }
        var bestMeter = 4
        var bestScore: Float = -.infinity
        var scores: [Int: Float] = [:]
        for meter in meters {
            scores[meter] = max(folds[meter]!, 0)
            let weighted = scores[meter]! * meterPrior[meter]!
            if weighted > bestScore { (bestScore, bestMeter) = (weighted, meter) }
        }
        // Accents that don't differ within the bar say nothing of its length: most music is in 4.
        if bestScore < leastMeterSpread { bestMeter = 4 }
        let beatAccent = (0..<grid.count).map { beat in
            zip(z, weights).reduce(Float(0)) { $0 + $1.1 * $1.0[beat] }
        }
        let windowBeats = agreementBars * bestMeter
        let windowStarts = Array(
            stride(from: 0, through: grid.count - windowBeats, by: windowBeats))
        // The bar's change; and where it turns at one place of nearly every bar, which is where
        // a loop starts and not always the bar, the change over `loopBars` on each side too,
        // which holds the whole loop and turns where a part enters or leaves.
        var changes = [changePeaks(barChange(accents, meter: bestMeter), meter: bestMeter)]
        if isLoop(changes[0], meter: bestMeter) {
            changes.append(
                changePeaks(
                    barChange(accents, meter: bestMeter, bars: loopBars), meter: bestMeter))
        }
        // How many windows of the track agree on the downbeat, read from the beats' accents
        // alone and from each change alone, and the least of them: kinds of evidence that
        // agree make a downbeat sure, and one that outweighs another doesn't. A change votes
        // only in the windows with turns enough that one alone doesn't decide them, and a
        // window where one kind sets no place apart doesn't count for it.
        var accent = beatAccent
        var votes = [(beatAccent, windowStarts)]
        for peaks in changes {
            let turnWindows = windowStarts.filter { start in
                peaks[start..<(start + windowBeats)].filter { $0 > 0 }.count >= leastWindowTurns
            }
            guard !turnWindows.isEmpty else { continue }
            let change = standardized(peaks)
            accent = zip(accent, change).map { $0 + barChangeWeight * $1 }
            votes.append((change, turnWindows))
        }
        let (phase, margin) = bestPhase(accent[...], meter: bestMeter)
        let agreement = votes.map { evidence, starts in
            var agree = 0
            var windows = 0
            for start in starts {
                let local = bestPhase(evidence[start..<(start + windowBeats)], meter: bestMeter)
                if local.margin > 0 {
                    if local.phase == phase { agree += 1 }
                    windows += 1
                }
            }
            return windows == 0 ? Float(0.5) : Float(agree) / Float(windows)
        }.min()!
        // How far the meter's spread stands over each other meter's, as a share of its own, and
        // nothing where the spread is under the least that says a meter: accents that differ
        // as much under another fold, or barely at all, leave the bar's length unsure. Both
        // folds hold what repeats at the greatest common divisor of the two, a backbeat's two
        // beats in 4 and in 6, which says nothing of which it is, so it is taken from both. A
        // fold at a multiple of the meter (6 for 3) reads its accents as well, so it isn't
        // another.
        var meterSure: Float = 1
        for other in meters where other != bestMeter && other % bestMeter != 0 {
            let shared = max(folds[gcd(bestMeter, other)]!, 0)
            let own = max(scores[bestMeter]! - shared, 0)
            let theirs = max(scores[other]! - shared, 0)
            meterSure = min(
                meterSure, DeepMath.clamp((own - theirs) / max(own, leastMeterSpread)))
        }
        // Folds of beats that aren't in the music, a 6/8's dotted 8ths, say how long its bar is
        // and nothing of its meter.
        meterSure *= 1 - offGrid

        let snare = (0..<bestMeter).map { place in
            meanOf(accents.snare, from: phase + place, step: bestMeter)
        }
        var halfTime: Float = 0
        if bestMeter == 4 {
            let backbeat = max(snare[1], snare[3])
            halfTime = DeepMath.clamp((snare[2] - backbeat) / max(snare[2], 1e-6))
        }
        return DeepMap.Bars(
            grid: grid, beatsPerBar: bestMeter, firstDownbeat: phase, meterConfidence: meterSure,
            downbeatConfidence: DeepMath.clamp(margin) * agreement,
            phraseBars: 4, phraseFirstBar: 0, phraseConfidence: 0, doubledByMids: doubledByMids,
            halfTimeFeel: halfTime)
    }

    /// The bars the change of content is also read over, on each side, where the bar's own
    /// change is a loop's (`isLoop`): a loop of one, two or four bars changes nothing over
    /// four. Over the corpus as the only span it left fewer downbeats sure (ADR 0274), so it
    /// is read only for a loop.
    static let loopBars = 4
    /// The share of bars with a turn of their change at one place from which that change is a
    /// loop's.
    static let loopShare: Float = 0.75

    /// Whether `peaks`, the bar's change's, turn at one place of the bar in at least
    /// `loopShare` of the bars.
    static func isLoop(_ peaks: [Float], meter: Int) -> Bool {
        let bars = peaks.count / meter
        guard bars > 0 else { return false }
        var places = [Int](repeating: 0, count: meter)
        for (beat, peak) in peaks.enumerated() where peak > 0 { places[beat % meter] += 1 }
        return Float(places.max() ?? 0) >= loopShare * Float(bars)
    }

    /// Each beat's change of content, the distance between the mean of the `bars` bars before
    /// it and of those after it, over the pitch classes (each beat's of length 1, so two chords
    /// that share no note are 1.4 apart) and the bands (0 to 1 over 70 dB, so a part 7 dB
    /// louder in 4 of the 16 is 0.2). The beats within `bars` bars of either end read 0. A NaN in
    /// the content makes every beat's distance after it NaN, which `changePeaks` keeps no
    /// peak of.
    static func barChange(_ accents: Accents, meter: Int, bars: Int = 1) -> [Float] {
        let span = meter * bars
        let count = accents.chroma.count
        precondition(
            accents.bands.count == count,
            "\(accents.bands.count) beats of bands for \(count) of pitch classes")
        var change = [Float](repeating: 0, count: count)
        guard count > 2 * span else { return change }
        let bandCount = accents.bands[0].count
        let dimensions = 12 + bandCount
        // Running sums of the features, so each beat's two bars cost one subtraction each; in
        // Double, since an hour's sums would lose a Float's last digits.
        var sums = [Double](repeating: 0, count: (count + 1) * dimensions)
        for beat in 0..<count {
            let row = beat * dimensions
            for pitch in 0..<12 {
                sums[row + dimensions + pitch] =
                    sums[row + pitch] + Double(accents.chroma[beat][pitch])
            }
            for band in 0..<bandCount {
                sums[row + dimensions + 12 + band] =
                    sums[row + 12 + band] + Double(accents.bands[beat][band])
            }
        }
        for beat in span..<(count - span) {
            var distance = 0.0
            for dimension in 0..<dimensions {
                let before =
                    sums[beat * dimensions + dimension]
                    - sums[(beat - span) * dimensions + dimension]
                let after =
                    sums[(beat + span) * dimensions + dimension]
                    - sums[beat * dimensions + dimension]
                distance += (after - before) * (after - before)
            }
            change[beat] = Float(distance.squareRoot()) / Float(span)
        }
        return change
    }

    /// `change`'s peaks: each beat whose change is the largest within half a bar on either
    /// side and over the track's mean keeps how far over, in standard deviations; every other
    /// beat reads 0. The change rises and falls over a bar around each turn, so only its peak
    /// says which beat the turn is on. Half a bar is the most that still keeps the peak of
    /// each of two turns a bar apart.
    static func changePeaks(_ change: [Float], meter: Int) -> [Float] {
        let z = standardized(change)
        let reach = meter / 2
        var peaks = [Float](repeating: 0, count: change.count)
        guard change.count > 2 * reach else { return peaks }
        for beat in reach..<(change.count - reach) where change[beat] > 0 && z[beat] > 0 {
            if change[(beat - reach)...(beat + reach)].allSatisfy({ $0 <= change[beat] }) {
                peaks[beat] = z[beat]
            }
        }
        return peaks
    }

    /// The place in the bar whose accent is highest, and its lead over the next, in standard
    /// deviations of the accent.
    private static func bestPhase(_ accent: ArraySlice<Float>, meter: Int) -> (
        phase: Int, margin: Float
    ) {
        var sums = [Float](repeating: 0, count: meter)
        var counts = [Float](repeating: 0, count: meter)
        for (offset, value) in accent.enumerated() {
            sums[offset % meter] += value
            counts[offset % meter] += 1
        }
        let means = zip(sums, counts).map { $0 / max($1, 1) }
        let order = means.indices.sorted { means[$0] > means[$1] }
        let base = accent.startIndex % meter
        let phase = (order[0] + base) % meter
        return (phase, means[order[0]] - means[order[1]])
    }

    /// The variance of `series`' means at each place of a `meter`-beat fold, against the
    /// variance a fold of noise would leave.
    private static func foldSpread(_ series: [Float], meter: Int) -> Float {
        var best: Float = 0
        var sums = [Float](repeating: 0, count: meter)
        var counts = [Float](repeating: 0, count: meter)
        for (index, value) in series.enumerated() {
            sums[index % meter] += value
            counts[index % meter] += 1
        }
        let means = zip(sums, counts).map { $0 / max($1, 1) }
        let average = DeepMath.mean(means)
        for mean in means { best += (mean - average) * (mean - average) }
        return best / Float(meter)
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

    private static func meanOf(_ values: [Float], from start: Int, step: Int) -> Float {
        var sum: Float = 0
        var count: Float = 0
        var index = start
        while index < values.count {
            sum += values[index]
            count += 1
            index += step
        }
        return count > 0 ? sum / count : 0
    }

    /// Each value less the mean, over the standard deviation.
    static func standardized(_ values: [Float]) -> [Float] {
        let mean = DeepMath.mean(values)
        let deviation = max(DeepMath.standardDeviation(values), 1e-6)
        return values.map { ($0 - mean) / deviation }
    }

    /// The phrase of `bars`: the length in bars, of `phraseLengths`, and the first bar, at
    /// which `change`, each bar's novelty against the bars around it, gathers most, as a t
    /// statistic against all bars.
    static func phrased(_ bars: DeepMap.Bars, change: [Float]) -> DeepMap.Bars {
        var phrased = bars
        guard change.count >= 8 else { return phrased }
        let found = phrase(change)
        phrased.phraseBars = found.bars
        phrased.phraseFirstBar = found.first
        phrased.phraseConfidence = found.confidence
        return phrased
    }

    private static func phrase(_ change: [Float]) -> (bars: Int, first: Int, confidence: Float) {
        let bars = change.count
        let average = DeepMath.mean(change)
        let deviation = max(DeepMath.standardDeviation(change), 1e-6)
        // Each length's best first bar, by how far above the average its bars change.
        let found = phraseLengths.filter { bars >= 2 * $0 }.map { length in
            var best = (bars: length, first: 0, z: -Float.infinity, t: -Float.infinity)
            for first in 0..<length {
                var sum: Float = 0
                var count: Float = 0
                var bar = first
                while bar < bars {
                    sum += change[bar]
                    count += 1
                    bar += length
                }
                let z = (sum / count - average) / deviation
                if z > best.z { best = (length, first, z, z * count.squareRoot()) }
            }
            return best
        }
        // The shortest length the changes gather on, and a longer one where its bars change
        // clearly more than the shorter's: a phrase of 8 holds two of 4 whose middle changes less.
        guard var chosen = found.first(where: { $0.t >= surePhraseT }) else {
            return (4, 0, 0)
        }
        for longer in found where longer.bars > chosen.bars && longer.t >= surePhraseT {
            if longer.z >= longerPhraseGain * chosen.z { chosen = longer }
        }
        return (chosen.bars, chosen.first, DeepMath.clamp((chosen.t - surePhraseT) / 4))
    }

    /// The tempo over the track from the low and mid peaks, in windows: each window's tempo,
    /// folded to the octave nearest `reference` (the grid's) or the window before, joined into
    /// spans where it holds.
    static func tempoSpans(
        _ input: DeepMapInput, reference: Double?, durationSeconds: Double
    ) -> [DeepMap.TempoSpan] {
        let low = BeatGrid.peaks(
            input.lowFlux, firstSeconds: input.firstHopSeconds, hopSeconds: input.hopSeconds)
        let mid = BeatGrid.peaks(
            input.midFlux, firstSeconds: input.firstHopSeconds, hopSeconds: input.hopSeconds)
        let merged = zip(low.times + mid.times, low.strengths + mid.strengths).sorted {
            $0.0 < $1.0
        }
        var windows: [(start: Double, bpm: Double, score: Float)] = []
        var start = 0.0
        var previous = reference
        while start + tempoWindowSeconds / 2 < durationSeconds {
            let inside = merged.filter { $0.0 >= start && $0.0 < start + tempoWindowSeconds }
            if inside.count >= 8,
                let found = BeatGrid.localTempo(inside.map(\.0), strengths: inside.map(\.1))
            {
                var bpm = found.bpm
                if let near = previous {
                    bpm = [bpm / 2, bpm, bpm * 2].min { abs(log($0 / near)) < abs(log($1 / near)) }!
                }
                windows.append((start, bpm, found.score))
                previous = reference ?? bpm
            }
            start += tempoStepSeconds
        }
        var spans: [DeepMap.TempoSpan] = []
        var scores: [Float] = []
        for window in windows where window.score >= 0.35 {
            let end = min(durationSeconds, window.start + tempoWindowSeconds)
            if var last = spans.last, abs(window.bpm / last.bpm - 1) < sameTempo,
                window.start <= last.endSeconds
            {
                scores.append(window.score)
                last.endSeconds = end
                last.bpm += (window.bpm - last.bpm) / Double(scores.count)
                last.confidence = DeepMath.clamp(DeepMath.mean(scores))
                spans[spans.count - 1] = last
            } else {
                scores = [window.score]
                spans.append(
                    DeepMap.TempoSpan(
                        startSeconds: max(window.start, spans.last?.endSeconds ?? 0),
                        endSeconds: end, bpm: window.bpm,
                        confidence: DeepMath.clamp(window.score)))
                if spans.count > 1, spans[spans.count - 1].startSeconds >= end {
                    spans.removeLast()
                }
            }
        }
        // A span of one window between two of another tempo is noise.
        return spans.filter {
            $0.endSeconds - $0.startSeconds >= tempoWindowSeconds + tempoStepSeconds - 0.01
        }
    }

    /// The changes of tempo between neighboring spans that differ by more than
    /// `tempoChange`, at the start of the later one.
    static func tempoChanges(_ spans: [DeepMap.TempoSpan]) -> [DeepMap.Moment] {
        zip(spans, spans.dropFirst()).compactMap { before, after in
            guard abs(after.bpm / before.bpm - 1) >= tempoChange,
                min(before.confidence, after.confidence) >= sureSpan
            else { return nil }
            // A window straddles the change: it is about half a window into the later span's
            // first window.
            let seconds = (before.endSeconds + after.startSeconds) / 2 - tempoStepSeconds / 2
            return DeepMap.Moment(
                kind: .tempoChange, seconds: max(seconds, before.startSeconds),
                confidence: min(before.confidence, after.confidence))
        }
    }
}
