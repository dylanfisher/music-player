import CoreGraphics
import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of one picture across two displays laid out as the owner's (ADR 0533), opt-in:
/// `VISUALIZER_WIDE=<folder under .build> ./scripts/test --filter
/// '^VisualizerTests\.WideCanvasStills'`. Each music is a sheet, a row a moment: what the two
/// displays show, side by side as they hang.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_WIDE"] != nil),
    .serialized, .largeStack)
struct WideCanvasStills {
    static let scale =
        ProcessInfo.processInfo.environment["VISUALIZER_WIDE_SCALE"].flatMap(Double.init) ?? 0.5
    static let places = [
        DisplayPlace(
            id: 1, frame: CGRect(x: 0, y: 0, width: 2560, height: 1440), scale: scale,
            framesPerSecond: 120),
        DisplayPlace(
            id: 2, frame: CGRect(x: -2560, y: 58, width: 2560, height: 1440), scale: scale,
            framesPerSecond: 60),
    ]
    static let moments = [4.0, 8, 14, 26, 40, 55]
    static let fps = 60.0

    @Test(arguments: ["ambient", "pattern", "hard"], [UInt32(7), 19])
    func theOwnersTwoDisplays(_ music: String, seed: UInt32) async throws {
        try await FlockPipelines.accentsBuilt()
        try draw(music, seed: seed)
    }

    /// The GPU's time a frame at 2M particles over the owner's displays, at 2x, with Wide Canvas
    /// at 0 and at 1, at a rate that steers the whole flock a step and at one that steers half: the two take turns, so the machine's state is the same for both.
    @Test(
        .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_WIDE_COST"] != nil),
        arguments: [60.0, 120])
    func theCostOfTheCanvas(_ rate: Double) throws {
        let places = Self.places.map {
            DisplayPlace(
                id: $0.id, frame: $0.frame, scale: 2, framesPerSecond: $0.framesPerSecond)
        }
        let parts = places.map { ViewPart(of: $0, across: places) }
        let (width, height) = (Int(parts[0].size.x), Int(parts[0].size.y))
        let renderers = try [0.0, 1].map { lever in
            let renderer = try WideCanvasWiringTests.renderer(2_000_000, wide: lever)
            renderer.views.part = parts[0]
            return renderer
        }
        let targets = try parts.map { _ in
            try renderers[0].makeTarget(width: width, height: height)
        }
        let held = [ViewTargets(), ViewTargets()]
        var times = [[Double](), [Double]()]
        for frame in 0..<1080 {
            for (index, renderer) in renderers.enumerated() {
                try autoreleasepool {
                    let features = DirectorTests.hard(Double(frame) / rate)
                    let commands = try #require(renderer.makeCommandBuffer())
                    if frame < 780 {
                        renderer.encodeStep(features: features, dt: Float(1 / rate), on: commands)
                    } else {
                        let tone = try #require(
                            renderer.encodeScene(
                                width: width, height: height, features: features,
                                dt: Float(1 / rate),
                                headroom: 1, on: commands))
                        renderer.encodeTone(tone, into: targets[0], on: commands)
                        renderer.encodeView(
                            of: tone, parts[1], headroom: 1, dt: Float(1 / rate),
                            targets: held[index],
                            into: targets[1], on: commands)
                    }
                    commands.commit()
                    commands.waitUntilCompleted()
                    if frame >= 840 {
                        times[index].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
                    }
                }
            }
        }
        for (lever, all) in zip([0, 1], times.map { $0.sorted() }) {
            let mean = all.reduce(0, +) / Double(all.count)
            print(
                "wide cost at \(rate) Hz lever \(lever): mean \(mean) ms, p95 \(all[all.count * 95 / 100]), "
                    + "worst \(all[all.count - 1])")
        }
        #expect(renderers[1].canvas.isOn && !renderers[0].canvas.isOn)
    }

    func draw(_ music: String, seed: UInt32) throws {
        let source: (Double) -> LiveFeatures =
            switch music {
            case "ambient": DirectorTests.ambient
            case "hard": DirectorTests.hard
            default: TestPattern.at
            }
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 1_000_000)
        renderer.canvas.compilesNow = true
        if let lever = ProcessInfo.processInfo.environment["VISUALIZER_WIDE_LEVER"] {
            renderer.tuning[.wideCanvas] = try #require(Double(lever))
        }
        renderer.follow(
            track: VisualizedTrack(title: "wide", artist: nil, genre: nil), seed: seed)
        let parts = Self.places.map { ViewPart(of: $0, across: Self.places) }
        renderer.views.part = parts[0]
        let (width, height) = (Int(parts[0].size.x), Int(parts[0].size.y))
        let targets = try parts.map { _ in try renderer.makeTarget(width: width, height: height) }
        let held = ViewTargets()
        let canvas = (width: Int(parts[0].canvas.x), height: Int(parts[0].canvas.y))
        let row = 400
        let across = row * canvas.width / canvas.height
        let sheet = try StillImage.context(width: across, height: row * Self.moments.count)
        var shaping = AudioShaping()
        var (dark, longest, all): (Double, Double, Double) = (0, 0, 0)
        for index in 0...Int(Self.moments.last! * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: source(time), mode: .live,
                smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / Self.fps)
            if time > 10, let sides = renderer.occupancyCount.sides {
                let empty = min(sides.x, sides.y) < WideCanvas.empty.lowerBound
                dark = empty ? dark + 1 / Self.fps : 0
                (longest, all) = (max(longest, dark), all + (empty ? 1 / Self.fps : 0))
            }
            let commands = try #require(renderer.makeCommandBuffer())
            // Only the frames before a moment are drawn: the slow trails need a few.
            guard Self.moments.contains(where: { (0..<60).contains(Int($0 * Self.fps) - index) })
            else {
                renderer.encodeStep(features: features, dt: Float(1 / Self.fps), on: commands)
                commands.commit()
                continue
            }
            let tone = try #require(
                renderer.encodeScene(
                    width: width, height: height, features: features, dt: Float(1 / Self.fps),
                    headroom: 1, on: commands))
            renderer.encodeTone(tone, into: targets[0], on: commands)
            renderer.encodeView(
                of: tone, parts[1], headroom: 1, dt: Float(1 / Self.fps), targets: held,
                into: targets[1], on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            guard let at = Self.moments.firstIndex(where: { Int($0 * Self.fps) == index }) else {
                continue
            }
            let small = CGFloat(row) / CGFloat(canvas.height)
            let top = CGFloat((Self.moments.count - at) * row)
            let lit = try zip(parts, targets).map { part, target in
                let pixels = try renderer.pixels(of: target)
                if at == 5, part.origin.x > 0 {
                    let folder = URL(
                        fileURLWithPath: ".build/"
                            + ProcessInfo.processInfo.environment["VISUALIZER_WIDE"]!)
                    try FileManager.default.createDirectory(
                        at: folder, withIntermediateDirectories: true)
                    try StillImage.writePNG(
                        try StillImage.image(pixels, width: width, height: height),
                        to: folder.appendingPathComponent("\(music)-\(seed)-right.png"))
                }
                sheet.draw(
                    try StillImage.image(pixels, width: width, height: height),
                    in: CGRect(
                        x: CGFloat(part.origin.x) * small,
                        y: top - CGFloat(part.origin.y + part.size.y) * small,
                        width: CGFloat(part.size.x) * small, height: CGFloat(part.size.y) * small))
                let bright = stride(from: 0, to: pixels.count, by: 4).count {
                    max(pixels[$0], pixels[$0 + 1], pixels[$0 + 2]) > 0.02
                }
                return Float(bright) / Float(pixels.count / 4)
            }
            print(
                "wide \(music) seed \(seed) \(time) s \(renderer.director.lookName): lit "
                    + "\(lit[1]) left, \(lit[0]) right, aim \(renderer.pose?.aim ?? .zero)")
        }
        print("wide \(music) seed \(seed): a half nearly empty \(all) s of 45, \(longest) at once")
        let name = ProcessInfo.processInfo.environment["VISUALIZER_WIDE"]!
        let folder = URL(fileURLWithPath: ".build/\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try StillImage.writePNG(
            try #require(sheet.makeImage()),
            to: folder.appendingPathComponent("\(music)-\(seed).png"))
    }
}
