import Analysis
import CoreGraphics
import Foundation

/// The rows under a reading sheet's spectrogram (ADR 0274), top to bottom, on its time axis.
/// A row draws what it reads of the track and returns nil, or returns what it lacks, which the
/// sheet writes in the row: so a part not built yet shows as a gap, and a new row (downbeats,
/// harmony, a tracker's output) is one more line in `all`.
struct ReadingRow: Sendable {
    var name: String
    var height: CGFloat
    var draw: @Sendable (ReadingCanvas, ReadingTrack) -> String?

    static let all: [ReadingRow] = [
        ReadingRow(name: "intensity", height: 44, draw: intensity),
        ReadingRow(name: "onsets/s (map)", height: 26, draw: onsetRate),
        ReadingRow(name: "onsets heard L M H", height: 30, draw: heardOnsets),
        ReadingRow(name: "beat grid", height: 16, draw: beats),
        ReadingRow(name: "bars, phrases", height: 16, draw: bars),
        ReadingRow(name: "sections", height: 30, draw: sections),
        ReadingRow(name: "letters, rhythm", height: 22, draw: structure),
        ReadingRow(name: "keys", height: 16, draw: keys),
        ReadingRow(name: "map events", height: 22, draw: mapEvents),
        ReadingRow(name: "moments", height: 22, draw: moments),
        ReadingRow(name: "layers (pulsing)", height: 60, draw: layers),
        ReadingRow(name: "sounds (top 3)", height: 39, draw: sounds),
        ReadingRow(name: "MU beats, bars", height: 16, draw: musicBars),
        ReadingRow(name: "MU sections", height: 24, draw: musicStructure),
        ReadingRow(name: "MU keys", height: 16, draw: musicKeys),
        ReadingRow(name: "MU drum bass vocal", height: 45, draw: musicInstruments),
        ReadingRow(name: "looks", height: 30, draw: looks),
        ReadingRow(name: "lead voices", height: 18, draw: leads),
        ReadingRow(name: "melody key", height: 36, draw: melody),
        ReadingRow(name: "drums K S H", height: 30, draw: drums),
        ReadingRow(name: "sweep (hint)", height: 18, draw: sweep),
        ReadingRow(name: "bursts, comets", height: 22) { canvas, track in
            instants(canvas, causes(track, [.burst, .comet]), color: Self.burstColor)
        },
        ReadingRow(name: "planned", height: 22) { canvas, track in
            instants(canvas, causes(track, [.planned]), color: Self.plannedColor)
        },
        ReadingRow(name: "camera cuts", height: 16) { canvas, track in
            instants(canvas, causes(track, [.camera]), color: Self.cameraColor, labels: false)
        },
        ReadingRow(name: "takeovers", height: 22, draw: takeovers),
        ReadingRow(name: "owner's marks", height: 18, draw: marks),
    ]

    static let intensityColor = ReadingCanvas.color(0.85, 0.85, 0.9)
    static let onsetColor = ReadingCanvas.color(0.55, 0.75, 0.95)
    static let beatColor = ReadingCanvas.color(0.7, 0.7, 0.7)
    static let burstColor = ReadingCanvas.color(1, 0.45, 0.3)
    static let plannedColor = ReadingCanvas.color(1, 0.8, 0.3)
    static let cameraColor = ReadingCanvas.color(0.6, 0.85, 1)
    static let markColor = ReadingCanvas.color(1, 0.95, 0.2)
    /// The thinnest a run of ticks can be apart and still be drawn one by one.
    static let leastTickPixels = 3.0

    static func sectionColor(_ kind: SongSection.Kind) -> CGColor {
        switch kind {
        case .intro: ReadingCanvas.color(0.35, 0.45, 0.6)
        case .build: ReadingCanvas.color(0.85, 0.55, 0.15)
        case .breakdown: ReadingCanvas.color(0.2, 0.45, 0.85)
        case .drop: ReadingCanvas.color(0.85, 0.2, 0.2)
        case .main: ReadingCanvas.color(0.25, 0.6, 0.3)
        case .outro: ReadingCanvas.color(0.4, 0.4, 0.45)
        }
    }

    /// The map's values ten times a second.
    static func mapSeries(_ map: SongMap, _ value: (SongMap.Frame) -> Float) -> [Float] {
        let perSecond = SongMap.framesPerSecond
        let count = Int((map.durationSeconds * perSecond).rounded(.up))
        return (0..<count).map { value(map.frame(at: (Double($0) + 0.5) / perSecond)) }
    }

    static func intensity(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let map = track.map else { return "no map" }
        canvas.curve(
            mapSeries(map, \.intensity), perSecond: SongMap.framesPerSecond, intensityColor)
        return nil
    }

    static func onsetRate(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let map = track.map else { return "no map" }
        canvas.curve(
            mapSeries(map) { $0.onsetRate / 20 }, perSecond: SongMap.framesPerSecond, onsetColor)
        canvas.text(
            "0–20/s", at: canvas.left + canvas.plotWidth - 44, baseline: 10, size: 9, gray: 0.6)
        return nil
    }

    /// The live onsets the director heard, low, mid and high in three lanes: each pixel's
    /// loudest where a pixel holds a few frames, their mean where it holds many, as on the
    /// whole track, so the lanes show how dense the onsets are.
    static func heardOnsets(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard !track.features.isEmpty else { return "no live features" }
        var lane = canvas
        lane.height = canvas.height / 3
        for group in 0..<3 {
            lane.top = canvas.top + CGFloat(group) * lane.height
            lane.curve(
                track.features.map { $0.onsets[group] }, perSecond: track.featuresPerSecond,
                ReadingCanvas.color(0.5 + 0.2 * CGFloat(group), 0.6, 0.9 - 0.2 * CGFloat(group)),
                mean: track.featuresPerSecond / canvas.pixelsPerSecond > 8)
        }
        return nil
    }

    /// Ticks at `times`, or, where they are too close to tell apart, a band over them with
    /// `dense` written in it.
    static func ticks(
        _ canvas: ReadingCanvas, _ times: [Double], spacing: Double, dense: String,
        color: CGColor
    ) {
        guard let first = times.first, let last = times.last else { return }
        if spacing * canvas.pixelsPerSecond >= leastTickPixels {
            for time in times { canvas.tick(time, color) }
        } else {
            canvas.span(first, last, ReadingCanvas.color(0.4, 0.4, 0.4), inset: 3)
            canvas.text(
                dense, at: max(canvas.x(first), canvas.left) + 4, baseline: canvas.height - 4,
                size: 10)
        }
    }

    static func beats(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let grid = track.map?.beats else {
            return track.map == nil ? "no map" : "no beat grid"
        }
        ticks(
            canvas, (0..<grid.count).map(grid.seconds(ofBeat:)), spacing: grid.beatSeconds,
            dense: String(format: "%.1f BPM, confidence %.2f", grid.bpm, grid.confidence),
            color: beatColor)
        return nil
    }

    /// The director's downbeat accents, for a track whose map has no bars.
    static func accents(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        let times = track.run.causes.filter { $0.kind == .accent }.map(\.start)
        guard times.count > 1 else { return "no downbeats in the map; the director accented none" }
        let gaps = zip(times, times.dropFirst()).map { $1 - $0 }.sorted()
        ticks(
            canvas, times, spacing: gaps[gaps.count / 2],
            dense: "the director's downbeat accents, \(times.count)", color: beatColor)
        return nil
    }

    static func sections(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let map = track.map else { return "no map" }
        for (index, section) in map.sections.enumerated() {
            canvas.span(section.startSeconds, section.endSeconds, sectionColor(section.kind))
            var label = "\(index) \(section.kind.rawValue)"
            if let rank = section.dropRank { label += " #\(rank)" }
            if let rank = section.arrivalRank { label += " arrival #\(rank)" }
            if let earlier = section.returnOf { label += " =\(earlier)" }
            let width = canvas.x(section.endSeconds) - canvas.x(section.startSeconds)
            if width > 14 {
                canvas.text(
                    width > CGFloat(label.count) * 6 ? label : "\(index)",
                    at: max(canvas.x(section.startSeconds), canvas.left) + 3,
                    baseline: canvas.height / 2 + 4)
            }
        }
        return nil
    }

    static func mapEvents(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let map = track.map else { return "no map" }
        for stretch in map.peakStretches {
            canvas.span(
                stretch.startSeconds, stretch.endSeconds,
                ReadingCanvas.color(0.7, 0.3, 0.5, 0.6), inset: 6)
        }
        let events = ReadingReport.events(track).map { ($0.seconds, $0.label) }
        instants(canvas, events, color: plannedColor)
        return events.isEmpty
            ? "no peak stretches or rests before a drop" : nil
    }

    static func looks(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        let looks = track.run.recorder.looks
        for (index, look) in looks.enumerated() {
            let end = index + 1 < looks.count ? looks[index + 1].seconds : track.run.seconds
            let formation = String(look.label.split(separator: "/").first ?? "")
            canvas.span(look.seconds, end, ReadingCanvas.color(for: formation))
            if canvas.x(end) - canvas.x(look.seconds) > CGFloat(look.label.count) * 6 {
                canvas.text(
                    look.label, at: max(canvas.x(look.seconds), canvas.left) + 3,
                    baseline: canvas.height / 2 + 4, size: 10, gray: 0.05)
            }
        }
        return looks.isEmpty ? "no looks" : nil
    }

    /// Who leads the hue: the only channel with drivers that take it over until 99u2's lead
    /// voice.
    static func leads(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        let points = track.run.recorder.points
        var start = 0
        for index in points.indices
        where index == points.count - 1 || points[index + 1].hueLead != points[start].hueLead {
            let lead = points[start].hueLead.rawValue
            canvas.span(
                points[start].seconds, points[index].seconds + 0.1,
                ReadingCanvas.color(for: "hue " + lead), inset: 3)
            let width = canvas.x(points[index].seconds) - canvas.x(points[start].seconds)
            if width > 70 {
                canvas.text(
                    "hue: \(lead)", at: max(canvas.x(points[start].seconds), canvas.left) + 3,
                    baseline: canvas.height - 5, size: 10, gray: 0.05)
            }
            start = index + 1
        }
        return points.isEmpty ? "no lead voices (99u2); no hue lead" : nil
    }

    /// A reading this confident is drawn; the snare's whole is 0.5, so a hit needs less.
    static let confident: Float = 0.5
    static let hit: Float = 0.25
    /// The melody's keys drawn, C2 to C7, bottom to top.
    static let keys: ClosedRange<Float> = 36...96

    /// The melody's confident keys, a dot a hop, the lowest keys at the bottom: where it falls
    /// to the bass shows as dots under the tune.
    static func melody(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard !track.trackers.isEmpty else { return "no trackers run" }
        let color = ReadingCanvas.color(0.95, 0.6, 0.85)
        var drawn = 0
        for hop in track.trackers
        where hop.melody.confidence >= confident && canvas.shows(hop.seconds) {
            let key = min(max(hop.melody.key, keys.lowerBound), keys.upperBound)
            let y =
                canvas.height - 2
                - CGFloat((key - keys.lowerBound) / (keys.upperBound - keys.lowerBound))
                * (canvas.height - 4)
            let x = canvas.x(hop.seconds).rounded(.down)
            canvas.fill(x, x + 1, y - 1, y + 1, color)
            drawn += 1
        }
        canvas.text(
            "C2–C7", at: canvas.left + canvas.plotWidth - 36, baseline: 10, size: 9, gray: 0.6)
        return drawn == 0 ? "no confident melody" : nil
    }

    /// The kicks, snares and hats in three lanes, a tick a hit.
    static func drums(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard !track.trackers.isEmpty else { return "no trackers run" }
        let lanes: [(KeyPath<DrumReading, Float>, CGColor)] = [
            (\.kickConfidence, ReadingCanvas.color(1, 0.5, 0.35)),
            (\.snareConfidence, ReadingCanvas.color(0.95, 0.9, 0.45)),
            (\.hatConfidence, ReadingCanvas.color(0.55, 0.85, 1)),
        ]
        let lane = canvas.height / 3
        for (index, (confidence, color)) in lanes.enumerated() {
            for hop in track.trackers where hop.drums[keyPath: confidence] >= hit {
                canvas.tick(
                    hop.seconds, color, from: CGFloat(index) * lane + 1,
                    to: CGFloat(index + 1) * lane - 1)
            }
        }
        return nil
    }

    /// The sweep's confidence over the most it reports, a hint that never leads (ADR 0261).
    static func sweep(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let last = track.trackers.last, last.seconds > 0 else { return "no trackers run" }
        canvas.curve(
            track.trackers.map { $0.sweep.confidence / SweepReading.trust },
            perSecond: Double(track.trackers.count) / last.seconds,
            ReadingCanvas.color(0.5, 0.95, 0.55))
        return nil
    }

    static func takeovers(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        let spans = track.run.causes.filter { $0.kind == .macro || $0.kind == .takeover }
        var labeled = -CGFloat.infinity
        for cause in spans {
            canvas.span(
                cause.start, cause.end, ReadingCanvas.color(for: cause.kind.rawValue), inset: 4)
            let x = max(canvas.x(cause.start), canvas.left)
            if x > labeled {
                labeled =
                    canvas.text(
                        cause.detail.isEmpty ? cause.kind.rawValue : cause.detail, at: x + 2,
                        baseline: canvas.height - 6, size: 10) + 6
            }
        }
        return spans.isEmpty ? "none on this track" : nil
    }

    static func marks(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard !track.marks.isEmpty else { return "no marks yet" }
        for mark in track.marks { canvas.tick(mark, markColor) }
        return nil
    }

    /// The run's causes of `kinds`, at their starts, with their details.
    static func causes(_ track: ReadingTrack, _ kinds: Set<Cause.Kind>) -> [(Double, String)] {
        track.run.causes.filter { kinds.contains($0.kind) }.map {
            ($0.start, $0.detail.isEmpty ? $0.kind.rawValue : $0.detail)
        }
    }

    /// A tick at each instant, labeled where the label clears the last one; returns a note
    /// when there are none.
    @discardableResult
    static func instants(
        _ canvas: ReadingCanvas, _ instants: [(Double, String)], color: CGColor,
        labels: Bool = true
    ) -> String? {
        var labeled = -CGFloat.infinity
        for (seconds, label) in instants where canvas.shows(seconds) {
            canvas.tick(seconds, color, from: 0, to: canvas.height * 0.45)
            let x = canvas.x(seconds)
            if labels, x > labeled {
                labeled = canvas.text(label, at: x + 1, baseline: canvas.height - 3, size: 9) + 4
            }
        }
        return instants.isEmpty ? "none on this track" : nil
    }
}
