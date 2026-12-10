/// What the flock gives up, in order, before its frames run late (ADR 0251): while the GPU's
/// frame takes most of the screen's interval for a moment, it steps down, and once it has room
/// to spare for a while it steps back; a step back that has to be undone at once waits twice
/// as long the next time, so a step that saves more than the gap between the two thresholds
/// doesn't cycle. It only ever thins the sample of the density field the particles
/// steer by; the particles' count and size are the halving's to change, and only when that's
/// on.
package struct FeatureScale {
    /// Each step: how many times thinner the field's sample is (ADR 0252), and what the
    /// stats line says of it.
    package static let steps: [(splatThinning: Int, note: String?)] = [
        (1, nil), (2, "field from half the sample"), (4, "field from a quarter of the sample"),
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
    /// A sample older than this many intervals is of frames no longer drawn, as after a pause
    /// or while the window was hidden, and says nothing of the next.
    static let staleFrames = 4.0
    /// A step down within this long of a step back is the step back undone; each such undoing
    /// doubles the wait for the next step back, to `longestIdleSeconds`, and a step down
    /// after longer than `forgiveSeconds` starts it again at `idleSeconds`.
    static let undoSeconds = 15.0
    static let forgiveSeconds = 60.0
    static let longestIdleSeconds = 48.0

    package private(set) var level = 0
    private var average: Double?
    private var since: Double?
    private var idleWait = idleSeconds
    private var steppedUp = -Double.infinity
    private var lastSample = -Double.infinity

    package var splatThinning: Int { Self.steps[level].splatThinning }
    package var note: String? { Self.steps[level].note }

    /// Forgets the frames so far, for a pause, a hidden window or a resume: what they took
    /// says nothing of the frames after.
    package mutating func reset() {
        average = nil
        since = nil
    }

    /// Takes the GPU time of a frame, finished at `sampledAt`, at `now`, seconds on a steady
    /// clock, against `nominal`, the screen's interval. A sample already taken, or older than
    /// `staleFrames` intervals, is passed over.
    package mutating func observe(
        gpuSeconds: Double, sampledAt: Double, nominal: Double, now: Double
    ) {
        guard sampledAt > lastSample, now - sampledAt <= Self.staleFrames * nominal else {
            return
        }
        lastSample = sampledAt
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
        guard now - since >= (busy ? Self.busySeconds : idleWait) else { return }
        level += busy ? 1 : -1
        if busy {
            if now - steppedUp < Self.undoSeconds {
                idleWait = min(idleWait * 2, Self.longestIdleSeconds)
            } else if now - steppedUp > Self.forgiveSeconds {
                idleWait = Self.idleSeconds
            }
        } else {
            steppedUp = now
        }
        self.since = nil
        // The field's time a frame changed with the step, so the frames before it say
        // little of the next.
        self.average = nil
    }
}
