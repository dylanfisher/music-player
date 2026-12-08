import Foundation

/// When the visualizer draws and taps, how far each frame steps, how many particles it draws,
/// and the stats line (ADR 0244). No AppKit: the window tells it what it can see.
struct VisualizerModel {
    /// The longest step a frame takes, so a stalled frame or a resume doesn't fling the flock.
    static let maxStepSeconds = 1.0 / 30
    /// How often the stats line changes, so reading it doesn't cost a string each frame.
    static let statsSeconds = 0.25
    /// How much of each frame's interval goes into the average the stats show.
    static let frameAverageShare = 0.05

    var isOpen = false {
        didSet { if isOpen != oldValue { restartClock() } }
    }
    var isVisible = true {
        didSet { if isVisible != oldValue { restartClock() } }
    }
    var isMiniaturized = false {
        didSet { if isMiniaturized != oldValue { restartClock() } }
    }
    var showsStats = false

    /// Draws, and steps the flock, only while some of the window can be seen.
    var isDrawing: Bool { isOpen && isVisible && !isMiniaturized }
    /// The tap stays on all the time the window is open, drawing or not: once on, it shows
    /// nothing until the audio queued after that plays, up to about 8 s.
    var isTapping: Bool { isOpen }

    private var budget: ParticleBudget
    private var lastFrame: Double?
    private var lastStats: Double?
    /// The average interval between frames.
    private(set) var frameSeconds: Double?

    /// `particles`: the device's tier, where the count starts.
    init(particles: Int) {
        budget = ParticleBudget(count: particles)
    }

    /// The particles to draw now.
    var particles: Int { budget.count }

    private mutating func restartClock() {
        lastFrame = nil
        budget.resume()
    }

    /// The step for a frame drawn at `now`, seconds on a steady clock: the time since the last
    /// frame, or `nominal`, the screen's frame interval, for the first frame since drawing
    /// started; never more than `maxStepSeconds`. Frames that run late halve `particles`.
    mutating func step(now: Double, nominal: Double) -> Float {
        defer { lastFrame = now }
        guard let lastFrame else { return Float(min(nominal, Self.maxStepSeconds)) }
        let interval = max(now - lastFrame, 0)
        frameSeconds =
            frameSeconds.map { $0 + (interval - $0) * Self.frameAverageShare }
            ?? interval
        if let frameSeconds {
            _ = budget.observe(frameSeconds: frameSeconds, nominal: nominal, now: now)
        }
        return Float(min(interval, Self.maxStepSeconds))
    }

    /// The stats line, when it's shown and due to change at `now`.
    mutating func statsLine(now: Double, headroom: Double) -> String? {
        guard showsStats else { return nil }
        if let lastStats, now - lastStats < Self.statsSeconds { return nil }
        lastStats = now
        return Self.statsLine(frameSeconds: frameSeconds, particles: particles, headroom: headroom)
    }

    static func statsLine(frameSeconds: Double?, particles: Int, headroom: Double) -> String {
        let timing =
            frameSeconds.map {
                String(format: "%.1f ms  %.0f fps", $0 * 1000, $0 > 0 ? 1 / $0 : 0)
            } ?? "– ms  – fps"
        return timing + "  \(particles.formatted()) particles  headroom "
            + String(format: "%.2f", headroom)
    }

    /// Shows the stats line, or hides it, at once.
    mutating func toggleStats() {
        showsStats.toggle()
        lastStats = nil
    }
}
