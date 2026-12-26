/// What the room's lights are sent of the colors on screen, so a color that toggles between two
/// far ones doesn't reach them (ADR 0608): one near the last sent goes on as it is; one far from
/// it waits until it has held, then goes with a long fade; and a quick flip back sends nothing of
/// the far one. While a long fade runs, a near color waits for its end, since a new post would cut
/// it short.
public struct LightTurn: Sendable {
    /// What to send: a color, and the seconds the lights fade to it over.
    public struct Send: Equatable, Sendable {
        package let color: LightColor
        package let fadeSeconds: Double
    }

    /// The least distance in CIE u′v′ of two colors that are very different: red to orange, or
    /// white to a clear blue.
    static let far: Float = 0.12
    /// How long a far color must hold.
    static let holdSeconds = 1.5
    /// The longest the lights wait, for a picture that goes on turning from one far color to
    /// another. With a long fade after it, they are without a post for less than the 10 s after
    /// which Home Assistant puts them back.
    static let longestWait = 4.0
    /// The fade between near colors, a little over the time from one post to the next, and the
    /// fade to a far one.
    static let fadeSeconds = 0.6
    static let farFadeSeconds = 2.5

    private var sent: LightColor?
    /// When a long fade ends.
    private var fadedAt = -Double.infinity
    /// The far color waiting: as last seen, since when it has held, and when the picture left the
    /// color sent.
    private var waiting: (color: LightColor, since: Double, left: Double)?

    package init() {}

    /// Takes the color on screen at `now`, in seconds; nil sends nothing.
    package mutating func take(_ color: LightColor, at now: Double) -> Send? {
        guard let sent, sent.distance(to: color) >= Self.far else {
            waiting = nil
            guard now >= fadedAt else { return nil }
            self.sent = color
            return Send(color: color, fadeSeconds: Self.fadeSeconds)
        }
        // A color that drifts as it holds is followed.
        let holds = waiting.map { $0.color.distance(to: color) < Self.far } ?? false
        let since = holds ? waiting?.since ?? now : now
        let left = waiting?.left ?? now
        waiting = (color, since, left)
        guard now - since >= Self.holdSeconds || now - left >= Self.longestWait else { return nil }
        (self.sent, waiting, fadedAt) = (color, nil, now + Self.farFadeSeconds)
        return Send(color: color, fadeSeconds: Self.farFadeSeconds)
    }
}
