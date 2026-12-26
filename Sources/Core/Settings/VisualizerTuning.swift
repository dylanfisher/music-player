/// The title of the visualizer's window, and of its pane in the settings window.
public let visualizerTitle = "Visualizer"

/// The visualizer tuning panel's values as the user set them, as the `identifier = value`
/// lines its Copy Settings writes: `["trailSeconds = 0.4", "streaks = lines"]` (ADR 0248).
/// Only the visualizer knows its parameters, so here they're text: it discards, and logs, a
/// line it can't use and keeps the rest, and a bad line never blocks the file.
public struct VisualizerTuning: SettingValue {
    public var lines: [String]

    public init(_ lines: [String] = []) { self.lines = lines }

    public init(from decoder: any Decoder) throws {
        lines = try decoder.singleValueContainer().decode([String].self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(lines)
    }

    public static var typeName: String { "a list of visualizer tuning lines" }
    public static var kind: SettingKind { .windowState }
}

/// The visualizer tuning panel's presets by name, each in `VisualizerTuning`'s lines:
/// `{"Long trails": ["trailSeconds = 0.4"]}` (ADR 0248).
public struct VisualizerTuningPresets: SettingValue {
    public var presets: [String: [String]]

    public init(_ presets: [String: [String]] = [:]) { self.presets = presets }

    public init(from decoder: any Decoder) throws {
        presets = try decoder.singleValueContainer().decode([String: [String]].self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(presets)
    }

    public static var typeName: String { "visualizer tuning presets by name" }
    public static var kind: SettingKind { .windowState }
}
