import CoreGraphics
import Foundation

/// The reading sheet's rows of Apple's Music Understanding (99v0c2, ADR 0274), under the deep
/// map's: its beats and bars, its sections, segments and phrases, its keys, and the activity
/// of each instrument it names.
extension ReadingRow {
    static let musicMissing = "no Music Understanding results; run it on macOS 27"
    static let musicLanes = [MusicReading.drum, MusicReading.bass, MusicReading.vocal]

    /// Its bars the row's height, its beats in the lower half.
    static func musicBars(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let music = track.music else { return musicMissing }
        guard let bpm = music.gridBPM(leastBeats: MusicComparison.leastBeats) else {
            return "no grid: \(music.beats.count) beats, \(music.bars.count) bars"
        }
        let beatSeconds = 60 / bpm
        if beatSeconds * canvas.pixelsPerSecond >= leastTickPixels {
            for beat in music.beats {
                canvas.tick(beat, beatColor, from: canvas.height * 0.5, to: canvas.height)
            }
        }
        ticks(
            canvas, music.bars, spacing: music.medianBarSeconds ?? beatSeconds * 4,
            dense: String(format: "%.1f BPM, %d bars", bpm, music.bars.count),
            color: phraseColor)
        return nil
    }

    /// Sections across the top half, alternating shades, segments and phrases as ticks in
    /// the lower half, segments the longer.
    static func musicStructure(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let music = track.music else { return musicMissing }
        guard !music.sections.isEmpty else { return "no sections" }
        let shades = [ReadingCanvas.color(0.3, 0.55, 0.75), ReadingCanvas.color(0.2, 0.38, 0.55)]
        for (index, section) in music.sections.enumerated() {
            canvas.fill(
                canvas.x(section.start), max(canvas.x(section.end), canvas.x(section.start) + 1),
                1, canvas.height * 0.5, shades[index % 2])
            if canvas.x(section.end) - canvas.x(section.start) > 14 {
                canvas.text(
                    "\(index)", at: max(canvas.x(section.start), canvas.left) + 3,
                    baseline: canvas.height * 0.5 - 3, size: 9)
            }
        }
        for segment in music.segments {
            canvas.tick(segment.start, momentColor, from: canvas.height * 0.5, to: canvas.height)
        }
        for phrase in music.phrases {
            canvas.tick(
                phrase.start, intensityColor, from: canvas.height * 0.75, to: canvas.height)
        }
        return nil
    }

    static func musicKeys(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let music = track.music else { return musicMissing }
        for key in music.keys {
            canvas.span(key.span.start, key.span.end, ReadingCanvas.color(for: key.name), inset: 2)
            if canvas.x(key.span.end) - canvas.x(key.span.start) > 24 {
                canvas.text(
                    key.name, at: max(canvas.x(key.span.start), canvas.left) + 3,
                    baseline: canvas.height - 4, size: 9, gray: 0.05)
            }
        }
        return music.keys.isEmpty ? "no key" : nil
    }

    /// Drums, bass and vocals a lane each, top to bottom: each activity value as bright as it
    /// is, and the ranges it was detected in as a line along the lane's foot.
    static func musicInstruments(_ canvas: ReadingCanvas, _ track: ReadingTrack) -> String? {
        guard let music = track.music else { return musicMissing }
        instrumentLanes(canvas, music)
        return nil
    }

    static func instrumentLanes(_ canvas: ReadingCanvas, _ music: MusicReading) {
        var lane = canvas
        lane.height = canvas.height / CGFloat(musicLanes.count)
        for (index, name) in musicLanes.enumerated() {
            lane.top = canvas.top + CGFloat(index) * lane.height
            guard let instrument = music.instrument(name) else {
                lane.text("no \(name)", at: lane.left + 4, baseline: lane.height - 3, size: 9)
                continue
            }
            let color = ReadingCanvas.color(for: name)
            let samples = instrument.activity
            for (index, sample) in samples.enumerated() {
                let end =
                    index + 1 < samples.count
                    ? samples[index + 1].seconds
                    : sample.seconds + (index > 0 ? sample.seconds - samples[index - 1].seconds : 0)
                lane.fill(
                    lane.x(sample.seconds), max(lane.x(end), lane.x(sample.seconds) + 1), 1,
                    lane.height - 3,
                    color.copy(alpha: CGFloat(min(max(sample.value, 0), 1))) ?? color)
            }
            for range in instrument.ranges {
                lane.fill(
                    lane.x(range.start), lane.x(range.end), lane.height - 2, lane.height,
                    ReadingRow.intensityColor)
            }
            lane.text(name, at: lane.left + 2, baseline: lane.height - 4, size: 9, gray: 0.6)
        }
    }
}
