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
    /// The most frames a second, nil for the display's own rate.
    case frameRateLimit(Int?)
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
    /// A key of the audition of looks (ADR 0447).
    case audition(LookAudition.Press)
    /// Keep the next frame drawn for a snapshot (ADR 0377).
    case capture(FrameCapture.Done)
    /// The screens changed, and whether the display link restarted (ADR 0422).
    case screen(restarted: Bool)
    /// Where the frame journal's dumps go (ADR 0423).
    case frameLog(FrameLog)
    /// The display the window is on, and whether the window fills it.
    case display(FrameDisplay)
    /// Whether to sample the color on screen, for the room's lights.
    case lights(Bool)
    /// What changed of the other displays that show the flock (ADR 0533).
    case others([OtherDisplay.State])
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
    /// The audition's label for the window, and how many it has made, so main shows each once
    /// (ADR 0449).
    var caption: LookCaption?
    var captions = 0
    /// Whether the audition's mode is on, for the window's mark.
    var auditioning = false
    /// The color for the room's lights, the screen's `ScreenSample.lead` on; nil while they take none.
    var screenColor: LightColor?
}

/// The flock's frames (ADR 0278): the renderer, with its director, the audio analysis, the
/// frame model and the played position, and a frame drawn into the view's layer. It touches no
/// AppKit, and only `RenderLoop` calls it, on its queue.
final class FlockFrames: RenderBody {
    let renderer: FlockRenderer
    private let output = OutputSlot()
    private let audio: FlockAudio
    private var layer: CAMetalLayer?
    /// The other displays that show the flock (ADR 0533), none but while it's on every display.
    private let others = OtherDisplays()
    /// Held while a drawable is taken from `layer` and while main resizes it.
    private var drawableLock = NSLock()
    /// Whether a frame takes its drawable last, unless `VISUALIZER_DRAWABLE_LAST=0`, read once,
    /// for comparing the two (ADR 0524); a test sets its own.
    static let drawableLast =
        ProcessInfo.processInfo.environment["VISUALIZER_DRAWABLE_LAST"] != "0"
    var takesDrawableLast = FlockFrames.drawableLast
    /// Holds the frames apart while the GPU can't make the display's rate, unless
    /// `VISUALIZER_EVEN_PACING=0`, read once (ADR 0524); a test sets its own.
    static let evenPacing = ProcessInfo.processInfo.environment["VISUALIZER_EVEN_PACING"] != "0"
    var pacesEvenly = FlockFrames.evenPacing
    var pacer = FramePacer()
    /// How long after a new size or a dropped frame the drawable is taken first.
    static let settleSeconds = 0.5
    private var layerSize = CGSize.zero
    private var unsettledAt = -Double.infinity
    /// Whether the last frame took its drawable last, for a test.
    private(set) var tookDrawableLast = false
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
    /// The audition of looks (ADR 0447), and the play's seed its rolls are drawn from.
    private(set) var audition = LookAudition()
    private var seed: UInt32 = 0
    /// Whether a frame has drawn the flock, after which it is never started over.
    private var flockSeen = false
    /// The screen's headroom, and the one the frame is drawn for, which follows it (ADR 0532).
    private var headroom: Float = 1
    private var follow = HeadroomFollow()
    private var shownHeadroom: Float { follow.value ?? headroom }
    private var framesPerSecond = 60
    private var frameRateLimit: Int?
    private var position = PlayPosition()
    private var panelShown = false
    /// The color on screen for the room's lights, nil when they take none.
    private var screenSample: ScreenSample?
    /// When the density field's thinning changed and a map or its layers arrived, the frame
    /// before's CPU time and this frame's wait for its drawable, for a snapshot (ADR 0410).
    private var thinningChanged = RecentTimes()
    private var mapArrived = RecentTimes()
    private var cpuSeconds: Double?
    private var drawableWait: Double?
    private var gpuSample: GPUTimes.Sample?
    /// How many frames were on the GPU when the last frame was committed, it among them, nil
    /// if it took no drawable.
    private var inFlight: Int?
    /// The last seconds of frames and what happened between them, dumped to `frameLog` after
    /// a long frame (ADR 0423); and what the journal last heard, so it notes only changes.
    private var journal = FrameJournal()
    private var frameLog = FrameLog(file: nil)
    private var lastFrameAt: Double?
    /// The last frame, recorded when the next one starts, which ends its interval; the CPU time
    /// of the one being drawn, by part; what main's inputs took since it; and the drawables the
    /// screen showed since the frame before, in an array that keeps its room.
    private var drawn: FrameJournal.Frame?
    private var cpu = FrameJournal.CPU()
    private var inputSeconds = 0.0
    private var presented: [GPUTimes.Presented] = {
        var made: [GPUTimes.Presented] = []
        made.reserveCapacity(GPUTimes.mostPresented)
        return made
    }()
    private var drawableID: Int?
    private var display = FrameDisplay(
        refresh: 1.0 / 60, longest: 1.0 / 60, granularity: 1.0 / 60, isFullScreen: false)
    private var journaledLook = 0
    private var journaledTiles = 0
    private var journaledKernels = (ready: 0, failed: 0)
    private var framesToKernels = 0
    /// The density counts that read nothing (ADR 0423), and the screen changes heard.
    private var emptyCount = EmptyCountWatch()
    private var lostParticles = LostWatch()
    private var mendedValues = MendedWatch()
    private var screenChangesHeard = 0
    private var journaledSeeks = 0
    /// Keeps two frames from running on the GPU at once; nil where the GPU has no such event.
    private(set) var order: FrameOrder?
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
        order = FrameOrder(device: renderer.device)
    }

    /// Draws into `layer` from now on, taking each drawable under `lock`, which main holds
    /// while it resizes the layer's drawables.
    func attach(_ layer: CAMetalLayer, sizedUnder lock: NSLock) {
        self.layer = layer
        drawableLock = lock
    }

    /// Draws `part` of the picture, or all of it for nil, and on `displays` besides, from now on.
    func show(part: ViewPart?, on displays: [OtherDisplay]) {
        others.displays = displays
        renderer.views.part = part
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
        let start = CACurrentMediaTime()
        defer { inputSeconds += CACurrentMediaTime() - start }
        for input in inputs {
            switch input {
            case .tuning(let values): tuning = values
            case .paused(let paused):
                if paused != model.isPaused {
                    journal.record(.paused(paused), at: CACurrentMediaTime())
                }
                model.isPaused = paused
            case .step: model.stepOnce()
            case .track(let track, let seed):
                renderer.follow(track: track, seed: seed)
                self.seed = seed
                if track != nil, !flockSeen { startFlock(seed: seed) }
                journal.record(.track, at: CACurrentMediaTime())
            case .output(let audio): output.audio = audio
            case .headroom(let headroom): self.headroom = headroom
            case .framesPerSecond(let rate): framesPerSecond = rate
            case .frameRateLimit(let limit): frameRateLimit = limit
            case .panel(let shown): panelShown = shown
            case .lights(let on): sampleScreen(on)
            case .position(let report): position.take(report)
            case .restart:
                renderer.restartTrack()
                journal.record(.track, at: CACurrentMediaTime())
            case .map(let map):
                let start = CACurrentMediaTime()
                mapArrived.record(start)
                renderer.useMap(map)
                journal.record(.map(seconds: CACurrentMediaTime() - start), at: start)
            case .layers(let map):
                let start = CACurrentMediaTime()
                mapArrived.record(start)
                renderer.useLayers(map)
                journal.record(.layers(seconds: CACurrentMediaTime() - start), at: start)
            case .note(let text): renderer.note(text)
            case .fire(let event): renderer.fire(event)
            case .nextLook: renderer.nextLook()
            case .audition(let press):
                // The mode holds the director's pick; with the director off there's none, and
                // A only turns a mode left on off.
                guard tuning.isOn(.director) || press == .toggle && audition.isOn else {
                    // A scroll comes as many events: it says nothing.
                    if case .scroll = press { continue }
                    renderer.note(LookAudition.directorOff)
                    continue
                }
                let line = audition.press(
                    press, base: tuning, look: renderer.director.lookStatus.look,
                    scheme: renderer.direction?.scheme, seed: seed)
                if let line { renderer.note(line) }
            case .capture(let done):
                captures.append(done)
                journal.record(.capture, at: CACurrentMediaTime())
            case .screen(let restarted):
                screenChangesHeard += 1
                journal.record(.screen(restarted: restarted), at: CACurrentMediaTime())
            case .frameLog(let log): frameLog = log
            case .display(let shown):
                display = shown
                pacer.reset()
            case .others(let states): others.take(states)
            }
        }
    }

    /// Starts the flock as the first track's play draws it (ADR 0626).
    private func startFlock(seed: UInt32) {
        do {
            try renderer.start(seed: seed)
        } catch {
            problem("\(error)")
        }
    }

    /// What the window shows; the tap is on while it's open. Closed, it lets go of the layer,
    /// so the view, on main, frees it.
    func window(open: Bool, visible: Bool, miniaturized: Bool) {
        if !open {
            layer = nil
            show(part: nil, on: [])
            failCaptures(
                VisualizerError(description: "The window closed before a frame was drawn."))
        }
        model.isOpen = open
        model.isVisible = visible
        model.isMiniaturized = miniaturized
        audio.isTapping = model.isTapping
        // The frames stop while nothing shows: the first after isn't a long one.
        guard !model.isDrawing else { return }
        (lastFrameAt, drawn) = (nil, nil)
        pacer.reset()
        if let dump = journal.takeWaiting() { write(dump) }
    }

    /// What a frame rate limit holds each frame to.
    private var limit: FramePacer.Hold? {
        FramePacer.limit(to: frameRateLimit, refresh: display.refresh)
    }

    /// The seconds from one frame to the next where none is late.
    private var nominalSeconds: Double {
        limit?.interval ?? 1 / Double(max(framesPerSecond, 1))
    }

    func frame() -> FrameReport? {
        let now = CACurrentMediaTime()
        // A tick between two held frames starts none, so no frame waits longer to be shown.
        guard
            pacer.isDue(now: now, last: lastFrameAt, refresh: display.refresh, limit: limit)
        else { return nil }
        let nominal = nominalSeconds
        journalFrame(before: now, nominal: max(nominal, pacer.hold(within: limit)?.interval ?? 0))
        applyParticles(tuning)
        flockSeen = true
        renderer.tuning = tuning
        renderer.halfSteer.tick = Float(nominal)
        (cpu, drawableWait, drawableID) = (FrameJournal.CPU(), nil, nil)
        defer { endFrame(now: now) }
        // The analysis reads what has played each frame, paused or not, so it doesn't fall
        // behind.
        let heard = CACurrentMediaTime()
        let live = audio.features(now: now)
        cpu.analysis = CACurrentMediaTime() - heard
        let source = tuning.choice(.audio, as: AudioMode.self)
        // The tones aren't the track: its map and its pauses would direct the picture over them.
        renderer.songPosition = source == .tones ? nil : position.position(at: now)
        // Paused with no step asked for, the frame is drawn again with a step of zero, so the
        // panel's changes and a resize still show.
        let dt =
            model.step(
                now: now, nominal: nominal,
                timestep: tuning.choice(.timestep, as: TimestepMode.self),
                halving: tuning.isOn(.halving)) ?? 0
        // The audition's look over the panel's values; with it off, the panel's own.
        renderer.tuning = audition.values(
            over: tuning, dt: dt, beatSeconds: renderer.director.clock.beatSeconds)
        renderer.director.audition(audition)
        if model.particles != renderer.particleCount { renderer.draw(count: model.particles) }
        let sample = gpuTimes.sample(presented: &presented)
        for shown in presented { journal.presented(shown.drawable, at: shown.at) }
        gpuSample = sample
        model.observe(sample: sample.map { ($0.seconds, $0.at) }, nominal: nominal, now: now)
        pace(now: now)
        if model.scale.splatThinning != renderer.splatThinning {
            thinningChanged.record(now)
            journal.record(
                .thinning(from: renderer.splatThinning, to: model.scale.splatThinning), at: now)
        }
        renderer.splatThinning = model.scale.splatThinning
        model.drawNote = renderer.drawNote
        shaping.tone = ToneSettings(tuning)
        features = shaping.features(
            live: live, mode: source,
            smoothingSeconds: tuning[.audioSmoothing], dt: Double(dt))
        _ = follow.step(toward: headroom, seconds: lastFrameAt.map { now - $0 } ?? 0)
        renderer.views.mostHeadroom = others.mostHeadroom(besides: shownHeadroom)
        if let layer {
            draw(into: layer, dt: dt, now: now, nominal: nominal)
        } else {
            inFlight = nil
        }
        return report(now: now, panel: panelShown)
    }

    /// Has the pacer judge the last GPU time, and notes in the journal what it changed. Halving
    /// the particles for late frames, when that's on, is the other answer to the same thing.
    private func pace(now: Double) {
        guard pacesEvenly, !tuning.isOn(.halving) else { return pacer.reset() }
        guard let gpuSample else { return }
        let before = pacer.hold
        let hold = pacer.step(
            own: gpuSample.own, sampledAt: gpuSample.at, display: display, now: now)
        if hold != before { journal.record(.pacing(seconds: hold?.interval), at: now) }
    }

    /// Draws the frame of `now` into `layer`'s next drawable, taken last (ADR 0524): the rest of
    /// the frame is on the GPU while it waits for one, and the last pass goes on a command
    /// buffer of its own. The size is then the layer's, read before; a drawable of another, or
    /// none, drops the frame. So just after either, while the window is being resized, and for a
    /// capture, whose conditions want this frame's wait, the drawable is taken first.
    private func draw(into layer: CAMetalLayer, dt: Float, now: Double, nominal: Double) {
        let start = CACurrentMediaTime()
        defer {
            cpu.encoding = CACurrentMediaTime() - start - (drawableWait ?? 0) - cpu.director
        }
        inFlight = nil
        let size = waited { layer.drawableSize }
        if size != layerSize { (layerSize, unsettledAt) = (size, now) }
        tookDrawableLast =
            takesDrawableLast && captures.isEmpty && now - unsettledAt > Self.settleSeconds
        let first = tookDrawableLast ? nil : takeDrawable(from: layer)
        guard tookDrawableLast || first != nil, let commands = renderer.makeCommandBuffer() else {
            return
        }
        order?.start(commands)
        let width = first?.texture.width ?? Int(size.width)
        let height = first?.texture.height ?? Int(size.height)
        let capture = first == nil ? nil : startCapture(width: width, height: height)
        let tone = renderer.encodeScene(
            width: width, height: height, features: features, dt: dt, headroom: shownHeadroom,
            on: commands)
        if let tone, let screenSample {
            renderer.encodeSample(
                screenSample, of: tone, width: width, height: height, now: now, on: commands)
        }
        cpu.director = renderer.directorSeconds
        let times = gpuTimes
        if let first {
            if let tone { renderer.encodeTone(tone, into: first.texture, on: commands) }
            journalChanges(now: now)
            if let capture {
                finishCapture(
                    capture, headroom: shownHeadroom,
                    pacing: model.pacing(now: now, nominal: nominal),
                    conditions: conditions(now: now), on: commands)
            }
            present(first, on: commands)
            commands.addCompletedHandler { done in
                times.record(
                    start: done.gpuStartTime, end: done.gpuEndTime, at: CACurrentMediaTime(),
                    error: done.status == .error ? done.error : nil)
            }
            inFlight = times.committing()
            commit(commands)
            drawOthers(tone, dt: dt, now: now, nominal: nominal)
            return
        }
        journalChanges(now: now)
        commands.addCompletedHandler { done in
            times.recordScene(
                start: done.gpuStartTime, end: done.gpuEndTime,
                error: done.status == .error ? done.error : nil)
        }
        inFlight = times.committing()
        commit(commands)
        // After the last pass, which reads the orbs where they lie on the window's display.
        defer { drawOthers(tone, dt: dt, now: now, nominal: nominal) }
        guard let drawable = takeDrawable(from: layer), let tone,
            (drawable.texture.width, drawable.texture.height) == (width, height),
            let last = renderer.makeCommandBuffer()
        else {
            unsettledAt = now
            times.dropped()
            return
        }
        renderer.encodeTone(tone, into: drawable.texture, on: last)
        present(drawable, on: last)
        last.addCompletedHandler { done in
            times.recordTone(
                start: done.gpuStartTime, end: done.gpuEndTime, at: CACurrentMediaTime(),
                error: done.status == .error ? done.error : nil)
        }
        commit(last)
    }

    /// The color on screen as it will be once the lights show it.
    private var lightColor: LightColor? {
        guard let color = screenSample?.color else { return nil }
        let share = renderer.direction?.scheme == nil ? 0 : renderer.direction?.schemeShare ?? 0
        return LightColor(
            renderer.schemeShow.leading(color, by: ScreenSample.lead, share: share))
    }

    private func sampleScreen(_ on: Bool) {
        guard on else {
            screenSample = nil
            return
        }
        do {
            screenSample = try ScreenSample(
                device: renderer.device, library: renderer.pipelines.library)
        } catch {
            problem("the room's lights get no color: \(error)")
        }
    }

    private func commit(_ commands: MTLCommandBuffer) {
        if let order { order.commit(commands) } else { commands.commit() }
    }

    /// Draws the frame `tone` is of on the other displays that are due one.
    private func drawOthers(
        _ tone: FlockRenderer.Tone?, dt: Float, now: Double, nominal: Double
    ) {
        guard let tone, !others.displays.isEmpty else { return }
        others.draw(
            tone, with: renderer, dt: dt, now: now,
            tick: pacer.hold(within: limit)?.interval ?? nominal,
            seconds: lastFrameAt.map { now - $0 } ?? 0, times: gpuTimes, commit: commit)
    }

    private func takeDrawable(from layer: CAMetalLayer) -> CAMetalDrawable? {
        waited { layer.nextDrawable() }
    }

    /// `read` from the layer under the lock main resizes it under, the wait for either added to
    /// the frame's for the journal.
    private func waited<T>(_ read: () -> T) -> T {
        let asked = CACurrentMediaTime()
        defer { drawableWait = (drawableWait ?? 0) + CACurrentMediaTime() - asked }
        return drawableLock.withLock(read)
    }

    /// Has `commands` present `drawable`, and the journal hear when the screen showed it.
    private func present(_ drawable: CAMetalDrawable, on commands: MTLCommandBuffer) {
        let times = gpuTimes
        // Metal calls it once the drawable is on screen, or was skipped, at time 0.
        drawable.addPresentedHandler { times.presented($0.drawableID, at: $0.presentedTime) }
        drawableID = drawable.drawableID
        if let hold = pacer.hold(within: limit) {
            commands.present(drawable, afterMinimumDuration: hold.minimum)
        } else {
            commands.present(drawable)
        }
    }

    /// Notes in the journal a look, tile lists or steer kernels that changed with the frame
    /// encoded at `now`; the kernels, which take a lock to read, every `kernelFrames` frames.
    private func journalChanges(now: Double) {
        let seeks = renderer.songPosition?.seeks ?? journaledSeeks
        if seeks != journaledSeeks {
            journaledSeeks = seeks
            journal.record(.seek, at: now)
        }
        let look = renderer.director.lookChanges
        if look != journaledLook {
            journaledLook = look
            journal.record(.look(renderer.director.lookName), at: now)
        }
        let tiles = (renderer.lineTiles?.capacity ?? 0) + (renderer.trailTiles?.capacity ?? 0)
        if tiles > journaledTiles { journal.record(.tiles(entries: tiles), at: now) }
        journaledTiles = tiles
        framesToKernels -= 1
        guard framesToKernels <= 0 else { return }
        framesToKernels = Self.kernelFrames
        let kernels = renderer.pipelines.steers.counts
        guard kernels != journaledKernels else { return }
        journaledKernels = kernels
        journal.record(.kernels(ready: kernels.ready, failed: kernels.failed), at: now)
    }

    static let kernelFrames = 30

    /// Ends the frame started at `now`: its CPU time, and what the journal records of it once
    /// the next one starts.
    private func endFrame(now: Double) {
        journalFailures(now: now)
        let seconds = CACurrentMediaTime() - now
        cpuSeconds = seconds
        cpu.rest = seconds - (drawableWait ?? 0) - cpu.analysis - cpu.director - cpu.encoding
        inputSeconds = 0
        drawn = FrameJournal.Frame(
            interval: 0, cpu: cpu, drawableWait: drawableWait ?? 0, gpu: gpuSample?.seconds,
            gpuOwn: gpuSample?.own, inFlight: inFlight, drawable: drawableID,
            thinning: renderer.splatThinning, particles: renderer.particleCount,
            headroom: shownHeadroom, look: journaledLook)
        lastFrameAt = now
    }

    /// Records the last frame in the journal as the next starts, at `now`: its interval, from
    /// its start to now, beside what it spent it on. `frameLog` gets the dump a long one asked
    /// for, which it writes off this thread.
    private func journalFrame(before now: Double, nominal: Double) {
        guard var frame = drawn, let last = lastFrameAt else { return }
        frame.interval = now - last
        frame.inputs = inputSeconds
        guard let dump = journal.record(frame, at: now, nominal: nominal) else { return }
        write(dump)
    }

    /// Hands `frameLog` a dump, under the look and the display as they are now.
    private func write(_ dump: FrameJournal.Dump) {
        let formation = tuning.choice(.formation, as: Formation.self).rawValue
        let look =
            tuning.isOn(.director)
            ? renderer.director.lookHeading : "director off, formation \(formation)"
        frameLog.dump(
            dump,
            heading: FrameJournal.Heading(
                look: look, display: display,
                switches: "drawable last \(takesDrawableLast ? "on" : "off"), "
                    + "even pacing \(pacesEvenly ? "on" : "off")"),
            taken: Date(timeIntervalSinceNow: dump.end - CACurrentMediaTime()))
    }

    /// Notes in the journal, and dumps it, a command buffer that ended in an error and the
    /// onset of a density count that read nothing while the flock played, with what the step
    /// and the count had (ADR 0423): the cause of a black frame.
    private func journalFailures(now: Double) {
        var dump: FrameJournal.Dump?
        if let failure = gpuTimes.takeFailure() {
            dump = journal.recordDumping(.commandFailed(failure), at: now)
        }
        let occupancy = renderer.occupancy
        if emptyCount.onset(occupancy: occupancy, playing: !model.isPaused), let occupancy {
            let step = renderer.lastStep
            let found = FrameJournal.EmptyCount(
                occupancy: occupancy, lit: renderer.litShare, step: step?.motion.x ?? 0,
                kernel: renderer.snapshotSteerKernel,
                mingle: step.flatMap { $0.mingle.y > 0 ? $0.mingle.x : nil },
                particles: renderer.particleCount, thinning: renderer.splatThinning,
                screenChanges: screenChangesHeard)
            dump = journal.recordDumping(.emptyCount(found), at: now) ?? dump
        }
        if let lost = lostParticles.onset(total: renderer.splat.finite.count) {
            journal.record(.lost(particles: lost), at: now)
            let found = FrameJournal.LostStep(
                lost: lost, drawn: renderer.particleCount, kernel: renderer.snapshotSteerKernel,
                occupancy: occupancy, lanes: renderer.splat.finite.steps.notFinite(),
                since: journal.since(now))
            dump = journal.recordDumping(.lostStep(found), at: now) ?? dump
        }
        let mended = shaping.mended + (model.mendedStep ? ["the frame's time"] : [])
        if let event = mendedValues.onset(mended) {
            dump = journal.recordDumping(event, at: now) ?? dump
        }
        if let dump { write(dump) }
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
            gpuMilliseconds: gpuSample.map { $0.seconds * 1000 },
            gpuOwnMilliseconds: gpuSample.map { $0.own * 1000 }, inFlight: inFlight,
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
            panel: panel ? self.panel : nil, caption: audition.caption,
            captions: audition.captions, auditioning: audition.isOn,
            screenColor: lightColor)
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
            journal.record(.rebuild(particles: wanted), at: CACurrentMediaTime())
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
        flockSeen = true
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
