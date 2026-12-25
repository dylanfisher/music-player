import Choreography
import Foundation
import Metal
import QuartzCore
import Testing

@testable import Choreography
@testable import Visualizer

/// The flock's frames into a layer of their own, on no screen (ADR 0423, ADR 0524).
@Suite(.serialized, .largeStack) struct FlockFramesTests {
    private static let size = CGSize(width: 320, height: 180)

    /// Frames of a small flock, playing nothing, that draw into the layer returned under the
    /// lock returned, at one a second, so the first, slow to start, is no long one.
    private static func frames(_ times: GPUTimes = GPUTimes()) throws -> (
        FlockFrames, CAMetalLayer, NSLock
    ) {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 4096, tuning: TuningValues(), gpuTimes: times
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

    /// The frames draw to another display's layer too while its window can be seen, and only then
    /// (ADR 0533). Fails if the frame's other views are left out, or a covered one is drawn.
    @Test func theFramesDrawToTheOtherDisplaysThatAreSeen() throws {
        let (frames, first, _) = try Self.frames()
        let layer = CAMetalLayer()
        layer.device = first.device
        layer.pixelFormat = FlockRenderer.pixelFormat
        layer.drawableSize = CGSize(width: 200, height: 100)
        let other = OtherDisplay(
            id: 7, layer: layer, part: ViewPart(width: 200, height: 100), refresh: 0.001,
            headroom: 1)
        frames.show(part: nil, on: [other])
        _ = frames.frame()
        #expect(other.framesDrawn == 1)
        frames.take([.others([OtherDisplay.State(id: 7, headroom: 1, isSeen: false)])])
        _ = frames.frame()
        #expect(other.framesDrawn == 1)
        frames.take([.others([OtherDisplay.State(id: 7, headroom: 1, isSeen: true)])])
        _ = frames.frame()
        #expect(other.framesDrawn == 2)
    }

    /// The scene, the last pass and the other display's view are each committed in the frames'
    /// order, or the next frame could start before one of them has ended (ADR 0580).
    @Test func everyBufferOfAFrameIsInTheOrder() throws {
        let (frames, first, _) = try Self.frames()
        let layer = CAMetalLayer()
        layer.device = first.device
        layer.pixelFormat = FlockRenderer.pixelFormat
        layer.drawableSize = CGSize(width: 200, height: 100)
        let other = OtherDisplay(
            id: 7, layer: layer, part: ViewPart(width: 200, height: 100), refresh: 0.001,
            headroom: 1)
        _ = frames.frame()
        let before = try #require(frames.order).committed
        frames.show(part: nil, on: [other])
        _ = frames.frame()
        #expect(try #require(frames.order).committed == before + (frames.tookDrawableLast ? 3 : 2))
        #expect(other.framesDrawn == 1)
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

    /// A frame drawn with its last pass on a command buffer of its own is the frame drawn whole,
    /// bit for bit, over frames that sort and trail. Fails if the split leaves out, or reads
    /// after its time, anything the pass draws from.
    @Test func theLastPassOnItsOwnBufferDrawsTheSamePicture() throws {
        func draw(apart: Bool) throws -> [Float] {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 50_000)
            // One kernel throughout, and no room for the accents: a lean kernel or the accents'
            // would come in once compiled, partway through either run.
            renderer.steerKernel = { pipelines, _ in pipelines.steerPipeline }
            let target = try renderer.makeTarget(width: 320, height: 180)
            for index in 0..<20 {
                let commands = try #require(renderer.makeCommandBuffer())
                let tone = try #require(
                    renderer.encodeScene(
                        width: 320, height: 180,
                        features: DirectorTests.hard(Double(index) / 60), dt: 1.0 / 60,
                        headroom: 2, on: commands))
                let last = apart ? try #require(renderer.makeCommandBuffer()) : commands
                if apart { commands.commit() }
                renderer.encodeTone(tone, into: target, on: last)
                last.commit()
                // The scene's handlers hand the director its counts, so both are waited for.
                commands.waitUntilCompleted()
                last.waitUntilCompleted()
                #expect(last.error == nil && commands.error == nil)
            }
            return try renderer.pixels(of: target)
        }
        let whole = try draw(apart: false)
        #expect(whole.contains { $0 > 0.01 && $0 < 1 })
        #expect(try draw(apart: true) == whole)
    }

    /// The drawable is taken last once the layer has kept its size a while, and first on the
    /// frame after a new size, for a capture, and with the switch off; no frame is left counted
    /// as on the GPU. Fails if a resize or a capture meets the late order, or a frame is lost.
    @Test func theDrawableIsTakenLastButForAResizeOrACapture() throws {
        let times = GPUTimes()
        let (frames, layer, lock) = try Self.frames(times)
        func draw() -> Bool {
            _ = frames.frame()
            return frames.tookDrawableLast
        }
        #expect(!draw())
        Thread.sleep(forTimeInterval: FlockFrames.settleSeconds + 0.01)
        #expect(draw())
        #expect(draw())
        lock.withLock { layer.drawableSize = CGSize(width: 200, height: 100) }
        #expect(!draw())
        #expect(frames.renderer.sceneSize?.width == 200)
        Thread.sleep(forTimeInterval: FlockFrames.settleSeconds + 0.01)
        #expect(draw())
        let captured = DispatchSemaphore(value: 0)
        frames.take([
            .capture { result in
                if case .success = result { captured.signal() }
            }
        ])
        #expect(!draw())
        #expect(captured.wait(timeout: .now() + 10) == .success)
        #expect(draw())
        frames.takesDrawableLast = false
        #expect(!draw())
        let done = try #require(frames.renderer.makeCommandBuffer())
        done.commit()
        done.waitUntilCompleted()
        let limit = Date(timeIntervalSinceNow: 5)
        var counted = times.committing()
        while counted != 1, Date() < limit {
            times.dropped()
            Thread.sleep(forTimeInterval: 0.01)
            counted = times.committing()
        }
        #expect(counted == 1)
        #expect(times.takeFailure() == nil)
    }

    /// While the pacer holds the frames apart, a tick before the next is due draws nothing; with
    /// the switch off each draws. Fails if the frames don't ask the pacer, or the switch keeps it.
    @Test func aTickBetweenHeldFramesDrawsNone() throws {
        let (frames, _, _) = try Self.frames()
        let refresh = 0.1
        let display = FrameDisplay(
            refresh: refresh, longest: refresh, granularity: refresh, isFullScreen: true)
        frames.take([.display(display)])
        let now = CACurrentMediaTime()
        for sample in stride(from: now - 2, to: now, by: refresh) {
            _ = frames.pacer.step(own: 0.15, sampledAt: sample, display: display, now: sample)
        }
        #expect(frames.pacer.hold?.interval == 2 * refresh)
        #expect(frames.frame() != nil)
        #expect(frames.frame() == nil)
        frames.pacesEvenly = false
        Thread.sleep(forTimeInterval: 2 * refresh)
        #expect(frames.frame() != nil)
        #expect(frames.frame() != nil)
    }
}
