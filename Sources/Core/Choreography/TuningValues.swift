import Foundation

/// The current value of every `Tune` parameter (ADR 0245). A fresh one is the
/// defaults, and every value it takes is clamped to its range and rounded to its resolution.
package struct TuningValues: Equatable {
    /// Each parameter's, by its place.
    private var values = Self.defaults
    private static let defaults = Tune.placed.map(\.defaultValue)

    package init() {}

    package subscript(tune: Tune) -> Double {
        get { values[tune.place] }
        set {
            precondition(newValue.isFinite, "\(tune.rawValue) set to \(newValue)")
            let value = Self.snapped(newValue, for: tune)
            // Setting a value it has copies nothing.
            if values[tune.place] != value { values[tune.place] = value }
        }
    }

    package func float(_ tune: Tune) -> Float { Float(self[tune]) }

    package func isOn(_ tune: Tune) -> Bool { self[tune] != 0 }

    package func choice<Choice: TuneChoice>(_ tune: Tune, as _: Choice.Type) -> Choice {
        Choice.allCases[Int(self[tune])]
    }

    /// The particle count these values ask for on a device whose tier is `tier`.
    package func particles(tier: Int) -> Int {
        choice(.particles, as: ParticleChoice.self).count ?? tier
    }

    /// The defaults, except the structural parameters, which keep these values (`Tune.isStructural`).
    var asDefaultsKeepingStructure: TuningValues {
        var shown = TuningValues()
        for tune in Tune.allCases where tune.isStructural { shown[tune] = self[tune] }
        return shown
    }

    /// The parameters that differ from their defaults, in the registry's order.
    package var changes: [Tune] { Tune.allCases.filter { self[$0] != $0.defaultValue } }

    /// `value` in `tune`'s range, at its resolution.
    static func snapped(_ value: Double, for tune: Tune) -> Double {
        let range = tune.range
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        let step = tune.resolution
        // Dividing by a whole power of ten gives the double nearest the decimal, where
        // multiplying by its inverse, which a double can't hold, may not.
        let snapped =
            step < 1
            ? (clamped * (1 / step).rounded()).rounded() / (1 / step).rounded()
            : (clamped / step).rounded() * step
        return min(max(snapped, range.lowerBound), range.upperBound)
    }

    // MARK: The text

    /// `tune`'s value as the text writes it: a number, an option's identifier, or on or off.
    package func text(of tune: Tune) -> String {
        Self.text(self[tune], of: tune)
    }

    package static func text(_ value: Double, of tune: Tune) -> String {
        switch tune.kind {
        case .number: String(format: "%.6g", value)
        case .choice(let options, _): options[Int(value)].id
        case .toggle: value != 0 ? onText : offText
        }
    }

    static let onText = "on"
    static let offText = "off"

    /// `text` as a value of `tune`, or why it isn't one; nothing outside the range is clamped,
    /// so a typo doesn't pass as the nearest value.
    package static func value(_ text: String, of tune: Tune) -> Result<Double, TuningProblem> {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch tune.kind {
        case .number(let range, _, _):
            guard let value = Double(trimmed), value.isFinite else {
                return .failure(TuningProblem("\(tune.rawValue): \"\(trimmed)\" isn't a number"))
            }
            guard range.contains(value) else {
                return .failure(
                    TuningProblem(
                        "\(tune.rawValue): \(trimmed) is outside \(Self.text(range.lowerBound, of: tune))"
                            + " to \(Self.text(range.upperBound, of: tune))"))
            }
            return .success(snapped(value, for: tune))
        case .choice(let options, _):
            guard let index = options.firstIndex(where: { $0.id == trimmed }) else {
                return .failure(
                    TuningProblem(
                        "\(tune.rawValue): \"\(trimmed)\" isn't one of "
                            + options.map(\.id).joined(separator: ", ")))
            }
            return .success(Double(index))
        case .toggle:
            switch trimmed {
            case onText: return .success(1)
            case offText: return .success(0)
            default:
                return .failure(
                    TuningProblem("\(tune.rawValue): \"\(trimmed)\" isn't \(onText) or \(offText)"))
            }
        }
    }

    /// The changed values as `identifier = value` lines, the format Copy Settings, Paste
    /// Settings and `--visualizer-settings` share.
    package var lines: [String] { changes.map { "\($0.rawValue) = \(text(of: $0))" } }

    /// The values `text` sets over the defaults, and a problem for each line it couldn't use;
    /// the lines it could use still apply. Blank lines and lines starting with # are skipped.
    static func parse(_ text: String) -> (values: TuningValues, problems: [TuningProblem]) {
        let read = read(text)
        return (read.values, read.problems)
    }

    /// `parse`, and how many lines it applied, which a value equal to its default still counts.
    package static func read(_ text: String) -> (
        values: TuningValues, problems: [TuningProblem], applied: Int
    ) {
        var applied = 0
        var values = TuningValues()
        var problems: [TuningProblem] = []
        var seen = Set<Tune>()
        for (number, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let equals = line.firstIndex(of: "=") else {
                problems.append(TuningProblem("line \(number + 1): no = in \"\(line)\""))
                continue
            }
            let name = line[..<equals].trimmingCharacters(in: .whitespaces)
            guard let tune = Tune(rawValue: name) else {
                problems.append(TuningProblem("line \(number + 1): no parameter named \"\(name)\""))
                continue
            }
            guard seen.insert(tune).inserted else {
                problems.append(TuningProblem("line \(number + 1): \(name) is given twice"))
                continue
            }
            switch value(String(line[line.index(after: equals)...]), of: tune) {
            case .success(let value):
                values[tune] = value
                applied += 1
            case .failure(let problem): problems.append(problem)
            }
        }
        return (values, problems, applied)
    }

    /// `text`'s values, or the first thing wrong with it: for a file, where nothing applies
    /// until it's fixed.
    package static func strict(_ text: String) throws -> TuningValues {
        let (values, problems) = parse(text)
        if let first = problems.first { throw first }
        return values
    }
}

/// Something in the tuning text, a typed value or the presets file that couldn't be used.
package struct TuningProblem: Error, Equatable, CustomStringConvertible {
    package var description: String
    init(_ description: String) { self.description = description }
}
