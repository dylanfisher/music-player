/// The most frames a second the visualizer draws: the display's own rate, or at most this many.
public enum FrameRateLimit: String, SettingChoice {
    case display
    case fps120 = "120"
    case fps60 = "60"
    case fps30 = "30"

    public var title: String {
        guard let framesPerSecond else { return "No Limit" }
        return "At Most \(framesPerSecond)"
    }

    /// Nil for the display's own rate.
    public var framesPerSecond: Int? { Int(rawValue) }
}
