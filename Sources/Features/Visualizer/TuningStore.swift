import Foundation
import StrictKeys

/// The tuning panel's file, beside the app's state file (ADR 0245): the current values and the
/// named presets, each as the changed values in the text Copy Settings writes, so a preset and
/// a pasted block read the same way. Stored data has one shape: a file that doesn't decode, an
/// unknown key or parameter or a value out of range included, is reported and discarded.
struct TuningStore {
    let fileURL: URL

    struct Contents: Equatable {
        var current = TuningValues()
        var presets: [String: TuningValues] = [:]
    }

    /// What the file holds, empty when there's no file yet.
    func load() throws -> Contents {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return Contents()
        }
        let file = try JSONDecoder().decode(File.self, from: data)
        return Contents(
            current: try TuningValues.strict(file.current.joined(separator: "\n")),
            presets: try file.presets.mapValues {
                try TuningValues.strict($0.joined(separator: "\n"))
            })
    }

    func save(_ contents: Contents) throws {
        let file = File(
            current: contents.current.lines, presets: contents.presets.mapValues(\.lines))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(file).write(to: fileURL, options: .atomic)
    }

    /// The file's shape: each set of values as its `identifier = value` lines.
    private struct File: Codable {
        var current: [String]
        var presets: [String: [String]]

        enum CodingKeys: String, CodingKey, CaseIterable {
            case current, presets
        }

        init(current: [String], presets: [String: [String]]) {
            self.current = current
            self.presets = presets
        }

        init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            current = try container.decode([String].self, forKey: .current)
            presets = try container.decode([String: [String]].self, forKey: .presets)
        }
    }
}
