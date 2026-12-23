import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A crash's release (ADR 0471) as stills, opt-in: `VISUALIZER_CRASH_STRIPS=<folder>
/// ./scripts/test --filter '^VisualizerTests\.CrashStrips'`. A quiet generated beat with one crash
/// in it, the director on, on the sphere and on the cells, two seeds: the frame the answer starts
/// on and 100, 300, 800 and 1600 ms later, the upper row with the release taking the whole body and
/// the lower as directed, in `crash-<form>-<seed>.png`. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CRASH_STRIPS"] != nil),
    .serialized, .largeStack)
struct CrashStrips {
    static let fps = 60.0
    static let (width, height) = (640, 480)
    /// The crash's strike, and the milliseconds after the answer starts the stills are of.
    static let strike = 10.0
    static let after = [0, 100, 300, 800, 1600]

    /// Bands at rest under a soft kick on each beat of 0.5 s, and a crash at `strike` whose highs
    /// ring for about 2 s.
    static func music(_ seconds: Double) -> LiveFeatures {
        let kick = Float(exp(-seconds.truncatingRemainder(dividingBy: 0.5) / 0.12))
        var bands = SIMD16<Float>(repeating: 0.4)
        for band in Orbs.lowBands { bands[band] = 0.5 + 0.2 * kick }
        for band in CymbalReading.highBands { bands[band] = 0.3 }
        let since = seconds - strike
        if since >= 0 {
            for band in CymbalReading.midBands { bands[band] += 0.35 * Float(exp(-since / 0.4)) }
            for band in CymbalReading.highBands {
                bands[band] += 0.6 * Float(max(1 - since / 2.6, 0))
            }
        }
        return LiveFeatures(
            bands: bands, level: 0.6 + 0.1 * kick, onsets: SIMD3(0.4 * kick, 0, 0), isTapped: true)
    }

    @Test(arguments: [Formation.sphere, .cells], [UInt32(7), 21])
    func drawTheCrash(_ form: Formation, seed: UInt32) throws {
        let out = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_CRASH_STRIPS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let features = (0..<Int((Self.strike + 3) * Self.fps)).map {
            Self.music(Double($0) / Self.fps)
        }
        let begins = Int((Self.strike + Double(CymbalReading.judgeSeconds)) * Self.fps)
        let held = Self.after.map { begins + Int(Double($0) / 1000 * Self.fps) }
        var rows: [[CGImage]] = []
        var labels: [[String]] = []
        for whole in [true, false] {
            var tuning = TuningValues()
            tuning[.formation] = Double(Formation.allCases.firstIndex(of: form)!)
            let render = try CorpusRender(
                particles: 400_000,
                track: VisualizedTrack(title: "Crash", artist: "Test", genre: "Techno"),
                seed: seed, map: nil, width: Self.width, height: Self.height, tuning: tuning)
            // Outside the body, all of it in the frame.
            render.renderer.eyeDistance = 2.2 * FlockSpace.sphereRadius
            if whole { render.renderer.directing = { $0.releaseReach = 1 } }
            var (row, texts) = ([CGImage](), [String]())
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: held.last! + 1,
                draws: { $0 >= begins - 60 }, holds: { held.contains($0) },
                onHeld: { frame, _ in
                    row.append(
                        try StillImage.image(
                            try render.pixels(), width: Self.width, height: Self.height))
                    let direction = render.renderer.direction
                    texts.append(
                        String(
                            format: "%@ +%d ms, release %.2f, reach %.2f, crash %.2f",
                            whole ? "whole body" : "shell",
                            Self.after[row.count - 1], direction?.release ?? 0,
                            direction?.releaseReach ?? 1, direction?.crash ?? 0))
                })
            rows.append(row)
            labels.append(texts)
        }
        let line = Self.height + 20
        let size = (width: Self.width * Self.after.count, height: line * rows.count)
        let context = try StillImage.context(width: size.width, height: size.height)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        for (row, images) in rows.enumerated() {
            for (column, image) in images.enumerated() {
                let (x, y) = (column * Self.width, (rows.count - 1 - row) * line)
                context.draw(image, in: CGRect(x: x, y: y, width: Self.width, height: Self.height))
                StillImage.label(
                    labels[row][column], in: context, x: CGFloat(x + 4),
                    y: CGFloat(y + Self.height + 5))
            }
        }
        try StillImage.writePNG(
            try #require(context.makeImage()),
            to: out.appendingPathComponent("crash-\(form.rawValue)-\(seed).png"))
    }
}
