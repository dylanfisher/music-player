import Analysis
import Choreography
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
        value.map { String(format: "%.1f", $0) } ?? "–"
    }

    /// A Markdown table's line of `cells`.
    static func line(_ cells: [String]) -> String {
        "| " + cells.joined(separator: " | ") + " |\n"
    }

    /// A Markdown table's header from its names separated by `|`, then the rule under them.
    static func header(_ names: String) -> String {
        let names = names.components(separatedBy: "|")
        return line(names) + line(names.map { _ in "-" }).replacingOccurrences(of: " ", with: "")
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
            rhythm(comparisons) + candidates(comparisons) + structure(comparisons)
            + instruments(comparisons) + kinds(comparisons) + cost(comparisons)
        return text
    }

    /// A share of the spans' beats half a beat off the deep grid over this is called off.
    static let offShare = 0.25

    static func candidates(_ comparisons: [MusicComparison]) -> String {
        var text = "### Their beats as a candidate grid\n\n"
        text +=
            "Spans: their beats cut where one line through a span no longer fits every beat "
            + "within \(Int(BeatSpans.spanFitSeconds * 1000)) ms, spans of "
            + "\(BeatSpans.leastSpanBeats) beats or more at a tempo a `BeatGrid` stores. "
            + "Steady: the share of their beats inside a span. Tempo agrees: of the spans' "
            + "seconds inside one of the deep map's tempo spans, the share inside one whose "
            + "tempo is the span's at half, one or double, within "
            + percent(BeatSpans.tempoAgreement) + ". Confidence: steady times tempo "
            + "agrees, 0 at a calm of \(BeatSpans.mostCalm) or more; it passes at "
            + "\(BeatSpans.leastConfidence). Where the deep map has a grid (its bars', or "
            + "the felt one), on beat and half off: of the spans' beats inside it, the share "
            + "within \(Int(MusicComparison.beatTolerance * 1000)) ms of its beats and of the "
            + "points halfway between them. Tempo and steadiness can't tell those apart. "
            + "Kept: of a passing track's spans, those the phase check against the map's low "
            + "peaks keeps, which the map stores: at least \(BeatSpans.leastPeaks) peaks in a "
            + "span, " + percent(BeatSpans.leastOnBeat) + " of them on its beats, and over "
            + "\(BeatSpans.onOverOff) times as many there as halfway between.\n\n"
        text += header(
            "track|calm|their BPM|spans|span BPM|steady|tempo agrees|confidence|passes|on beat|half off|kept"
        )
        for c in comparisons {
            let k = c.candidate
            let tempos = k.spans.map(\.bpm)
            text += line([
                c.id, String(format: "%.2f", k.calm), bpm(c.theirBPM), "\(k.spans.count)",
                tempos.isEmpty
                    ? "–"
                    : String(format: "%.0f–%.0f", tempos.min()!, tempos.max()!),
                percent(k.steadiness), percent(k.agreement),
                String(format: "%.2f", k.confidence), k.passes ? "yes" : "no",
                percent(k.onBeat), percent(k.halfBeatOff),
                k.kept.map { "\($0) of \(k.spans.count)" } ?? "–",
            ])
        }
        func list(_ ids: [String]) -> String {
            ids.isEmpty ? "–" : ids.joined(separator: ", ")
        }
        let without = comparisons.filter { !$0.candidate.hasGrid }
        let with = comparisons.filter(\.candidate.hasGrid)
        let passing = with.filter(\.candidate.passes)
        let checked = comparisons.filter { $0.candidate.kept != nil }
        text +=
            "\nWithout a deep grid, \(without.filter(\.candidate.passes).count) of "
            + "\(without.count) pass: "
            + list(without.filter(\.candidate.passes).map(\.id)) + ". With one, "
            + "\(passing.count) of \(with.count) would pass; of those, over "
            + percent(offShare) + " of the spans' beats half a beat off on: "
            + list(passing.filter { ($0.candidate.halfBeatOff ?? 0) > offShare }.map(\.id))
            + ". The phase check keeps every span on "
            + list(checked.filter { $0.candidate.kept == $0.candidate.spans.count }.map(\.id))
            + ", some on "
            + list(
                checked.filter { (1..<$0.candidate.spans.count).contains($0.candidate.kept!) }
                    .map(\.id))
            + ", none on " + list(checked.filter { $0.candidate.kept == 0 }.map(\.id)) + ".\n\n"
        return text
    }

    static func rhythm(_ comparisons: [MusicComparison]) -> String {
        var text = "### Rhythm against `BeatGrid` and the deep map's bars\n\n"
        text +=
            "Beats hit: their beats within \(Int(MusicComparison.beatTolerance * 1000)) ms of "
            + "the deep map's grid (halved for a ratio of 2); chance: the share beats falling "
            + "anywhere would hit, the tolerance either side over our beat. At a ratio of 1/2 "
            + "their beats fall on every other of ours, so a hit shows only that the beats "
            + "line up, not which of ours is theirs. Lag: the median of theirs less the "
            + "nearest of ours. Bars on a beat: their bars' starts on a beat of that grid; "
            + "downbeat: of those, the share on its downbeat, so it counts only the starts on "
            + "a beat; its chance is one over the beats in our bar. Offset: the beat of our bar "
            + "most of theirs start on.\n\n"
        text += header(
            "track|BeatGrid BPM|deep BPM|their BPM|ratio|beats hit|chance|lag ms|bar ratio|bars on beat|downbeat|chance|offset"
        )
        func ratio(_ value: Double?) -> String {
            value.map { MusicComparison.ratioName($0) ?? String(format: "%.2f", $0) } ?? "–"
        }
        for c in comparisons {
            text += line([
                c.id, bpm(c.ourBPM), bpm(c.deepBPM), bpm(c.theirBPM), ratio(c.ratio),
                percent(c.beatHits), percent(c.beatChance),
                c.beatOffset.map { String(format: "%+.0f", $0 * 1000) } ?? "–",
                ratio(c.barRatio), percent(c.barsOnBeat), percent(c.downbeatAgreement),
                percent(c.downbeatChance), c.commonOffset.map(String.init) ?? "–",
            ])
        }
        func list(_ ids: [String]) -> String {
            ids.isEmpty ? "–" : ids.joined(separator: ", ")
        }
        text +=
            "\nA grid in theirs and no bars in the deep map: "
            + list(comparisons.filter { $0.theirGrid && $0.deepBPM == nil }.map(\.id))
            + ". Bars in the deep map and no grid in theirs: "
            + list(comparisons.filter { !$0.theirGrid && $0.deepBPM != nil }.map(\.id)) + ".\n\n"
        return text
    }

    static func structure(_ comparisons: [MusicComparison]) -> String {
        var text = "### Section boundaries against the deep map's and the owner's marks\n\n"
        text +=
            "A boundary is a section's start after the first. Within a bar: of the deep map's "
            + "bars, 2 s without. The marks are ideas, not ground truth: the counts say how "
            + "many marks each source has a boundary near, not which is right. In brackets, "
            + "the share of the track within a bar of that source's boundaries: the share of "
            + "marks it would have near by chance. Theirs near ours and ours near theirs have, "
            + "in brackets, the count boundaries falling anywhere would reach: the count times "
            + "the share of the track within a bar of the other source's.\n\n"
        text += header(
            "track|bar s|theirs|deep map's|theirs near ours|ours near theirs|marks|near theirs|near ours"
        )
        for c in comparisons {
            text += line([
                c.id, String(format: "%.2f", c.barSeconds), "\(c.theirBoundaries.count)",
                "\(c.ourBoundaries.count)",
                String(
                    format: "%d (%.1f)", c.theirsHit,
                    Double(c.theirBoundaries.count) * c.chanceNearOurs),
                String(
                    format: "%d (%.1f)", c.oursHit,
                    Double(c.ourBoundaries.count) * c.chanceNearTheirs),
                "\(c.marks)",
                "\(c.marksNearTheirs) (\(percent(c.chanceNearTheirs)))",
                "\(c.marksNearOurs) (\(percent(c.chanceNearOurs)))",
            ])
        }
        return text + "\n"
    }

    static func instruments(_ comparisons: [MusicComparison]) -> String {
        var text = "### Instrument activity beside `SoundAnalysis`'s voice\n\n"
        text +=
            "The share of each track's seconds inside an instrument's detected ranges. "
            + "SA voice: `SoundAnalysis`'s share of seconds with any voice label over 0.3; "
            + "SA voice called vocal: of those seconds, the share inside one of Music "
            + "Understanding's vocal ranges; vocal heard as voice: of the seconds inside one, "
            + "the share `SoundAnalysis` hears a voice in.\n\n"
        let names = MusicReading.instrumentOrder
        text += header(
            "track|" + names.joined(separator: "|")
                + "|SA voice|SA voice called vocal|vocal heard as voice")
        for c in comparisons {
            text += line(
                [c.id] + names.map { percent(c.instrumentShares[$0]) }
                    + [
                        percent(c.soundVoiceShare), percent(c.voiceCalledVocal),
                        percent(c.vocalHeardAsVoice),
                    ])
        }
        return text + "\n"
    }

    /// The reading by kind of each track's map (99v0d, ADR 0311) beside the kinds the
    /// manifest expects, which are hints: "yes" where the reading's top kind is among them.
    static func kinds(_ comparisons: [MusicComparison]) -> String {
        var text = "### Reading by kind\n\n"
        text +=
            "`TrackReading` from the map alone, with no tags (the corpus keeps none): its "
            + "mix, the share of the evidence its top kind had, and its sources. Expected: the "
            + "manifest's kinds, a hint from each track's genre, not a bar.\n\n"
        text += header("track|expected|read|top among expected")
        for c in comparisons {
            let expected = c.expectedReading.map(\.rawValue).joined(separator: ", ")
            let among = c.reading.map { reading in
                reading.top.map { c.expectedReading.contains($0) ? "yes" : "no" }
                    ?? TrackReading.general
            }
            text += line([c.id, expected, c.reading?.summary ?? "-", among ?? "-"])
        }
        let read = comparisons.filter { $0.reading != nil }
        let agreed = read.filter { c in c.reading?.top.map(c.expectedReading.contains) == true }
        return text
            + "\nTop kind among the expected on \(agreed.count) of \(read.count) tracks.\n\n"
    }

    static func cost(_ comparisons: [MusicComparison]) -> String {
        var text = "### Cost, and the analyses with no result\n\n"
        text += header("track|length|wall s|CPU s|s/min|CPU/wall|no result")
        for c in comparisons {
            let f = c.facts
            text += line([
                c.id, ReadingReport.clock(f.durationSeconds), String(format: "%.1f", f.wallSeconds),
                String(format: "%.1f", f.cpuSeconds),
                String(
                    format: "%.2f",
                    f.durationSeconds > 0 ? f.wallSeconds / f.durationSeconds * 60 : 0),
                percent(f.wallSeconds > 0 ? f.cpuSeconds / f.wallSeconds : 0),
                c.missing.isEmpty ? "–" : c.missing.joined(separator: ", "),
            ])
        }
        return text
    }
}
