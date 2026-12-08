import CoreGraphics
import Foundation
import ImageIO
import Metal
import Testing
import UniformTypeIdentifiers

@testable import Analysis
@testable import Visualizer

/// A clip of frames from `TestPattern`, written as PNGs under `.build/visualizer-clip/`
/// for a person to look at, with the GPU time per frame at the full particle count. It takes
/// about a minute, so it runs only when `VISUALIZER_CLIP` is set. `VISUALIZER_SETTINGS` names
/// a file of settings in Copy Settings' text to draw with, as `--visualizer-settings` does,
/// and the frames go in a folder named after it.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CLIP"] != nil))
struct FlockClipTests {
    static let width = 1920
    static let height = 1080
    static let fps = 120.0
    static let seconds = 20.0
    /// The frames written, in seconds; 10.0 is on a kick.
    static let written: [Double] = [2, 6, 10, 10.1, 14.3, 19.9]

    static let settingsFile = ProcessInfo.processInfo.environment["VISUALIZER_SETTINGS"].map {
        URL(fileURLWithPath: $0, isDirectory: false)
    }

    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/visualizer-clip")
        .appendingPathComponent(
            settingsFile?.deletingPathExtension().lastPathComponent ?? "defaults",
            isDirectory: true)

    private func fullRenderer() throws -> FlockRenderer {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let device = try FlockRenderer.systemDevice()
        let tuning =
            try Self.settingsFile.map { try VisualizerSettings(contentsOf: $0).values }
            ?? TuningValues()
        let renderer = try FlockRenderer(
            device: device,
            particleCount: tuning.particles(tier: FlockRenderer.particleCount(for: device)))
        renderer.tuning = tuning
        return renderer
    }

    /// What `--snapshot-of visualizer` shows: no audio, 600 steps, then one frame.
    @MainActor @Test func writeAStillWithNoAudio() throws {
        let renderer = try fullRenderer()
        let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)
        let target = try renderer.makeTarget(width: Self.width, height: Self.height)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<Visualizer.snapshotSteps {
            renderer.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
        }
        renderer.encodeFrame(into: target, features: quiet, dt: 1.0 / 60, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        try writePNG(
            renderer.pixels(of: target), to: Self.folder.appendingPathComponent("still.png"))
    }

    /// A still of each event, from no audio so only the event shows, after the snapshot's
    /// steps: none, a shock from the low orb mid-flight, a burst a second after it starts, a
    /// comet mid-crossing, and spread 0 and 1, with the occupancy of each.
    @MainActor @Test func writeEventStills() throws {
        let quiet = LiveFeatures.untapped
        func still(
            _ name: String, spread: Double = 0, seconds: Double = 0,
            fire: (inout FlockEvents, FlockRenderer) -> Void = { _, _ in }
        ) throws {
            let renderer = try fullRenderer()
            renderer.tuning[.spread] = spread
            let target = try renderer.makeTarget(width: Self.width, height: Self.height)
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<Visualizer.snapshotSteps {
                renderer.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
            }
            fire(&renderer.events, renderer)
            for _ in 0..<Int((seconds * 60).rounded()) {
                renderer.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
            }
            renderer.encodeFrame(
                into: target, features: quiet, dt: 1.0 / 60, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            print(
                String(
                    format: "visualizer event %@: occupancy %.3f", name,
                    try renderer.readOccupancy()))
            try writePNG(
                renderer.pixels(of: target),
                to: Self.folder.appendingPathComponent("event-\(name).png"))
        }
        try still("none")
        try still("shock", seconds: 0.3) { events, renderer in
            events.startShock(at: renderer.orbs.orbs[0].position, size: 1)
        }
        try still("burst", seconds: 1) { events, _ in events.startBurst(size: 1) }
        let crossing = TuningValues()[.cometSeconds] / 2
        try still("comet", seconds: crossing) { events, _ in events.startComet(size: 1) }
        try still("spread-0", seconds: 10)
        try still("spread-1", spread: 1, seconds: 10)
    }

    @Test func writeAClip() throws {
        let renderer = try fullRenderer()
        let folder = Self.folder
        let target = try renderer.makeTarget(width: Self.width, height: Self.height)
        let frames = Int(Self.seconds * Self.fps)
        var gpuSeconds: [Double] = []
        let writtenFrames = Set(Self.written.map { Int(($0 * Self.fps).rounded()) })
        // The pattern shaped as the view shapes the live features.
        var shaping = AudioShaping()
        for index in 0..<frames {
            let commands = try #require(renderer.makeCommandBuffer())
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: TestPattern.at(time), mode: .live,
                smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / Self.fps)
            renderer.encodeFrame(
                into: target, features: features, dt: Float(1 / Self.fps),
                headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            if index > 60 { gpuSeconds.append(commands.gpuEndTime - commands.gpuStartTime) }
            if writtenFrames.contains(index) {
                let name = String(format: "frame-%05.2fs.png", time)
                try writePNG(renderer.pixels(of: target), to: folder.appendingPathComponent(name))
            }
        }
        let sorted = gpuSeconds.sorted()
        let mean = gpuSeconds.reduce(0, +) / Double(gpuSeconds.count)
        print(
            String(
                format: "visualizer clip %@: %d particles at %dx%d, GPU %.2f ms mean, %.2f ms p95",
                Self.folder.lastPathComponent, renderer.particleCount, Self.width, Self.height,
                mean * 1000,
                sorted[sorted.count * 95 / 100] * 1000))
    }

    /// RGBA floats in extended linear Display P3, as an 8-bit sRGB PNG.
    private func writePNG(_ pixels: [Float], to url: URL) throws {
        var pixels = pixels
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        let image = try pixels.withUnsafeMutableBytes { bytes in
            try #require(
                CGContext(
                    data: bytes.baseAddress, width: Self.width, height: Self.height,
                    bitsPerComponent: 32, bytesPerRow: Self.width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage())
        }
        let srgb = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: Self.width, height: Self.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: srgb,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        let output = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, output, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
}
