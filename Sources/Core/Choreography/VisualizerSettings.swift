import Foundation

/// The values `--visualizer-settings` reads from a file in the text Copy Settings writes, so
/// an agent can render the frames the owner tuned (ADR 0245). Every line must apply.
public struct VisualizerSettings {
    package let values: TuningValues

    public init(contentsOf url: URL) throws {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw TuningProblem("\(url.path) didn't open: \(error.localizedDescription)")
        }
        do {
            values = try TuningValues.strict(text)
        } catch {
            throw TuningProblem("\(url.path): \(error)")
        }
    }
}
