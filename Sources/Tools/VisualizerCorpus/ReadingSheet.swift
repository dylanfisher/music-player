import Accelerate
import Analysis
import CoreGraphics
import Foundation

/// A track's reading sheet (ADR 0274), drawn with Core Graphics, no GPU: its spectrogram over
/// the whole length, and under it, on the same time axis, the rows of `ReadingRow.all`, with
/// the map's section boundaries and the owner's marks drawn down the whole sheet. `sheet.png`
/// is the whole track at the width a critic agent is shown; each section also has zoom strips
/// at `zoomPixelsPerSecond`, so a bar at a techno tempo is legible, two strips an image.
enum ReadingSheet {
    static let width = StillImage.criticEdge
    static let gutter: CGFloat = 112
    static let rightMargin: CGFloat = 8
    static let headerHeight: CGFloat = 40
    static let axisHeight: CGFloat = 22
    static let overviewSpectrogramHeight: CGFloat = 340
    static let zoomSpectrogramHeight: CGFloat = 200
    /// A bar at 130 BPM is 1.85 s, 55 px at this: its four beats 14 px apart.
    static let zoomPixelsPerSecond = 30.0
    static let stripsPerImage = 2
    /// How much of the section before a zoom's starts, so its boundary is seen from both sides;
    /// the strips run on past its end the same way.
    static let zoomLeadSeconds = 4.0
    /// The levels the spectrogram's colors span; quieter is black, louder the top color.
    static let decibels: ClosedRange<Float> = -90 ... -10
    static let boundaryColor = ReadingCanvas.color(1, 1, 1, 0.35)
    static let background = ReadingCanvas.color(0.07, 0.07, 0.08)

    static var plotWidth: CGFloat { CGFloat(width) - gutter - rightMargin }
    static var rowsHeight: CGFloat { ReadingRow.all.reduce(0) { $0 + $1.height + 1 } }

    /// The whole track at `pixelsPerSecond`, the plot's width wide by default.
    static func overview(_ track: ReadingTrack, pixelsPerSecond: Double? = nil) throws -> CGImage {
        let plot =
            pixelsPerSecond.map { CGFloat($0 * track.durationSeconds).rounded(.up) } ?? plotWidth
        let height = headerHeight + overviewSpectrogramHeight + rowsHeight + axisHeight
        let context = try StillImage.context(
            width: Int(gutter + plot + rightMargin), height: Int(height))
        fillBackground(context)
        let canvas = ReadingCanvas(
            context: context, imageHeight: height, left: gutter, plotWidth: plot, start: 0,
            end: track.durationSeconds)
        header(canvas, track, note: String(format: "%.2f px/s", canvas.pixelsPerSecond))
        strip(canvas, track, top: headerHeight, spectrogramHeight: overviewSpectrogramHeight)
        return try image(context)
    }

    /// Each section's zoom strips, two an image, named `section-NN` and a page after the
    /// first: the images and their names.
    static func zooms(_ track: ReadingTrack, pixelsPerSecond: Double = zoomPixelsPerSecond)
        throws -> [(name: String, image: CGImage)]
    {
        let sections =
            track.map?.sections.map { ($0.startSeconds, $0.endSeconds, $0.kind.rawValue) }
            ?? [(0, track.durationSeconds, "whole track")]
        let stripSeconds = Double(plotWidth) / pixelsPerSecond
        let stripHeight = headerHeight + zoomSpectrogramHeight + rowsHeight + axisHeight
        var images: [(String, CGImage)] = []
        for (index, (start, end, kind)) in sections.enumerated() {
            let count = max(Int(((end - start + zoomLeadSeconds) / stripSeconds).rounded(.up)), 1)
            for page in stride(from: 0, to: count, by: stripsPerImage) {
                let strips = min(stripsPerImage, count - page)
                let height = stripHeight * CGFloat(strips)
                let context = try StillImage.context(width: width, height: Int(height))
                fillBackground(context)
                for strip in 0..<strips {
                    let from =
                        max(start - zoomLeadSeconds, 0) + Double(page + strip) * stripSeconds
                    let canvas = ReadingCanvas(
                        context: context, imageHeight: height, left: gutter,
                        plotWidth: plotWidth, start: from, end: from + stripSeconds)
                    var top = canvas
                    top.top = stripHeight * CGFloat(strip)
                    header(
                        top, track,
                        note: String(
                            format: "section %d %@, %@ to %@, strip %d of %d, %.0f px/s",
                            index, kind, ReadingReport.clock(start), ReadingReport.clock(end),
                            page + strip + 1, count, pixelsPerSecond))
                    self.strip(
                        canvas, track, top: top.top + headerHeight,
                        spectrogramHeight: zoomSpectrogramHeight)
                }
                let name =
                    String(format: "section-%02d", index)
                    + (page == 0 ? "" : "-\(page / stripsPerImage + 1)")
                images.append((name, try image(context)))
            }
        }
        return images
    }

    /// Writes `sheet.png`, the zoom strips, the report against the marks and the score beside
    /// them (`SongPlan.scoreSheet(marks:)`) into `folder`, replacing what a last run left.
    static func write(_ track: ReadingTrack, into folder: URL) throws {
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try StillImage.writePNG(
            overview(track), to: folder.appendingPathComponent("sheet.png", isDirectory: false))
        for (name, image) in try zooms(track) {
            try StillImage.writePNG(
                image, to: folder.appendingPathComponent(name + ".png", isDirectory: false))
        }
        try ReadingReport.make(track).text.write(
            to: folder.appendingPathComponent("marks-report.txt", isDirectory: false),
            atomically: true,
            encoding: .utf8)
        try (track.run.plan?.scoreSheet(marks: track.marks) ?? "no map, no score\n").write(
            to: folder.appendingPathComponent("score.txt", isDirectory: false), atomically: true,
            encoding: .utf8)
    }

    private static func fillBackground(_ context: CGContext) {
        context.setFillColor(background)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
    }

    private static func image(_ context: CGContext) throws -> CGImage {
        guard let image = context.makeImage() else {
            throw CorpusError.badImage("a \(context.width) by \(context.height) reading sheet")
        }
        return image
    }

    /// The track's name, tempo, character and the scales, over the strip at `canvas.top`.
    private static func header(_ canvas: ReadingCanvas, _ track: ReadingTrack, note: String) {
        var line = canvas
        line.height = headerHeight
        var facts = ["\(track.id): \(track.title)", ReadingReport.clock(track.durationSeconds)]
        if let grid = track.map?.beats { facts.append(String(format: "%.1f BPM", grid.bpm)) }
        if let character = track.map?.character {
            facts.append(
                String(
                    format: "calm %.2f hard %.2f drops %.2f pace %.2f", character.calm,
                    character.hardness, character.drops, character.pace))
        }
        StillImage.label(
            facts.joined(separator: "  ·  "), in: canvas.context, x: 6,
            y: canvas.imageHeight - canvas.top - 16, size: 13)
        StillImage.label(
            String(
                format: "spectrogram %.0f to %.0f dB of full scale, log %.0f Hz to %.0f kHz; %@",
                decibels.lowerBound, decibels.upperBound, ReadingSpectrogram.lowestHz,
                ReadingSpectrogram.highestHz / 1000, note),
            in: canvas.context, x: 6, y: canvas.imageHeight - canvas.top - 33, size: 11, gray: 0.7)
    }

    /// The spectrogram, the rows, the guides and the time axis, from `top` down.
    private static func strip(
        _ base: ReadingCanvas, _ track: ReadingTrack, top: CGFloat, spectrogramHeight: CGFloat
    ) {
        var canvas = base
        canvas.top = top
        canvas.height = spectrogramHeight
        spectrogram(canvas, track.spectrogram, until: track.durationSeconds)
        var y = top + spectrogramHeight + 1
        for row in ReadingRow.all {
            canvas.top = y
            canvas.height = row.height
            canvas.fill(
                canvas.left, canvas.left + canvas.plotWidth, 0, row.height,
                ReadingCanvas.color(0.11, 0.11, 0.13))
            canvas.name(row.name)
            if let gap = row.draw(canvas, track) {
                canvas.text(
                    gap, at: canvas.left + 4, baseline: row.height / 2 + 4, size: 10, gray: 0.5)
            }
            y += row.height + 1
        }
        for boundary in track.boundaries {
            canvas.guide(boundary, from: top, to: y, boundaryColor)
        }
        for mark in track.marks {
            canvas.guide(mark, from: top, to: y, ReadingRow.markColor)
        }
        canvas.top = y
        canvas.height = axisHeight
        axis(canvas)
    }

    /// Ticks every so many seconds, at least 70 px apart, labeled as minutes and seconds.
    private static func axis(_ canvas: ReadingCanvas) {
        let steps: [Double] = [1, 2, 5, 10, 15, 30, 60, 120, 300, 600]
        let step = steps.first { $0 * canvas.pixelsPerSecond >= 70 } ?? 1200
        var seconds = (canvas.start / step).rounded(.up) * step
        while seconds <= canvas.end {
            canvas.tick(seconds, ReadingCanvas.color(0.7, 0.7, 0.7), from: 0, to: 5)
            canvas.text(
                ReadingReport.clock(seconds).replacingOccurrences(of: ".0", with: ""),
                at: canvas.x(seconds) + 2, baseline: 16, size: 10, gray: 0.75)
            seconds += step
        }
    }

    /// The spectrogram in `canvas`'s row, each pixel the loudest cell it covers, with the
    /// frequencies marked in the gutter.
    private static func spectrogram(
        _ canvas: ReadingCanvas, _ spectrogram: ReadingSpectrogram, until: Double
    ) {
        let width = Int(canvas.plotWidth)
        let height = Int(canvas.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let perSecond = ReadingSpectrogram.columnsPerSecond
        let rows = ReadingSpectrogram.rows
        for pixel in 0..<width {
            let from = canvas.start + Double(pixel) / canvas.pixelsPerSecond
            let to = canvas.start + Double(pixel + 1) / canvas.pixelsPerSecond
            guard from < until else { break }
            let first = max(Int(from * perSecond), 0)
            let last = min(max(Int(to * perSecond), first + 1), spectrogram.columns)
            guard first < last else { continue }
            // The loudest of each row over the pixel's columns, a column's rows contiguous.
            var column = [Float](repeating: -.infinity, count: rows)
            spectrogram.decibels.withUnsafeBufferPointer { cells in
                column.withUnsafeMutableBufferPointer { column in
                    for index in first..<last {
                        vDSP_vmax(
                            cells.baseAddress! + index * rows, 1, column.baseAddress!, 1,
                            column.baseAddress!, 1, vDSP_Length(rows))
                    }
                }
            }
            for line in 0..<height {
                // Line 0 is the top: the highest frequency.
                let low = Int(Double(height - 1 - line) * Double(rows) / Double(height))
                let high = max(Int(Double(height - line) * Double(rows) / Double(height)), low + 1)
                let loudest = column[low..<min(high, rows)].max()!
                let (red, green, blue) = heat(
                    (loudest - decibels.lowerBound) / (decibels.upperBound - decibels.lowerBound))
                let at = (line * width + pixel) * 4
                pixels[at] = red
                pixels[at + 1] = green
                pixels[at + 2] = blue
                pixels[at + 3] = 255
            }
        }
        let made = pixels.withUnsafeMutableBytes { bytes -> CGImage? in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
        }
        if let made {
            canvas.context.draw(
                made,
                in: CGRect(
                    x: canvas.left, y: canvas.imageHeight - canvas.top - canvas.height,
                    width: canvas.plotWidth, height: canvas.height))
        }
        for hz in [50.0, 100, 200, 500, 1000, 2000, 5000, 10_000] {
            let y = canvas.height * (1 - CGFloat(ReadingSpectrogram.row(of: hz)) / CGFloat(rows))
            canvas.fill(canvas.left - 6, canvas.left, y, y + 1, ReadingCanvas.color(0.7, 0.7, 0.7))
            StillImage.label(
                hz >= 1000 ? "\(Int(hz / 1000)) kHz" : "\(Int(hz)) Hz", in: canvas.context,
                x: canvas.left - 52, y: canvas.imageHeight - canvas.top - y - 4, size: 10,
                gray: 0.7)
        }
    }

    /// A share from 0 to 1 as black, through purple, red and orange, to pale yellow.
    static func heat(_ share: Float) -> (UInt8, UInt8, UInt8) {
        let stops: [(Float, Float, Float)] = [
            (0, 0, 0), (0.23, 0.06, 0.43), (0.69, 0.13, 0.42), (0.96, 0.42, 0.21),
            (0.99, 0.8, 0.35), (1, 1, 0.85),
        ]
        let at = min(max(share.isFinite ? share : 0, 0), 1) * Float(stops.count - 1)
        let index = min(Int(at), stops.count - 2)
        let fraction = at - Float(index)
        func mix(_ a: Float, _ b: Float) -> UInt8 {
            UInt8((255 * (a + (b - a) * fraction)).rounded())
        }
        let (a, b) = (stops[index], stops[index + 1])
        return (mix(a.0, b.0), mix(a.1, b.1), mix(a.2, b.2))
    }
}
