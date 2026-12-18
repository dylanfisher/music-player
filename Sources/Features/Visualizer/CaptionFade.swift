import Choreography

/// The audition's label in the window (ADR 0449): shown whole for `seconds` after a key, then
/// faded out over `fadeSeconds`, on the clock the caller gives, the frames' report time.
struct CaptionFade {
    static let seconds = 3.0
    static let fadeSeconds = 0.5

    private(set) var caption: LookCaption?
    private var shownAt = 0.0

    /// Shows `caption` from `now`, in place of any shown.
    mutating func show(_ caption: LookCaption, at now: Double) {
        (self.caption, shownAt) = (caption, now)
    }

    /// How opaque the label is at `now`, 0 once it has faded or with none shown.
    func opacity(at now: Double) -> Double {
        guard caption != nil else { return 0 }
        return min(max(1 - (now - shownAt - Self.seconds) / Self.fadeSeconds, 0), 1)
    }
}
