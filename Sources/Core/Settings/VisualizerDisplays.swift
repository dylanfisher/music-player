/// Where the visualizer opens: in its window, on the display that was on, or on every display, the
/// same picture on each or one picture across them (ADR 0533).
public enum VisualizerDisplays: String, SettingChoice {
    case window, every, across

    public var title: String {
        switch self {
        case .window: "Show a Window"
        case .every: "Show on Every Display"
        case .across: "Show Across All Displays"
        }
    }
}
