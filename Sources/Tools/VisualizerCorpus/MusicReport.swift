import Foundation

/// The Music Understanding section of `understanding.md` (99v0c2, ADR 0274): per track, its
/// rhythm against the deep map's, its boundaries against the deep map's and the owner's marks,
/// its instruments beside `SoundAnalysis`'s voice, and its cost. The section replaces only
/// itself in the report, so the `SoundAnalysis` section and what was added to it by hand stay.
enum MusicReport {
    static let heading = "## Music Understanding"

    /// Where the section is in `lines`: from its heading to the next heading of its level.
    private static func bounds(in lines: [String]) -> Range<Int>? {
        guard let start = lines.firstIndex(where: { $0.hasPrefix(heading) }) else { return nil }
        return start..<(lines[(start + 1)...].firstIndex { $0.hasPrefix("## ") } ?? lines.endIndex)
    }

    /// The Music Understanding section of `text`, ending in one line break; nil without one.
    static func extract(from text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let bounds = bounds(in: lines) else { return nil }
        return lines[bounds].joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    /// `text` with its Music Understanding section replaced by `section`, or `section` added at
    /// its end after a blank line.
    static func merge(_ section: String, into text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        let body = section.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        guard let bounds = bounds(in: lines) else {
            let kept = text.trimmingCharacters(in: .newlines)
            return (kept.isEmpty ? "" : kept + "\n\n") + body.joined(separator: "\n") + "\n"
        }
        let last = bounds.upperBound == lines.endIndex
        lines.replaceSubrange(bounds, with: body + (last ? [] : [""]))
        return lines.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    private static func percent(_ share: Double?) -> String {
        share.map { String(format: "%.0f%%", $0 * 100) } ?? "–"
    }

    private static func bpm(_ value: Double?) -> String {
        value.map { String(format: "%.1f", $0) } ?? "none"
    }

    /// The section for `comparisons`, and the tracks asked for that have no results.
    static func section(_ comparisons: [MusicComparison], missing: [String], commit: String)
        -> String
    {
        var text = "\(heading): `MusicUnderstandingSession.analyze()`, every analysis\n\n"
        let music = comparisons.reduce(0) { $0 + $1.durationSeconds }
        let wall = comparisons.reduce(0) { $0 + $1.facts.wallSeconds }
        let cpu = comparisons.reduce(0) { $0 + $1.facts.cpuSeconds }
        let machines = Set(comparisons.map { "\($0.facts.machine), \($0.facts.system)" })
        text +=
            "Compared at commit \(commit): \(comparisons.count) tracks, "
            + "\(ReadingReport.clock(music)) of music, run on "
            + machines.sorted().joined(separator: "; ") + ".\n"
        if !missing.isEmpty {
            text += "No results for: " + missing.joined(separator: ", ") + ".\n"
        }
        text += String(
            format:
                "\nAnalysis %.1f s of wall clock over all tracks, one at a time, %.2f s per minute of audio; %.1f s of the process's CPU time, %.0f%% of the wall clock.\n\n",
            wall, music > 0 ? wall / music * 60 : 0, cpu, wall > 0 ? cpu / wall * 100 : 0)
        text +=
            rhythm(comparisons) + structure(comparisons) + instruments(comparisons)
            + cost(comparisons)
        return text
    }

    static func rhythm(_ comparisons: [MusicComparison]) -> String {
        var text = "### Rhythm against `BeatGrid` and the deep map's bars\n\n"
        text +=
            "Beats hit: their beats within \(Int(MusicComparison.beatTolerance * 1000)) ms of "
            + "the deep map's grid (halved for a ratio of 2); lag: the median of theirs less "
            + "the nearest of ours. Bars on a beat: their bars' starts "
            + "on a beat of that grid; downbeat: of those, on its downbeat; offset: the beat of "
            + "our bar most of theirs start on.\n\n"
        text +=
            "| track | BeatGrid BPM | deep BPM | their BPM | ratio | beats hit | lag ms | bar ratio | bars on beat | downbeat | offset |\n"
            + "|---|---|---|---|---|---|---|---|---|---|---|\n"
        for c in comparisons {
            let ratio = c.ratio.map { MusicComparison.ratioName($0) ?? String(format: "%.2f", $0) }
            let barRatio = c.barRatio.map {
                MusicComparison.ratioName($0) ?? String(format: "%.2f", $0)
            }
            text +=
                "| \(c.id) | \(bpm(c.ourBPM)) | \(bpm(c.deepBPM)) | \(bpm(c.theirBPM)) | "
                + "\(ratio ?? "–") | \(percent(c.beatHits)) | "
                + (c.beatOffset.map { String(format: "%+.0f", $0 * 1000) } ?? "–")
                + " | \(barRatio ?? "–") | "
                + "\(percent(c.barsOnBeat)) | \(percent(c.downbeatAgreement)) | "
                + "\(c.commonOffset.map(String.init) ?? "–") |\n"
        }
        let onlyTheirs = comparisons.filter { $0.theirGrid && $0.deepBPM == nil }.map(\.id)
        let onlyOurs = comparisons.filter { !$0.theirGrid && $0.deepBPM != nil }.map(\.id)
        text +=
            "\nA grid in theirs and no bars in the deep map: "
            + (onlyTheirs.isEmpty ? "none" : onlyTheirs.joined(separator: ", "))
            + ". Bars in the deep map and no grid in theirs: "
            + (onlyOurs.isEmpty ? "none" : onlyOurs.joined(separator: ", ")) + ".\n\n"
        return text
    }

    static func structure(_ comparisons: [MusicComparison]) -> String {
        var text = "### Section boundaries against the deep map's and the owner's marks\n\n"
        text +=
            "A boundary is a section's start after the first. Within a bar: of the deep map's "
            + "bars, 2 s without. The marks are ideas, not ground truth: the counts say how "
            + "many marks each source has a boundary near, not which is right. In brackets, "
            + "the share of the track within a bar of that source's boundaries: the share of "
            + "marks it would have near by chance.\n\n"
        text +=
            "| track | bar s | theirs | deep map's | theirs near ours | ours near theirs | marks | near theirs | near ours |\n"
            + "|---|---|---|---|---|---|---|---|---|\n"
        for c in comparisons {
            text +=
                "| \(c.id) | " + String(format: "%.2f", c.barSeconds)
                + " | \(c.theirBoundaries.count) | \(c.ourBoundaries.count) | "
                + "\(c.theirsHit) | \(c.oursHit) | \(c.marks) | "
                + "\(c.marksNearTheirs) (\(percent(c.chanceNearTheirs))) | "
                + "\(c.marksNearOurs) (\(percent(c.chanceNearOurs))) |\n"
        }
        return text + "\n"
    }

    static func instruments(_ comparisons: [MusicComparison]) -> String {
        var text = "### Instrument activity beside `SoundAnalysis`'s voice\n\n"
        text +=
            "The share of each track's seconds inside an instrument's detected ranges. "
            + "SA voice: `SoundAnalysis`'s share of seconds with any voice label over 0.3; "
            + "in MU vocal: of those seconds, the share inside a vocal range.\n\n"
        let names = MusicReading.instrumentOrder
        text +=
            "| track | " + names.joined(separator: " | ") + " | SA voice | in MU vocal |\n|---|"
            + String(repeating: "---|", count: names.count + 2) + "\n"
        for c in comparisons {
            text +=
                "| \(c.id) | "
                + names.map { percent(c.instrumentShares[$0]) }.joined(separator: " | ")
                + " | \(percent(c.soundVoiceShare)) | \(percent(c.bothVoiceShare)) |\n"
        }
        return text + "\n"
    }

    static func cost(_ comparisons: [MusicComparison]) -> String {
        var text =
            "### Cost, and the analyses with no result\n\n"
            + "| track | length | wall s | CPU s | s/min | CPU/wall | no result |\n"
        text += "|---|---|---|---|---|---|---|\n"
        for c in comparisons {
            let f = c.facts
            text +=
                "| \(c.id) | \(ReadingReport.clock(f.durationSeconds)) | "
                + String(
                    format: "%.1f | %.1f | %.2f | %.0f%% | ", f.wallSeconds, f.cpuSeconds,
                    f.durationSeconds > 0 ? f.wallSeconds / f.durationSeconds * 60 : 0,
                    f.wallSeconds > 0 ? f.cpuSeconds / f.wallSeconds * 100 : 0)
                + (c.missing.isEmpty ? "–" : c.missing.joined(separator: ", ")) + " |\n"
        }
        return text
    }
}
