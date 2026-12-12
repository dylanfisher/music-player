import Analysis
import CoreGraphics
import Foundation

/// The reading sheet's rows of the deep map (ADR 0274, 99v0c): bars and phrases, the parts'
/// letters and rhythms, the keys, the pulsing of each band group, and the moments.
extension ReadingRow {
    static let phraseColor = ReadingCanvas.color(1, 0.6, 0.15)
    static let momentColor = ReadingCanvas.color(0.75, 0.55, 1)
    /// The names of the pitch classes, from C.
    static let pitchNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    /// The band groups' names, low to high, for the layers' lanes.
    static let groupNames = ["lows", "low mids", "high mids", "highs"]
    /// The least confidence a moment is drawn at.
    static let drawnMoment: Float = 0.4

    /// The map's downbeats in the row's lower half, as bright as the downbeat is sure, and each
    /// phrase's first bar in orange the row's height; the director's accents where the map has
    /// no bars.
    static func bars(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let bars = track.map?.deep?.bars else { return accents(canvas, track) }
        let grid = bars.grid
        let barCount = (grid.count - bars.firstDownbeat) / bars.beatsPerBar
        let downbeats = (0..<max(barCount, 0)).map { grid.seconds(ofBeat: bars.beat(ofBar: $0)) }
        let barSeconds = grid.beatSeconds * Double(bars.beatsPerBar)
        let summary = String(
            format: "bars of %d at %.1f BPM, meter %.2f, downbeat %.2f; phrases of %d",
            bars.beatsPerBar, grid.bpm, bars.meterConfidence, bars.downbeatConfidence,
            bars.phraseBars)
        guard barSeconds * canvas.pixelsPerSecond >= leastTickPixels else {
            ticks(canvas, downbeats, spacing: barSeconds, dense: summary, color: beatColor)
            return nil
        }
        let sure = CGFloat(bars.downbeatConfidence)
        let downbeat = beatColor.copy(alpha: 0.2 + 0.8 * sure) ?? beatColor
        for time in downbeats {
            canvas.tick(time, downbeat, from: canvas.height * 0.5, to: canvas.height)
        }
        for bar in stride(from: bars.phraseFirstBar, to: barCount, by: bars.phraseBars)
        where Double(bars.phraseBars) * barSeconds * canvas.pixelsPerSecond >= leastTickPixels {
            canvas.tick(downbeats[bar], phraseColor)
        }
        return nil
    }

    /// Each of the deep map's sections, with its letter (A, B, A′) and rhythm.
    static func structure(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let deep = track.map?.deep else { return "no deep map" }
        for (section, reading) in zip(deep.sections, deep.readings) {
            let letter =
                String(UnicodeScalar(UInt8(65 + reading.letter % 26)))
                + (reading.prime ? "′" : "")
            canvas.span(
                section.startSeconds, section.endSeconds, ReadingCanvas.color(for: letter),
                inset: 2)
            let label = "\(letter) \(reading.rhythm.rawValue)"
            let width = canvas.x(section.endSeconds) - canvas.x(section.startSeconds)
            if width > 14 {
                canvas.text(
                    width > CGFloat(label.count) * 6 ? label : letter,
                    at: max(canvas.x(section.startSeconds), canvas.left) + 3,
                    baseline: canvas.height / 2 + 4, size: 10, gray: 0.05)
            }
        }
        return nil
    }

    static func keys(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let deep = track.map?.deep else { return "no deep map" }
        for key in deep.keys {
            let name = pitchNames[key.tonic] + (key.minor ? "m" : "")
            canvas.span(
                key.startSeconds, key.endSeconds,
                ReadingCanvas.color(for: name).copy(alpha: 0.3 + 0.7 * CGFloat(key.confidence))
                    ?? ReadingCanvas.color(for: name),
                inset: 2)
            if canvas.x(key.endSeconds) - canvas.x(key.startSeconds) > 30 {
                canvas.text(
                    String(format: "%@ %.2f", name, key.confidence),
                    at: max(canvas.x(key.startSeconds), canvas.left) + 3,
                    baseline: canvas.height - 4, size: 9, gray: 0.05)
            }
        }
        return deep.keys.isEmpty ? "no key sure enough" : nil
    }

    /// The pulsing of each band group in its lane, low at the bottom: the layers the map
    /// tells apart until 99v-b's trackers name the instruments.
    static func layers(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let deep = track.map?.deep else { return "no deep map" }
        var lane = canvas
        lane.height = canvas.height / CGFloat(groupNames.count)
        for group in groupNames.indices {
            lane.top = canvas.top + CGFloat(groupNames.count - 1 - group) * lane.height
            var labeled = -CGFloat.infinity
            for pulse in deep.pulses where pulse.groups & (1 << group) != 0 {
                lane.span(
                    pulse.startSeconds, pulse.endSeconds,
                    ReadingCanvas.color(for: pulse.kind.rawValue).copy(
                        alpha: 0.3 + 0.7 * CGFloat(pulse.confidence))
                        ?? ReadingCanvas.color(for: pulse.kind.rawValue),
                    inset: 1)
                let x = max(lane.x(pulse.startSeconds), lane.left)
                if x > labeled,
                    lane.x(pulse.endSeconds) - x > CGFloat(pulse.kind.rawValue.count) * 6
                {
                    labeled =
                        lane.text(
                            pulse.kind.rawValue, at: x + 2, baseline: lane.height - 3, size: 10,
                            gray: 0.05) + 4
                }
            }
        }
        return deep.pulses.isEmpty
            ? "no pulsing; instruments per bar wait for 99v-b's trackers" : nil
    }

    static func moments(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let deep = track.map?.deep else { return "no deep map" }
        let sure = deep.moments.filter { $0.confidence >= drawnMoment }
        return instants(canvas, sure.map { ($0.seconds, $0.kind.rawValue) }, color: momentColor)
    }

    /// The lanes of `sounds`, the strongest label a second at the top.
    static let soundLanes = 3

    /// `SoundAnalysis`'s strongest labels a second over 0.3 (99v0c3), `music` left out, in
    /// lanes, as bright as their score, a run of the same label named where it fits.
    static func sounds(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let sounds = track.sounds else {
            return "no sound labels; run ./scripts/visualizer-corpus understanding"
        }
        soundLanes(canvas, sounds)
        return nil
    }

    static func soundLanes(_ canvas: ReadingCanvas, _ sounds: SoundScores) {
        let tops = (0..<sounds.count).map { sounds.strongest($0, top: soundLanes) }
        var lane = canvas
        lane.height = canvas.height / CGFloat(soundLanes)
        for index in 0..<soundLanes {
            lane.top = canvas.top + CGFloat(index) * lane.height
            func name(_ second: Int) -> String? {
                tops[second].count > index ? tops[second][index].0 : nil
            }
            var runStart = 0
            for second in tops.indices {
                guard let label = name(second) else {
                    runStart = second + 1
                    continue
                }
                let score = tops[second][index].1
                let color = ReadingCanvas.color(for: label)
                lane.span(
                    Double(second), Double(second + 1),
                    color.copy(alpha: 0.25 + 0.75 * CGFloat(score)) ?? color, inset: 1)
                guard second + 1 == tops.count || name(second + 1) != label else { continue }
                if lane.x(Double(second + 1)) - lane.x(Double(runStart))
                    > CGFloat(label.count) * 5.5
                {
                    lane.text(
                        label, at: max(lane.x(Double(runStart)), lane.left) + 2,
                        baseline: lane.height - 3, size: 9, gray: 0.05)
                }
                runStart = second + 1
            }
        }
    }
}
