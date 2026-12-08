import CoreGraphics
import Foundation
import ImageIO
import Metal
import Testing
import UniformTypeIdentifiers

@testable import Analysis
@testable import Visualizer

/// Features as the live analysis would give them for a steady track at 120 BPM: a kick on
/// every beat (the low onset), a snare on two and four (the mid), hats on the eighths (the
/// high), the low bands following the kick and the others moving slowly.
enum GeneratedFeatures {
    static let beatSeconds = 0.5
    static let pulseSeconds = 0.15

    static func at(_ seconds: Double) -> LiveFeatures {
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / pulseSeconds))
        }
        let kick = pulse(every: beatSeconds)
        let snare = pulse(every: 2 * beatSeconds, offset: beatSeconds)
        let hat = pulse(every: beatSeconds / 2, offset: beatSeconds / 4)
        var bands = SIMD16<Float>.zero
        for index in 0..<16 {
            let band = Float(index)
            let drift = 0.5 + 0.3 * Float(sin(seconds * 0.4 + Double(index) * 0.7))
            switch index {
            case 0..<5: bands[index] = min(1, 0.45 + 0.5 * kick - 0.03 * band)
            case 5..<11: bands[index] = min(1, drift * 0.8 + 0.3 * snare)
            default: bands[index] = min(1, drift * 0.6 + 0.3 * hat)
            }
        }
        return LiveFeatures(
            bands: bands, level: 0.55 + 0.25 * kick, onsets: SIMD3(kick, snare, hat),
            isTapped: true)
    }
}

/// A clip of frames from `GeneratedFeatures`, written as PNGs under `.build/visualizer-clip/`
/// for a person to look at, with the GPU time per frame at the full particle count. It takes
/// about a minute, so it runs only when `VISUALIZER_CLIP` is set.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CLIP"] != nil))
struct FlockClipTests {
    static let width = 1920
    static let height = 1080
    static let fps = 120.0
    static let seconds = 20.0
    /// The frames written, in seconds; 10.0 is on a kick.
    static let written: [Double] = [2, 6, 10, 10.1, 14.3, 19.9]

    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/visualizer-clip")

    private func fullRenderer() throws -> FlockRenderer {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let device = try FlockRenderer.systemDevice()
        return try FlockRenderer(
            device: device, particleCount: FlockRenderer.particleCount(for: device))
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

    @Test func writeAClip() throws {
        let renderer = try fullRenderer()
        let folder = Self.folder
        let target = try renderer.makeTarget(width: Self.width, height: Self.height)
        let frames = Int(Self.seconds * Self.fps)
        var gpuSeconds: [Double] = []
        let writtenFrames = Set(Self.written.map { Int(($0 * Self.fps).rounded()) })
        for index in 0..<frames {
            let commands = try #require(renderer.makeCommandBuffer())
            let time = Double(index) / Self.fps
            renderer.encodeFrame(
                into: target, features: GeneratedFeatures.at(time), dt: Float(1 / Self.fps),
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
                format: "visualizer clip: %d particles at %dx%d, GPU %.2f ms mean, %.2f ms p95",
                renderer.particleCount, Self.width, Self.height, mean * 1000,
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
