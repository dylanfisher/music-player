import Analysis
import Choreography
import Foundation
import Metal
import Playback
import QuartzCore

/// What main posts the frames (ADR 0278), in the order main produced it: what it read after a
/// frame or before a key that changed, the played position's reports, a restart, a map, a
/// note, a key.
enum FrameInput: Sendable {
    case tuning(TuningValues)
    case paused(Bool)
    /// One step while paused.
    case step
    /// A track change, with the seed of its picks.
    case track(VisualizedTrack?, seed: UInt32)
    /// The output in use changed; nil, none to tap.
    case output((any PlayedAudio)?)
    case headroom(Float)
    case framesPerSecond(Int)
    case position(PlayReport)
    /// The track playing started again as another item.
    case restart
    case map(SongMap)
    /// A line for the director's log.
    case note(String)
    case fire(FlockRenderer.HandEvent)
    case nextLook
}

/// What a frame tells main: for the stats line, the tuning panel's readouts and chart.
struct FrameReport: Sendable {
    var now: Double
    var model: VisualizerModel
    var features: LiveFeatures
    var particles: Int
    var sceneSize: TuningReadouts.Size?
    var occupancy: Double?
    var directorLog: DirectorLog
    var direction: Direction?
    /// The director's readout, nil with it off.
    var directorReadout: [String]?
}

/// The flock's frames (ADR 0278): the renderer, with its director, the audio analysis, the
/// frame model and the played position, and a frame drawn into the view's layer. It touches no
/// AppKit, and only `RenderLoop` calls it, on its queue.
final class FlockFrames: RenderBody {
    let renderer: FlockRenderer
    private let output = OutputSlot()
    private let audio: FlockAudio
    private var layer: CAMetalLayer?
    /// Held while a drawable is taken from `layer` and while main resizes it.
    private var drawableLock = NSLock()
    /// The device's particle tier, which the Particles parameter's default stands for.
    private let tier: Int
    /// The particle count the renderer was last built for.
    private var builtParticles: Int
    /// A count the renderer couldn't be built for, so it isn't tried again each frame.
    private var refusedParticles: Int?
    private let problem: @Sendable (String) -> Void
    private var shaping = AudioShaping()
    private var model: VisualizerModel
    private var features = LiveFeatures.untapped
    private let gpuTimes: GPUTimes
    private var tuning: TuningValues
    private var headroom: Float = 1
    private var framesPerSecond = 60
    private var position = PlayPosition()

    /// `problem` hears, on any thread, a particle count the GPU refused.
    init(
        renderer: FlockRenderer, tier: Int, tuning: TuningValues, gpuTimes: GPUTimes,
        problem: @escaping @Sendable (String) -> Void
    ) {
        self.renderer = renderer
        self.tier = tier
        self.tuning = tuning
        self.gpuTimes = gpuTimes
        self.problem = problem
        builtParticles = renderer.capacity
        model = VisualizerModel(particles: renderer.capacity)
        let output = output
        audio = FlockAudio { output.audio }
    }

    /// Draws into `layer` from now on, taking each drawable under `lock`, which main holds
    /// while it resizes the layer's drawables.
    func attach(_ layer: CAMetalLayer, sizedUnder lock: NSLock) {
        self.layer = layer
        drawableLock = lock
    }

    /// The report before the first frame.
    var report: FrameReport {
        report(now: CACurrentMediaTime())
    }

    func take(_ inputs: [FrameInput]) {
        for input in inputs {
            switch input {
            case .tuning(let values): tuning = values
            case .paused(let paused): model.isPaused = paused
            case .step: model.stepOnce()
            case .track(let track, let seed): renderer.follow(track: track, seed: seed)
            case .output(let audio): output.audio = audio
            case .headroom(let headroom): self.headroom = headroom
            case .framesPerSecond(let rate): framesPerSecond = rate
            case .position(let report): position.take(report)
            case .restart: renderer.restartTrack()
            case .map(let map): renderer.useMap(map)
            case .note(let text): renderer.note(text)
            case .fire(let event): renderer.fire(event)
            case .nextLook: renderer.nextLook()
            }
        }
    }

    /// What the window shows; the tap is on while it's open. Closed, it lets go of the layer,
    /// so the view, on main, frees it.
    func window(open: Bool, visible: Bool, miniaturized: Bool) {
        if !open { layer = nil }
        model.isOpen = open
        model.isVisible = visible
        model.isMiniaturized = miniaturized
        audio.isTapping = model.isTapping
    }

    private var nominalSeconds: Double { 1 / Double(max(framesPerSecond, 1)) }

    func frame() -> FrameReport? {
        let now = CACurrentMediaTime()
        applyParticles(tuning)
        renderer.tuning = tuning
        let nominal = nominalSeconds
        // The analysis reads what has played each frame, paused or not, so it doesn't fall
        // behind.
        let live = audio.features(now: now)
        renderer.songPosition = position.position(at: now)
        // Paused with no step asked for, the frame is drawn again with a step of zero, so the
        // panel's changes and a resize still show.
        let dt =
            model.step(
                now: now, nominal: nominal,
                timestep: tuning.choice(.timestep, as: TimestepMode.self),
                halving: tuning.isOn(.halving)) ?? 0
        if model.particles != renderer.particleCount { renderer.draw(count: model.particles) }
        model.observe(sample: gpuTimes.sample, nominal: nominal, now: now)
        renderer.splatThinning = model.scale.splatThinning
        model.drawNote = renderer.tileNote
        features = shaping.features(
            live: live, mode: tuning.choice(.audio, as: AudioMode.self),
            smoothingSeconds: tuning[.audioSmoothing], dt: Double(dt))
        let layer = layer
        guard let drawable = drawableLock.withLock({ layer?.nextDrawable() }),
            let commands = renderer.makeCommandBuffer()
        else { return report(now: now) }
        renderer.encodeFrame(
            into: drawable.texture, features: features, dt: dt, headroom: headroom, on: commands)
        commands.present(drawable)
        let times = gpuTimes
        commands.addCompletedHandler { done in
            times.record(done.gpuEndTime - done.gpuStartTime, at: CACurrentMediaTime())
        }
        commands.commit()
        return report(now: now)
    }

    private func report(now: Double) -> FrameReport {
        FrameReport(
            now: now, model: model, features: features, particles: renderer.particleCount,
            sceneSize: renderer.sceneSize.map {
                TuningReadouts.Size(width: $0.width, height: $0.height)
            },
            occupancy: renderer.occupancy.map(Double.init), directorLog: renderer.director.log,
            direction: renderer.direction,
            directorReadout: tuning.isOn(.director) ? renderer.director.readout : nil)
    }

    /// Builds the particles again when the Particles parameter asks for another count.
    private func applyParticles(_ values: TuningValues) {
        let wanted = values.particles(tier: tier)
        guard wanted != builtParticles else {
            refusedParticles = nil
            model.refused = nil
            return
        }
        guard wanted != refusedParticles else { return }
        do {
            try renderer.rebuild(capacity: wanted)
            builtParticles = wanted
            refusedParticles = nil
            model.restartParticles(at: wanted)
            model.refused = nil
        } catch {
            refusedParticles = wanted
            model.refused = wanted
            problem("Couldn't make \(wanted.formatted()) particles: \(error)")
        }
    }

    /// Steps the flock `steps` frames at 60 a second without drawing, then draws one frame of
    /// `width` by `height`, mapped for SDR, for `--snapshot-of visualizer`.
    func still(afterSteps steps: Int, width: Int, height: Int) throws -> CGImage {
        applyParticles(tuning)
        renderer.tuning = tuning
        guard let commands = renderer.makeCommandBuffer() else {
            throw VisualizerError(description: "The GPU couldn't step the flock.")
        }
        for _ in 0..<steps {
            renderer.encodeStep(
                features: audio.features(now: CACurrentMediaTime()), dt: 1.0 / 60, on: commands)
        }
        let target = try renderer.makeTarget(width: width, height: height)
        renderer.encodeFrame(
            into: target, features: audio.features(now: CACurrentMediaTime()), dt: 1.0 / 60,
            headroom: 1, on: commands)
        commands.commit()
        var pixels = try renderer.pixels(of: target)
        return try pixels.withUnsafeMutableBytes { bytes -> CGImage in
            guard
                let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3),
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                    bytesPerRow: width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue),
                let made = context.makeImage()
            else { throw VisualizerError(description: "Couldn't make the still.") }
            return made
        }
    }
}

/// The output `FlockAudio` reads, which inputs from main change.
private final class OutputSlot {
    var audio: (any PlayedAudio)?
}

extension RenderLoop where Body.Input == FrameInput {
    /// Posts what `follower` hears to the frames as it hears it: a restart crosses with the
    /// reports around it, in their order, so no frame plans the new start from the old
    /// position.
    @MainActor func follow(_ follower: SongFollower) {
        follower.mapped = { self.post(.map($0)) }
        follower.failed = { self.post(.note($0)) }
        follower.restarted = { self.post(.restart) }
        follower.reported = { self.post(.position($0)) }
    }
}
