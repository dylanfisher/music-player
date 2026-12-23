import Foundation
import StrictKeys

/// Music Understanding's beats as the map keeps them (99v0c2, ADR 0301): the stretches of them
/// one steady tempo fits, each checked against the track's own low peaks so it is on the beat,
/// not half a beat off. The framework gives a list of beat times with no confidence, and they
/// step in phase and tempo over a track, so one `BeatGrid` doesn't fit them (ADR 0279).
/// `BeatTracker`'s beats take the same shape (ADR 0529), each span with its bars where they were
/// read.
package struct BeatSpans: Sendable, Equatable, Codable {
    /// A stretch of the framework's beats that one line through them fits.
    package struct Span: Sendable, Equatable, Codable {
        package var firstSeconds: Double
        package var beatSeconds: Double
        package var count: Int
        /// How sure the beats are, 0 to 1, where they were judged a stretch at a time; nil for
        /// the framework's, judged over the track.
        var confidence: Double?
        /// The bars; nil where none were read.
        var bars: Bars?

        package init(
            firstSeconds: Double, beatSeconds: Double, count: Int, confidence: Double? = nil,
            bars: Bars? = nil
        ) {
            self.firstSeconds = firstSeconds
            self.beatSeconds = beatSeconds
            self.count = count
            self.confidence = confidence
            self.bars = bars
        }

        package var bpm: Double { 60 / beatSeconds }
        var lastSeconds: Double { firstSeconds + Double(count - 1) * beatSeconds }
        package var beats: [Double] { (0..<count).map { firstSeconds + Double($0) * beatSeconds } }
    }

    /// The farthest, in seconds, a beat may sit from the line through its span.
    package static let spanFitSeconds = 0.05
    /// The fewest beats a span keeps.
    package static let leastSpanBeats = 32
    /// A span's tempo agrees with a deep tempo span's within this share, at half, one or
    /// double.
    package static let tempoAgreement = 0.05
    /// At or over this calm a track has no spans: the deep map reads calm music as having no
    /// pulse on purpose.
    package static let mostCalm: Float = 0.4
    /// The least of steadiness times agreement that the track's spans are kept at.
    package static let leastConfidence = 0.5
    /// The phase check: a span is kept where at least `leastPeaks` low peaks fall inside it,
    /// at least `leastOnBeat` of them within `BeatGrid.matchShare` of a beat of its beats, and
    /// more than `onOverOff` times as many there as halfway between them.
    package static let leastPeaks = 16
    package static let leastOnBeat = 0.3
    package static let onOverOff = 1.25

    /// The spans kept, in time order.
    package var spans: [Span]
    /// Steadiness, the share of the framework's beats inside a span, times the share of the
    /// spans' time whose tempo agrees with the deep map's.
    package var confidence: Double

    /// The spans of the framework's `beats` on a track of `calm` whose deep map read
    /// `tempoSpans` and whose low peaks are `lowPeaks`: none at `mostCalm` or over or under
    /// `leastConfidence`, and of the rest those that pass the phase check. Nil with none kept.
    package static func make(
        beats: [Double], calm: Float, tempoSpans: [DeepMap.TempoSpan], lowPeaks: [Double]
    ) -> BeatSpans? {
        guard calm < mostCalm, !beats.isEmpty else { return nil }
        let steady = spans(beats)
        let steadiness = Double(steady.reduce(0) { $0 + $1.count }) / Double(beats.count)
        let confidence = steadiness * (agreement(steady, tempoSpans) ?? 0)
        guard confidence >= leastConfidence else { return nil }
        let kept = steady.filter { onTheBeat($0, lowPeaks: lowPeaks) }
        return kept.isEmpty ? nil : BeatSpans(spans: kept, confidence: confidence)
    }

    /// Whether `span` passes the phase check against `lowPeaks`, sorted.
    static func onTheBeat(_ span: Span, lowPeaks: [Double]) -> Bool {
        let reach = BeatGrid.matchShare
        var (inside, on, off) = (0, 0, 0)
        for peak in lowPeaks
        where peak >= span.firstSeconds - span.beatSeconds / 2
            && peak <= span.lastSeconds + span.beatSeconds / 2
        {
            inside += 1
            let place = (peak - span.firstSeconds) / span.beatSeconds
            let fromBeat = abs(place - place.rounded())
            if fromBeat < reach { on += 1 }
            if abs(fromBeat - 0.5) < reach { off += 1 }
        }
        return inside >= leastPeaks && Double(on) >= leastOnBeat * Double(inside)
            && Double(on) > onOverOff * Double(off)
    }

    /// `beats` cut into spans: from each span's first beat, as many beats as one line fits
    /// within `spanFitSeconds`, the next span starting at the first beat it doesn't; spans
    /// under `leastSpanBeats` or at a tempo `BeatGrid` doesn't store are dropped.
    package static func spans(_ beats: [Double]) -> [Span] {
        var spans: [Span] = []
        var start = 0
        while start + 1 < beats.count {
            var fitted = line(beats[start..<(start + 2)])
            var end = start + 2
            while end < beats.count, let next = fits(beats[start...end]) {
                fitted = next
                end += 1
            }
            let span = Span(
                firstSeconds: fitted.first, beatSeconds: fitted.step, count: end - start)
            if span.count >= leastSpanBeats,
                (BeatGrid.shortestBeat * 0.9...BeatGrid.longestBeat * 1.1).contains(
                    span.beatSeconds)
            {
                spans.append(span)
            }
            start = end
        }
        return spans
    }

    /// The least-squares line through `beats` against their index, if every beat is within
    /// `spanFitSeconds` of it.
    private static func fits(_ beats: ArraySlice<Double>) -> (first: Double, step: Double)? {
        let fitted = line(beats)
        let fitsAll = beats.enumerated().allSatisfy { index, seconds in
            abs(seconds - fitted.first - Double(index) * fitted.step) <= spanFitSeconds
        }
        return fitsAll ? fitted : nil
    }

    private static func line(_ beats: ArraySlice<Double>) -> (first: Double, step: Double) {
        let n = Double(beats.count)
        let meanIndex = (n - 1) / 2
        let meanSeconds = beats.reduce(0, +) / n
        var covariance = 0.0
        var variance = 0.0
        for (index, seconds) in beats.enumerated() {
            covariance += (Double(index) - meanIndex) * (seconds - meanSeconds)
            variance += (Double(index) - meanIndex) * (Double(index) - meanIndex)
        }
        let step = covariance / variance
        return (meanSeconds - step * meanIndex, step)
    }

    /// Whether `ours` is `theirs` at half, one or double, within `tempoAgreement`.
    package static func agrees(_ ours: Double, _ theirs: Double) -> Bool {
        [0.5, 1, 2].contains { abs(ours * $0 / theirs - 1) <= tempoAgreement }
    }

    /// Of `spans`' seconds inside one of `tempoSpans`, the share inside one whose tempo agrees.
    package static func agreement(_ spans: [Span], _ tempoSpans: [DeepMap.TempoSpan]) -> Double? {
        var met = 0.0
        var agreeing = 0.0
        for span in spans {
            for tempo in tempoSpans {
                let overlap =
                    min(span.lastSeconds, tempo.endSeconds)
                    - max(span.firstSeconds, tempo.startSeconds)
                guard overlap > 0 else { continue }
                met += overlap
                if agrees(span.bpm, tempo.bpm) { agreeing += overlap }
            }
        }
        return met > 0 ? agreeing / met : nil
    }

    /// The span playing at `seconds`, from half a beat before its first beat to half a beat
    /// after its last, or to the next one where that goes on from it; nil between spans.
    package func index(at seconds: Double) -> Int? {
        for (index, span) in spans.enumerated() {
            let reach = span.beatSeconds / 2
            if seconds < span.firstSeconds - reach {
                return index > 0 && continues(index) ? index - 1 : nil
            }
            if seconds <= span.lastSeconds + reach { return index }
        }
        return nil
    }

    /// Whether span `index` goes on from the one before it, its first beat where that one's
    /// next would fall.
    package func continues(_ index: Int) -> Bool {
        guard index > 0 else { return false }
        let last = spans[index - 1]
        let gap = spans[index].firstSeconds - last.lastSeconds
        return abs(gap / last.beatSeconds - 1) < BeatGrid.matchShare
            && abs(spans[index].beatSeconds / last.beatSeconds - 1) < BeatTracker.tempoStep
    }

    /// Whether every span's beats are on `grid`'s.
    func keep(_ grid: BeatGrid) -> Bool {
        spans.allSatisfy { grid.isOnBeat($0.firstSeconds) && grid.isOnBeat($0.lastSeconds) }
    }

    /// Span `index` as a grid.
    package func grid(_ index: Int) -> BeatGrid {
        let span = spans[index]
        return BeatGrid(
            firstSeconds: span.firstSeconds, beatSeconds: span.beatSeconds,
            count: span.count, confidence: Float(span.confidence ?? confidence))
    }

    /// Span `index`'s bars, on its grid; nil where none were read.
    package func bars(_ index: Int) -> DeepMap.Bars? {
        spans[index].bars.map { bars in
            DeepMap.Bars(
                grid: grid(index), beatsPerBar: bars.beatsPerBar,
                firstDownbeat: bars.firstDownbeat, meterConfidence: bars.meterConfidence,
                downbeatConfidence: bars.downbeatConfidence, phraseBars: bars.phraseBars,
                phraseFirstBar: bars.phraseFirstBar, phraseConfidence: bars.phraseConfidence,
                doubledByMids: 0, halfTimeFeel: bars.halfTimeFeel)
        }
    }

    /// `theirs`, Music Understanding's spans, with the bars of `ours` where the two keep one
    /// beat, and `ours` where it gave none. Either alone where the other is nil.
    static func preferring(_ theirs: BeatSpans?, over ours: BeatSpans?) -> BeatSpans? {
        guard let theirs, let ours else { return theirs ?? ours }
        var spans = theirs.spans.map { span -> Span in
            var span = span
            span.confidence = theirs.confidence
            span.bars = ours.bars(under: span)
            return span
        }
        for span in ours.spans {
            // Our beats outside each of theirs, half a beat clear of it.
            var first = 0
            for index in 0...span.count {
                let seconds = span.firstSeconds + Double(index) * span.beatSeconds
                let taken =
                    index == span.count
                    || theirs.spans.contains {
                        seconds > $0.firstSeconds - span.beatSeconds
                            && seconds < $0.lastSeconds + span.beatSeconds
                    }
                guard taken else { continue }
                if index - first >= leastPieceBeats {
                    spans.append(
                        Span(
                            firstSeconds: span.firstSeconds + Double(first) * span.beatSeconds,
                            beatSeconds: span.beatSeconds, count: index - first,
                            confidence: span.confidence,
                            bars: span.bars?.starting(atBeat: first)))
                }
                first = index + 1
            }
        }
        spans.sort { $0.firstSeconds < $1.firstSeconds }
        let beats = Double(spans.reduce(0) { $0 + $1.count })
        let sure = spans.reduce(0) { $0 + Double($1.count) * ($1.confidence ?? 0) }
        return BeatSpans(spans: spans, confidence: sure / beats)
    }

    /// The fewest beats kept of a span another's take part of.
    static let leastPieceBeats = 8

    /// The bars of the span that overlaps `other` most and keeps its beat, counted from
    /// `other`'s first beat.
    private func bars(under other: Span) -> Bars? {
        func overlap(_ span: Span) -> Double {
            min(span.lastSeconds, other.lastSeconds) - max(span.firstSeconds, other.firstSeconds)
        }
        guard let span = spans.filter({ $0.bars != nil }).max(by: { overlap($0) < overlap($1) }),
            overlap(span) > 0,
            abs(span.beatSeconds / other.beatSeconds - 1) < BeatTracker.tempoStep
        else { return nil }
        let seconds = max(span.firstSeconds, other.firstSeconds)
        let (own, theirs) = (
            (seconds - span.firstSeconds) / span.beatSeconds,
            (seconds - other.firstSeconds) / other.beatSeconds
        )
        let apart = own - theirs
        guard abs(apart - apart.rounded()) < BeatGrid.matchShare else { return nil }
        return span.bars?.starting(atBeat: Int(apart.rounded()))
    }

    /// These spans inside a track `durationSeconds` long: the line through a span's beats can
    /// put its first beat just before the track's start or its last just past its end, and
    /// those beats are dropped. Nil with no span of two beats left.
    package func trimmed(to durationSeconds: Double) -> BeatSpans? {
        var kept: [Span] = []
        for var span in spans {
            while span.count >= 2, span.firstSeconds < 0 {
                span.firstSeconds += span.beatSeconds
                span.count -= 1
                span.bars = span.bars?.starting(atBeat: 1)
            }
            while span.count >= 2, span.lastSeconds > durationSeconds { span.count -= 1 }
            if span.count >= 2, span.firstSeconds >= 0, span.lastSeconds <= durationSeconds {
                kept.append(span)
            }
        }
        return kept.isEmpty ? nil : BeatSpans(spans: kept, confidence: confidence)
    }

    /// Whether every span lies inside a track `durationSeconds` long, at a tempo `BeatGrid`
    /// stores, in time order.
    func fits(durationSeconds: Double) -> Bool {
        let range = BeatGrid.shortestBeat * 0.9...BeatGrid.longestBeat * 1.1
        return spans.allSatisfy {
            $0.count >= 2 && range.contains($0.beatSeconds) && $0.firstSeconds >= 0
                && $0.lastSeconds <= durationSeconds
        } && zip(spans, spans.dropFirst()).allSatisfy { $0.lastSeconds < $1.firstSeconds }
    }
}

extension BeatSpans {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case spans, confidence
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        spans = try container.decode([Span].self, forKey: .spans)
        confidence = try container.decode(Double.self, forKey: .confidence)
        guard !spans.isEmpty, (0...1).contains(confidence) else {
            throw invalidMap(decoder, "beat spans out of range")
        }
    }
}

extension BeatSpans.Span {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case firstSeconds, beatSeconds, count, confidence, bars
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        firstSeconds = try container.decode(Double.self, forKey: .firstSeconds)
        beatSeconds = try container.decode(Double.self, forKey: .beatSeconds)
        count = try container.decode(Int.self, forKey: .count)
        confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        bars = try container.decodeIfPresent(BeatSpans.Bars.self, forKey: .bars)
        guard firstSeconds.isFinite, beatSeconds.isFinite, beatSeconds > 0, count >= 2,
            confidence.map({ (0...1).contains($0) }) ?? true
        else {
            throw invalidMap(decoder, "a beat span out of range")
        }
    }
}

extension BeatSpans {
    /// A span's bars, as `DeepMap.Bars` has them for a grid: read over the whole stretch the
    /// span is a piece of, so a bar and a phrase go on from one span to the next.
    package struct Bars: Sendable, Equatable, Codable {
        /// The bars a phrase's place is counted over, the longest phrase read.
        static let phraseCycle = 32

        var beatsPerBar: Int
        /// The span's beat of its first downbeat.
        var firstDownbeat: Int
        var meterConfidence: Float
        var downbeatConfidence: Float
        var phraseBars: Int
        /// The bar, from the first downbeat, a phrase starts on, under `phraseCycle`.
        var phraseFirstBar: Int
        var phraseConfidence: Float
        var halfTimeFeel: Float

        init(_ bars: DeepMap.Bars) {
            beatsPerBar = bars.beatsPerBar
            firstDownbeat = bars.firstDownbeat
            meterConfidence = bars.meterConfidence
            downbeatConfidence = bars.downbeatConfidence
            phraseBars = bars.phraseBars
            phraseFirstBar = bars.phraseFirstBar
            phraseConfidence = bars.phraseConfidence
            halfTimeFeel = bars.halfTimeFeel
        }

        /// The same bars counted from `beat`, which may be before the first.
        func starting(atBeat beat: Int) -> Bars {
            var moved = self
            let into = beat - firstDownbeat
            let bar = Int((Double(into) / Double(beatsPerBar)).rounded(.up))
            moved.firstDownbeat = firstDownbeat + bar * beatsPerBar - beat
            let phrase = (phraseFirstBar - bar) % Self.phraseCycle
            moved.phraseFirstBar = phrase < 0 ? phrase + Self.phraseCycle : phrase
            return moved
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case beatsPerBar, firstDownbeat, meterConfidence, downbeatConfidence
            case phraseBars, phraseFirstBar, phraseConfidence, halfTimeFeel
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            beatsPerBar = try container.decode(Int.self, forKey: .beatsPerBar)
            firstDownbeat = try container.decode(Int.self, forKey: .firstDownbeat)
            meterConfidence = try container.decode(Float.self, forKey: .meterConfidence)
            downbeatConfidence = try container.decode(Float.self, forKey: .downbeatConfidence)
            phraseBars = try container.decode(Int.self, forKey: .phraseBars)
            phraseFirstBar = try container.decode(Int.self, forKey: .phraseFirstBar)
            phraseConfidence = try container.decode(Float.self, forKey: .phraseConfidence)
            halfTimeFeel = try container.decode(Float.self, forKey: .halfTimeFeel)
            guard BarFinder.meters.contains(beatsPerBar),
                (0..<beatsPerBar).contains(firstDownbeat),
                BarFinder.phraseLengths.contains(phraseBars),
                (0..<Self.phraseCycle).contains(phraseFirstBar),
                [meterConfidence, downbeatConfidence, phraseConfidence, halfTimeFeel]
                    .allSatisfy({ (0...1).contains($0) })
            else { throw invalidMap(decoder, "a beat span's bars out of range") }
        }
    }
}
