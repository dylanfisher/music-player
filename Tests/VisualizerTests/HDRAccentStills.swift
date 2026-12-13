import CoreGraphics
import Foundation
import ImageIO
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the HDR accents (99t6), opt-in: `VISUALIZER_HDR_STILLS=before` at the commit
/// before the accents' curve, then `VISUALIZER_HDR_STILLS=after`, `./scripts/test --filter
/// HDRAccentStills`. Each moment at 2 million particles, played from the track's start, drawn
/// at headroom 1 and by the second tone at 3.2 and at 8, one run a headroom. The moments are
/// found as the run plays: a chain lightning strike 0.3 s in, and a drop's burst 0.2 s in, its
/// hit across the flock. Each still is shown divided by its headroom, so the headroom is
/// white; a third picture marks green every pixel past the flock's cap, the knee plus
/// `highlightRoom`. Into `.build/hdr/round1/<label>/`, and with both labels there, the sheet,
/// `.build/hdr/round1/sheet.png`. `VISUALIZER_HDR_ROUND` names another round's folder, and
/// `VISUALIZER_HDR_BASE` the label the sheet sets `after` against, `before` without it.
@Suite(.largeStack) struct HDRAccentStills {
    static let environment = ProcessInfo.processInfo.environment
    static let folder = CorpusPaths.repository.appendingPathComponent(
        ".build/hdr/\(environment["VISUALIZER_HDR_ROUND"] ?? "round1")", isDirectory: true)
    static let base = environment["VISUALIZER_HDR_BASE"] ?? "before"
    static let headrooms: [Float] = [3.2, 8]
    static let edge = 960

    /// A track, how far it plays, the strikes taken after `from` seconds, and whether its
    /// first big burst after `from` is taken.
    struct Plan {
        var id: String
        var seconds: Double
        var from: Double
        var strikes: Int
        var burst: Bool
    }

    static let plans = [
        // Louder: the drop at 0:54.9, its burst and its strike.
        Plan(id: "06", seconds: 72, from: 50, strikes: 1, burst: true),
        // Higher State of Consciousness: strikes on the hi-hats' accents.
        Plan(id: "17", seconds: 150, from: 20, strikes: 2, burst: false),
    ]

    @Test func renderTheAccents() async throws {
        guard let label = ProcessInfo.processInfo.environment["VISUALIZER_HDR_STILLS"] else {
            return
        }
        try await FlockPipelines.accentsBuilt()
        let out = Self.folder.appendingPathComponent(label, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var stats: [String] = ["still\theadroom\tbrightest\tover cap\tover 0.9 headroom"]
        for plan in Self.plans {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(plan.id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            for headroom in Self.headrooms {
                stats += try Self.stills(plan, loaded, headroom: headroom, into: out)
            }
        }
        try stats.joined(separator: "\n").write(
            to: out.appendingPathComponent("stats.tsv"), atomically: true, encoding: .utf8)
        if FileManager.default.fileExists(
            atPath: Self.folder.appendingPathComponent(Self.base).path),
            FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent("after").path)
        {
            try StillImage.writePNG(
                try Self.sheet(), to: Self.folder.appendingPathComponent("sheet.png"))
        }
    }

    /// The plan's stills at `headroom`, written into `out`, and a line of figures for each.
    static func stills(_ plan: Plan, _ loaded: CorpusRun.Loaded, headroom: Float, into out: URL)
        throws -> [String]
    {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.hdrHeadroom = headroom
        let cap = 1 + FlockRenderer.highlightRoom
        var strikeFrames = 0
        var burstFrames: Int?
        var strikes = 0
        var bursts = 0
        var pending: String?
        var lines: [String] = []
        func pick(_ frame: Int) -> Bool {
            pending = nil
            guard Double(frame) / fps > plan.from else { return false }
            if strikeFrames == Int(0.3 * fps) - 1 && strikes < plan.strikes {
                strikes += 1
                pending = "strike\(strikes)"
            } else if burstFrames == Int(0.2 * fps) - 1 && plan.burst && bursts < 1 {
                bursts += 1
                pending = "burst"
            }
            return pending != nil
        }
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: Int(plan.seconds * fps), draws: pick,
            holds: { _ in pending != nil }, hdr: { _ in pending != nil },
            onHeld: { _, seconds in
                let target = try #require(render.hdrTarget)
                let pixels = try render.renderer.pixels(of: target)
                let name = "\(plan.id)-\(pending!)"
                var brightest: Float = 0
                var over = (cap: 0, peak: 0)
                var shown = pixels
                var marked = pixels
                for at in stride(from: 0, to: pixels.count, by: 4) {
                    let value = max(pixels[at], pixels[at + 1], pixels[at + 2])
                    brightest = max(brightest, value)
                    if value > 0.9 * headroom { over.peak += 1 }
                    for channel in 0..<3 {
                        shown[at + channel] = pixels[at + channel] / headroom
                        marked[at + channel] = shown[at + channel]
                    }
                    if value > cap {
                        over.cap += 1
                        marked[at] = 0
                        marked[at + 1] = 1
                        marked[at + 2] = 0
                    }
                }
                let count = Float(pixels.count / 4)
                for (picture, suffix) in [(shown, ""), (marked, "-marked")] {
                    let image = try StillImage.image(
                        picture, width: target.width, height: target.height)
                    try StillImage.writePNG(
                        try StillImage.scaled(image, longEdge: Self.edge),
                        to: out.appendingPathComponent("\(name)-h\(headroom)\(suffix).png"))
                }
                lines.append(
                    "\(name) \(ContactSheet.clock(seconds))\t\(headroom)\t"
                        + String(
                            format: "%.3f\t%.4f%%\t%.4f%%", brightest,
                            100 * Float(over.cap) / count, 100 * Float(over.peak) / count))
            },
            onStep: { _, _ in
                let renderer = render.renderer
                strikeFrames = renderer.lightning.isActive ? strikeFrames + 1 : 0
                if let frames = burstFrames {
                    burstFrames = frames + 1
                } else if (renderer.direction?.burst ?? 0) >= ChainLightning.bigBurst {
                    burstFrames = 0
                }
            })
        #expect(strikes == plan.strikes, "\(plan.id): \(strikes) strikes at \(headroom)")
        #expect(bursts == (plan.burst ? 1 : 0), "\(plan.id): \(bursts) bursts at \(headroom)")
        return lines
    }

    /// A row a moment: `base` and after at each headroom, then after at the last, marked.
    static func sheet() throws -> CGImage {
        let before = folder.appendingPathComponent(base, isDirectory: true)
        let after = folder.appendingPathComponent("after", isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: before.path)
            .filter { $0.hasSuffix("-h\(headrooms[0]).png") }
            .map { String($0.dropLast("-h\(headrooms[0]).png".count)) }.sorted()
        var columns: [(String, URL, String)] = []
        for headroom in headrooms {
            columns.append(("\(base) \(headroom)", before, "-h\(headroom)"))
            columns.append(("after \(headroom)", after, "-h\(headroom)"))
        }
        columns.append(
            ("after \(headrooms.last!), past the cap green", after, "-h\(headrooms.last!)-marked"))
        let (thumbWidth, thumbHeight, label, gap, top) = (480, 270, 22, 6, 34)
        let width = columns.count * thumbWidth + (columns.count + 1) * gap
        let height = top + names.count * (thumbHeight + label)
        let context = try StillImage.context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        StillImage.label(
            "HDR accents: each still divided by its headroom (headroom = white)", in: context,
            x: 8, y: CGFloat(height - 24), size: 18)
        for (row, name) in names.enumerated() {
            for (column, (title, folder, suffix)) in columns.enumerated() {
                let url = folder.appendingPathComponent("\(name)\(suffix).png")
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
                else { throw CorpusError.badImage("no \(url.path)") }
                let x = gap + column * (thumbWidth + gap)
                let y = height - top - row * (thumbHeight + label) - thumbHeight
                context.draw(image, in: CGRect(x: x, y: y, width: thumbWidth, height: thumbHeight))
                StillImage.label(
                    "\(name) \(title)", in: context, x: CGFloat(x + 2), y: CGFloat(y - 15),
                    size: 11)
            }
        }
        guard let image = context.makeImage() else { throw CorpusError.badImage("a sheet") }
        return image
    }
}
