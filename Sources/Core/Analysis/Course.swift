import Foundation
import StrictKeys

/// A live reading's course over the whole track (ADR 0496): its value a second, 0 to 1 in a
/// byte as `SoundLayers.Layer` keeps a strength, and the stretches it is present. From those,
/// on decode as when made, the track's own low, middle and high of it over the present seconds
/// and the time of its peak, so an answer can be scaled to the track and see what comes. The
/// acid line's is the first (`DeepMap.acid`); the hats', the drums' and the breaks' are the
/// same shape (ADR 0504).
package struct Course: Sendable, Equatable, Codable {
    /// The seconds each side of a second its value is averaged over when finding the peak, so
    /// one bright second doesn't make it.
    static let peakRadius = 4

    /// A byte a second, 0 to 255 for 0 to 1.
    let values: Data
    /// Where the reading is present, in order, apart.
    package let present: [SoundLayers.Stretch]
    /// The track's own low, middle and high of the value over the present seconds.
    package private(set) var range = LevelRange(low: 0, middle: 0, high: 0)
    package var low: Float { range.low }
    package var middle: Float { range.middle }
    package var high: Float { range.high }
    /// The middle of the present second around which the value is highest.
    package private(set) var peakSeconds: Double = 0

    enum CodingKeys: String, CodingKey, CaseIterable { case values, present }

    init(values: Data, present: [SoundLayers.Stretch]) {
        precondition(!values.isEmpty, "a course has a value for each second")
        precondition(Self.inOrder(present), "a course's stretches in order and apart")
        self.values = values
        self.present = present
        findRange()
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        values = try container.decode(Data.self, forKey: .values)
        present = try container.decode([SoundLayers.Stretch].self, forKey: .present)
        guard !values.isEmpty, !present.isEmpty, Self.inOrder(present) else {
            throw invalidMap(decoder, "a course with no seconds, none present or out of order")
        }
        findRange()
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(values, forKey: .values)
        try container.encode(present, forKey: .present)
    }

    /// The course of `values`, one a second of a track `durationSeconds` long, present in the
    /// seconds `heard` marks: runs apart by less than `heldSeconds` are joined, and a run
    /// shorter than it is dropped. A value outside every stretch is 0. Nil when nothing is
    /// present.
    init?(values: [Float], heard: [Bool], heldSeconds: Int, durationSeconds: Double) {
        precondition(values.count == heard.count, "a presence for each second")
        var runs: [(start: Int, end: Int)] = []
        var start: Int?
        for second in 0...heard.count {
            let isHeard = second < heard.count && heard[second]
            if isHeard, start == nil { start = second }
            guard !isHeard, let from = start else { continue }
            start = nil
            if let last = runs.last, from - last.end < heldSeconds {
                runs[runs.count - 1].end = second
            } else {
                runs.append((from, second))
            }
        }
        runs = runs.filter { $0.end - $0.start >= heldSeconds }
        guard !runs.isEmpty else { return nil }
        var codes = [UInt8](repeating: 0, count: values.count)
        for run in runs {
            for second in run.start..<run.end {
                codes[second] = UInt8((min(max(values[second], 0), 1) * 255).rounded())
            }
        }
        self.init(
            values: Data(codes),
            present: runs.map {
                SoundLayers.Stretch(
                    startSeconds: Double($0.start),
                    endSeconds: min(Double($0.end), durationSeconds))
            })
    }

    private static func inOrder(_ stretches: [SoundLayers.Stretch]) -> Bool {
        zip(stretches, stretches.dropFirst()).allSatisfy { $0.endSeconds < $1.startSeconds }
    }

    /// The present seconds, inside the values.
    private var presentSeconds: [Int] {
        present.flatMap { stretch in
            Int(stretch.startSeconds)..<min(Int(stretch.endSeconds.rounded(.up)), values.count)
        }
    }

    private mutating func findRange() {
        let seconds = presentSeconds
        guard let range = LevelRange(of: seconds.map { value(second: $0) }) else { return }
        self.range = range
        let around = seconds.map { second in
            mean(from: Double(second - Self.peakRadius), to: Double(second + Self.peakRadius + 1))
        }
        let peak = around.indices.max { around[$0] < around[$1] }!
        peakSeconds = Double(seconds[peak]) + 0.5
    }

    private func value(second: Int) -> Float {
        Float(values[values.startIndex + second]) / 255
    }

    /// The value in the second `seconds` into the track falls in, 0 to 1, the first or last
    /// second outside it. A time that isn't a number gives the first second: this is read on
    /// the draw path, which can't fail.
    package func value(at seconds: Double) -> Float {
        let last = Double(values.count - 1)
        return value(second: seconds.isNaN ? 0 : Int(min(max(seconds, 0), last)))
    }

    /// The mean value of the whole seconds from `start` up to `end`, clamped to the track; the
    /// nearest second's where that holds none.
    package func mean(from start: Double, to end: Double) -> Float {
        let last = values.count - 1
        let first = start.isNaN ? 0 : min(max(Int(start.rounded(.down)), 0), last)
        let past = end.isNaN ? first + 1 : min(max(Int(end.rounded(.up)), first + 1), last + 1)
        var sum: Float = 0
        for second in first..<past { sum += value(second: second) }
        return sum / Float(past - first)
    }

    /// The mean value of the present seconds from `start` up to `end`; nil with none.
    package func presentMean(from start: Double, to end: Double) -> Float? {
        // A loop, not a filter: this is read on the draw path, where a copy would allocate.
        let first = max(Int(min(max(start, 0), Double(values.count))), 0)
        let past = Int(min(max(end, 0), Double(values.count)).rounded(.up))
        guard first < past else { return nil }
        var (sum, count): (Float, Float) = (0, 0)
        for second in first..<past where isPresent(at: Double(second)) {
            sum += value(second: second)
            count += 1
        }
        return count > 0 ? sum / count : nil
    }

    /// Whether `seconds` into the track falls in a stretch the reading is present.
    package func isPresent(at seconds: Double) -> Bool {
        present.contains { $0.startSeconds <= seconds && seconds < $0.endSeconds }
    }

    func fits(durationSeconds: Double) -> Bool {
        values.count == SoundLayers.secondCount(durationSeconds: durationSeconds)
            && (present.last?.endSeconds ?? 0) <= durationSeconds
    }
}

/// A track's own low, middle and high of a value, 0 to 1 (ADR 0496): what an answer takes the
/// value now against.
package struct LevelRange: Sendable, Equatable, Codable {
    /// The shares of the values, from the lowest, that are the low, the middle and the high.
    static let lowShare = 0.1
    static let middleShare = 0.5
    static let highShare = 0.9

    package var low: Float
    package var middle: Float
    package var high: Float

    enum CodingKeys: String, CodingKey, CaseIterable { case low, middle, high }

    package init(low: Float, middle: Float, high: Float) {
        (self.low, self.middle, self.high) = (low, middle, high)
    }

    /// The range of `values`; nil with none.
    init?(of values: [Float]) {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return nil }
        func share(_ share: Double) -> Float {
            sorted[Int((share * Double(sorted.count - 1)).rounded())]
        }
        self.init(
            low: share(Self.lowShare), middle: share(Self.middleShare),
            high: share(Self.highShare))
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        low = try container.decode(Float.self, forKey: .low)
        middle = try container.decode(Float.self, forKey: .middle)
        high = try container.decode(Float.self, forKey: .high)
        guard low >= 0, low <= middle, middle <= high, high <= 1 else {
            throw invalidMap(decoder, "a level's range out of order")
        }
    }
}
