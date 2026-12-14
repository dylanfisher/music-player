import Analysis
import Foundation

/// The score as text, for the corpus's reading sheet (99v0e, ADR 0274): what the score decided
/// for a track, section by section, beside the owner's marks. It lays nothing.
extension SongPlan {
    /// The sheet: the reading, the events with the gestures the budget granted or refused
    /// and the build each prepares from, the fakes, the ending, then a line a section with
    /// its role, its leads, look time, the section it returns to and the marks within it.
    package func scoreSheet(marks: [Double]) -> String {
        var lines = ["read as " + reading.summary, "plan: " + summary]
        for event in events {
            lines.append(
                "\(event.description) at \(Self.clock(event.seconds)), section "
                    + "\(event.section + 1): \(Self.gesture(event.size))"
                    + (event.isDrop ? "; " + Self.build(event) : ""))
        }
        for fake in fakes {
            lines.append("fake \(fake.description) at \(Self.clock(fake.seconds)): fires nothing")
        }
        lines.append("ending: " + Self.describe(score.ending))
        let sections = map.sections
        let sorted = marks.sorted()
        for (index, section) in sections.enumerated() {
            let end = index + 1 < sections.count ? sections[index + 1].startSeconds : .infinity
            let within = sorted.filter { $0 >= section.startSeconds && $0 < end }
            var line = String(
                format: "%2d %@ %@ %.2f: %@", index + 1, Self.clock(score.starts[index]),
                section.kind.rawValue, section.intensity, score.describe(index))
            if let looks = score.looks { line += "; look at " + Self.clock(looks[index]) }
            if let root = score.roots[index] { line += "; returns to \(root + 1)" }
            line +=
                within.isEmpty
                ? "; no marks" : "; marks " + within.map(Self.clock).joined(separator: ", ")
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// "the largest gesture", "a large gesture" or "small, past the budget", by `size`.
    static func gesture(_ size: Float) -> String {
        size >= 1
            ? "the largest gesture"
            : size > Score.leastSize ? "a large gesture" : "small, past the budget"
    }

    /// "built from a cue at 1:45.0", "built up over a breakdown of 16.0 s" or "no build".
    static func build(_ event: Event) -> String {
        if let cue = event.cue { return "built from a cue at " + clock(cue) }
        guard let buildUp = event.buildUp else { return "no build" }
        return String(format: "built up over a %@ of %.1f s", "\(buildUp.kind)", buildUp.seconds)
    }

    static func describe(_ ending: Score.Ending) -> String {
        switch ending {
        case .fade(let from): "a fade from " + clock(from)
        case .lastChord(let at): "a last chord at " + clock(at)
        case .cut: "a cut"
        }
    }

    /// `seconds` as m:ss.s.
    package static func clock(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        return String(format: "%d:%04.1f", minutes, seconds - Double(minutes) * 60)
    }
}
