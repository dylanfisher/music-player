import Foundation

/// How much of a run's time shows a ball (`Ball`), by look and by what made it: a frame
/// sampled every so often, each with the formation then shown and the mechanism the renderer's
/// state names as its source. Written as a markdown table, the body slice's prevalence table.
struct BallTally {
    struct Sample: Equatable {
        var seconds: Double
        var formation: String
        var source: String
        /// Whether the camera stood at the camera floor, framing the flock's reach.
        var floored: Bool
        var ball: Ball?
        /// The frame's fog (`Fog`), which framing the flock nearer may raise.
        var fog = 0.0
    }

    private(set) var samples: [Sample] = []

    mutating func add(_ sample: Sample) { samples.append(sample) }
    mutating func add(_ other: BallTally) { samples += other.samples }

    /// The edge widths a ball's hardness is counted in, in its radii: the upper ends.
    static let edgeBins: [Double] = [0.05, 0.1, 0.15, 0.2, 0.25, 0.35, .infinity]
    /// The distances from the frame's center a ball's is counted in, in frame halves.
    static let offsetBins: [Double] = [0.1, 0.2, 0.3, 0.5, .infinity]

    /// One group's figures: its samples, the shares of them showing a compact object and a
    /// ball, and of the balls the shares hard, centered and with the camera at the floor; and
    /// the fog summed over all of them.
    struct Row: Equatable {
        var samples = 0
        var compact = 0
        var balls = 0
        var hard = 0
        var centered = 0
        var floored = 0
        var fog = 0.0

        mutating func add(_ sample: Sample) {
            samples += 1
            fog += sample.fog
            guard let ball = sample.ball, ball.isCompact else { return }
            compact += 1
            guard ball.isBall else { return }
            balls += 1
            if ball.isHard { hard += 1 }
            if ball.isCentered { centered += 1 }
            if sample.floored { floored += 1 }
        }
    }

    func rows(by key: (Sample) -> String) -> [(String, Row)] {
        var rows: [String: Row] = [:]
        for sample in samples { rows[key(sample), default: Row()].add(sample) }
        return rows.sorted { $0.value.samples > $1.value.samples }
    }

    var total: Row {
        var row = Row()
        for sample in samples { row.add(sample) }
        return row
    }

    /// The balls counted in `bins` of `value`, as shares of the balls.
    func histogram(_ bins: [Double], _ value: (Ball) -> Double) -> [Double] {
        let balls = samples.compactMap { $0.ball }.filter(\.isBall)
        var counts = [Double](repeating: 0, count: bins.count)
        for ball in balls {
            let v = value(ball)
            counts[bins.firstIndex { v < $0 } ?? bins.count - 1] += 1
        }
        return counts.map { balls.isEmpty ? 0 : $0 / Double(balls.count) }
    }

    /// The markdown tables: by source, by formation, the edge widths and the offsets.
    func markdown(secondsApart: Double) -> String {
        func percent(_ part: Int, of whole: Int) -> String {
            whole > 0 ? String(format: "%.1f", 100 * Double(part) / Double(whole)) : "-"
        }
        func table(_ title: String, _ rows: [(String, Row)]) -> String {
            var text = "| \(title) | seconds | compact % | ball % | hard ball % "
            text += "| hard % of balls | centered % of balls | at floor % of balls | mean fog |\n"
            text += "|---|---|---|---|---|---|---|---|---|\n"
            for (name, row) in rows + [("all", total)] {
                text += "| \(name) | \(Int((Double(row.samples) * secondsApart).rounded())) "
                text += "| \(percent(row.compact, of: row.samples)) "
                text += "| \(percent(row.balls, of: row.samples)) "
                text += "| \(percent(row.hard, of: row.samples)) "
                text += "| \(percent(row.hard, of: row.balls)) "
                text += "| \(percent(row.centered, of: row.balls)) "
                text += "| \(percent(row.floored, of: row.balls)) "
                text += String(format: "| %.3f |\n", row.fog / Double(max(row.samples, 1)))
            }
            return text
        }
        func bands(_ title: String, _ bins: [Double], _ shares: [Double]) -> String {
            var text = "| \(title) | share of ball time % |\n|---|---|\n"
            var lower = 0.0
            for (upper, share) in zip(bins, shares) {
                let name =
                    upper.isFinite
                    ? String(format: "%.2f to %.2f", lower, upper)
                    : String(format: "%.2f and over", lower)
                text += "| \(name) | " + String(format: "%.1f", 100 * share) + " |\n"
                lower = upper
            }
            return text
        }
        return table("what made it", rows { $0.source }) + "\n"
            + table("formation", rows { $0.formation })
            + "\n"
            + bands("edge width, radii", Self.edgeBins, histogram(Self.edgeBins) { $0.edgeWidth })
            + "\n"
            + bands(
                "center offset, frame halves", Self.offsetBins,
                histogram(Self.offsetBins) { $0.offset })
    }

    /// The samples a line each, tab-separated, for a reader.
    func text() -> String {
        var lines = [
            "seconds\tformation\tsource\tfloored\tcompact\tball\tblob\tblack\tframe\tinside\tround\tedge\tx\ty\tfog"
        ]
        for sample in samples {
            var line = String(format: "%.1f", sample.seconds)
            line += "\t\(sample.formation)\t\(sample.source)\t\(sample.floored ? 1 : 0)"
            if let b = sample.ball {
                line += "\t\(b.isCompact ? 1 : 0)\t\(b.isBall ? 1 : 0)"
                line += String(
                    format: "\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f", b.blobShare,
                    b.blackAround, b.frameShare, b.inside, b.roundness, b.edgeWidth, b.center.x,
                    b.center.y)
            } else {
                line += "\t0\t0" + String(repeating: "\t", count: 8)
            }
            line += String(format: "\t%.3f", sample.fog)
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
