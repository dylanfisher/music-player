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

    /// The values and presets as lines, each set followed by the lines of `kept` it can't use,
    /// but not one for a parameter the set now changes, which the user has set since.
    package init(
        current: TuningValues, presets: [String: TuningValues], kept: SavedTuning = SavedTuning()
    ) {
        func lines(_ values: TuningValues, _ kept: [String]) -> [String] {
            let changed = Set(values.changes.map(\.rawValue))
            return values.lines + kept.filter { !changed.contains(Self.identifier(of: $0)) }
        }
        self.init(
            current: lines(current, kept.current),
            presets: Dictionary(
                uniqueKeysWithValues: presets.map {
                    ($0.key, lines($0.value, kept.presets[$0.key] ?? []))
                }))
    }

    /// What comes before a line's `=`, trimmed.
    package static func identifier(of line: String) -> String {
        String(line.prefix { $0 != "=" }).trimmingCharacters(in: .whitespaces)
    }

    /// The values and presets these lines give, and a line for each thing discarded: a line
    /// whose parameter is unknown or whose value is out of range, or a preset with no name.
    /// What can be used still loads, as stored data has one shape and the rest is kept.
    /// The lines it can't use on their own (an unknown parameter, a value out of range, which
    /// another build may know) are given back in `kept`, so a save writes them back unchanged; a
    /// line given twice is not, as the first already applies. A preset's name is trimmed, as
    /// `savePreset` trims it.
    package func read() -> (
        current: TuningValues, presets: [String: TuningValues], discarded: [String],
        kept: SavedTuning
    ) {
        var discarded: [String] = []
        func values(_ lines: [String], _ place: String) -> (TuningValues, [String]) {
            let (values, problems) = TuningValues.parse(lines.joined(separator: "\n"))
            discarded += problems.map { "\(place): \($0)" }
            let unusable = lines.filter { line in
                let read = TuningValues.read(line)
                return read.applied == 0 && !read.problems.isEmpty
            }
            return (values, unusable)
        }
        let (current, keptCurrent) = values(current, "the current values")
        var kept = SavedTuning(current: keptCurrent)
        var presets: [String: TuningValues] = [:]
        for name in self.presets.keys.sorted() {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else {
                discarded.append("a preset with no name")
                continue
            }
            guard presets[trimmed] == nil else {
                discarded.append("preset \(trimmed): named twice")
                continue
            }
            let (values, unusable) = values(self.presets[name]!, "preset \(trimmed)")
            presets[trimmed] = values
            if !unusable.isEmpty { kept.presets[trimmed] = unusable }
        }
        return (current, presets, discarded, kept)
    }
}
