import CoreGraphics
import Foundation
import ImageIO

@testable import VisualizerCorpus

/// The judge's controls (ADR 0273), from a sheets baseline's three runs: for each critic's
/// still, a pair of the same picture twice (the same build run again), a pair with the second
/// seed, and a pair with a planted defect, a soft white blob over a tenth of the frame. A round
/// shows them to its judges beside the real pairs and reports how often a verdict flips.
/// Written into `controls/` under the results, with `pairs.tsv` listing them.
enum CorpusControls {
    /// The blob's radius, in frame heights, and its place, from the still's number.
    static let blobRadius = 0.2

    static func write(results: URL, ids: [String]) throws -> Int {
        let out = results.appendingPathComponent("controls", isDirectory: true)
        let manager = FileManager.default
        if manager.fileExists(atPath: out.path) { try manager.removeItem(at: out) }
        try manager.createDirectory(at: out, withIntermediateDirectories: true)
        var lines = ["kind\tfirst\tsecond"]
        for id in ids {
            let critics = results.appendingPathComponent("\(id)/sheets/critics", isDirectory: true)
            let again = results.appendingPathComponent(
                "noise-sheets/again/\(id)/sheets/critics", isDirectory: true)
            let seed = results.appendingPathComponent(
                "noise-sheets/seed/\(id)/sheets/critics", isDirectory: true)
            let names = try manager.contentsOfDirectory(atPath: critics.path).filter {
                $0.hasSuffix(".png")
            }.sorted()
            for (number, name) in names.enumerated() {
                let first = critics.appendingPathComponent(name, isDirectory: false).path
                for (kind, folder) in [("same", again), ("seed", seed)] {
                    let second = folder.appendingPathComponent(name, isDirectory: false).path
                    if manager.fileExists(atPath: second) {
                        lines.append("\(kind)\t\(first)\t\(second)")
                    }
                }
                let planted = out.appendingPathComponent("\(id)-\(name)", isDirectory: false)
                try StillImage.writePNG(try blob(read(first), number: number), to: planted)
                lines.append("defect\t\(first)\t\(planted.path)")
            }
        }
        try (lines.joined(separator: "\n") + "\n").write(
            to: out.appendingPathComponent("pairs.tsv", isDirectory: false), atomically: true,
            encoding: .utf8)
        return lines.count - 1
    }

    static func read(_ path: String) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw CorpusError.badImage("can't read \(path)") }
        return image
    }

    /// `image` with a soft white blob, placed by `number` so the blobs don't all sit in one spot.
    static func blob(_ image: CGImage, number: Int) throws -> CGImage {
        let context = try StillImage.context(width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let radius = blobRadius * Double(image.height)
        let center = CGPoint(
            x: Double(image.width) * (0.25 + 0.5 * Double(number % 3) / 2),
            y: Double(image.height) * (0.3 + 0.4 * Double(number % 2)))
        guard
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                colors: [CGColor(gray: 1, alpha: 0.95), CGColor(gray: 1, alpha: 0)] as CFArray,
                locations: [0, 1])
        else { throw CorpusError.badImage("a blob's gradient") }
        context.drawRadialGradient(
            gradient, startCenter: center, startRadius: 0, endCenter: center,
            endRadius: CGFloat(radius), options: [])
        guard let made = context.makeImage() else { throw CorpusError.badImage("a planted still") }
        return made
    }
}
