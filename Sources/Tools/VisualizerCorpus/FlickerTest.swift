import Foundation

/// Flicker nobody asked for (ADR 0273). A flash is never a fault in itself: the owner wants no
/// unintended strobing or flickering, and an intended flash may come at any rate. Each flash is
/// matched to a cause the director's log names; one with none is a finding, and three or more
/// with none inside a second fail the run.
///
/// A cause covers a flash only when it is near in time and could make a flash that large. An
/// onset (a hit, a shock, a hat's sparkle, an accent) covers one flash, the first after it, and
/// only of its reach: a shock is at one point and a sparkle scattered and small, so each covers
/// a small flash, and a hit covers more the harder the kick. The beat strobe covers a frame-wide flash only on an onset it can take, since it
/// flashes on the beat; it is on nearly all of a hard track, and without that it would excuse
/// every flash there. A cut, a burst, a comet, a planned event, a phrase's event and a move of
/// the director's light cover any flash in their reach of time; a macro-event or a takeover
/// covers its arrival and its leaving, not all it lasts. A look easing in covers none: it eases
/// (rule 4). The beat pump covers a flash just after a beat it lights while it moves the
/// brightness, named last so a flash an event meant is the event's. Uncaused flashes
/// evenly spaced, as on a timer, stay uncaused and are named apart.
enum FlickerTest {
    /// When a cause can cover a flash, in seconds from the cause, and how much of the frame.
    struct Rule {
        var before: Double
        var after: Double
        /// The largest share of the grid's cells it covers, from the cause's detail.
        var reach: (Cause) -> Double
        /// Whether it covers one flash only.
        var once: Bool
    }

    /// A frame before a cause, for the frame the recorder saw it on.
    static let frameSlack = 1.0 / 60
    /// An onset's light rises and falls within this.
    static let onsetSeconds = 0.15
    /// The share of the frame a flash covers to count as the strobe's: a strobe lights it all.
    static let strobeShare = 0.25
    static let shockReach = 0.15
    static let accentReach = 0.3
    /// A hit's reach over its kick's weight.
    static let hitReach = 0.1
    /// The uncaused flashes inside `failSeconds` that fail a run.
    static let failCount = 3
    static let failSeconds = 1.0

    static func rule(_ kind: Cause.Kind) -> Rule? {
        let all: (Cause) -> Double = { _ in 1 }
        switch kind {
        case .camera: return Rule(before: frameSlack, after: 0.25, reach: all, once: false)
        case .burst, .comet: return Rule(before: frameSlack, after: 1.5, reach: all, once: false)
        case .planned: return Rule(before: frameSlack, after: 1.0, reach: all, once: false)
        case .phrase: return Rule(before: frameSlack, after: 0.5, reach: all, once: false)
        case .light: return Rule(before: 0.125, after: onsetSeconds, reach: all, once: false)
        case .macro, .takeover: return Rule(before: 0.25, after: 1.0, reach: all, once: false)
        case .hit:
            return Rule(
                before: frameSlack, after: onsetSeconds,
                reach: { min(hitReach + weight($0), 1) }, once: true)
        case .shock, .sparkle:
            return Rule(
                before: frameSlack, after: onsetSeconds, reach: { _ in shockReach }, once: true)
        case .accent:
            return Rule(
                before: frameSlack, after: onsetSeconds, reach: { _ in accentReach }, once: true)
        case .pump: return Rule(before: frameSlack, after: pumpSeconds, reach: all, once: false)
        case .strobe, .look: return nil
        }
    }

    /// A beat's pump lights the frame on the tick and lets it fall after: the flash of each is
    /// within this of the tick.
    static let pumpSeconds = 0.3
    /// Uncaused flashes this many or more, each the same time after the last within
    /// `timerSlack`, `timerSpacing` apart, are on a timer: still uncaused, and named so.
    static let timerCount = 4
    static let timerSlack = 2.0 / 60
    static let timerSpacing = 0.2...4.0

    /// The last number in a cause's detail: a hit's kick weight, a shock's scale.
    static func weight(_ cause: Cause) -> Double {
        cause.detail.split(separator: " ").last.flatMap { Double($0) } ?? 0
    }

    struct Match: Equatable {
        var flash: Flash
        /// The cause, as `kind detail`; nil for none.
        var cause: String?
    }

    /// Three or more uncaused flashes inside a second, merged where they overlap.
    struct Failure: Equatable {
        var start: Double
        var end: Double
        var count: Int
        var cells: String
    }

    struct Result: Equatable {
        var matches: [Match]
        var failures: [Failure]
        /// The uncaused flashes on a timer.
        var timers: [Flash] = []
        var uncaused: [Flash] { matches.filter { $0.cause == nil }.map(\.flash) }
        /// The flashes the beat pump caused.
        var pumped: [Flash] {
            matches.filter { $0.cause?.hasPrefix(Cause.Kind.pump.rawValue + " ") == true }
                .map(\.flash)
        }
    }

    /// Which of `uncaused`, in time order, are on a timer: `timerCount` or more evenly spaced.
    static func timers(_ uncaused: [Flash]) -> [Flash] {
        let peaks = uncaused.map(\.peak)
        func near(_ seconds: Double) -> Int? {
            peaks.firstIndex { abs($0 - seconds) <= timerSlack }
        }
        var timed = Set<Int>()
        for first in peaks.indices {
            for second in peaks.indices.dropFirst(first + 1) {
                let spacing = peaks[second] - peaks[first]
                if spacing > timerSpacing.upperBound { break }
                guard spacing >= timerSpacing.lowerBound else { continue }
                var chain = [first, second]
                while let next = near(peaks[chain.last!] + spacing), !chain.contains(next) {
                    chain.append(next)
                }
                if chain.count >= timerCount { timed.formUnion(chain) }
            }
        }
        return timed.sorted().map { uncaused[$0] }
    }

    static func run(_ flashes: [Flash], causes: [Cause]) -> Result {
        let strobes = causes.filter { $0.kind == .strobe }
        // A macro-event or a takeover covers its arrival and its leaving, as instants; what
        // flashes while it lasts needs a cause of its own.
        let instants = causes.flatMap { cause -> [Cause] in
            guard cause.kind == .macro || cause.kind == .takeover else { return [cause] }
            var arrives = cause
            var leaves = cause
            arrives.end = cause.start
            leaves.start = cause.end
            return [arrives, leaves]
        }
        let candidates = instants.enumerated().compactMap { index, cause in
            rule(cause.kind).map { (index, cause, $0) }
        }
        var used = Set<Int>()
        var matches: [Match] = []
        for flash in flashes.sorted(by: { $0.peak < $1.peak }) {
            let strobing = strobes.contains { $0.start <= flash.peak && flash.peak <= $0.end }
            var best: (index: Int, cause: Cause, rule: Rule, strobe: Bool)?
            for (index, cause, rule) in candidates
            where !(rule.once && used.contains(index))
                && cause.start - rule.before <= flash.peak && flash.peak <= cause.end + rule.after
            {
                let strobe =
                    strobing && rule.once && ![.shock, .sparkle].contains(cause.kind)
                    && flash.share >= strobeShare
                guard strobe || flash.share <= rule.reach(cause) else { continue }
                // A cause that covers many flashes first, so an onset is kept for the next one;
                // of those the pump last, so an event that meant the flash is named.
                if best == nil || rank(cause, rule) < rank(best!.cause, best!.rule) {
                    best = (index, cause, rule, strobe)
                }
            }
            if let best, best.rule.once { used.insert(best.index) }
            matches.append(
                Match(
                    flash: flash,
                    cause: best.map {
                        ($0.strobe ? "strobe on " : "") + "\($0.cause.kind.rawValue) "
                            + String(format: "%.3f", $0.cause.start)
                            + ($0.cause.detail.isEmpty ? "" : " \($0.cause.detail)")
                    }))
        }
        return Result(
            matches: matches, failures: failures(matches),
            timers: timers(matches.filter { $0.cause == nil }.map(\.flash)))
    }

    /// The order causes are preferred in, lowest first.
    static func rank(_ cause: Cause, _ rule: Rule) -> Int {
        cause.kind == .pump ? 1 : rule.once ? 2 : 0
    }

    static func failures(_ matches: [Match]) -> [Failure] {
        let uncaused = matches.filter { $0.cause == nil }.map(\.flash)
        var failures: [Failure] = []
        var spans: [(first: Int, last: Int)] = []
        var first = 0
        for last in uncaused.indices {
            while uncaused[last].peak - uncaused[first].peak > failSeconds { first += 1 }
            guard last - first + 1 >= failCount else { continue }
            let start = uncaused[first].peak
            if var open = failures.last, open.end >= start {
                open.end = uncaused[last].peak
                open.count = last - spans[spans.count - 1].first + 1
                failures[failures.count - 1] = open
                spans[spans.count - 1].last = last
            } else {
                failures.append(
                    Failure(
                        start: start, end: uncaused[last].peak, count: last - first + 1, cells: ""))
                spans.append((first, last))
            }
        }
        for (index, span) in spans.enumerated() {
            let run = uncaused[span.first...span.last]
            failures[index].cells =
                "columns \(run.map(\.left).min()!)–\(run.map(\.right).max()!), "
                + "rows \(run.map(\.top).min()!)–\(run.map(\.bottom).max()!)"
        }
        return failures
    }

    /// The matches as a tab-separated file: a header line, then a flash a line.
    static func text(_ result: Result) -> String {
        (["peak\tstart\tend\tshare\tswing\tkind\tcells\tcause"]
            + result.matches.map {
                String(
                    format: "%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%@\t%@\t%@", $0.flash.peak,
                    $0.flash.start, $0.flash.end, $0.flash.share, $0.flash.swing,
                    $0.flash.bright ? "light" : "dark", $0.flash.cells, $0.cause ?? "-")
            }).joined(separator: "\n") + "\n"
    }
}
