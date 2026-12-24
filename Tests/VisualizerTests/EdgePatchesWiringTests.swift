import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Edge Patches (ADR 0491) on the GPU: with the lever at 1 the steer withholds a kick's push from
/// the edge in most directions and little in others, other directions on another kick, so the
/// edge's push is less than the whole outline's.
@Suite(.serialized, .largeStack)
struct EdgePatchesWiringTests {
    /// The equal-area bins of direction from the bound's centre: bands of z by turns round it.
    static let bands = 4
    static let turns = 8
    /// The generated hard music's beat, 138 BPM.
    static let beat = 60.0 / 138
    /// The frames after a kick its push is read at: the kick's throw acts over its first two.
    static let after = 4

    /// Two renderers on the generated hard music, the director on and Edge Patches 1, alike to
    /// the frame before kick `kick`, from which the second has the patches and the first doesn't
    /// (the whole outline); each bin's mean speed of the particles in the outer half of the
    /// flock's reach, the first's less the second's over the first's, `after` frames after the
    /// kick: the share the patches took; the first's mean speed there; and the first cap the
    /// director drew. By bins, not particles, since the particles' sort may part the two's orders.
    static func takenBack(
        kick: Int
    ) throws -> (bins: [Double], whole: Double, firstCap: SIMD4<Float>) {
        let start = Int((Double(kick) * beat * 60).rounded(.down))
        var frame = 0
        func renderer(passFrom: Int) throws -> FlockRenderer {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning[.director] = 1
            made.tuning[.edgePatches] = 1
            // The Kick Hardness at Shackleton 1:55, where the whole outline sprayed.
            made.tuning[.kickHardness] = 2.37
            made.steerUniforms = { if frame < passFrom { $0.edgePatch.x = 0 } }
            return made
        }
        let (whole, patched) = (try renderer(passFrom: .max), try renderer(passFrom: start))
        var shaping = AudioShaping()
        for index in 0...(start + Self.after) {
            frame = index
            let features = shaping.features(
                live: DirectorTests.hard(Double(index) / 60), mode: .live,
                smoothingSeconds: whole.tuning[.audioSmoothing], dt: 1.0 / 60)
            for made in [whole, patched] {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        let step = try #require(patched.lastStep)
        #expect(step.edgePatch.x == 1 && step.edgePatch.z == 0)
        func speeds(_ made: FlockRenderer) throws -> [Double] {
            let (positions, velocities) = (try made.readPositions(), try made.readVelocities())
            let centre = SIMD3(step.thrown.x, step.thrown.y, step.thrown.z)
            var sums = [Double](repeating: 0, count: bands * turns)
            var counts = [Int](repeating: 0, count: bands * turns)
            for index in positions.indices {
                let p = positions[index]
                let from = SIMD3(p.x, p.y, p.z) - centre
                let r = simd_length(from)
                guard r > 0.5 * step.reach.x else { continue }
                let way = from / r
                let v = velocities[index]
                let band = min(Int((way.z + 1) / 2 * Float(bands)), bands - 1)
                let turn = min(
                    Int((atan2(way.y, way.x) + .pi) / (2 * .pi) * Float(turns)), turns - 1)
                sums[band * turns + turn] += Double(simd_length(SIMD3(v.x, v.y, v.z)))
                counts[band * turns + turn] += 1
            }
            return zip(sums, counts).map { $1 > 0 ? $0 / Double($1) : 0 }
        }
        let (all, kept) = (try speeds(whole), try speeds(patched))
        return (
            zip(all, kept).map { ($0 - $1) / max($0, 1e-9) }, all.reduce(0, +) / Double(all.count),
            step.edgePatchWays.0
        )
    }

    /// The correlation of two kicks' bins.
    static func correlation(_ a: [Double], _ b: [Double]) -> Double {
        let (ma, mb) = (a.reduce(0, +) / Double(a.count), b.reduce(0, +) / Double(b.count))
        var (ab, aa, bb) = (0.0, 0.0, 0.0)
        for (x, y) in zip(a, b) {
            ab += (x - ma) * (y - mb)
            aa += (x - ma) * (x - ma)
            bb += (y - mb) * (y - mb)
        }
        return ab / max((aa * bb).squareRoot(), 1e-12)
    }

    /// On each of two kicks the patches take much speed in some directions and little in
    /// others, the edge in all slower than the whole outline's; the two kicks' patches differ.
    @Test func aKickPushesPatchesOfTheEdgeEachKickOthers() throws {
        let (first, second) = (try Self.takenBack(kick: 9), try Self.takenBack(kick: 13))
        for kick in [first, second] {
            let sorted = kick.bins.sorted()
            let quarter = sorted.count / 4
            let least = sorted.prefix(quarter).reduce(0, +) / Double(quarter)
            let most = sorted.suffix(quarter).reduce(0, +) / Double(quarter)
            let mean = kick.bins.reduce(0, +) / Double(kick.bins.count)
            print(
                "edge patches: taken back \(least) to \(most) by direction, mean \(mean), of "
                    + "the whole outline's \(kick.whole)")
            #expect(mean > 0.05)
            #expect(most > 1.5 * max(least, 0))
        }
        print(
            "edge patches: the two kicks' correlation \(Self.correlation(first.bins, second.bins))")
        #expect(first.firstCap != second.firstCap)
    }

    /// A lit particle that keeps less than the whole push is held to a top speed that a shape's
    /// hold doesn't raise, so a sphere in loud music turns slowly. Fails without `edgeSlowed`: at
    /// 2M particles its speeds were 1.8 times as high (ADR 0569).
    @Test func theMaskHoldsAShapeToItsPace() throws {
        let speeds = try [0.0, 1].map { lever in
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning[.director] = 1
            made.tuning[.edgePatches] = lever
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
            try AfterSteerTests.step(made, 0..<360)
            let all = try made.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
            return all.sorted()[all.count / 2]
        }
        print("edge patches: a sphere's middle speed \(speeds[1]), \(speeds[0]) without")
        #expect(speeds[1] < 0.8 * speeds[0], "\(speeds)")
    }
}
