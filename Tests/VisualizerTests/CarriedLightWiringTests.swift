import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The light the flocks out of the body carry, on the GPU (ADR 0647).
@Suite(.serialized, .largeStack) struct CarriedLightWiringTests {
    private static let quiet = LiveFeatures(
        bands: SIMD16(repeating: 0.3), level: 0.3, onsets: .zero, isTapped: true)
    /// A stream from the body's middle out to one side, a flock as far off on the other and thin dust past
    /// the stream, each as its particles, its half length and radius, its middle and its temper.
    private static let flocks:
        [(count: Int, size: SIMD2<Float>, middle: SIMD3<Float>, temper: UInt32)] = [
            (3600, SIMD2(1, 0.17), SIMD3(0.9, 0, 0), 1400 | 1200 << 11 | 1 << 22),
            (1500, SIMD2(0.3, 0.3), SIMD3(-1.9, 0, 0), 700 | 900 << 11 | 1 << 22),
            (60, SIMD2(0.35, 0.35), SIMD3(1.6, 0.9, 0), 300 | 1500 << 11 | 1 << 22),
        ]

    /// How bright each flock's particles are, of the stream those past the body alone, just before a flash
    /// starts in the body, 0.6 s after it and 4 s after that,
    /// before they drift back to the body and its light.
    private static func played(_ lever: Double) throws -> [[Float]] {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        for tune in [Tune.shoaling, .circlingFlocks, .inheritedColor, .swimmers, .largerWorld] {
            made.tuning[tune] = 0
        }
        made.tuning[.carriedLight] = lever
        made.follow(
            track: VisualizedTrack(title: "Carried", artist: "Test", genre: "Techno"), seed: 7)
        var isFlash = false
        made.directing = { direction in
            // None may take on a flock's temper, nor go home.
            (direction.tempers.weight, direction.tempers.most, direction.tempers.rate) = (1, 0.2, 0)
            (direction.tempers.gift, direction.tempers.soft) = (nil, 0)
            direction.carriedLight = Float(lever)
            direction.flash = FlashTravel.Frame(level: 1, size: isFlash ? 1 : 0)
        }
        func step(_ count: Int) throws {
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<count { made.encodeStep(features: quiet, dt: 1.0 / 60, on: commands) }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        try step(60)
        try made.restoreOrder()
        var random = SeededRandom(seed: 3)
        func ball() -> SIMD3<Float> {
            var at = SIMD3<Float>(repeating: 1)
            while simd_length(at) > 1 {
                at = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
            }
            return at
        }
        let places = flocks.flatMap { flock in
            (0..<flock.count).map { _ in
                SIMD4(
                    flock.middle + SIMD3(flock.size.x, flock.size.y, flock.size.y) * ball(),
                    random.next())
            }
        }
        try ShoalWiringTests.write(places, to: made.positions, on: made)
        try ShoalWiringTests.write(
            [SIMD4<Float>](repeating: .zero, count: places.count), to: made.velocities, on: made)
        try ShoalWiringTests.write(
            flocks.flatMap { [UInt32](repeating: $0.temper, count: $0.count) },
            to: try #require(made.sorter.marks[.temper]), on: made)
        func bright() throws -> [Float] {
            let lights = try made.readLights()
            var first = 0
            return flocks.map { flock in
                defer { first += flock.count }
                let ids = (first..<(first + flock.count)).filter { abs(places[$0].x) > 1.25 }
                return ids.reduce(Float(0)) {
                    $0 + max(lights[$1].x, lights[$1].y, lights[$1].z)
                } / Float(ids.count)
            }
        }
        try step(30)
        #expect(made.swarmGrid.carriedLight.isMade == (lever > 0))
        let before = try bright()
        isFlash = true
        try step(1)
        isFlash = false
        try step(35)
        let after = try bright()
        for _ in 0..<4 { try step(60) }
        return [before, after, try bright()]
    }

    /// Against the same flocks at 0, a flash in the body lights the stream that runs into it out to its far
    /// end, and not the flock on the other side; the light fades over seconds; and thin dust gains none.
    /// Fails if the flash stops at the body's edge, if it lights all of them, or if nothing drains it.
    @Test func aFlashCrossesAStreamAndFades() throws {
        let (on, off) = (try Self.played(1), try Self.played(0))
        let gains = zip(on, off).map { zip($0, $1).map { $0 / $1 } }
        #expect(gains[1][0] > 1.1 && gains[1][0] > 1.8 * gains[0][0], "\(gains)")
        #expect(gains[1][1] < 0.8, "\(gains)")
        #expect(gains[2][0] < 0.8 * gains[1][0], "\(gains)")
        #expect(gains.allSatisfy { $0[2] < 1 }, "\(gains)")
        print("carried light, stream, flock and dust against 0: \(gains)")
    }

    /// At Carried Light 0, and at Many Flocks 0, nothing runs and nothing is made; at 1 the same music
    /// steps it.
    @Test func atZeroNothingRuns() throws {
        for (lever, runs) in [(Tune.carriedLight, false), (.manyFlocks, false), (nil, true)] {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
            if let lever { made.tuning[lever] = 0 }
            made.follow(
                track: VisualizedTrack(title: "Carried", artist: "Test", genre: "Techno"), seed: 7)
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<120 {
                made.encodeStep(features: Self.quiet, dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(made.swarmGrid.carriedLight.isMade == runs)
            #expect((made.direction?.carriedLight == 0) == !runs)
        }
    }
}
