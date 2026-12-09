/// How many particles the flock draws (ADR 0244): it starts at the count chosen and, while
/// halving is on, halves, down to a floor, each time the frames run later than the screen's
/// interval for a while. It doesn't grow back while halving stays on, so the picture doesn't
/// step up and down; with halving off it's the count chosen (ADR 0248).
struct ParticleBudget {
    /// How long the frames must run late before the count halves.
    static let lateSeconds = 2.0
    /// A frame interval this much over the screen's counts as late, so jitter doesn't.
    static let lateShare = 1.2
    static let floor = 50_000

    private(set) var count: Int
    /// The count asked for, before any halving.
    let chosen: Int
    private var lateSince: Double?

    init(count: Int) {
        self.count = count
        chosen = count
    }

    /// Back to the count chosen, with halving off.
    mutating func restore() {
        count = chosen
        lateSince = nil
    }

    /// Takes the average frame interval at `now`, seconds on a steady clock, against
    /// `nominal`, the screen's; true when it halved the count.
    mutating func observe(frameSeconds: Double, nominal: Double, now: Double) -> Bool {
        guard frameSeconds > nominal * Self.lateShare, count > Self.floor else {
            lateSince = nil
            return false
        }
        guard let lateSince else {
            self.lateSince = now
            return false
        }
        guard now - lateSince >= Self.lateSeconds else { return false }
        count = max(count / 2, Self.floor)
        self.lateSince = nil
        return true
    }

    /// Forgets a late run, after a pause: the frames before it say nothing about the next.
    mutating func resume() {
        lateSince = nil
    }
}
