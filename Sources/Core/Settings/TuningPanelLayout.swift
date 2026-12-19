import StrictKeys

/// How the visualizer's tuning panel was left (ADR 0245): collapsed to its title bar or not,
/// the height it opens to again once collapsed, and the sections open, by title. Its frame is
/// kept with the other windows'.
public struct TuningPanelLayout: SettingValue {
    public var collapsed: Bool
    /// The panel's height before it collapsed; nil while it isn't.
    public var expandedHeight: Double?
    /// The sections open, by title; nil opens the panel's own.
    public var openSections: [String]?

    public init(
        collapsed: Bool = false, expandedHeight: Double? = nil, openSections: [String]? = nil
    ) {
        self.collapsed = collapsed
        self.expandedHeight = expandedHeight
        self.openSections = openSections
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case collapsed, expandedHeight, openSections
    }

    public init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        collapsed = try container.decode(Bool.self, forKey: .collapsed)
        expandedHeight = try container.decodeIfPresent(Double.self, forKey: .expandedHeight)
        openSections = try container.decodeIfPresent([String].self, forKey: .openSections)
    }

    public static var typeName: String {
        "a tuning panel layout (collapsed, expandedHeight, openSections)"
    }
    public static var kind: SettingKind { .windowState }

    public func problem() -> String? {
        guard let expandedHeight, expandedHeight <= 0 else { return nil }
        return "expandedHeight must be positive, not \(expandedHeight)"
    }
}
