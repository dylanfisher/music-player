import Foundation

/// When the visualizer draws and taps, how far each frame steps, how many particles it draws,
/// and the stats line (ADR 0244). No AppKit: the window tells it what it can see.
package struct VisualizerModel {
    /// The longest step a frame takes, so a stalled frame or a resume doesn't fling the flock.
    static let maxStepSeconds = 1.0 / 30
    /// How often the stats line changes, so reading it doesn't cost a string each frame.
    static let statsSeconds = 0.25
    /// How much of each frame's interval goes into the average the stats show.
    static let frameAverageShare = 0.05
    /// How much of each frame's interval goes into the smoothed timestep.
    static let smoothedStepShare = 0.1

    package var isOpen = false {
        didSet { if isOpen != oldValue { restartClock() } }
    }
    package var isVisible = true {
        didSet { if isVisible != oldValue { restartClock() } }
    }
    package var isMiniaturized = false {
        didSet { if isMiniaturized != oldValue { restartClock() } }
    }
    package var showsStats = false
    /// Holds the flock still; `stepOnce` moves it one frame.
    package var isPaused = false
    private var stepPending = false

    /// Draws, and steps the flock, only while some of the window can be seen.
    package var isDrawing: Bool { isOpen && isVisible && !isMiniaturized }
    /// The tap stays on all the time the window is open, drawing or not: once on, it shows
    /// nothing until the audio queued after that plays, up to about 8 s.
    package var isTapping: Bool { isOpen }

    private var budget: ParticleBudget
    /// What the flock gives up before frames run late (ADR 0251).
    package private(set) var scale = FeatureScale()
    private var lastFrame: Double?
    private var lastStats: Double?
    /// The average interval between frames.
    private(set) var frameSeconds: Double?
    /// The timestep `TimestepMode.smoothed` gives.
    private var smoothedSeconds: Double?
    /// The intervals between the last frames, for the tuning panel.
    package private(set) var frames = FrameStats()
    /// The step the last frame took, for the tuning panel.
    package private(set) var lastStep: Float = 0
    /// Whether the last frame's time wasn't a finite number, for the frame journal.
    package private(set) var mendedStep = false

    /// `particles`: the device's tier, where the count starts.
    package init(particles: Int) {
        budget = ParticleBudget(count: particles)
    }

    /// The particles to draw now.
    package var particles: Int { budget.count }
    /// Why the lines are drawn singly, for the stats line, nil when they're drawn in tiles.
    package var drawNote: String?
    /// A count the Particles parameter asked for that the GPU couldn't make.
    package var refused: Int?

    /// Why fewer particles are drawn than were chosen, nil when they're all drawn, for the
    /// stats line and the panel.
    package var particleNote: String? {
        if let refused { return "\(refused.formatted()) couldn't be made" }
        guard budget.count < budget.chosen else { return nil }
        return "halved from \(budget.chosen.formatted()) for late frames"
    }

    /// Takes the GPU time of the last frame drawn and when it finished, at `now`, against
    /// `nominal`, the screen's interval, for `scale`; not while paused, when the frames say
    /// nothing of the playing.
    package mutating func observe(
        sample: (seconds: Double, at: Double)?, nominal: Double, now: Double
    ) {
        guard let sample, !isPaused else { return }
        scale.observe(gpuSeconds: sample.seconds, sampledAt: sample.at, nominal: nominal, now: now)
    }

    private mutating func restartClock() {
        lastFrame = nil
        smoothedSeconds = nil
        budget.resume()
        scale.reset()
    }

    /// Starts over at `particles`, after the Particles parameter changed.
    package mutating func restartParticles(at particles: Int) {
        budget = ParticleBudget(count: particles)
    }

    /// Moves the flock one frame at the next draw while it's paused.
    package mutating func stepOnce() {
        stepPending = true
    }

    /// The step for a frame drawn at `now`, seconds on a steady clock, or nil while paused
    /// with no step asked for. The first frame since drawing started steps `nominal`, the
    /// screen's frame interval; after it, `timestep` says how (ADR 0245); never more than
    /// `maxStepSeconds`. The measured interval goes into the frame statistics either way, and
    /// with `halving`, frames that run late halve `particles`. An interval that isn't a finite
    /// number counts as `nominal`, since the averages would keep it for good, and one under 0
    /// as 0, a step that moves nothing.
    package mutating func step(now: Double, nominal: Double, timestep: TimestepMode, halving: Bool)
        -> Float?
    {
        defer { lastFrame = now }
        mendedStep = false
        let dt: Double
        if let lastFrame {
            mendedStep = !(now - lastFrame).isFinite
            let interval = mendedStep ? nominal : max(now - lastFrame, 0)
            frames.record(interval: interval, at: now)
            frameSeconds =
                frameSeconds.map { $0 + (interval - $0) * Self.frameAverageShare } ?? interval
            if !halving {
                budget.restore()
            } else if let frameSeconds, !isPaused {
                _ = budget.observe(frameSeconds: frameSeconds, nominal: nominal, now: now)
            }
            let smoothed = (smoothedSeconds ?? nominal)
            smoothedSeconds = smoothed + (interval - smoothed) * Self.smoothedStepShare
            switch timestep {
            case .measured: dt = interval
            case .fixed: dt = Self.wholeFrames(interval, nominal: nominal)
            case .smoothed: dt = smoothedSeconds ?? nominal
            }
        } else {
            dt = nominal
        }
        if isPaused {
            guard stepPending else { return nil }
            stepPending = false
            lastStep = Float(min(nominal, Self.maxStepSeconds))
            return lastStep
        }
        lastStep = Float(min(dt, Self.maxStepSeconds))
        return lastStep
    }

    /// How the frames before one drawn at `now` ran, for a snapshot (ADR 0410), against
    /// `nominal`, the screen's interval.
    package func pacing(now: Double, nominal: Double) -> VisualizerSnapshot.Pacing {
        let summary = frames.summary(now: now)
        return VisualizerSnapshot.Pacing(
            step: lastStep, nominal: nominal, averageSeconds: summary?.averageSeconds,
            worstSeconds: summary?.worstSeconds, frames: summary?.frames ?? 0,
            dropped: frames.dropped(now: now, nominal: nominal))
    }

    /// `interval` as a whole number of `nominal` frame intervals, at least one: a callback a
    /// millisecond late still shows one frame, and a dropped frame shows two.
    static func wholeFrames(_ interval: Double, nominal: Double) -> Double {
        max((interval / nominal).rounded(), 1) * nominal
    }

    /// The stats line, when it's shown and due to change at `now`.
    mutating func statsLine(now: Double, headroom: Double) -> String? {
        statsDue(now: now) ? stats.line(headroom: headroom) : nil
    }

    /// Whether the stats line is shown and due to change at `now`; when it is, it's due next
    /// `statsSeconds` later.
    package mutating func statsDue(now: Double) -> Bool {
        guard showsStats else { return false }
        if let lastStats, now - lastStats < Self.statsSeconds { return false }
        lastStats = now
        return true
    }

    /// What the stats line says of the frames so far, without their statistics, so a frame on
    /// another thread can hand it over each time without copying them (ADR 0278).
    package struct Stats: Sendable {
        var frameSeconds: Double?
        var particles: Int
        /// Why fewer particles are drawn than were chosen, as `particleNote`.
        package var note: String?
        var scaleNote: String?
        var drawNote: String?

        package func line(headroom: Double) -> String {
            VisualizerModel.statsLine(
                frameSeconds: frameSeconds, particles: particles, note: note,
                headroom: headroom,
                scaled: [scaleNote, drawNote].compactMap { $0 }.joined(separator: "  "))
        }
    }

    package var stats: Stats {
        Stats(
            frameSeconds: frameSeconds, particles: particles, note: particleNote,
            scaleNote: scale.note, drawNote: drawNote)
    }

    /// `scaled` says what the flock gave up for the frames' time, nil for nothing.
    static func statsLine(
        frameSeconds: Double?, particles: Int, note: String?, headroom: Double,
        scaled: String? = nil
    ) -> String {
        let timing =
            frameSeconds.map {
                String(format: "%.1f ms  %.0f fps", $0 * 1000, $0 > 0 ? 1 / $0 : 0)
            } ?? "– ms  – fps"
        return timing + "  \(TuningReadouts.particlesText(particles, note: note))  headroom "
            + String(format: "%.2f", headroom)
            + (scaled.flatMap { $0.isEmpty ? nil : "  \($0)" } ?? "")
    }

    /// Shows the stats line, or hides it, at once.
    package mutating func toggleStats() {
        showsStats.toggle()
        lastStats = nil
    }
}
