import Foundation

/// The look on screen and the change that brought it (ADR 0280), for the tuning panel's look
/// line and the song strip's mark: read from the director's own state at its last step, as
/// `BeatSource` is, and formatted on main.
package struct LookStatus: Equatable, Sendable {
    /// How a look comes in. Each kind has its own length; a kind timed in beats or with more
    /// stages of its own is a case beside these.
    package enum Change: Equatable, Sendable {
        /// The director's ease of the shape (`LookDirector.step`), over the `seconds` it takes
        /// at the pace it runs at now, which a comeback shortens; the steer pass draws it as a
        /// wipe where both looks are shapes of the shape library.
        case ease(seconds: Float)
        /// A mingle of the two looks in one flock (ADR 0281), over `seconds`, its particles
        /// changing side twice in `sideBars` bars at the last step.
        case mingle(seconds: Float, sideBars: Float)

        package var seconds: Float {
            switch self {
            case .ease(let seconds), .mingle(let seconds, _): seconds
            }
        }
    }

    /// A change cut short by the next: the look it came from and how far it had gone.
    package struct Earlier: Equatable, Sendable {
        package var from: Look
        package var progress: Float
    }

    package var look: Look
    /// The look it changed from, which `earlier`, where a change was cut short, never fully
    /// showed.
    package var from: Look
    package var earlier: Earlier?
    package var reason: LookDirector.Reason
    package var change: Change
    /// How far the change has gone, 0 to 1, and the seconds it has run.
    package var progress: Float
    package var elapsed: Float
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
        let kind = Self.kind(
            from: [from.formation] + [earlier?.from.formation].compactMap { $0 }, to: look, change)
        // A change cut short by formation alone, so three looks fit the panel's width.
        let left =
            earlier.map {
                "\($0.from.formation.label) → \(from.formation.label)"
                    + " (\(Int(($0.progress * 100).rounded()))% in)"
            } ?? Self.label(from)
        if isChanging {
            let done = min(max(Int((progress * Float(Self.barCells)).rounded(.down)), 0), 9)
            let bar =
                String(repeating: "■", count: done)
                + String(repeating: "□", count: Self.barCells - done)
            let sides =
                if case .mingle(_, let sideBars) = change {
                    String(format: ", sides every %.1f bars", sideBars)
                } else { "" }
            return [
                "look \(left) → \(Self.label(look))",
                String(
                    format: "  %@ %@ %.2f of %.2f s%@, %@", kind, bar, elapsed,
                    change.seconds, sides, Self.cause(reason)),
            ]
        }
        return [
            "look \(Self.label(look))  (was \(left))",
            "  arrived \(Self.ago(since)) ago, \(Self.cause(reason)), "
                + String(format: "%@ of %.2f s", kind, change.seconds),
        ]
    }

    /// A look's formation, palette and camera, by the panel's names for them.
    package static func label(_ look: Look) -> String {
        "\(look.formation.label)/\(look.palette.label)/\(look.camera.label)"
    }

    /// "mingle" for a mingle; "wipe" where the steer pass hands particles from a library
    /// shape in the picture, one of `formations`, to another, `look`'s, else "ease".
    static func kind(from formations: [Formation], to look: Look, _ change: Change) -> String {
        switch change {
        case .mingle: "mingle"
        case .ease:
            look.formation.isLibraryShape
                && formations.contains { $0 != look.formation && $0.isLibraryShape }
                ? "wipe" : "ease"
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
        case .recall: "recall"
        }
    }

    /// "4.2 s" under a minute, else "1:12".
    static func ago(_ seconds: Float) -> String {
        seconds < 60
            ? String(format: "%.1f s", seconds)
            : String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}

extension LookStatus {
    /// `looks`' look and change, `since` seconds after it, arrived at `arrived`. The change
    /// takes the seconds it has run and those left at its pace now, so a comeback's shorter
    /// ease shows its own length; one the music leads, the most it may take.
    init(_ looks: LookDirector, since: Float, arrived: Double?) {
        let length =
            looks.spread?.most ?? looks.elapsed + (1 - looks.progress) * looks.easeTime
        self.init(
            look: looks.look, from: looks.from,
            earlier: looks.earlier.map { Earlier(from: $0.from, progress: $0.progress) },
            reason: looks.lastReason,
            change: looks.mingles
                ? .mingle(seconds: length, sideBars: looks.mingleSideBars)
                : .ease(seconds: length),
            progress: looks.progress, elapsed: looks.elapsed, since: since, arrived: arrived)
    }
}

extension Director {
    /// How many times the look changed, and the look's formation and palette, for the frame
    /// journal (ADR 0423).
    package var lookChanges: Int { looks.changes }
    package var lookName: String {
        "\(looks.look.formation.rawValue)/\(looks.look.palette.rawValue)"
    }

    /// The look for a dump's heading: with the one it comes from while it eases in.
    package var lookHeading: String {
        guard looks.progress < 1 else { return "look \(lookName)" }
        return "look \(lookName), \(Int(looks.progress * 100))% in from "
            + "\(looks.from.formation.rawValue)/\(looks.from.palette.rawValue)"
    }

    /// The look on screen and the change that brought it, as of the last step.
    package var lookStatus: LookStatus {
        LookStatus(
            looks, since: sinceLook,
            // A change since the last step's start comes in at the next.
            arrived: lookArrival.flatMap { $0.change == looks.changes ? $0.seconds : nil })
    }
}
