/// The intervals between the last frames, kept in a ring that never grows, so recording one
/// costs nothing a frame (ADR 0245). The tuning panel reads the average, the worst and the
/// spread over the last few seconds, and draws the ring as a chart.
package struct FrameStats {
    package static let capacity = 240
    /// The seconds the average, worst and spread cover.
    static let windowSeconds = 3.0

    private var intervals = [Double](repeating: 0, count: capacity)
    private var times = [Double](repeating: 0, count: capacity)
    /// Where the next interval goes, and how many the ring holds.
    private var next = 0
    package private(set) var count = 0

    package struct Summary: Equatable {
        var averageSeconds: Double
        var worstSeconds: Double
        /// The standard deviation of the intervals: a steady rate has none, and a rate that
        /// alternates between 60 and 120 frames a second about 4 ms.
        var spreadSeconds: Double
        package var frames: Int
    }

    package mutating func record(interval: Double, at now: Double) {
        intervals[next] = interval
        times[next] = now
        next = (next + 1) % Self.capacity
        count = min(count + 1, Self.capacity)
    }

    /// The intervals of the frames drawn in the `windowSeconds` before `now`, or nil for none.
    package func summary(now: Double) -> Summary? {
        var sum = 0.0
        var squares = 0.0
        var worst = 0.0
        var frames = 0
        eachInterval { interval, time in
            guard now - time <= Self.windowSeconds else { return }
            sum += interval
            squares += interval * interval
            worst = max(worst, interval)
            frames += 1
        }
        guard frames > 0 else { return nil }
        let mean = sum / Double(frames)
        return Summary(
            averageSeconds: mean, worstSeconds: worst,
            spreadSeconds: max(squares / Double(frames) - mean * mean, 0).squareRoot(),
            frames: frames)
    }

    /// Each interval the ring holds and when it ended, oldest first.
    package func eachInterval(_ body: (_ interval: Double, _ time: Double) -> Void) {
        let start = (next - count + Self.capacity) % Self.capacity
        for offset in 0..<count {
            let index = (start + offset) % Self.capacity
            body(intervals[index], times[index])
        }
    }
}
