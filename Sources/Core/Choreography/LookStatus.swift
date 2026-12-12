import Foundation

/// The look on screen and the change that brought it (ADR 0280), for the tuning panel's look
/// line and the song strip's mark: read from the director's own state at its last step, as
/// `BeatSource` is, and formatted on main.
package struct LookStatus: Equatable, Sendable {
    /// How a look comes in. Each kind has its own length; a kind timed in beats or with more
    /// stages of its own is a case beside these.
    package enum Change: Equatable, Sendable {
        /// The director's ease of the shape over `seconds` (`LookDirector.step`), which the
        /// steer pass draws as a wipe where both looks are shapes of the shape library.
        case ease(seconds: Float)

        package var seconds: Float {
            switch self {
            case .ease(let seconds): seconds
            }
        }
    }

    package var look: Look
    /// The look it changed from.
    package var from: Look
    package var reason: LookDirector.Reason
    package var change: Change
    /// How far the change has gone, 0 to 1.
    package var progress: Float
    /// Seconds since the director changed the look (`Director.sinceLook`).
    package var since: Float
    /// Where in the track the change began, in the seconds the director plans from; nil until
    /// a step with a position after it.
    var arrived: Double?

    /// Whether the change is still under way.
    var isChanging: Bool { progress < 1 }

    /// The cells of the progress bar.
    static let barCells = 10

    /// The panel's two lines: the look, and while it comes in the look it leaves; then how far
    /// the change has gone, or after it, how long ago it came and why.
    package var lines: [String] {
        let kind = Self.kind(from: from, to: look, change)
        if isChanging {
            let done = min(max(Int((progress * Float(Self.barCells)).rounded(.down)), 0), 9)
            let bar =
                String(repeating: "■", count: done)
                + String(repeating: "□", count: Self.barCells - done)
            return [
                "look \(Self.label(from)) → \(Self.label(look))",
                String(
                    format: "  %@ %@ %.2f of %.2f s, %@", kind, bar, progress * change.seconds,
                    change.seconds, Self.cause(reason)),
            ]
        }
        return [
            "look \(Self.label(look))  (was \(Self.label(from)))",
            "  arrived \(Self.ago(since)) ago, \(Self.cause(reason)), "
                + String(format: "%@ of %.2f s", kind, change.seconds),
        ]
    }

    /// A look's formation, palette and camera, by the panel's names for them.
    package static func label(_ look: Look) -> String {
        "\(look.formation.label)/\(look.palette.label)/\(look.camera.label)"
    }

    /// "wipe" where the steer pass hands each particle from one library shape to the other,
    /// else "ease".
    static func kind(from: Look, to look: Look, _ change: Change) -> String {
        switch change {
        case .ease:
            from.formation != look.formation && from.formation.shapeKind != .none
                && look.formation.shapeKind != .none ? "wipe" : "ease"
        }
    }

    /// What brought a look, in words.
    static func cause(_ reason: LookDirector.Reason) -> String {
        switch reason {
        case .section: "section start"
        case .burst: "burst"
        case .cut: "phrase cut"
        case .gather: "takeover's end"
        case .hand: "N key"
        case .drift: "drift"
        case .track: "new track"
        case .share: "free flock's share"
        }
    }

    /// "4.2 s" under a minute, else "1:12".
    static func ago(_ seconds: Float) -> String {
        seconds < 60
            ? String(format: "%.1f s", seconds)
            : String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}

extension Director {
    /// The look on screen and the change that brought it, as of the last step.
    package var lookStatus: LookStatus {
        LookStatus(
            look: looks.look, from: looks.from, reason: looks.lastReason,
            change: .ease(seconds: looks.seconds), progress: looks.progress, since: sinceLook,
            // A change since the last step's start comes in at the next.
            arrived: lookArrival.flatMap { $0.change == looks.changes ? $0.seconds : nil })
    }
}
