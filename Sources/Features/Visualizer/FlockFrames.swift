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
    /// Whether the tuning panel is open, so the frames report what it shows.
    case panel(Bool)
    case position(PlayReport)
    /// The track playing started again as another item.
    case restart
    case map(SongMap)
    /// The map of the track playing, once it has its sound layers.
    case layers(SongMap)
    /// A line for the director's log.
    case note(String)
    case fire(FlockRenderer.HandEvent)
    case nextLook
    /// Keep the next frame drawn for a snapshot (ADR 0377).
    case capture(FrameCapture.Done)
}

/// What a frame tells main: for the stats line, the tuning panel's readouts and chart.
struct FrameReport: Sendable {
    /// What only the tuning panel shows, built and copied only while it's open.
    struct Panel: Sendable {
        var frames: FrameStats
        var lastStep: Float
        var sceneSize: TuningReadouts.Size?
        var occupancy: Double?
        var focus: FocusFigure?
        var directorLog: DirectorLog
        var direction: Direction?
        /// The director's readout, nil with it off.
        var directorReadout: [String]?
        /// What drives the director's count and phrases, nil with it off.
        var beatSource: BeatSource?
        /// The look on screen and the change that brought it, nil with the director off.
        var look: LookStatus?
        /// Who leads each channel and the track's cast (99u2), nil with the director off.
        var leads: LeadVoice?
        var cast: TrackCast?
        /// The director's plan and the position it plans from, for the song strip.
        var plan: SongPlan?
        var planSeconds: Double?
    }

    var now: Double
    /// The screen's frame interval, which the frames step by.
    var nominalSeconds: Double
    var stats: VisualizerModel.Stats
    var features: LiveFeatures
    var particles: Int
    /// Nil while the panel is closed.
    var panel: Panel?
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
    private var panelShown = false
    /// When the density field's thinning changed and a map or its layers arrived, the frame
    /// before's CPU time and this frame's wait for its drawable, for a snapshot (ADR 0410).
    private var thinningChanged = RecentTimes()
    private var mapArrived = RecentTimes()
    private var cpuSeconds: Double?
    private var drawableWait: Double?
    /// The snapshots waiting for a frame to be drawn.
    var captures: [FrameCapture.Done] = []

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
        report(now: CACurrentMediaTime(), panel: false)
    }

    /// What the panel shows now.
    var panel: FrameReport.Panel {
        FrameReport.Panel(
            frames: model.frames, lastStep: model.lastStep,
            sceneSize: renderer.sceneSize.map {
                TuningReadouts.Size(width: $0.width, height: $0.height)
            },
            occupancy: renderer.occupancy.map(Double.init), focus: renderer.focus,
            directorLog: renderer.director.log,
            direction: renderer.direction,
            directorReadout: tuning.isOn(.director) ? renderer.director.readout : nil,
            beatSource: tuning.isOn(.director) ? renderer.director.beatSource : nil,
            look: tuning.isOn(.director) ? renderer.director.lookStatus : nil,
            leads: tuning.isOn(.director) ? renderer.director.leadVoice : nil,
            cast: tuning.isOn(.director) ? renderer.director.cast : nil,
            plan: renderer.director.plan,
            // The director moves the reported position back by Map Lead (`Director.step`).
            planSeconds: renderer.songPosition.map { $0.seconds - Double(tuning.float(.mapLead)) })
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
            case .panel(let shown): panelShown = shown
            case .position(let report): position.take(report)
            case .restart: renderer.restartTrack()
            case .map(let map):
                mapArrived.record(CACurrentMediaTime())
                renderer.useMap(map)
            case .layers(let map):
                mapArrived.record(CACurrentMediaTime())
                renderer.useLayers(map)
            case .note(let text): renderer.note(text)
            case .fire(let event): renderer.fire(event)
            case .nextLook: renderer.nextLook()
            case .capture(let done): captures.append(done)
            }
        }
    }

    /// What the window shows; the tap is on while it's open. Closed, it lets go of the layer,
    /// so the view, on main, frees it.
    func window(open: Bool, visible: Bool, miniaturized: Bool) {
        if !open {
            layer = nil
            failCaptures(
                VisualizerError(description: "The window closed before a frame was drawn."))
        }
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
        if model.scale.splatThinning != renderer.splatThinning { thinningChanged.record(now) }
        renderer.splatThinning = model.scale.splatThinning
        model.drawNote = renderer.tileNote
        features = shaping.features(
            live: live, mode: tuning.choice(.audio, as: AudioMode.self),
            smoothingSeconds: tuning[.audioSmoothing], dt: Double(dt))
        let layer = layer
        let asked = CACurrentMediaTime()
        let next = drawableLock.withLock { layer?.nextDrawable() }
        drawableWait = CACurrentMediaTime() - asked
        guard let drawable = next, let commands = renderer.makeCommandBuffer() else {
            return report(now: now, panel: panelShown)
        }
        let capture = startCapture(width: drawable.texture.width, height: drawable.texture.height)
        renderer.encodeFrame(
            into: drawable.texture, features: features, dt: dt, headroom: headroom, on: commands)
        if let capture {
            finishCapture(
                capture, headroom: headroom, pacing: model.pacing(now: now, nominal: nominal),
                conditions: conditions(now: now), on: commands)
        }
        commands.present(drawable)
        let times = gpuTimes
        commands.addCompletedHandler { done in
            times.record(done.gpuEndTime - done.gpuStartTime, at: CACurrentMediaTime())
        }
        commands.commit()
        cpuSeconds = CACurrentMediaTime() - now
        return report(now: now, panel: panelShown)
    }

    /// What a snapshot of the frame drawn at `now` records of the frames and the Mac
    /// (ADR 0410).
    private func conditions(now: Double) -> VisualizerSnapshot.Conditions {
        var load = [0.0, 0, 0]
        let loads = Int(getloadavg(&load, 3))
        #if DEBUG
            let debug = true
        #else
            let debug = false
        #endif
        return VisualizerSnapshot.Conditions(
            framesPerSecond: framesPerSecond, cpuMilliseconds: cpuSeconds.map { $0 * 1000 },
            drawableWaitMilliseconds: drawableWait.map { $0 * 1000 },
            gpuMilliseconds: gpuTimes.seconds.map { $0 * 1000 },
            thinningChanges: thinningChanged.count(now: now),
            thinningSeconds: thinningChanged.secondsSince(now: now),
            steerKernel: renderer.snapshotSteerKernel,
            readyKernels: renderer.pipelines.steers.ready.count,
            accents: renderer.drewAccents,
            mapSeconds: mapArrived.secondsSince(now: now),
            particlesSet: tuning.changes.contains(.particles),
            thermalState: "\(ProcessInfo.processInfo.thermalState)",
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            loadAverage: Array(load.prefix(max(loads, 0))), debugBuild: debug)
    }

    private func report(now: Double, panel: Bool) -> FrameReport {
        FrameReport(
            now: now, nominalSeconds: nominalSeconds, stats: model.stats, features: features,
            particles: renderer.particleCount,
            panel: panel ? self.panel : nil)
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
        return try FlockRenderer.image(&pixels, width: width, height: height)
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
        follower.layered = { self.post(.layers($0)) }
        follower.failed = { self.post(.note($0)) }
        follower.restarted = { self.post(.restart) }
        follower.reported = { self.post(.position($0)) }
    }
}
