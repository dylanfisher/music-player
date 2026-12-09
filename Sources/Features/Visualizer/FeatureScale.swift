/// What the flock gives up, in order, before its frames run late (ADR 0251): while the GPU's
/// frame takes most of the screen's interval for a moment, it steps down, and once it has room
/// to spare for a while it steps back. It only ever slows the density field the particles
/// steer by; the particles' count and size are the halving's to change, and only when that's
/// on.
struct FeatureScale {
    /// Each step: every how many frames the field is splatted again, and what the stats line
    /// says of it.
    static let steps: [(fieldEvery: Int, note: String?)] = [
        (1, nil), (2, "field at half rate"), (4, "field at a quarter rate"),
    ]
    /// A GPU frame over this share of the screen's interval counts as busy, and under
    /// `idleShare` as idle.
    static let busyShare = 0.9
    static let idleShare = 0.6
    /// How long the frames must stay busy before a step down, and idle before a step back.
    static let busySeconds = 0.5
    static let idleSeconds = 3.0
    /// How much of each frame's GPU time goes into the average judged, so one slow frame
    /// doesn't step.
    static let averageShare = 0.1

    private(set) var level = 0
    private var average: Double?
    private var since: Double?

    var fieldEvery: Int { Self.steps[level].fieldEvery }
    var note: String? { Self.steps[level].note }

    /// Takes the GPU time of a frame at `now`, seconds on a steady clock, against `nominal`,
    /// the screen's interval.
    mutating func observe(gpuSeconds: Double, nominal: Double, now: Double) {
        let average = self.average.map { $0 + (gpuSeconds - $0) * Self.averageShare } ?? gpuSeconds
        self.average = average
        let busy = average > nominal * Self.busyShare && level < Self.steps.count - 1
        let idle = average < nominal * Self.idleShare && level > 0
        guard busy || idle else {
            since = nil
            return
        }
        guard let since else {
            self.since = now
            return
        }
        guard now - since >= (busy ? Self.busySeconds : Self.idleSeconds) else { return }
        level += busy ? 1 : -1
        self.since = nil
        // The field's time a frame changed with the step, so the frames before it say
        // little of the next.
        self.average = nil
    }
}
