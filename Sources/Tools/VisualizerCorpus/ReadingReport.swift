import Foundation

/// A track's map and plan against the owner's marks (ADR 0274): the share of marks with a
/// boundary or an event within a bar, and the boundaries and big gestures with no mark that
/// near. A mark is where the owner heard the music change, so a mark nothing is near is a
/// change the map missed, and a boundary or gesture no mark is near is one the owner didn't
/// hear.
struct ReadingReport: Equatable {
    /// A time something happened, with what it was.
    struct Moment: Equatable {
        var seconds: Double
        var label: String
    }

    var marks: [Double]
    var barSeconds: Double
    /// The marks with a boundary or event within a bar.
    var heard: [Double]
    /// The boundaries, events and gestures within a bar of no mark.
    var unmarkedBoundaries: [Double]
    var unmarkedGestures: [Moment]

    var heardShare: Double? { marks.isEmpty ? nil : Double(heard.count) / Double(marks.count) }
    /// The marks with nothing near: changes the owner heard that the map and plan missed.
    var missed: [Double] { marks.filter { !heard.contains($0) } }

    /// The director's causes that count as big gestures: a burst, a comet, a takeover or
    /// macro-event's start, or an event the cues found or the plan placed.
    static let gestureKinds: Set<Cause.Kind> = [.burst, .comet, .takeover, .macro, .planned]

    /// `marks` against the map's section `boundaries`, its `events` (drops, peak stretches and
    /// the like, which count as near for a mark but are reported for no mark), and the
    /// director's big `gestures`, a mark near one within `barSeconds`.
    static func make(
        marks: [Double], boundaries: [Double], events: [Moment], gestures: [Moment],
        barSeconds: Double
    ) -> ReadingReport {
        let near = boundaries + events.map(\.seconds) + gestures.map(\.seconds)
        func within(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= barSeconds }
        let marks = marks.sorted()
        return ReadingReport(
            marks: marks, barSeconds: barSeconds,
            heard: marks.filter { mark in near.contains { within($0, mark) } },
            unmarkedBoundaries: boundaries.filter { b in !marks.contains { within($0, b) } },
            unmarkedGestures: gestures.filter { g in !marks.contains { within($0, g.seconds) } })
    }

    /// The report of `track`: its map's boundaries and events, and its run's big gestures.
    static func make(_ track: ReadingTrack) -> ReadingReport {
        make(
            marks: track.marks, boundaries: track.boundaries, events: events(track),
            gestures: gestures(track.run.causes), barSeconds: track.barSeconds)
    }

    /// The map's events: each peak stretch's start and each rest before a drop.
    static func events(_ track: ReadingTrack) -> [Moment] {
        var events = (track.extras.peakStretches ?? []).map {
            Moment(seconds: $0.startSeconds, label: "peak stretch")
        }
        for (section, extra) in zip(track.map?.sections ?? [], track.extras.sections ?? []) {
            if let rest = extra.preDropRestSeconds {
                events.append(
                    Moment(seconds: section.startSeconds - rest, label: "rest before drop"))
            }
        }
        return events.sorted { $0.seconds < $1.seconds }
    }

    /// The big gestures among `causes`, at their starts.
    static func gestures(_ causes: [Cause]) -> [Moment] {
        causes.filter { gestureKinds.contains($0.kind) }.map {
            Moment(
                seconds: $0.start,
                label: $0.detail.isEmpty ? $0.kind.rawValue : "\($0.kind.rawValue) \($0.detail)")
        }
    }

    /// The report as lines of text, times as minutes and seconds.
    var text: String {
        guard let share = heardShare else {
            return "no marks yet: \(unmarkedBoundaries.count) boundaries and "
                + "\(unmarkedGestures.count) big gestures unmarked\n"
        }
        var lines = [
            String(
                format: "%d marks, %d (%.0f%%) with a boundary or event within a bar (%.2f s)",
                marks.count, heard.count, 100 * share, barSeconds)
        ]
        lines.append("marks with nothing near: " + list(missed))
        lines.append("boundaries with no mark near: " + list(unmarkedBoundaries))
        lines.append(
            "big gestures with no mark near: "
                + (unmarkedGestures.isEmpty
                    ? "(none)"
                    : unmarkedGestures.map { "\(Self.clock($0.seconds)) \($0.label)" }.joined(
                        separator: ", ")))
        return lines.joined(separator: "\n") + "\n"
    }

    private func list(_ times: [Double]) -> String {
        times.isEmpty ? "(none)" : times.map(Self.clock).joined(separator: ", ")
    }

    /// `seconds` as m:ss.s.
    static func clock(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        return String(format: "%d:%04.1f", minutes, seconds - Double(minutes) * 60)
    }
}
