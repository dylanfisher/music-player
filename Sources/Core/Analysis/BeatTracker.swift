import Foundation

/// The beat of music no one grid fits (ADR 0529): a tempo that drifts, a stop, a change of
/// tempo, two tracks mixed. Four steps, on the peaks `BeatGrid.find` reads:
///
/// 1. A tempogram, the autocorrelation of the onsets in windows (Grosche and Müller,
///    "Extracting predominant local pulse information from music recordings", IEEE TASLP 19(6),
///    2011, for the windowed reading), and the path through it that changes tempo least.
/// 2. The beats by dynamic programming (Ellis, "Beat tracking by dynamic programming", JNMR
///    36(1), 2007): the times that gather most onset at spacings near the local tempo's.
/// 3. The evidence. Those beats always exist, in noise too, so each `windowBeats` of them must
///    lie on one straight line with onsets on it, or they are dropped. Being silent costs the
///    director less than being wrong.
/// 4. Straight pieces, `BeatSpans.Span`s, each starting where the last ends, so a slow drift is
///    a chain of lines with no step between them.
enum BeatTracker {
    typealias Peaks = (times: [Double], strengths: [Float])

    /// The tempogram's windows, and how far apart they start.
    static let tempoWindowSeconds = 10.0
    static let tempoStepSeconds = 2.0
    /// The tempos tried, each this share faster than the last.
    static let tempoRatio = 1.01
    /// How far an onset's interval may miss a beat count and still speak for it.
    static let jitterSeconds = 0.03
    /// The beats of an interval that votes.
    static let comb = 4
    /// The tempo a beat and its double are settled toward, a bell over octaves.
    static let likelyBPM = 120.0
    static let likelyOctaves = 0.8
    /// What a step of the path costs, for each `tempoRatio` it moves past `freeSteps`, and at
    /// most, for a jump to any tempo.
    static let freeSteps = 1
    static let stepCost = 0.04
    static let jumpCost = 0.5
    /// The dynamic program's frames, its spacing's reach either side of the tempo's beat, and
    /// how much a spacing off it costs (Ellis's tightness).
    static let frameSeconds = 0.01
    static let spacingReach = 0.2
    static let tightness = 150.0
    /// The beats a line is fitted to, how far from it an onset is on a beat, and the root mean
    /// square of those distances at which the line says nothing. The nearer an onset must be,
    /// the fewer fall there by chance, so loose playing stands out from it at a lower confidence.
    static let windowBeats = 16
    static let onBeatSeconds = 0.03
    static let mostSpreadSeconds = 0.03
    /// The confidence a line keeps its beats at, and the fewest beats a stretch of them has.
    static let leastLine = 0.22
    static let leastBeats = 32
    /// The mean confidence a stretch needs: the first and, at `leastBeats`, the second more,
    /// which falls with the root of its length, as onsets at random keep it up less the longer
    /// they go on.
    static let leastStretch = 0.22
    static let shortStretch = 0.17
    /// The beats either side of a step of tempo, and the least step, as a share: a drift moves
    /// under a percent over as many.
    static let stepBeats = 6
    static let tempoStep = 0.04
    /// The farthest a beat may sit from its span's line.
    static let spanFitSeconds = 0.012
    /// The share of a stretch's confidence at which one line through all of it takes its beats.
    static let straightShare = 0.7
}

extension BeatTracker {
    /// The onsets of both groups in one list, each group's strengths against its own median,
    /// a kick's click and body one onset.
    static func onsets(low: Peaks, mid: Peaks) -> [(time: Double, weight: Double)] {
        func scaled(_ peaks: Peaks, share: Double) -> [(time: Double, weight: Double)] {
            guard !peaks.strengths.isEmpty else { return [] }
            let median = Double(peaks.strengths.sorted()[peaks.strengths.count / 2])
            return zip(peaks.times, peaks.strengths).map {
                ($0, share * min(max(Double($1) / median, 0.5), 1.5))
            }
        }
        var merged: [(time: Double, weight: Double)] = []
        for onset in (scaled(low, share: 1) + scaled(mid, share: 0.8)).sorted(by: {
            $0.time < $1.time
        }) {
            if let last = merged.last, onset.time - last.time < BeatGrid.togetherSeconds {
                if onset.weight > last.weight { merged[merged.count - 1] = onset }
            } else {
                merged.append(onset)
            }
        }
        return merged
    }
}

extension BeatTracker {
    /// The beat length of each tempogram window, `tempoStepSeconds` apart from 0: the path
    /// through the windows' autocorrelations that scores most for the tempo it changes.
    static func tempoPath(
        _ onsets: [(time: Double, weight: Double)], durationSeconds: Double
    ) -> [Double] {
        let count = Int(
            (log(BeatGrid.longestBeat / BeatGrid.shortestBeat) / log(tempoRatio)).rounded(.up))
        let beats = (0...count).map { BeatGrid.shortestBeat * pow(tempoRatio, Double($0)) }
        let likely = beats.map { beat in
            let octaves = log2(60 / beat / likelyBPM) / likelyOctaves
            return exp(-octaves * octaves / 2)
        }
        let binSeconds = 0.005
        let longest = beats[count] * Double(comb) + 4 * jitterSeconds
        let bell = (-Int(3 * jitterSeconds / binSeconds)...Int(3 * jitterSeconds / binSeconds))
            .map { exp(-pow(Double($0) * binSeconds / jitterSeconds, 2) / 2) }
        var scores: [[Double]] = []
        var first = 0
        // Each window's middle is its step, so the first and last reach past the track.
        for step in 0...Int(durationSeconds / tempoStepSeconds) {
            let start = Double(step) * tempoStepSeconds - tempoWindowSeconds / 2
            while first < onsets.count, onsets[first].time < start { first += 1 }
            var end = first
            while end < onsets.count, onsets[end].time < start + tempoWindowSeconds { end += 1 }
            var pairs = [Double](repeating: 0, count: Int(longest / binSeconds) + 1)
            var (sum, squares) = (0.0, 0.0)
            for a in first..<end {
                sum += onsets[a].weight
                squares += onsets[a].weight * onsets[a].weight
                var b = a + 1
                while b < end, onsets[b].time - onsets[a].time < longest {
                    pairs[Int((onsets[b].time - onsets[a].time) / binSeconds)] +=
                        onsets[a].weight * onsets[b].weight
                    b += 1
                }
            }
            guard squares > 0 else {
                scores.append([Double](repeating: 0, count: beats.count))
                continue
            }
            // What onsets at random would leave at any interval.
            let chance = sum * sum * bell.reduce(0, +) * binSeconds / tempoWindowSeconds
            scores.append(
                beats.indices.map { index in
                    var score = 0.0
                    for beat in 1...comb {
                        let interval = beats[index] * Double(beat)
                        let bin = Int(interval / binSeconds)
                        var near = 0.0
                        for (offset, share) in bell.enumerated() {
                            let at = bin + offset - bell.count / 2
                            if pairs.indices.contains(at) { near += share * pairs[at] }
                        }
                        score += near / (1 - interval / tempoWindowSeconds) - chance
                    }
                    return likely[index] * score / Double(comb) / squares
                })
        }
        var total = scores[0]
        var from: [[Int]] = []
        for score in scores.dropFirst() {
            let jump = total.indices.max { total[$0] < total[$1] }!
            var next = score
            var came = [Int](repeating: jump, count: beats.count)
            for index in beats.indices {
                var best = total[jump] - jumpCost
                let reach = freeSteps + Int(jumpCost / stepCost)
                for near in max(0, index - reach)...min(count, index + reach) {
                    let cost = stepCost * Double(max(0, abs(near - index) - freeSteps))
                    if total[near] - cost > best {
                        (best, came[index]) = (total[near] - cost, near)
                    }
                }
                next[index] += best
            }
            total = next
            from.append(came)
        }
        var index = total.indices.max { total[$0] < total[$1] }!
        var path = [beats[index]]
        for came in from.reversed() {
            index = came[index]
            path.append(beats[index])
        }
        return path.reversed()
    }

    /// The beats along `path`: the times that gather most of `onsets` for how evenly they
    /// follow the local beat (Ellis 2007).
    static func track(
        _ onsets: [(time: Double, weight: Double)], path: [Double], durationSeconds: Double
    ) -> [Double] {
        let count = Int(durationSeconds / frameSeconds) + 1
        var strength = [Double](repeating: 0, count: count)
        for onset in onsets {
            let at = onset.time / frameSeconds
            for frame in max(0, Int(at) - 4)...max(0, min(count - 1, Int(at) + 5)) {
                let off = (Double(frame) - at) / 2
                strength[frame] = max(strength[frame], onset.weight * exp(-off * off / 2))
            }
        }
        // The cost of each spacing, for each tempo on the path.
        var costs: [Double: (from: Int, cost: [Double])] = [:]
        for beat in path where costs[beat] == nil {
            let from = Int(beat * (1 - spacingReach) / frameSeconds)
            let to = Int(beat * (1 + spacingReach) / frameSeconds)
            costs[beat] = (
                from,
                (from...to).map { tightness * pow(log(Double($0) * frameSeconds / beat), 2) }
            )
        }
        var total = strength
        var came = [Int](repeating: -1, count: count)
        for step in path.indices {
            let (from, cost) = costs[path[step]]!
            let start = max(0, Int((Double(step) - 0.5) * tempoStepSeconds / frameSeconds))
            // The last tempo holds to the end, up to half a step past its reach.
            let end =
                step == path.count - 1
                ? count
                : min(count, Int((Double(step) + 0.5) * tempoStepSeconds / frameSeconds))
            guard start < end else { continue }
            for frame in start..<end {
                var best = 0.0
                for (offset, cost) in cost.enumerated() {
                    let earlier = frame - from - offset
                    guard earlier >= 0 else { break }
                    if total[earlier] - cost > best {
                        (best, came[frame]) = (total[earlier] - cost, earlier)
                    }
                }
                total[frame] += best
            }
        }
        let last = Int(path.last! * 1.5 / frameSeconds)
        var frame = (max(0, count - last)..<count).max { total[$0] < total[$1] }!
        var beats: [Double] = []
        while frame >= 0 {
            beats.append(Double(frame) * frameSeconds)
            frame = came[frame]
        }
        return beats.reversed()
    }

    /// A line through `windowBeats` beats and what the onsets say of it.
    struct Line {
        var first: Double
        var step: Double
        var filled = 0.0
        var spread = 0.0
        /// The first and last of its beats with an onset.
        var heard = 0...0

        func seconds(_ index: Int) -> Double { first + Double(index) * step }

        /// How sure it is, 0 to 1: the share of its beats with an onset past what as many
        /// onsets at random would fill, less for how far they spread about it.
        var confidence = 0.0
    }

    /// The line through the beats `beats`, fitted to the onsets on them; nil with too few.
    static func line(
        _ beats: ArraySlice<Double>, _ onsets: [(time: Double, weight: Double)]
    ) -> Line? {
        guard var line = fitted(beats.enumerated().map { (Double($0), $1) }) else { return nil }
        func firstOnset(after seconds: Double) -> Int {
            var (low, high) = (0, onsets.count)
            while low < high {
                let middle = (low + high) / 2
                if onsets[middle].time < seconds { low = middle + 1 } else { high = middle }
            }
            return low
        }
        // Twice, so the first fit's own error isn't the onsets'.
        for reach in [1.5 * onBeatSeconds, onBeatSeconds] {
            var points: [(Double, Double)] = []
            var inside = 0
            var squares = 0.0
            var heard: ClosedRange<Int>?
            var taken = -1
            var at = firstOnset(after: line.seconds(0) - line.step / 2)
            while at < onsets.count, onsets[at].time < line.seconds(beats.count) - line.step / 2 {
                let place = (onsets[at].time - line.first) / line.step
                let index = Int(place.rounded())
                let off = (place - place.rounded()) * line.step
                inside += 1
                if abs(off) < reach {
                    if index == taken, let last = points.last {
                        // Of two onsets on a beat the nearer.
                        let lastOff = last.1 - line.seconds(index)
                        if abs(off) < abs(lastOff) {
                            points[points.count - 1].1 = onsets[at].time
                            squares += off * off - lastOff * lastOff
                        }
                    } else {
                        points.append((Double(index), onsets[at].time))
                        squares += off * off
                        taken = index
                        heard = (heard?.lowerBound ?? index)...index
                    }
                }
                at += 1
            }
            guard points.count >= beats.count / 2, let refitted = fitted(points) else { return nil }
            line = refitted
            line.filled = Double(points.count) / Double(beats.count)
            line.spread = (squares / Double(points.count)).squareRoot()
            let rate = Double(inside) / (Double(beats.count) * line.step)
            let chance = 1 - exp(-rate * 2 * onBeatSeconds)
            line.confidence =
                max(0, (line.filled - chance) / (1 - chance))
                * max(0, 1 - line.spread / mostSpreadSeconds)
            line.heard = heard!
        }
        return line
    }

    private static func fitted(_ points: [(Double, Double)]) -> Line? {
        let n = Double(points.count)
        guard n >= 2 else { return nil }
        let x = points.reduce(0) { $0 + $1.0 } / n
        let y = points.reduce(0) { $0 + $1.1 } / n
        var (across, along) = (0.0, 0.0)
        for point in points {
            across += (point.0 - x) * (point.1 - y)
            along += (point.0 - x) * (point.0 - x)
        }
        guard along > 0, across > 0 else { return nil }
        return Line(first: y - across / along * x, step: across / along)
    }
}

extension BeatTracker {
    /// A stretch of beats the onsets bear out, one after another, and how sure it is.
    struct Stretch: Equatable {
        var beats: [Double]
        var confidence: Double
    }

    /// The stretches of `beats` that lines through `windowBeats` of them keep, each beat moved
    /// to where the lines through it say, so an onset played early or late moves none.
    static func stretches(
        _ beats: [Double], _ onsets: [(time: Double, weight: Double)]
    ) -> [Stretch] {
        guard beats.count >= windowBeats else { return [] }
        let lines = (0...(beats.count - windowBeats)).map { start -> Line? in
            guard let line = line(beats[start..<(start + windowBeats)], onsets),
                line.confidence >= leastLine
            else { return nil }
            return line
        }
        var sums = [Double](repeating: 0, count: beats.count)
        var weights = [Double](repeating: 0, count: beats.count)
        // Whether one line holds a beat and the next.
        var joined = [Bool](repeating: false, count: beats.count)
        for (start, line) in lines.enumerated() {
            guard let line else { continue }
            for index in line.heard {
                let middle = Double(windowBeats - 1) / 2
                let weight = line.confidence * (1 - abs(Double(index) - middle) / (middle + 1))
                sums[start + index] += weight * line.seconds(index)
                weights[start + index] += weight
                if index < line.heard.upperBound { joined[start + index] = true }
            }
        }
        var stretches: [Stretch] = []
        var first = 0
        while first < beats.count {
            var last = first
            while joined[last] { last += 1 }
            defer { first = last + 1 }
            guard last - first + 1 >= leastBeats else { continue }
            let sure = lines[first...min(last, lines.count - 1)].compactMap { $0?.confidence }
            let confidence = sure.reduce(0, +) / Double(max(last - first + 2 - windowBeats, 1))
            let length = Double(last - first + 1) / Double(leastBeats)
            guard confidence >= leastStretch + shortStretch / length.squareRoot() else { continue }
            for beats in steady((first...last).map { sums[$0] / weights[$0] }) {
                // One tempo's beats wander with the few onsets each short line has. A line
                // through them all that the onsets bear out about as well says they don't move.
                let whole = line(beats[...], onsets)
                let isStraight = (whole?.confidence ?? 0) >= straightShare * confidence
                stretches.append(
                    Stretch(
                        beats: isStraight ? beats.indices.map(whole!.seconds) : beats,
                        confidence: min(confidence, 1)))
            }
        }
        return stretches
    }

    /// `beats` cut where the tempo steps, the beats caught between the two tempos left out: a
    /// drift stays whole. Pieces under `windowBeats` go.
    static func steady(_ beats: [Double]) -> [[Double]] {
        let side = stepBeats
        guard beats.count > 2 * side else { return [beats] }
        let steps = zip(beats, beats.dropFirst()).map { $1 - $0 }
        // Each step's beat length against the mean of the steps before it kept so far.
        var pieces: [[Double]] = []
        var first = 0
        var index = side
        while index + side <= steps.count {
            let before = (beats[index] - beats[index - side]) / Double(side)
            let after = (beats[index + side] - beats[index]) / Double(side)
            guard index - first >= side, abs(after / before - 1) > tempoStep else {
                index += 1
                continue
            }
            // The whole change lies within a side of here: the old tempo ends at the first step
            // off it, the new starts where the steps are its own.
            var last = index - side
            while last < index + side, abs(steps[last] / before - 1) < tempoStep / 2 { last += 1 }
            var next = last
            let settled =
                (beats[min(last + 3 * side, beats.count - 1)]
                    - beats[min(last + side, beats.count - 1)])
                / Double(max(min(last + 3 * side, beats.count - 1) - last - side, 1))
            while next < steps.count, next < last + side,
                abs(steps[next] / settled - 1) > tempoStep / 2
            { next += 1 }
            pieces.append(Array(beats[first...last]))
            first = max(next, last + 1)
            index = first + side
        }
        if first < beats.count { pieces.append(Array(beats[first...])) }
        return pieces.filter { $0.count >= windowBeats }
    }

    /// `beats` as straight pieces, each ending where the next starts: from each one's first
    /// beat, as far as every beat between lies within `spanFitSeconds` of the line, and at
    /// least two beats, which a beat on its own out of place can bend further.
    static func spans(_ beats: [Double]) -> [BeatSpans.Span] {
        var spans: [BeatSpans.Span] = []
        var from = 0
        while from < beats.count - 1 {
            var to = min(from + 2, beats.count - 1)
            while to + 1 < beats.count {
                let step = (beats[to + 1] - beats[from]) / Double(to + 1 - from)
                let fits = (from...to).allSatisfy {
                    abs(beats[$0] - beats[from] - Double($0 - from) * step) <= spanFitSeconds
                }
                guard fits else { break }
                to += 1
            }
            // A last piece of one beat would be no span.
            if to == beats.count - 2 { to += to - from > 2 ? -1 : 1 }
            let isLast = to == beats.count - 1
            spans.append(
                BeatSpans.Span(
                    firstSeconds: beats[from],
                    beatSeconds: (beats[to] - beats[from]) / Double(to - from),
                    count: to - from + (isLast ? 1 : 0)))
            from = to
        }
        return spans
    }
}

extension BeatTracker {
    /// The stretches found in a track, and whether they lie on its tempo's grid.
    struct Reading {
        var stretches: [Stretch] = []
        var isOnGrid = false
    }

    /// The stretches of beats in a track's low and mid flux, one value a hop from
    /// `firstSeconds`, inside its `durationSeconds`. One tempo's `grid` can fit the two bands
    /// together and still drift off a drummer, so its beats are taken only where they stay on
    /// the ones the onsets bear out, over as much of the track as the beats found without it.
    static func stretches(
        lowFlux: [Float], midFlux: [Float], firstSeconds: Double, hopSeconds: Double,
        durationSeconds: Double, grid: BeatGrid?
    ) -> Reading {
        let onsets = onsets(
            low: BeatGrid.peaks(lowFlux, firstSeconds: firstSeconds, hopSeconds: hopSeconds),
            mid: BeatGrid.peaks(midFlux, firstSeconds: firstSeconds, hopSeconds: hopSeconds))
        guard onsets.count >= leastBeats / 2 else { return Reading() }
        func borneOut(_ beats: [Double]) -> [Stretch] {
            stretches(beats, onsets).compactMap { stretch in
                var stretch = stretch
                stretch.beats.removeAll { $0 < 0 || $0 > durationSeconds }
                return stretch.beats.count >= windowBeats ? stretch : nil
            }
        }
        let free = borneOut(
            track(
                onsets, path: tempoPath(onsets, durationSeconds: durationSeconds),
                durationSeconds: durationSeconds))
        guard let grid else { return Reading(stretches: free) }
        let gridded = borneOut((0..<grid.count).map(grid.seconds(ofBeat:)))
        func covered(_ stretches: [Stretch]) -> Double {
            stretches.reduce(0) { $0 + $1.beats.last! - $1.beats[0] }
        }
        // A stretch's ends move by a few beats with the lines that reach them.
        let slack = Double(windowBeats) * grid.beatSeconds
        let isOnGrid =
            !gridded.isEmpty && covered(gridded) + slack >= covered(free)
            && gridded.allSatisfy { $0.beats.allSatisfy(grid.isOnBeat) }
        return Reading(stretches: isOnGrid ? gridded : free, isOnGrid: isOnGrid)
    }

    /// `stretches` as spans, with `bars`, each stretch's, counted from its first beat.
    static func spans(_ stretches: [Stretch], bars: [DeepMap.Bars?]) -> BeatSpans? {
        guard !stretches.isEmpty else { return nil }
        var spans: [BeatSpans.Span] = []
        for (stretch, bars) in zip(stretches, bars) {
            let bars = bars.map(BeatSpans.Bars.init)
            var beat = 0
            for var span in self.spans(stretch.beats) {
                (span.confidence, span.bars) = (stretch.confidence, bars?.starting(atBeat: beat))
                beat += span.count
                spans.append(span)
            }
        }
        let beats = Double(stretches.reduce(0) { $0 + $1.beats.count })
        let sure = stretches.reduce(0) { $0 + Double($1.beats.count) * $1.confidence }
        return BeatSpans(spans: spans, confidence: sure / beats)
    }

    /// Each stretch's bars and phrase, read as a grid's are; nil where it is too short.
    static func bars(
        _ stretches: [Stretch], _ input: DeepMapInput, frameSeconds: Double
    ) -> [DeepMap.Bars?] {
        stretches.map { stretch in
            let beats = stretch.beats
            let nominal = BeatGrid(
                firstSeconds: beats[0],
                beatSeconds: (beats[beats.count - 1] - beats[0]) / Double(beats.count - 1),
                count: beats.count, confidence: Float(stretch.confidence))
            let accents = BarFinder.accents(beats, input, frameSeconds: frameSeconds)
            guard let found = BarFinder.bars(nominal, accents, doubledByMids: 0) else {
                return nil
            }
            let starts = stride(from: found.firstDownbeat, to: beats.count, by: found.beatsPerBar)
                .map { beats[$0] }
            guard starts.count >= 2 * BarFinder.phraseLengths[0] else { return found }
            let units = StructureFinder.units(
                starts: starts, end: beats[beats.count - 1] + nominal.beatSeconds, input: input,
                frameSeconds: frameSeconds)
            return BarFinder.phrased(
                found,
                change: StructureFinder.novelty(units, kernel: StructureFinder.shortKernel))
        }
    }
}
