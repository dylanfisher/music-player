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
        /// Whether the music was calm (`Ambience.Frame.calm` at least a half), and the fog
        /// the GPU's count measured (`CameraFloor.fog`), nil before the first count.
        var calm = false
        var countFog: Double?
        /// What the renderer told the bound (item 11): its softness (`uniforms.body.x`), how
        /// far the look keeps the camera outside the flock (`CameraFloor.outside`), and the
        /// camera's tier for the music then (`CameraTier`).
        var boundSoftness: Float = 0
        var outside: Float = 0
        var tier = ""
        /// The share of the flock on or just inside the grid's guard (ADR 0346), the shell
        /// that draws the hard-edged disc.
        var guardShare: Float = 0
        /// How much of the bound's band the step had (`FlockUniforms.body.w`), 0 for the wall.
        var band: Float = 0
    }

    private(set) var samples: [Sample] = []

    mutating func add(_ sample: Sample) { samples.append(sample) }
    mutating func add(_ other: BallTally) { samples += other.samples }

    /// The edge widths a ball's hardness is counted in, in its radii: the upper ends.
    static let edgeBins: [Double] = [0.05, 0.1, 0.15, 0.2, 0.25, 0.35, .infinity]
    /// The distances from the frame's center a ball's is counted in, in frame halves.
    static let offsetBins: [Double] = [0.1, 0.2, 0.3, 0.5, .infinity]

    /// One group's figures: its samples, the shares of them showing a compact object and a
    /// ball, and of the balls the shares hard, centered and with the camera at the floor; the
    /// balls the frame cuts and how many of them are hard; the fog summed over all of them; and
    /// the hard balls as round as a circle (`Ball.isRound`).
    struct Row: Equatable {
        var samples = 0
        var compact = 0
        var balls = 0
        var hard = 0
        var centered = 0
        var floored = 0
        var clipped = 0
        var clippedHard = 0
        var fog = 0.0
        var roundHard = 0

        mutating func add(_ sample: Sample) {
            samples += 1
            fog += sample.fog
            if let ball = sample.ball, ball.isClippedBall {
                clipped += 1
                if ball.isHard { clippedHard += 1 }
            }
            guard let ball = sample.ball, ball.isCompact else { return }
            compact += 1
            guard ball.isBall else { return }
            balls += 1
            if ball.isHard { hard += 1 }
            if ball.isHard && ball.isRound { roundHard += 1 }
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

    /// A markdown table's line of `cells`, and its head of `titles` with the line under it.
    static func line(_ cells: [String]) -> String { "| " + cells.joined(separator: " | ") + " |\n" }
    static func head(_ titles: [String]) -> String {
        line(titles) + String(repeating: "|---", count: titles.count) + "|\n"
    }

    /// The markdown tables: by source, by formation, the edge widths and the offsets.
    func markdown(secondsApart: Double) -> String {
        func percent(_ part: Int, of whole: Int) -> String {
            whole > 0 ? String(format: "%.1f", 100 * Double(part) / Double(whole)) : "-"
        }
        func table(_ title: String, _ rows: [(String, Row)]) -> String {
            var text = Self.head([
                title, "time, s", "compact %", "ball %", "hard ball %", "hard % of balls",
                "centered % of balls", "at floor % of balls", "cut ball %", "hard cut ball %",
                "mean fog", "round hard ball %",
            ])
            for (name, row) in rows + [("all", total)] {
                text += Self.line([
                    name, "\(Int((Double(row.samples) * secondsApart).rounded()))",
                    percent(row.compact, of: row.samples), percent(row.balls, of: row.samples),
                    percent(row.hard, of: row.samples), percent(row.hard, of: row.balls),
                    percent(row.centered, of: row.balls), percent(row.floored, of: row.balls),
                    percent(row.clipped, of: row.samples),
                    percent(row.clippedHard, of: row.samples),
                    String(format: "%.3f", row.fog / Double(max(row.samples, 1))),
                    percent(row.roundHard, of: row.samples),
                ])
            }
            return text
        }
        func bands(_ title: String, _ bins: [Double], _ shares: [Double]) -> String {
            var text = Self.head([title, "share of ball time %"])
            var lower = 0.0
            for (upper, share) in zip(bins, shares) {
                let name =
                    upper.isFinite
                    ? String(format: "%.2f to %.2f", lower, upper)
                    : String(format: "%.2f and over", lower)
                text += Self.line([name, String(format: "%.1f", 100 * share)])
                lower = upper
            }
            return text
        }
        return fogTable() + "\n" + table("what made it", rows { $0.source }) + "\n"
            + table("formation", rows { $0.formation })
            + "\n"
            + bands("edge width, radii", Self.edgeBins, histogram(Self.edgeBins) { $0.edgeWidth })
            + "\n"
            + bands(
                "center offset, frame halves", Self.offsetBins,
                histogram(Self.offsetBins) { $0.offset })
    }

    /// The fog on calm music and on music that isn't: the shares of frames over 0.2 and over
    /// 0.4, the median and the 90th percentile, of the frame's fog and of the count's.
    func fogTable() -> String {
        func quantile(_ values: [Double], _ q: Double) -> String {
            guard !values.isEmpty else { return "-" }
            let sorted = values.sorted()
            let index = min(Int(q * Double(sorted.count)), sorted.count - 1)
            return String(format: "%.3f", sorted[index])
        }
        func over(_ values: [Double], _ bound: Double) -> String {
            guard !values.isEmpty else { return "-" }
            let share = Double(values.filter { $0 > bound }.count) / Double(values.count)
            return String(format: "%.1f", 100 * share)
        }
        var text = Self.head([
            "the music", "time, s", "fog over 0.2 %", "over 0.4 %", "median", "90th",
            "count's fog median", "count's 90th",
        ])
        for (name, calm) in [("calm", true), ("not calm", false)] {
            let group = samples.filter { $0.calm == calm }
            let fog = group.map(\.fog)
            let count = group.compactMap(\.countFog)
            text += Self.line([
                name, "\(group.count)", over(fog, 0.2), over(fog, 0.4), quantile(fog, 0.5),
                quantile(fog, 0.9), quantile(count, 0.5), quantile(count, 0.9),
            ])
        }
        return text
    }

    /// The samples a line each, tab-separated, for a reader.
    func text() -> String {
        var lines = [
            "seconds\tformation\tsource\tfloored\tcompact\tball\tblob\tblack\tframe\tinside\tround\tedge\tx\ty\tfog\tcalm\tcount fog\tcut\tsoftness\toutside\ttier\tdisc\trim\tslope\tguard\tband"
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
            line += String(format: "\t%.3f", sample.fog) + "\t\(sample.calm ? 1 : 0)"
            line += sample.countFog.map { String(format: "\t%.3f", $0) } ?? "\t"
            line += "\t\(sample.ball?.isClippedBall == true ? 1 : 0)"
            line += String(format: "\t%.3f\t%.3f", sample.boundSoftness, sample.outside)
            line += "\t\(sample.tier)"
            if let b = sample.ball {
                line +=
                    "\t\(b.isDisc ? 1 : 0)"
                    + String(format: "\t%.2f\t%.3f", b.rimPixels, b.insideSlope)
            } else {
                line += "\t0\t\t"
            }
            line += String(format: "\t%.3f\t%.3f", sample.guardShare, sample.band)
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
