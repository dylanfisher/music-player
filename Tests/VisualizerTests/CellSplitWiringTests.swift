import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A body dividing (ADR 0509) on this Mac's GPU: over calm music in the cells look, a split
/// leaves the flock in more separate dense bodies than the same seed has at Cell Split 0.
/// `LeverZeroPassesTests` holds that nothing runs at 0.
@Suite(.largeStack) struct CellSplitWiringTests {
    static let particles = 32768
    static let dt: Float = 1.0 / 60
    static let begins = 8 * 60

    /// The most dense bodies seen once the cuts are open, each second, and how many
    /// there were before it.
    static func bodies(lever: Double) throws -> (most: Int, before: Int) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning[.cellSplit] = lever
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .cells)!)
        made.follow(track: VisualizedTrack(title: "Calm", artist: nil, genre: "Ambient"), seed: 7)
        var before = 0
        var most = 0
        for second in 0..<42 {
            if second * 60 == begins {
                made.director.cellSplit = CellSplit()
                made.director.cellSplit.always = true
            }
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<60 {
                made.encodeStep(
                    features: DirectorTests.ambient(Double(second) + Double(frame) / 60), dt: dt,
                    on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            guard second == 7 || second >= 24 else { continue }
            let positions = try made.readPositions()
            #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            let count = CellSplitBodies.count(positions, reach: made.lastStep?.reach.x ?? 1)
            if second == 7 { before = count } else { most = max(most, count) }
        }
        #expect(made.splitsBody == (lever > 0))
        return (most, before)
    }

    @Test func aSplitLeavesMoreDenseBodiesThanNone() throws {
        let split = try Self.bodies(lever: 1)
        let whole = try Self.bodies(lever: 0)
        print("split: bodies \(split), whole \(whole)")
        #expect(split.before == whole.before)
        #expect(split.most > whole.most, "\(split) against \(whole)")
    }
}

/// The dense bodies of a flock, counted on a grid of its space.
enum CellSplitBodies {
    /// The grid's cells a side, over `span` body radii either way.
    static let side = 22
    static let span: Float = 1.6
    /// The least share of the flock a body holds.
    static let least = 0.03

    /// The separate dense bodies of `positions`: the runs of face-joined cells each holding over
    /// `times` the mean of the filled ones, of at least `least` of the flock.
    static func count(_ positions: [SIMD4<Float>], reach: Float, times: Double = 1.5) -> Int {
        var counts = [Int](repeating: 0, count: side * side * side)
        for p in positions {
            let cell = (SIMD3(p.x, p.y, p.z) / (span * reach) + 1) / 2 * Float(side)
            guard cell.min() >= 0, cell.max() < Float(side) else { continue }
            counts[(Int(cell.z) * side + Int(cell.y)) * side + Int(cell.x)] += 1
        }
        let filled = counts.filter { $0 > 0 }
        let dense = times * Double(filled.reduce(0, +)) / Double(max(filled.count, 1))
        var seen = counts.map { Double($0) <= dense }
        var bodies = 0
        for start in counts.indices where !seen[start] {
            var (open, held) = ([start], 0)
            seen[start] = true
            while let at = open.popLast() {
                held += counts[at]
                let (x, y, z) = (at % side, at / side % side, at / (side * side))
                for (dx, dy, dz) in [
                    (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1),
                ] {
                    let (a, b, c) = (x + dx, y + dy, z + dz)
                    guard min(a, b, c) >= 0, max(a, b, c) < side else { continue }
                    let next = (c * side + b) * side + a
                    if !seen[next] {
                        seen[next] = true
                        open.append(next)
                    }
                }
            }
            if Double(held) >= least * Double(positions.count) { bodies += 1 }
        }
        return bodies
    }
}
