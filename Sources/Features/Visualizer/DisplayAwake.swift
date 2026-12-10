import SleepAssertion

/// Keeps the display from sleeping while the visualizer's window shows (ADR 0265): held when
/// it's open, not minimized and not fully covered, let go otherwise. Nobody is at the keys
/// while it plays, so the display's idle timer would otherwise blank it mid-song.
@MainActor
final class DisplayAwake {
    static let reason = "Music Player showing the visualizer"

    private let assertion: SleepAssertion

    init(calls: SleepAssertionCalls = .live) {
        assertion = SleepAssertion(calls: calls, kind: .displayIdle)
    }

    /// Says what the window shows; takes or lets go only when that changes.
    func update(open: Bool, visible: Bool, miniaturized: Bool) {
        assertion.hold(open && visible && !miniaturized, as: Self.reason)
    }
}
