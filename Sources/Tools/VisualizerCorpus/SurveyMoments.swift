import Analysis
import Choreography
import Foundation

/// A moment of a track's structure that its map names, for the director's survey (99v-a): a
/// place where the music does something the picture could answer.
struct SurveyMoment: Equatable {
    enum Kind: String, CaseIterable {
        case drop
        case fakeDrop = "fake drop"
        case stop
        case build = "build start"
        case riser
        case section = "section change"
        case letter = "letter change"
        case phrase16 = "16-bar phrase"
        case phrase8 = "8-bar phrase"
    }

    var kind: Kind
    var seconds: Double
    /// How sure the map is, 0 to 1: the deep map's own confidence, the meter's for a phrase,
    /// and 1 for the map's first part, which keeps none.
    var confidence: Float
    var detail: String
}

/// The moments of a map (ADR 0274): the drops, where the director fires them, builds and
/// section changes of its first part, which the director plans from; the fake drops, stops and
/// risers the deep map is sure of from `ReadingRow.drawnMoment`, as the reading sheet draws
/// them; the changes of letter; and the downbeats of 8 and 16 bars counted from the deep map's
/// first phrase.
enum SurveyMoments {
    /// The beat a track's lags are counted in: the bars' grid's, at the track's tempo (twice
    /// the felt grid's on drum and bass), then the felt grid's, then 120 BPM's.
    static func beatSeconds(_ map: SongMap) -> Double {
        map.deep?.bars?.grid.beatSeconds ?? map.beats?.beatSeconds ?? 0.5
    }

    static func barBeats(_ map: SongMap) -> Int { map.deep?.bars?.beatsPerBar ?? 4 }

    /// A drop's reading (`DeepMap.DropReading`) for its detail: how sure a fake, its build's
    /// seconds and tension, its stop's beats.
    static func reading(_ reading: DeepMap.DropReading?) -> String {
        guard let reading else { return "" }
        let build = reading.buildStart.map {
            String(
                format: ", build %.1f s from %.1f, tension %.2f",
                (reading.stopStart ?? reading.seconds) - $0, $0, reading.tension)
        }
        let stop = reading.stopStart.map {
            String(format: ", stop %.1f beats from %.1f", reading.stopBeats ?? 0, $0)
        }
        return String(format: ", fake %.2f", reading.fake) + (build ?? "") + (stop ?? "")
    }

    static func of(_ map: SongMap) -> [SurveyMoment] {
        var moments: [SurveyMoment] = []
        let sections = map.sections
        for (index, section) in sections.enumerated() {
            if section.kind == .drop {
                moments.append(
                    SurveyMoment(
                        kind: .drop, seconds: SongPlan.dropSeconds(of: section, map: map),
                        confidence: 1,
                        detail: String(
                            format: "rank %@, intensity %.2f%@%@",
                            section.dropRank.map(String.init) ?? "-", section.intensity,
                            section.preDropRestSeconds.map { String(format: ", rest %.1f s", $0) }
                                ?? "",
                            index > 0
                                ? String(
                                    format: ", after a %@ of %.1f s",
                                    sections[index - 1].kind.rawValue,
                                    sections[index - 1].endSeconds
                                        - sections[index - 1].startSeconds) : "")
                            + reading(map.deep?.drops.first { $0.section == index })))
            }
            if section.kind == .build {
                moments.append(
                    SurveyMoment(
                        kind: .build, seconds: section.startSeconds, confidence: 1,
                        detail: String(
                            format: "%.1f s long", section.endSeconds - section.startSeconds)))
            }
            if index > 0 {
                moments.append(
                    SurveyMoment(
                        kind: .section, seconds: section.startSeconds, confidence: 1,
                        detail: "\(sections[index - 1].kind.rawValue) to \(section.kind.rawValue)"
                    ))
            }
        }
        guard let deep = map.deep else { return moments.sorted { $0.seconds < $1.seconds } }
        for moment in deep.moments where moment.confidence >= ReadingRow.drawnMoment {
            let kind: SurveyMoment.Kind? =
                switch moment.kind {
                case .fakeDrop: .fakeDrop
                case .stop: .stop
                case .riser: .riser
                default: nil
                }
            if let kind {
                moments.append(
                    SurveyMoment(
                        kind: kind, seconds: moment.seconds, confidence: moment.confidence,
                        detail: ""))
            }
        }
        func letter(_ index: Int) -> String {
            let reading = deep.readings[index]
            return String(UnicodeScalar(UInt8(65 + reading.letter % 26)))
                + (reading.prime ? "′" : "")
        }
        for index in deep.sections.indices.dropFirst() where letter(index) != letter(index - 1) {
            moments.append(
                SurveyMoment(
                    kind: .letter, seconds: deep.sections[index].startSeconds, confidence: 1,
                    detail: "\(letter(index - 1)) to \(letter(index))"))
        }
        if let bars = deep.bars {
            moments += phrases(bars)
        }
        return moments.sorted { $0.seconds < $1.seconds }
    }

    /// The downbeats every 8 bars from the first phrase's, as far back as the first bar, those
    /// of 16 apart from it as 16-bar phrases, at the meter's confidence.
    static func phrases(_ bars: DeepMap.Bars) -> [SurveyMoment] {
        let grid = bars.grid
        let barCount = (grid.count - bars.firstDownbeat) / bars.beatsPerBar
        var moments: [SurveyMoment] = []
        for bar in stride(from: bars.phraseFirstBar % 8, to: max(barCount, 0), by: 8) {
            let sixteen = (bar - bars.phraseFirstBar) % 16 == 0
            moments.append(
                SurveyMoment(
                    kind: sixteen ? .phrase16 : .phrase8,
                    seconds: grid.seconds(ofBeat: bars.beat(ofBar: bar)),
                    confidence: bars.meterConfidence, detail: "bar \(bar + 1)"))
        }
        return moments
    }
}
