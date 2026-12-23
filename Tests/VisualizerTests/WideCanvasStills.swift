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
    static let moments = [6.0, 14, 26, 40, 55]
    static let fps = 60.0

    @Test(arguments: ["ambient", "pattern", "hard"], [UInt32(7), 19])
    func theOwnersTwoDisplays(_ music: String, seed: UInt32) async throws {
        try await FlockPipelines.accentsBuilt()
        try draw(music, seed: seed)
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
        for index in 0...Int(Self.moments.last! * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: source(time), mode: .live,
                smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / Self.fps)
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
                if at == 4, part.origin.x > 0 {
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
        let name = ProcessInfo.processInfo.environment["VISUALIZER_WIDE"]!
        let folder = URL(fileURLWithPath: ".build/\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try StillImage.writePNG(
            try #require(sheet.makeImage()),
            to: folder.appendingPathComponent("\(music)-\(seed).png"))
    }
}
