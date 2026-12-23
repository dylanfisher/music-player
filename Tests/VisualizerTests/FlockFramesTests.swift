import Choreography
import Foundation
import Metal
import QuartzCore
import Testing

@testable import Visualizer

/// The flock's frames into a layer of their own, on no screen (ADR 0423, ADR 0524).
@Suite(.serialized, .largeStack) struct FlockFramesTests {
    private static let size = CGSize(width: 320, height: 180)

    /// Frames of a small flock, playing nothing, that draw into the layer returned under the
    /// lock returned, at one a second, so the first, slow to start, is no long one.
    private static func frames() throws -> (FlockFrames, CAMetalLayer, NSLock) {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 4096, tuning: TuningValues(), gpuTimes: GPUTimes()
        ) { _ in }
        let layer = CAMetalLayer()
        layer.device = renderer.device
        layer.pixelFormat = FlockRenderer.pixelFormat
        layer.drawableSize = size
        let lock = NSLock()
        frames.attach(layer, sizedUnder: lock)
        frames.take([.framesPerSecond(1)])
        frames.window(open: true, visible: true, miniaturized: false)
        return (frames, layer, lock)
    }

    /// The frame that waits 60 ms for its drawable is itself the long line, with the wait on it.
    /// Fails if the interval goes to the frame after, as it did.
    @Test func aLongWaitIsOnTheLongFramesOwnLine() throws {
        let (frames, _, lock) = try Self.frames()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "flock-frames-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(FrameLog.fileName)
        frames.take([.frameLog(FrameLog(file: file))])
        for _ in 0..<3 { _ = frames.frame() }
        frames.take([.framesPerSecond(120)])
        let held = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            lock.withLock {
                held.signal()
                Thread.sleep(forTimeInterval: 0.06)
            }
        }
        held.wait()
        _ = frames.frame()
        _ = frames.frame()
        // Hidden, the frames stop, and a dump that waits for more is written.
        frames.window(open: true, visible: false, miniaturized: false)
        FrameLog.finishWriting()
        let text = try String(contentsOf: file, encoding: .utf8)
        let long = try #require(
            text.components(separatedBy: "\n").first { $0.hasPrefix("  0.000") })
        func number(after name: String) throws -> Double {
            let rest = try #require(long.components(separatedBy: name).dropFirst().first)
            return try #require(Double(rest.prefix { $0.isNumber || $0 == "." }))
        }
        #expect(try number(after: "wait ") >= 50)
        #expect(try number(after: "frame ") >= 50)
    }
}
