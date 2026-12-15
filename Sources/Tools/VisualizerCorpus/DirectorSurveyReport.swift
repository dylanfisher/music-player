import Choreography
import Foundation

/// The director's survey as Markdown (99v-a), in `director-survey.md`: per kind of moment
/// what answers it, the camera at the drops, the looks against the phrases, how much of what
/// the director does lands near a moment at all, neighbouring drops' answers, each drop on the
/// tracks `listed`, and each track's map.
enum DirectorSurveyReport {
    /// The moves whose share of a kind's moments is shown, after the zoom and the takeover.
    static let shownMoves = 8
    /// The phrases counted against the looks: where the meter is this sure.
    static let sureMeter: Float = 0.5

    static func text(_ tracks: [DirectorSurvey.Track], commit: String, listed: [String]) -> String {
        var out = "# The director at the track's structure (99v-a survey)\n\n"
        out += "Commit \(commit), \(tracks.count) tracks, "
        out += String(format: "%.0f min of music. ", tracks.reduce(0) { $0 + $1.seconds } / 60)
        out += """
            A moment is answered by the moves from \(DirectorSurvey.leadBeats) beat before it \
            to a bar after it, the background left out: \
            \(SurveyMove.background.sorted().joined(separator: ", ")). \
            Beats are the bars' grid's, at the track's tempo (175 on drum and bass, twice the \
            felt grid the director counts). The camera's distance is framed as the renderer \
            frames it, before the floor, which needs the GPU.\n\n
            """
        out += kinds(tracks) + camera(tracks) + looks(tracks) + grid(tracks) + neighbours(tracks)
        out += moves(tracks) + patterns(tracks)
        out += drops(tracks, listed: listed) + maps(tracks)
        return out
    }

    static func share(_ part: Int, _ whole: Int) -> String {
        whole == 0 ? "-" : String(format: "%.0f%%", 100 * Double(part) / Double(whole))
    }

    static func median(_ values: [Double]) -> Double? {
        let sorted = values.sorted()
        return sorted.isEmpty ? nil : sorted[sorted.count / 2]
    }

    static func format(_ value: Double?, _ pattern: String = "%.2f") -> String {
        value.map { String(format: pattern, $0) } ?? "-"
    }

    /// Per kind of moment: how many, answered at all, by a zoom, a takeover, a burst, a change
    /// of look, nothing, the first answer's lag, and the moves most often among the answers.
    static func kinds(_ tracks: [DirectorSurvey.Track]) -> String {
        var out = "## What answers each kind of moment\n\n"
        out +=
            "| moment | n | any | zoom in | takeover | burst | look | nothing | lag s | lag beats |\n"
        out += "|---|---|---|---|---|---|---|---|---|---|\n"
        var common = ""
        for kind in SurveyMoment.Kind.allCases {
            let answers = tracks.flatMap { track in
                track.answers.filter { $0.moment.kind == kind }.map { (track, $0) }
            }
            guard !answers.isEmpty else { continue }
            func with(_ test: (String) -> Bool) -> Int {
                answers.filter { $0.1.answers.contains { test($0.name) } }.count
            }
            let lags = answers.compactMap { pair in
                pair.1.answers.first.map {
                    ($0.seconds - pair.1.moment.seconds, pair.0.beatSeconds)
                }
            }
            let any = answers.filter { !$0.1.answers.isEmpty }.count
            out += "| \(kind.rawValue) | \(answers.count) | \(share(any, answers.count)) "
            out += "| \(share(with { $0 == SurveyMove.zoomIn }, answers.count)) "
            out += "| \(share(with { $0 == SurveyMove.takeover }, answers.count)) "
            out += "| \(share(with { $0.hasPrefix(SurveyMove.burstPrefix) }, answers.count)) "
            out += "| \(share(with { $0.hasPrefix(SurveyMove.lookPrefix) }, answers.count)) "
            out += "| \(share(answers.count - any, answers.count)) "
            out +=
                "| \(format(median(lags.map(\.0)))) | \(format(median(lags.map { $0.0 / $0.1 }), "%.1f")) |\n"
            var counts: [String: Int] = [:]
            for pair in answers { for name in pair.1.signature { counts[name, default: 0] += 1 } }
            let top = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
                .prefix(shownMoves)
            common +=
                "- **\(kind.rawValue)**: "
                + top.map { "\($0.key) \(share($0.value, answers.count))" }.joined(separator: ", ")
                + "\n"
        }
        return out + "\nThe moves among the answers, by the share of moments they answer:\n\n"
            + common + "\n"
    }

    /// The camera at the drops: the least distance over two bars against the bar before,
    /// how fast it fell, how long it stayed deep in, the spread and the kick.
    static func camera(_ tracks: [DirectorSurvey.Track]) -> String {
        var out = "## The camera at the drops\n\n"
        out +=
            "| drops | n | least / before (median) | under 0.6 | to least s | deep s (median) | deep s (most) | fastest stops/s | spread before → after | takeover after | kick before → after |\n"
        out += "|---|---|---|---|---|---|---|---|---|---|---|\n"
        let drops = tracks.flatMap { $0.answers.filter { $0.moment.kind == .drop } }
        for (label, set) in [
            ("all", drops),
            ("with a takeover", drops.filter { $0.signature.contains(SurveyMove.takeover) }),
            ("without", drops.filter { !$0.signature.contains(SurveyMove.takeover) }),
        ] where !set.isEmpty {
            let cameras = set.map(\.camera)
            func m(_ value: (DirectorSurvey.Camera) -> Double) -> String {
                format(median(cameras.map(value)))
            }
            out += "| \(label) | \(set.count) | \(m { Double($0.ratio) }) "
            out +=
                "| \(share(cameras.filter { $0.ratio < DirectorSurvey.deepIn }.count, set.count)) "
            out += "| \(m(\.toLeast)) | \(m(\.deepSeconds)) "
            out += "| \(format(cameras.map(\.deepSeconds).max())) | \(m { Double($0.fastest) }) "
            out += "| \(m { Double($0.spreadBefore) }) → \(m { Double($0.spreadAfter) }) "
            out += "| \(m { Double($0.takeoverAfter) }) "
            out += "| \(m { Double($0.kickBefore) }) → \(m { Double($0.kickAfter) }) |\n"
        }
        return out + "\n"
    }

    /// The changes of look against the nearest 8- or 16-bar phrase where the meter is sure,
    /// and against the nearest section or letter change, by the look's reason.
    static func looks(_ tracks: [DirectorSurvey.Track]) -> String {
        var out = "## Changes of look against the phrases and sections\n\n"
        out +=
            "Phrases only on tracks whose meter is sure from \(sureMeter); a bar is the track's.\n\n"
        out +=
            "| reason | n | phrase ≤ ½ beat | ≤ 1 beat | ≤ 1 bar | section ≤ 1 beat | ≤ 1 bar |\n"
        out += "|---|---|---|---|---|---|---|\n"
        var rows: [String: [(phrase: Double?, section: Double, bar: Double)]] = [:]
        for track in tracks {
            let phrases = track.moments.filter {
                ($0.kind == .phrase8 || $0.kind == .phrase16) && $0.confidence >= sureMeter
            }
            let sections = track.moments.filter { $0.kind == .section || $0.kind == .letter }
            for move in track.moves where move.name.hasPrefix(SurveyMove.lookPrefix) {
                func off(_ set: [SurveyMoment]) -> Double? {
                    set.map { abs($0.seconds - move.seconds) / track.beatSeconds }.min()
                }
                let row = (off(phrases), off(sections) ?? .infinity, Double(track.barBeats))
                rows[move.name, default: []].append(row)
                rows["every look", default: []].append(row)
            }
        }
        for (name, set) in rows.sorted(by: { $0.value.count > $1.value.count }) {
            let phrased = set.compactMap { row in row.phrase.map { ($0, row.bar) } }
            func near(_ limit: (Double) -> Double) -> String {
                share(phrased.filter { $0.0 <= limit($0.1) }.count, phrased.count)
            }
            out += "| \(name) | \(set.count) | \(near { _ in 0.5 }) | \(near { _ in 1 }) "
            out += "| \(near { $0 }) | \(share(set.filter { $0.section <= 1 }.count, set.count)) "
            out += "| \(share(set.filter { $0.section <= $0.bar }.count, set.count)) |\n"
        }
        return out + "\n"
    }

    /// Each kind of move and how near it falls to any moment of the structure, and to a
    /// drop, section, letter change or 16-bar phrase.
    static func grid(_ tracks: [DirectorSurvey.Track]) -> String {
        var out = "## How much of what the director does lands on the structure\n\n"
        out +=
            "The nearest moment of any kind (8-bar phrases included), then of the larger ones.\n\n"
        out +=
            "| move | n | any ≤ ½ beat | ≤ 1 beat | ≤ 1 bar | large ≤ 1 beat | ≤ 1 bar | median beats to any |\n"
        out += "|---|---|---|---|---|---|---|---|\n"
        let large: Set<SurveyMoment.Kind> = [.drop, .section, .letter, .phrase16, .fakeDrop, .stop]
        var rows: [String: [(any: Double, large: Double, bar: Double)]] = [:]
        for track in tracks {
            let big = track.moments.filter { large.contains($0.kind) }
            for near in track.nearest {
                let toLarge =
                    big.map { abs($0.seconds - near.move.seconds) / track.beatSeconds }.min()
                    ?? .infinity
                rows[near.move.name, default: []].append(
                    (abs(near.beats), toLarge, Double(track.barBeats)))
            }
        }
        for (name, set) in rows.sorted(by: { $0.value.count > $1.value.count }) {
            func within(_ value: (Double, Double, Double) -> Bool) -> String {
                share(set.filter { value($0.any, $0.large, $0.bar) }.count, set.count)
            }
            out += "| \(name) | \(set.count) | \(within { a, _, _ in a <= 0.5 }) "
            out += "| \(within { a, _, _ in a <= 1 }) | \(within { a, _, b in a <= b }) "
            out += "| \(within { _, l, _ in l <= 1 }) | \(within { _, l, b in l <= b }) "
            out += "| \(format(median(set.map(\.any)), "%.1f")) |\n"
        }
        return out + "\n"
    }

    /// How often two drops in a row on a track got the same answer, or both a zoom.
    static func neighbours(_ tracks: [DirectorSurvey.Track]) -> String {
        var pairs = 0
        var same = 0
        var zooms = 0
        var takeovers = 0
        var silent = 0
        for track in tracks {
            let drops = track.answers.filter { $0.moment.kind == .drop }
            for (a, b) in zip(drops, drops.dropFirst()) {
                pairs += 1
                if a.signature == b.signature { same += 1 }
                if a.signature.isEmpty && b.signature.isEmpty { silent += 1 }
                func both(_ name: String) -> Bool {
                    a.signature.contains(name) && b.signature.contains(name)
                }
                if both(SurveyMove.zoomIn) { zooms += 1 }
                if both(SurveyMove.takeover) { takeovers += 1 }
            }
        }
        return """
            ## Neighbouring drops

            \(pairs) pairs of neighbouring drops: the same answer \(share(same, pairs)) \
            (both nothing \(share(silent, pairs))), both a zoom in \(share(zooms, pairs)), \
            both a takeover \(share(takeovers, pairs)).\n\n
            """
    }

    /// A drop's move, from its answers, nil for none.
    static func move(_ drop: DirectorSurvey.Answer) -> String? {
        drop.answers.first { $0.name.hasPrefix(SurveyMove.dropMovePrefix) }.map {
            String($0.name.dropFirst(SurveyMove.dropMovePrefix.count))
        }
    }

    /// The share of the drops each move answers, and how often two drops in a row on a track
    /// got the same one.
    static func moves(_ tracks: [DirectorSurvey.Track]) -> String {
        let drops = tracks.map { $0.answers.filter { $0.moment.kind == .drop }.map(move) }
        let all = drops.flatMap { $0 }
        var counts: [String: Int] = [:]
        for name in all { counts[name ?? "no move", default: 0] += 1 }
        let pairs = drops.flatMap { zip($0, $0.dropFirst()) }
        let same = pairs.filter { $0.0 != nil && $0.0 == $0.1 }.count
        return "## The drops' moves\n\n"
            + counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { "\($0.key) \(share($0.value, all.count))" }.joined(separator: ", ")
            + " of \(all.count) drops; \(pairs.count) pairs of neighbouring drops, "
            + "the same move \(share(same, pairs.count)).\n\n"
    }

    /// The camera's patterns (ADR 0365): each track's sequences started by pattern, from the
    /// log's `camera pattern` lines, and the riff's turns, in sequences and on medium music.
    static func patterns(_ tracks: [DirectorSurvey.Track]) -> String {
        let started = tracks.map { track in
            track.log.compactMap { line in
                line.range(of: CameraCuts.startedNote).map { String(line[$0.upperBound...]) }
            }
        }
        let names = Set(started.joined()).sorted()
        func line(_ cells: [String]) -> String { "|" + cells.map { " \($0) |" }.joined() + "\n" }
        var out =
            "## The camera's patterns\n\nSequences started by pattern, and the riff's turns.\n\n"
        out += line(["corpus track"] + names + ["riff turns"])
        out += line(Array(repeating: "-", count: names.count + 2))
        for (track, patterns) in zip(tracks, started) {
            let counts = names.map { name in patterns.filter { $0 == name }.count }
            let turns = track.log.filter { $0.hasSuffix(CameraCuts.riffNote) }.count
            out += line([track.id] + (counts + [turns]).map(String.init))
        }
        return out + "\n"
    }

    /// Every drop on the tracks `listed`, then on the rest in brief.
    static func drops(_ tracks: [DirectorSurvey.Track], listed: [String]) -> String {
        var out = "## Every drop\n\n"
        let ordered =
            listed.compactMap { id in tracks.first { $0.id == id } }
            + tracks.filter { !listed.contains($0.id) }
        for track in ordered {
            let drops = track.answers.filter {
                $0.moment.kind == .drop || $0.moment.kind == .fakeDrop
            }
            guard !drops.isEmpty else { continue }
            out += "### \(track.id), \(track.title)\n\n"
            for drop in drops {
                let c = drop.camera
                out += String(
                    format: "- %@ at %@ (%@): move %@, camera %.2f → %.2f in %.1f s, "
                        + "deep %.1f s; %@ → %@\n",
                    drop.moment.kind.rawValue, clock(drop.moment.seconds),
                    drop.moment.detail.isEmpty
                        ? String(format: "%.2f", drop.moment.confidence) : drop.moment.detail,
                    move(drop) ?? "no move", c.before, c.least, c.toLeast, c.deepSeconds,
                    drop.lookBefore, drop.lookAfter)
                if listed.contains(track.id) {
                    for move in drop.around where !SurveyMove.background.contains(move.name) {
                        let beats = (move.seconds - drop.moment.seconds) / track.beatSeconds
                        out +=
                            String(format: "  - %+.1f beats: %@", beats, move.name)
                            + (move.detail.isEmpty ? "" : " (\(move.detail))") + "\n"
                    }
                }
            }
            out += "\n"
        }
        return out
    }

    /// Each track's map: where its features came from, its bars, and its counts of moments.
    static func maps(_ tracks: [DirectorSurvey.Track]) -> String {
        var out = "## The maps\n\n"
        for track in tracks {
            var counts: [String] = []
            for kind in SurveyMoment.Kind.allCases {
                let n = track.moments.filter { $0.kind == kind }.count
                if n > 0 { counts.append("\(kind.rawValue) \(n)") }
            }
            out +=
                "- **\(track.id)** (\(track.character)): \(track.mapNote). "
                + counts.joined(separator: ", ") + "\n"
        }
        return out
    }

    static func clock(_ seconds: Double) -> String {
        String(format: "%d:%04.1f", Int(seconds) / 60, seconds.truncatingRemainder(dividingBy: 60))
    }

    /// A track's moves and moments, a line each, tab-separated.
    static func tsv(_ track: DirectorSurvey.Track) -> (moves: String, moments: String) {
        let moves =
            "seconds\tmove\tdetail\tnearest\tbeats\n"
            + track.nearest.map {
                String(format: "%.3f\t", $0.move.seconds) + "\($0.move.name)\t\($0.move.detail)\t"
                    + "\($0.moment?.kind.rawValue ?? "-")\t" + String(format: "%+.2f", $0.beats)
            }.joined(separator: "\n") + "\n"
        let moments =
            "seconds\tmoment\tconfidence\tdetail\tanswers\tcamera\tlook before\tlook after\n"
            + track.answers.map {
                String(format: "%.3f\t", $0.moment.seconds)
                    + "\($0.moment.kind.rawValue)\t"
                    + String(format: "%.2f\t", $0.moment.confidence) + "\($0.moment.detail)\t"
                    + $0.signature.joined(separator: ", ") + "\t"
                    + String(format: "%.2f→%.2f\t", $0.camera.before, $0.camera.least)
                    + "\($0.lookBefore)\t\($0.lookAfter)"
            }.joined(separator: "\n") + "\n"
        return (moves, moments)
    }
}
