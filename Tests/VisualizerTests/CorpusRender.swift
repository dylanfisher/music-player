import Foundation
import Metal

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A corpus track through the renderer, as the app would draw it (ADR 0273): its cached
/// features replayed frame by frame, the map handed over at the first frame, the track's seed.
/// The flock steps every frame; the frames `draws` names are drawn at headroom 1 and their light
/// grid read back; the frames `holds` names wait for the GPU so a caller can read the frame
/// itself, for a still, a strip or a clip. The renderer's own director, which hears the GPU's
/// counts, records the causes and the timeline the picture is matched against.
final class CorpusRender {
    /// A drawn frame's grid, and the GPU's time drawing it, in milliseconds.
    struct Grid {
        var frame: Int
        var seconds: Double
        var grid: LightGrid
        var gpuMilliseconds: Double
        /// The frame reduced for the descriptors, when asked for.
        var image: [Float]?
    }

    /// What the run's director meant, as a timeline run records it.
    struct Result {
        var seconds: Double
        var causes: [Cause]
        var recorder: TimelineRecorder
        var log: [String]
    }

    /// A frame waiting on the GPU, read once it's done.
    private struct Pending {
        var frame: Int
        var seconds: Double
        var draw: MTLCommandBuffer
        var read: MTLCommandBuffer
        var grid: MTLBuffer
        var image: MTLBuffer?
    }

    static let width = 1920
    static let height = 1080
    /// Frames drawn but not yet read, at most: enough to keep the GPU busy.
    static let depth = 3
    /// Steps between commits, and between waits so the director's counts stay recent, as
    /// `FlockTrackTests` steps.
    static let stepsPerCommit = 30
    static let stepsPerWait = 240

    let renderer: FlockRenderer
    let frameGrid: FrameGrid
    /// Stops a run whose memory grows past the bound; its samples go to the run's log.
    let memory: MemoryGuard
    let target: MTLTexture
    /// The headroom `hdrTarget` is drawn at: HLG's for a clip, a screen's for an HDR still.
    var hdrHeadroom = ClipShaders.hlgHeadroom
    /// The headroom `target` is drawn at: 1, or a snapshot's screen's, whose SDR picture is
    /// then `hdrTarget`'s at an `hdrHeadroom` of 1, as the app keeps a snapshot's frame.
    var headroom: Float = 1
    /// The HDR picture of a frame `hdr` names, drawn by the same tone pass at `hdrHeadroom`.
    private(set) lazy var hdrTarget: MTLTexture? = try? renderer.makeTarget(  // nil: no HDR clip
        width: target.width, height: target.height)
    private var gridBuffers: [MTLBuffer] = []
    private var imageBuffers: [MTLBuffer] = []

    init(
        particles: Int, track: VisualizedTrack, seed: UInt32, map: SongMap?,
        width: Int = CorpusRender.width, height: Int = CorpusRender.height,
        tuning: TuningValues = TuningValues(), memoryLog: URL? = nil
    ) throws {
        memory = try MemoryGuard(log: memoryLog)
        let device = try FlockRenderer.systemDevice()
        renderer = try FlockRenderer(device: device, particleCount: particles)
        renderer.tuning = tuning
        renderer.follow(track: track, seed: seed)
        if let map { renderer.useMap(map) }
        frameGrid = try FrameGrid(
            device: device, columns: LightGrid.columns, rows: LightGrid.rows,
            lit: LightGrid.litLuminance, nearWhite: LightCeiling.nearWhite,
            pastel: LightGrid.pastelChannel,
            imageWidth: PictureDescriptors.width, imageHeight: PictureDescriptors.height)
        target = try renderer.makeTarget(width: width, height: height)
        for _ in 0...Self.depth {
            gridBuffers.append(try frameGrid.makeGridBuffer())
            imageBuffers.append(try frameGrid.makeImageBuffer())
        }
    }

    /// The features a render at `framesPerSecond` hears of `cache`, one a frame. The drums'
    /// hits of the cached frames a render frame passes over are merged into it, as the live
    /// tap holds the hits of every hop since the last call: a hit the tracker reports in one
    /// cached frame would otherwise be lost to a slower render.
    static func heard(_ cache: FeatureCache, framesPerSecond: Double) -> [LiveFeatures] {
        let ratio = cache.framesPerSecond / framesPerSecond
        let frames = Int(Double(cache.features.count) / ratio)
        var passed = 0
        return (0..<frames).map {
            let index = min(
                Int((Double($0 + 1) * ratio).rounded()) - 1, cache.features.count - 1)
            var heard = cache.features[index]
            for skipped in passed..<index {
                heard.drums = heard.drums.merged(with: cache.features[skipped].drums)
            }
            passed = index + 1
            return heard
        }
    }

    /// The run over `features`, one a frame, stepped at `framesPerSecond`, up to `last` frames. `imageEvery` drawn frames, the grid also carries the reduced frame.
    /// `onGrid` gets each drawn frame's grid in order; `onHeld` each frame `holds` names, with
    /// the frame still in `target` (and `hdrTarget` for one `hdr` names); `onStep` each frame
    /// once its director has stepped, with the look it started, if one did, so a caller can
    /// plan frames still to come from the run's own director. `position` gives a frame's
    /// second in the song, by default its own, so a run can hold it through a pause.
    func run(
        features: [LiveFeatures], framesPerSecond: Double,
        last: Int? = nil, position: ((Int) -> Double)? = nil, draws: (Int) -> Bool,
        holds: (Int) -> Bool = { _ in false },
        hdr: (Int) -> Bool = { _ in false }, imageEvery: Int? = nil,
        onGrid: (Grid) throws -> Void = { _ in },
        onHeld: (Int, Double) throws -> Void = { _, _ in },
        onStep: (Int, String?) throws -> Void = { _, _ in }
    ) throws -> Result {
        try Self.onLargeStack {
            let frames = min(features.count, last ?? .max)
            let dt = 1 / framesPerSecond
            var shaping = AudioShaping()
            var causes = CauseRecorder(framesPerSecond: framesPerSecond)
            var recorder = TimelineRecorder(framesPerSecond: framesPerSecond)
            var log = renderer.director.log.lines
            var written = renderer.director.log.written
            var steps = renderer.makeCommandBuffer()
            var stepped = 0
            var pending: [Pending] = []
            var drawnCount = 0
            var seconds = 0.0
            func finish(_ done: Pending) throws {
                done.read.waitUntilCompleted()
                guard done.draw.error == nil, done.read.error == nil else {
                    throw CorpusError.badRender(
                        "frame \(done.frame): \(String(describing: done.draw.error ?? done.read.error))"
                    )
                }
                let cells = frameGrid.cells(done.grid)
                try onGrid(
                    Grid(
                        frame: done.frame, seconds: done.seconds,
                        grid: LightGrid(
                            luminance: cells.luminance, lit: cells.lit, white: cells.white,
                            lumaWhite: cells.lumaWhite),
                        gpuMilliseconds: (done.draw.gpuEndTime - done.draw.gpuStartTime) * 1000,
                        image: done.image.map { frameGrid.pixels($0) }))
            }
            // Each frame in its own pool: its command buffers and encoders are autoreleased, and a
            // whole track's of them kept to the end of the run is tens of gigabytes.
            for frame in 1...max(frames, 1) where frames > 0 {
                try autoreleasepool {
                    try memory.check("frame \(frame)")
                    seconds = Double(frame) / framesPerSecond
                    let live = features[frame - 1]
                    let heard = shaping.features(
                        live: live, mode: .live, smoothingSeconds: renderer.tuning[.audioSmoothing],
                        dt: dt)
                    renderer.songPosition = SongPosition(
                        seconds: position?(frame) ?? seconds, seeks: 0)
                    if draws(frame) {
                        if let steps, stepped > 0 {
                            steps.commit()
                            stepped = 0
                        }
                        let slot = drawnCount % (Self.depth + 1)
                        drawnCount += 1
                        guard let draw = renderer.makeCommandBuffer(),
                            let read = renderer.makeCommandBuffer()
                        else { throw CorpusError.badRender("no command buffer") }
                        renderer.secondTone =
                            hdr(frame) ? hdrTarget.map { ($0, hdrHeadroom) } : nil
                        renderer.encodeFrame(
                            into: target, features: heard, dt: Float(dt), headroom: headroom,
                            on: draw)
                        renderer.secondTone = nil
                        draw.commit()
                        frameGrid.encodeGrid(of: target, into: gridBuffers[slot], on: read)
                        let image = imageEvery.map { drawnCount % $0 == 1 || $0 == 1 } == true
                        if image {
                            frameGrid.encodeImage(of: target, into: imageBuffers[slot], on: read)
                        }
                        read.commit()
                        pending.append(
                            Pending(
                                frame: frame, seconds: seconds, draw: draw, read: read,
                                grid: gridBuffers[slot], image: image ? imageBuffers[slot] : nil))
                        if holds(frame) {
                            for done in pending { try finish(done) }
                            pending.removeAll()
                            try onHeld(frame, seconds)
                        } else if pending.count > Self.depth {
                            try finish(pending.removeFirst())
                        }
                        steps = renderer.makeCommandBuffer()
                    } else {
                        guard let buffer = steps else {
                            throw CorpusError.badRender("no command buffer")
                        }
                        renderer.encodeStep(features: heard, dt: Float(dt), on: buffer)
                        stepped += 1
                        if frame % Self.stepsPerCommit == 0 {
                            buffer.commit()
                            if frame % Self.stepsPerWait == 0 { buffer.waitUntilCompleted() }
                            steps = renderer.makeCommandBuffer()
                            stepped = 0
                        }
                    }
                    guard let direction = renderer.direction else {
                        throw CorpusError.badRender("the director is off")
                    }
                    let trace = renderer.director.trace(direction)
                    let started = recorder.record(
                        seconds: seconds, direction: direction, trace: trace, focus: renderer.focus,
                        camera: camera)
                    causes.record(
                        seconds: seconds, features: heard, direction: direction, trace: trace,
                        lookStarted: started)
                    try onStep(frame, started)
                    if renderer.director.log.written != written {
                        log += renderer.director.log.lines(after: written) ?? ["(log lines lost)"]
                        written = renderer.director.log.written
                    }
                }
            }
            steps?.commit()
            for done in pending { try finish(done) }
            steps?.waitUntilCompleted()
            causes.finish(at: seconds)
            recorder.finish(at: seconds)
            try memory.check("the end", force: true)
            print("visualizer corpus memory: peak \(memory.peak >> 20) MB")
            return Result(seconds: seconds, causes: causes.causes, recorder: recorder, log: log)
        }
    }

    /// Runs `body` on a thread with a 64 MB stack and waits for it. A test runs on a pool thread
    /// with 512 KB, and a debug build's director chain from the render loop down to
    /// `ShapeMix.mixed` (`Director.step` 58 KB, `onBeat` 54 KB, `makeUniforms` 50 KB,
    /// `LookDirector.change` 23 KB, `Tune.spec` 21 KB, `changeLook` 18 KB and more) reached 474 KB
    /// on one track, so a longer run overflowed (SIGBUS on 2026-12-12). The release frames are a
    /// fraction of that.
    private static func onLargeStack<T>(_ body: () throws -> T) throws -> T {
        try withoutActuallyEscaping(body) { body in
            nonisolated(unsafe) var outcome: Swift.Result<T, any Error>?
            nonisolated(unsafe) var work: (() throws -> T)? = body
            let finished = DispatchSemaphore(value: 0)
            let thread = Thread {
                outcome = Swift.Result { try work!() }
                // The thread outlives the run, and `body` mustn't.
                work = nil
                finished.signal()
            }
            thread.stackSize = 64 << 20
            thread.start()
            finished.wait()
            return try outcome!.get()
        }
    }

    /// The camera the last frame was posed from, its floor and the burst's scatter; nil before
    /// a frame.
    var camera: CameraReading? {
        renderer.pose.map {
            CameraReading($0, floor: renderer.cameraFloor, scatter: renderer.events.scatter)
        }
    }

    /// The frame now in `target`, read back as RGBA floats.
    func pixels() throws -> [Float] { try renderer.pixels(of: target) }

    /// The frame now in `target`, reduced for the descriptors.
    func reducedImage() throws -> [Float] {
        guard let commands = renderer.makeCommandBuffer() else {
            throw CorpusError.badRender("no command buffer")
        }
        frameGrid.encodeImage(of: target, into: imageBuffers[0], on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        return frameGrid.pixels(imageBuffers[0])
    }
}
