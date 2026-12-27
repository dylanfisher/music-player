import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The unseen predator and the turn that crosses a flock from it, on the GPU (ADR 0636).
@Suite(.serialized, .largeStack) struct ShoalWiringTests {
    private static let middle = SIMD3<Float>(1.7, 0, 0)
    private static let wide: Float = 0.45
    /// The predator comes in when the flock's grid has filled, and its food is gone this long after.
    private static let comes = 30
    private static let fed = 45
    private static let quiet = LiveFeatures(
        bands: SIMD16(repeating: 0.3), level: 0.3, onsets: .zero, isTapped: true)

    /// Half of the flock laid out as one, all going one way, off the body, in quiet, and where and how
    /// they go in each of the steps after the predator came: from below, or none at `energy` 0.
    private static func played(energy: Float) throws -> (
        near: [Int], far: [Int], velocities: [[SIMD3<Float>]]
    ) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.follow(
            track: VisualizedTrack(title: "Shoal", artist: "Test", genre: "Techno"), seed: 7)
        var frame = 0
        made.directing = { direction in
            // None may take on the flock's temper, nor go home.
            (direction.tempers.weight, direction.tempers.most, direction.tempers.rate) = (1, 0.6, 0)
            direction.tempers.gift = nil
            direction.shoal.start = middle + SIMD3(0, -1.1, 0)
            direction.shoal.way = SIMD3(0, 1, 0)
            direction.shoal.energy = (comes..<(comes + fed)).contains(frame) ? energy : 0
        }
        func step(_ count: Int = 1) throws {
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<count {
                made.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
                frame += 1
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        try step()
        try made.restoreOrder()
        let count = made.particleCount / 2
        var random = SeededRandom(seed: 3)
        let places = (0..<count).map { _ -> SIMD4<Float> in
            var at = SIMD3<Float>(repeating: 1)
            while simd_length(at) > 1 {
                at = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
            }
            return SIMD4(middle + wide * at, random.next())
        }
        try write(places, to: made.positions, on: made)
        try write(
            [SIMD4<Float>](repeating: SIMD4(0, 0, 0.4, 0), count: count), to: made.velocities,
            on: made)
        // Tight, neither fast nor slow, and hardly turning: the way (1, 0, 0) as a temper is packed.
        try write(
            [UInt32](repeating: 2047 | 1024 << 11 | 1 << 22, count: count),
            to: try #require(made.sorter.marks[.temper]), on: made)
        let near = places.indices.filter { places[$0].y < -0.5 * wide }
        let far = places.indices.filter { places[$0].y > 0.5 * wide }
        try step(comes - 1)
        var velocities: [[SIMD3<Float>]] = []
        for _ in 0..<30 {
            velocities.append(try made.readVelocities()[..<count].map { SIMD3($0.x, $0.y, $0.z) })
            try step(4)
        }
        return (near, far, velocities)
    }

    private static func write<Value>(
        _ values: [Value], to buffer: MTLBuffer, on made: FlockRenderer
    )
        throws
    {
        let length = values.count * MemoryLayout<Value>.stride
        let shared = try #require(
            values.withUnsafeBytes {
                made.device.makeBuffer(
                    bytes: $0.baseAddress!, length: length, options: .storageModeShared)
            })
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(from: shared, sourceOffset: 0, to: buffer, destinationOffset: 0, size: length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
    }

    /// The mean speed of `ids`, and how much of it goes one way, 0 to 1.
    private static func going(_ ids: [Int], _ v: [SIMD3<Float>]) -> (speed: Float, along: Float) {
        let mean = ids.reduce(SIMD3<Float>.zero) { $0 + v[$1] } / Float(ids.count)
        let speed = ids.reduce(Float(0)) { $0 + simd_length(v[$1]) } / Float(ids.count)
        return (speed, simd_length(mean) / speed)
    }

    /// Those near the predator's path dart while those far from it go on as before; those take it up a
    /// moment later; and after it they slow and go one way again. Fails if the fright reaches the
    /// flock all at once or not at all, or leaves it scattered.
    @Test func theTurnCrossesTheFlockAndItLinesUpAgain() throws {
        let (near, far, scared) = try Self.played(energy: 1)
        let (_, _, calm) = try Self.played(energy: 0)
        func added(_ ids: [Int]) -> [Float] {
            zip(scared, calm).map { Self.going(ids, $0).speed - Self.going(ids, $1).speed }
        }
        let (first, later) = (added(near), added(far))
        let peaks = try (first: #require(first.max()), later: #require(later.max()))
        #expect(peaks.first > 0.3 && peaks.later > 0.3, "\(peaks)")
        let turn = try (
            first: #require(first.firstIndex(of: peaks.first)),
            later: #require(later.firstIndex(of: peaks.later))
        )
        // A step here is a fifteenth of a second.
        #expect(turn.later >= turn.first + 3, "\(turn)")
        #expect(later[turn.first] < 0.25 * peaks.later, "\(later)")
        #expect(first[turn.later] < 0.6 * peaks.first, "\(first)")
        let ends = (Self.going(near + far, scared.last!), Self.going(near + far, calm.last!))
        #expect(ends.0.speed < ends.1.speed + 0.1 && ends.0.along > ends.1.along - 0.05, "\(ends)")
    }

    /// At Shoaling 0 no hit feeds it, and nothing of it runs or is made; nor at Many Flocks 0.
    @Test func atZeroNothingRuns() throws {
        for lever in [Tune.shoaling, .manyFlocks] {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
            made.tuning[lever] = 0
            made.follow(
                track: VisualizedTrack(title: "Shoal", artist: "Test", genre: "Techno"), seed: 7)
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<240 {
                made.encodeStep(
                    features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60, on: commands)
                #expect(made.direction?.shoal.energy == 0 && !made.swarmGrid.shoal.isMade)
            }
            commands.commit()
            commands.waitUntilCompleted()
        }
    }
}
