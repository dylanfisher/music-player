import Foundation

/// The score's outcomes (99v0e, ADR 0312): what became of a planned event when the plan was made
/// again with the deep map, or when the position crossed it, which the log says.
extension SongPlan {
    enum Outcome: Equatable {
        /// Still planned at its time.
        case kept
        /// Still planned, `by` seconds later (or earlier, under 0).
        case nudged(by: Double)
        /// No longer planned: the deep map reads it as a fake, or finds none there.
        case dropped
        /// Crossed while the director was idle, so it fired nothing; it doesn't fire later.
        case skipped
    }

    /// The events of `old` still ahead of where it played and not fired, each with what
    /// became of it in this plan, by its section's start: the sections of a plan made again
    /// can be other sections than the first part's.
    func outcomes(from old: SongPlan) -> [(event: Event, outcome: Outcome)] {
        let reached = old.reached ?? -.infinity
        return old.events.filter { event in
            event.seconds > reached && !old.firedBefore.contains(old.start(of: event))
        }.map { event in
            let start = old.start(of: event)
            guard let now = events.first(where: { self.start(of: $0) == start }) else {
                return (event, .dropped)
            }
            let by = now.seconds - event.seconds
            return (event, abs(by) < Self.sameSeconds ? .kept : .nudged(by: by))
        }
    }

    /// The times within which an event made again is the same.
    static let sameSeconds = 0.001

    /// The start of `event`'s section, which keys it, or a found drop's own time.
    func start(of event: Event) -> Double {
        event.found == nil ? map.sections[event.section].startSeconds : event.seconds
    }

    /// "drop #2 nudged 0.45 s later", for the log; nil for one kept.
    static func describe(_ event: Event, _ outcome: Outcome) -> String? {
        switch outcome {
        case .kept: nil
        case .nudged(let by):
            String(
                format: "%@ nudged %.2f s %@", event.description, abs(by),
                by > 0 ? "later" : "earlier")
        case .dropped: "\(event.description) dropped"
        case .skipped: "\(event.description) skipped, idle"
        }
    }

    /// "drop #2 nudged 0.45 s later, drop #3 dropped, 1 kept", for the log; nil with none.
    static func summary(_ outcomes: [(event: Event, outcome: Outcome)]) -> String? {
        guard !outcomes.isEmpty else { return nil }
        let kept = outcomes.filter { $0.outcome == .kept }.count
        let changed = outcomes.compactMap { describe($0.event, $0.outcome) }
        return (changed + (kept > 0 ? ["\(kept) kept"] : [])).joined(separator: ", ")
    }
}
