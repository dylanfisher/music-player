import Analysis
import Choreography
import Foundation

/// Whether the picture answers each drum hit (plan item 10): a hit reads if the motion curve m(t)
/// peaks just after it, well over the quiet around it. Judged per kind against as many random
/// times as the null, so it can't be won by making everything pulse; a band and an alarm, as
/// `PictureFollowsMusic` is, never a target.
struct HitResponse {
    enum Kind: String, CaseIterable {
        case kick, snare, hat
    }

    /// The seconds from the hit it reads in, and the ones the peak is looked for in, a little
    /// past them: a picture later than its sound by more than about 75 ms, plus a display
    /// frame, is seen late. A caller may widen `onTime` to see an answer that builds over
    /// frames, as a force does (ADR 0296); the figures in the corpus run keep it.
    static let onTime = -0.03...0.1
    static func search(_ onTime: ClosedRange<Double>) -> ClosedRange<Double> {
        onTime.lowerBound...(onTime.upperBound + 0.02)
    }
    /// The quiet a hit's peak is measured against, before the hit and after its answer.
    static let quiet = [-0.4 ... -0.1, 0.3...0.6]
    /// A hit reads with its peak this many times the quiet's median.
    static let readsOver: Float = 1.5
    /// The null's seed, so a run's figure repeats.
    static let nullSeed: UInt32 = 10

    /// The picture's answer to one hit.
    struct Answer: Equatable {
        var seconds: Double
        /// The peak of m in `search` over the quiet's median.
        var response: Float
        /// The peak's seconds after the hit.
        var lag: Double
        var reads: Bool
    }

    /// The figure of one kind's hits.
    struct Figure: Equatable {
        var hits: Int
        var reads: Double
        var medianResponse: Float
        /// The median lag of the hits that read, nil for none.
        var medianLag: Double?
        /// The share of as many random times that read.
        var nullReads: Double
    }

    /// The answer to a hit at `seconds` in `motion`, whose entry `i` is the frame at
    /// `(i + 1) / framesPerSecond`, as `MotionCurve` adds them; nil when its windows run off the
    /// curve. A hit reads with its peak within `onTime`.
    static func answer(
        at seconds: Double, motion: [Float], framesPerSecond: Double,
        onTime: ClosedRange<Double> = onTime
    ) -> Answer? {
        func frames(_ span: ClosedRange<Double>) -> ClosedRange<Int>? {
            let low = Int(((seconds + span.lowerBound) * framesPerSecond).rounded(.up)) - 1
            let high = Int(((seconds + span.upperBound) * framesPerSecond).rounded(.down)) - 1
            guard low >= 0, high < motion.count, low <= high else { return nil }
            return low...high
        }
        guard let searched = frames(search(onTime)) else { return nil }
        var quietValues: [Float] = []
        for span in quiet {
            guard let range = frames(span) else { return nil }
            quietValues += motion[range]
        }
        let peak = searched.max { motion[$0] < motion[$1] }!
        let median = MotionCurve.median(quietValues)
        let response = motion[peak] > 0 ? motion[peak] / max(median, 1e-9) : 0
        let lag = Double(peak + 1) / framesPerSecond - seconds
        return Answer(
            seconds: seconds, response: response, lag: lag,
            reads: response >= readsOver && lag >= onTime.lowerBound - 1e-9
                && lag <= onTime.upperBound + 1e-9)
    }

    /// The answers to `hits` that fit on the curve.
    static func answers(
        _ hits: [Double], motion: [Float], framesPerSecond: Double,
        onTime: ClosedRange<Double> = onTime
    ) -> [Answer] {
        hits.compactMap {
            answer(at: $0, motion: motion, framesPerSecond: framesPerSecond, onTime: onTime)
        }
    }

    /// The figure of `hits` in `motion`, the null as many random times between the first hit
    /// that fits on the curve and the last, each read within `onTime`.
    static func figure(
        _ hits: [Double], motion: [Float], framesPerSecond: Double,
        onTime: ClosedRange<Double> = onTime
    ) -> Figure {
        figure(of: hits) {
            answers($0, motion: motion, framesPerSecond: framesPerSecond, onTime: onTime)
        }
    }

    /// The figure of the answers `answered` gives `hits`, the null the answers it gives as
    /// many random times between the first hit answered and the last.
    static func figure(of hits: [Double], answered: ([Double]) -> [Answer]) -> Figure {
        let answers = answered(hits)
        var random = SeededRandom(seed: nullSeed)
        let fitted = answers.map(\.seconds)
        let span = (fitted.min() ?? 0)...(fitted.max() ?? 0)
        let null = answers.indices.map { _ in
            span.lowerBound + Double(random.next()) * (span.upperBound - span.lowerBound)
        }
        let nullAnswers = answered(null)
        func share(_ of: [Answer]) -> Double {
            of.isEmpty ? 0 : Double(of.filter(\.reads).count) / Double(of.count)
        }
        let lags = answers.filter(\.reads).map(\.lag).sorted()
        return Figure(
            hits: answers.count, reads: share(answers),
            medianResponse: MotionCurve.median(answers.map(\.response)),
            medianLag: lags.isEmpty ? nil : lags[lags.count / 2], nullReads: share(nullAnswers))
    }

    /// A force builds over frames and peaks 150 to 250 ms after its hit, past `onTime`; a wide
    /// window credits it to whatever hit came just before its peak, a hat after a snare. The
    /// own read (ADR 0328) asks the cause instead: a hit reads as its own if m's peak within
    /// `ownOnTime` is `readsOver` times the peak in the same frames of a run with that kind's
    /// answer off, so what the other kinds' answers do shows in both runs and cancels.
    static let ownOnTime = -0.03...0.25

    /// A hit's own answer at `seconds`: the peak of `motion` in `ownOnTime` over the peak of
    /// `without`, the same run with the kind's answer off, in the same frames; nil when the
    /// window runs off either curve.
    static func ownAnswer(
        at seconds: Double, motion: [Float], without: [Float], framesPerSecond: Double
    ) -> Answer? {
        let low = Int(((seconds + ownOnTime.lowerBound) * framesPerSecond).rounded(.up)) - 1
        let high = Int(((seconds + ownOnTime.upperBound) * framesPerSecond).rounded(.down)) - 1
        guard low >= 0, high < min(motion.count, without.count), low <= high else { return nil }
        let peak = (low...high).max { motion[$0] < motion[$1] }!
        let base = without[low...high].max()!
        let response = motion[peak] > 0 ? motion[peak] / max(base, 1e-9) : 0
        return Answer(
            seconds: seconds, response: response,
            lag: Double(peak + 1) / framesPerSecond - seconds, reads: response >= readsOver)
    }

    /// The own figure of `hits` (`ownAnswer`), the null as many random times between the first
    /// hit and the last read the same way: how often the kind's answer lifts m on its own at
    /// any moment.
    static func ownFigure(
        _ hits: [Double], motion: [Float], without: [Float], framesPerSecond: Double
    ) -> Figure {
        figure(of: hits) {
            $0.compactMap {
                ownAnswer(
                    at: $0, motion: motion, without: without, framesPerSecond: framesPerSecond)
            }
        }
    }

    /// The hits of each kind the trackers heard at `DrumReading.heard` or more, at the seconds
    /// they sounded: the hop's less the drums' `lagSeconds` and the kind's lateness.
    static func hits(_ hops: [TrackerHop], lagSeconds: Double) -> [Kind: [Double]] {
        var hits: [Kind: [Double]] = [:]
        for hop in hops {
            let drums = hop.drums
            let at = hop.seconds - lagSeconds
            if drums.kickConfidence >= DrumReading.heard { hits[.kick, default: []].append(at) }
            if drums.snareConfidence >= DrumReading.heard {
                hits[.snare, default: []].append(at - Double(drums.snareLateSeconds))
            }
            if drums.hatConfidence >= DrumReading.heard {
                hits[.hat, default: []].append(at - Double(drums.hatLateSeconds))
            }
        }
        return hits
    }

    /// The figure of each kind as a table, a line a kind.
    static func text(_ figures: [(Kind, Figure)]) -> String {
        var text = "kind   hits  reads  null  median response  median lag (ms)\n"
        for (kind, figure) in figures {
            text += String(
                format: "%@ %4d  %5.2f  %4.2f  %15.2f  %@\n",
                kind.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0), figure.hits,
                figure.reads, figure.nullReads, figure.medianResponse,
                figure.medianLag.map { String(format: "%+.0f", $0 * 1000) } ?? "-")
        }
        return text
    }
}
