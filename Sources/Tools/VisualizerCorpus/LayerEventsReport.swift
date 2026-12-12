import Choreography
import Foundation

/// `layer-events.md` (ADR 0279): the voice, drum and bass events each corpus track's sound
/// layers give, by each reader the track has layers from, with the totals of each kind. A
/// measurement for settling `LayerEvents`' constants, not a test.
enum LayerEventsReport {
    /// One track's events from one reader's layers.
    struct Reading {
        var reader: String
        var events: LayerEvents
    }

    struct Track {
        var id: String
        var durationSeconds: Double
        var hasBars: Bool
        var readings: [Reading]
    }

    static func text(_ tracks: [Track], commit: String) -> String {
        let readers = tracks.flatMap { $0.readings.map(\.reader) }.reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }
        var text = "# The sound layers' events over the corpus\n\n"
        text += "Commit \(commit), \(tracks.count) tracks. "
        text += "A time marked `bar` moved to the nearest bar line; the seconds after it are how "
        text += "long the new state holds.\n\n## Totals\n\n"
        text += MusicReport.header(
            "kind|" + readers.map { "\($0) (snapped)" }.joined(separator: "|"))
        for kind in LayerEvents.Kind.allCases {
            text += MusicReport.line(
                [kind.rawValue]
                    + readers.map { reader in
                        let events = tracks.flatMap { track in
                            track.readings.filter { $0.reader == reader }.flatMap(\.events.events)
                        }.filter { $0.kind == kind }
                        return "\(events.count) (\(events.filter(\.snapped).count))"
                    })
        }
        text += "\n## Per track\n"
        for track in tracks {
            text += "\n### \(track.id), \(ReadingReport.clock(track.durationSeconds))"
            text += track.hasBars ? "\n" : ", no bars\n"
            for reading in track.readings {
                let events = reading.events.events
                text += "\n- \(reading.reader): "
                text += events.isEmpty ? "none\n" : "\(events.count)\n"
                for event in events {
                    text += String(
                        format: "  - %@ %@%@, %.0f s\n", event.kind.rawValue,
                        ReadingReport.clock(event.seconds), event.snapped ? " bar" : "",
                        event.holdSeconds)
                }
            }
        }
        return text
    }
}
