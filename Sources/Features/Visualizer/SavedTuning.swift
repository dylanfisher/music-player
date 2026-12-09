/// The tuning panel's values and presets as the player's config keeps them (ADR 0248): each
/// set as its `identifier = value` lines, the text Copy Settings writes, so a preset, a pasted
/// block and the saved values read the same way. The App tier reads and writes the config file;
/// this is what it hands in and gets back.
public struct SavedTuning: Equatable, Sendable {
    public var current: [String]
    public var presets: [String: [String]]

    public init(current: [String] = [], presets: [String: [String]] = [:]) {
        self.current = current
        self.presets = presets
    }

    init(current: TuningValues, presets: [String: TuningValues]) {
        self.init(current: current.lines, presets: presets.mapValues(\.lines))
    }

    /// The values and presets these lines give, and a line for each thing discarded: a line
    /// whose parameter is unknown or whose value is out of range, or a preset with no name.
    /// What can be used still loads, as stored data has one shape and the rest is kept.
    func read() -> (current: TuningValues, presets: [String: TuningValues], discarded: [String]) {
        var discarded: [String] = []
        func values(_ lines: [String], _ place: String) -> TuningValues {
            let (values, problems) = TuningValues.parse(lines.joined(separator: "\n"))
            discarded += problems.map { "\(place): \($0)" }
            return values
        }
        let current = values(current, "the current values")
        var presets: [String: TuningValues] = [:]
        for name in self.presets.keys.sorted() {
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
                discarded.append("a preset with no name")
                continue
            }
            presets[name] = values(self.presets[name]!, "preset \(name)")
        }
        return (current, presets, discarded)
    }
}
