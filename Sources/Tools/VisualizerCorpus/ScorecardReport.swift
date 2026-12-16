import Foundation

/// What a run says against its bands and its baseline: each figure outside its band, and each
/// that moved past its noise floor, appeared or vanished.
enum ScorecardReport {
    struct Finding: Equatable {
        enum Kind: String {
            case outOfBand = "out of band"
            case moved, appeared, vanished
        }
        var track: String
        var figure: String
        var kind: Kind
        var text: String
    }

    /// The findings of `rows`, by track id, for tracks of `characters`, against `definitions`'
    /// bands and `baseline`.
    static func findings(
        _ rows: [String: Scorecard.Row], characters: [String: CorpusManifest.Character],
        definitions: [Scorecard.Definition], baseline: ScorecardBaseline?
    ) -> [Finding] {
        var findings: [Finding] = []
        for track in rows.keys.sorted() {
            let row = rows[track] ?? [:]
            for definition in definitions where definition.gap == nil {
                let name = definition.name
                let value = row[name]
                if let value, let character = characters[track],
                    let band = definition.band(character), !band.contains(value)
                {
                    findings.append(
                        Finding(
                            track: track, figure: name, kind: .outOfBand,
                            text: String(
                                format: "%.3f outside %.3f…%.3f", value, band.lowerBound,
                                band.upperBound)))
                }
                guard let stored = baseline?.tracks[track] else { continue }
                if let finding = moved(track, name, stored: stored, value: value) {
                    findings.append(finding)
                }
            }
        }
        return findings
    }

    private static func moved(
        _ track: String, _ name: String, stored: ScorecardBaseline.Track, value: Double?
    ) -> Finding? {
        switch (stored.figures[name], value) {
        case (let old?, let new?):
            let noise = max(
                stored.seeds[name] ?? 0, stored.rerun[name] ?? 0, ScorecardBaseline.resolution)
            guard abs(new - old) > noise else { return nil }
            return Finding(
                track: track, figure: name, kind: .moved,
                text: String(format: "%.3f → %.3f (noise %.3f)", old, new, noise))
        case (nil, let new?):
            return Finding(
                track: track, figure: name, kind: .appeared,
                text: String(format: "none → %.3f", new))
        case (let old?, nil):
            return Finding(
                track: track, figure: name, kind: .vanished,
                text: String(format: "%.3f → none", old))
        case (nil, nil): return nil
        }
    }

    static func text(_ findings: [Finding]) -> String {
        findings.isEmpty
            ? "no figure left its band or moved\n"
            : findings.map { "\($0.track): \($0.figure) \($0.kind.rawValue): \($0.text)" }.joined(
                separator: "\n") + "\n"
    }

    /// One line of `row` for track `id`: the director's figures that read at a glance.
    static func line(_ id: String, _ row: Scorecard.Row) -> String {
        func value(_ figure: Scorecard.Figure, _ format: String, _ scale: Double = 1) -> String {
            row[figure.rawValue].map { String(format: format, $0 * scale) } ?? "-"
        }
        return [
            id.padding(toLength: 22, withPad: " ", startingAt: 0),
            "looks/min " + value(.looks, "%.2f"),
            "longest " + value(.longestWithoutLook, "%.0f s"),
            "bursts/min " + value(.bursts, "%.2f"),
            "comets/min " + value(.comets, "%.2f"),
            "hard beat " + value(.hardBeat, "%.0f%%", 100),
            "pumps/s " + value(.pumps, "%.1f"),
            "shocks/s " + value(.shocks, "%.1f"),
            "sparkles/s " + value(.sparkles, "%.1f"),
            "cuts/min " + value(.cuts, "%.1f"),
            "shape " + value(.onShape, "%.0f%%", 100) + " in " + value(.showings, "%.0f")
                + " (" + value(.countedShowings, "%.0f%%", 100) + " count, form "
                + value(.weightToForm, "%.1f s") + ", formed " + value(.weightFormed, "%.1f s")
                + ")",
            "hue m/k/l " + value(.hueMelody, "%.0f", 100) + "/"
                + value(.hueKey, "%.0f", 100) + "/" + value(.hueLook, "%.0f", 100),
            "r13 " + value(.spinFollowsMids, "%.2f"),
            "forms " + value(.formations, "%.0f") + " pals "
                + value(.palettes, "%.0f"),
        ].joined(separator: " | ")
    }
}
