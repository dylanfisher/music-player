import Foundation
import Testing

@testable import Analysis

/// The file `SONG_MAP_FILE` names, which the owner's reference tracks fill when the map is
/// tuned by hand; unset, as in every automated run, the test is off.
private let referencePath = ProcessInfo.processInfo.environment["SONG_MAP_FILE"]

/// Prints the map of the reference file and draws it as an SVG under `.build/song-maps`: the
/// intensity, level, low bands and onsets a second over time, the sections and the beat grid.
@Test(.enabled(if: referencePath != nil))
func aReferenceTrackIsMappedAndDrawn() throws {
    let url = URL(fileURLWithPath: try #require(referencePath), isDirectory: false)
    let start = Date()
    let map = try mapFile(at: url)
    print("mapped \(url.lastPathComponent) in \(Date().timeIntervalSince(start)) s")
    print(describe(map))
    let root = URL(fileURLWithPath: #filePath, isDirectory: false).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let folder = root.appendingPathComponent(".build/song-maps", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let chart = folder.appendingPathComponent(
        url.deletingPathExtension().lastPathComponent + ".svg", isDirectory: false)
    try svg(map).write(to: chart, atomically: true, encoding: .utf8)
    print("chart: \(chart.path)")
}

func describe(_ map: SongMap) -> String {
    let beats = map.beats.map {
        String(
            format: "%.2f BPM from %.2f s, %d beats, confidence %.2f", $0.bpm, $0.firstSeconds,
            $0.count, $0.confidence)
    }
    let character = map.character
    return
        (["beats: \(beats ?? "none")"]
        + map.sections.enumerated().map { index, section in
            String(
                format: "%2d %7.2f–%7.2f %-9@ intensity %.2f rise %.2f%@%@", index,
                section.startSeconds, section.endSeconds, section.kind.rawValue as NSString,
                section.intensity, section.rise,
                (section.dropRank.map { " drop #\($0)" } ?? "")
                    + (section.arrivalRank.map { " arrival #\($0)" } ?? ""),
                section.returnOf.map { " returns \($0)" } ?? "")
        } + [
            String(
                format: "calm %.2f, hardness %.2f, drops %.2f, pace %.2f", character.calm,
                character.hardness, character.drops, character.pace)
        ]).joined(separator: "\n")
}

private func svg(_ map: SongMap) -> String {
    let width = 1600.0
    let height = 400.0
    let x = { (seconds: Double) in seconds / map.durationSeconds * width }
    func line(_ value: (SongMap.Frame) -> Float, _ color: String) -> String {
        let points = (0..<map.frameCount).map { index in
            String(
                format: "%.1f,%.1f", x(Double(index) * SongMap.frameSeconds),
                height * (1 - Double(value(map.frame(index)))))
        }.joined(separator: " ")
        return "<polyline fill='none' stroke='\(color)' stroke-width='1' points='\(points)'/>"
    }
    var parts = [
        "<svg xmlns='http://www.w3.org/2000/svg' width='\(Int(width))' height='\(Int(height) + 20)'>",
        "<rect width='100%' height='100%' fill='#111'/>",
    ]
    if let beats = map.beats {
        parts.append(
            String(
                format: "<rect x='%.1f' y='%.0f' width='%.1f' height='6' fill='#555'/>",
                x(beats.firstSeconds), height + 4,
                x(beats.seconds(ofBeat: beats.count - 1)) - x(beats.firstSeconds)))
    }
    for section in map.sections {
        let color = section.kind == .drop ? "#f44" : "#666"
        parts.append(
            String(
                format: "<line x1='%.1f' x2='%.1f' y1='0' y2='%.0f' stroke='%@'/>",
                x(section.startSeconds), x(section.startSeconds), height, color))
        parts.append(
            String(
                format: "<text x='%.1f' y='12' fill='#ccc' font-size='10'>%@%@</text>",
                x(section.startSeconds) + 2, section.kind.rawValue,
                section.dropRank.map { " #\($0)" } ?? ""))
    }
    parts.append(line({ $0.level }, "#4a8"))
    parts.append(line({ $0.low }, "#48c"))
    parts.append(line({ $0.onsetRate / (255 * SongMap.onsetRateStep) }, "#a6a"))
    parts.append(line({ $0.intensity }, "#fd5"))
    parts.append("</svg>")
    return parts.joined(separator: "\n")
}
