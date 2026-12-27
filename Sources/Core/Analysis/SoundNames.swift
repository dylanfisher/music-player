import Foundation
import StrictKeys

/// What `SoundAnalysis` names over a track (99v0c3, ADR 0310): each of `SoundLabels.listed`'s
/// scores a second, a byte each, from the window centered nearest the second. It names what is
/// playing (a piano, a crowd, rain) where Music Understanding times its parts; it is read on
/// every macOS the app runs on. About 46 bytes a second, 28 kB for ten minutes.
package struct SoundNames: Sendable, Equatable, Codable {
    /// The labels, `SoundLabels.listed` when stored.
    package let labels: [String]
    /// A byte a label a second, second by second: 0 to 255 for a score of 0 to 1.
    let bytes: Data

    /// The seconds named.
    package var seconds: Int { bytes.count / labels.count }

    /// The names of a track `durationSeconds` long from the classifier's `windows`; nil for a
    /// track too short for one window. A window without one of the labels fails.
    static func make(
        _ windows: [SoundLabels.Window], durationSeconds: Double
    ) throws -> SoundNames? {
        guard !windows.isEmpty else { return nil }
        do {
            return SoundNames(
                labels: SoundLabels.listed,
                bytes: try SoundLabels.codes(
                    windows.sorted { $0.startSeconds < $1.startSeconds },
                    seconds: SoundLayers.secondCount(durationSeconds: durationSeconds),
                    labels: SoundLabels.listed))
        } catch {
            throw error.reading
        }
    }

    private init(labels: [String], bytes: Data) {
        self.labels = labels
        self.bytes = bytes
    }

    /// `label`'s score at `seconds` into the track, 0 to 1; the last second's past the end.
    /// A label the map doesn't keep is a mistake in the caller.
    package func score(_ label: String, at seconds: Double) -> Float {
        guard let index = labels.firstIndex(of: label) else {
            preconditionFailure("\(label) isn't a label the map keeps")
        }
        let second = min(max(Int(seconds), 0), self.seconds - 1)
        return Float(bytes[second * labels.count + index]) / 255
    }

    /// How much new is heard over the seconds from `second` on against those before it, `span`
    /// of each: the sum of how far each label's mean score rose.
    package func risen(at second: Int, span: Int) -> Float {
        func sums(_ range: Range<Int>) -> [Float] {
            let range = range.clamped(to: 0..<seconds)
            return labels.indices.map { label in
                range.reduce(0) {
                    $0 + Float(bytes[bytes.startIndex + $1 * labels.count + label]) / 255
                } / Float(max(range.count, 1))
            }
        }
        let (before, after) = (sums(second - span..<second), sums(second..<second + span))
        return zip(before, after).reduce(0) { $0 + max($1.1 - $1.0, 0) }
    }

    /// The share of the seconds named, or of those from `span`'s start to its end, in which
    /// any of `labels` scores `SoundLabels.heardScore` or more. A label the map doesn't keep is
    /// a mistake in the caller.
    package func heardShare(_ labels: [String], in span: Range<Double>? = nil) -> Float {
        let indices = labels.map { label in
            guard let index = self.labels.firstIndex(of: label) else {
                preconditionFailure("\(label) isn't a label the map keeps")
            }
            return index
        }
        let least = SoundLabels.code(Double(SoundLabels.heardScore))
        let first = span.map { min(max(Int($0.lowerBound), 0), seconds) } ?? 0
        let end = span.map { min(max(Int($0.upperBound.rounded(.up)), first), seconds) } ?? seconds
        var heard = 0
        for second in first..<end {
            let row = second * self.labels.count
            if indices.contains(where: { bytes[bytes.startIndex + row + $0] >= least }) {
                heard += 1
            }
        }
        return Float(heard) / Float(max(end - first, 1))
    }

    /// Whether it names each second of a track `durationSeconds` long.
    func fits(durationSeconds: Double) -> Bool {
        seconds == SoundLayers.secondCount(durationSeconds: durationSeconds)
    }

    enum CodingKeys: String, CodingKey, CaseIterable { case labels, bytes }

    /// Names kept for other labels than `SoundLabels.listed` are of another shape, and fail.
    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        labels = try container.decode([String].self, forKey: .labels)
        bytes = try container.decode(Data.self, forKey: .bytes)
        guard labels == SoundLabels.listed, !bytes.isEmpty, bytes.count % labels.count == 0 else {
            throw invalidMap(decoder, "sound names of other labels, or a part of a second")
        }
    }
}
