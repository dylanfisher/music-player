import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The turning of the large quiet flocks and the streaming of the small, on the GPU (ADR 0642).
@Suite(.serialized, .largeStack) struct CirclingWiringTests {
    private static let quiet = LiveFeatures(
        bands: SIMD16(repeating: 0.3), level: 0.3, onsets: .zero, isTapped: true)
    /// A large flock and a small one, each as its particles, its radius, its middle and its temper.
    private static let flocks: [(count: Int, wide: Float, middle: SIMD3<Float>, temper: UInt32)] = [
        (6600, 0.62, SIMD3(1.95, 0.35, 0), 1400 | 1200 << 11 | 1 << 22),
        (660, 0.28, SIMD3(-1.6, -0.4, 0.3), 700 | 900 << 11 | 1 << 22),
    ]

    /// How strongly the cells round each flock's particles turn, how far those near each other turn in a
    /// second round one axis, as its sine, and how far the flock goes one way, each 0 to 1.
    private struct Going { var fed, turning, along: Float }

    /// Each flock in the 12th second of held sound, and in the 12th of silence after it.
    private static func played(amount: Float) throws -> [[Going]] {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.tuning[.shoaling] = 0
        made.follow(
            track: VisualizedTrack(title: "Circling", artist: "Test", genre: "Techno"), seed: 7)
        var held: Float = 1
        made.directing = { direction in
            // None may take on a flock's temper, nor go home.
            (direction.tempers.weight, direction.tempers.most, direction.tempers.rate) = (1, 0.2, 0)
            (direction.tempers.gift, direction.tempers.soft) = (nil, 1)
            (direction.circling.amount, direction.circling.held) = (amount, held)
        }
        func step(_ count: Int) throws {
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<count { made.encodeStep(features: quiet, dt: 1.0 / 60, on: commands) }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        try step(1)
        try made.restoreOrder()
        var random = SeededRandom(seed: 3)
        func ball() -> SIMD3<Float> {
            var at = SIMD3<Float>(repeating: 1)
            while simd_length(at) > 1 {
                at = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
            }
            return at
        }
        let (places, ways, tempers) = (
            flocks.flatMap { flock in
                (0..<flock.count).map { _ in
                    SIMD4(flock.middle + flock.wide * ball(), random.next())
                }
            },
            flocks.flatMap { flock in (0..<flock.count).map { _ in SIMD4(0.15 * ball(), 0) } },
            flocks.flatMap { [UInt32](repeating: $0.temper, count: $0.count) }
        )
        try ShoalWiringTests.write(places, to: made.positions, on: made)
        try ShoalWiringTests.write(ways, to: made.velocities, on: made)
        try ShoalWiringTests.write(
            tempers, to: try #require(made.sorter.marks[.temper]), on: made)
        return try [Float(1), 0].map { sound in
            held = sound
            for _ in 0..<11 { try step(60) }
            let before = try made.readVelocities()
            try step(60)
            #expect(made.swarmGrid.circling.isMade == (amount > 0))
            let (after, places) = (try made.readVelocities(), try made.readPositions())
            let axes = try made.swarmGrid.circling.axis.map { try lengths($0, made) }
            var first = 0
            return flocks.map { flock in
                defer { first += flock.count }
                let ids = first..<(first + flock.count)
                let fed = ids.reduce(Float(0)) { $0 + (axes?[cell(places[$1])] ?? 0) }
                return going(
                    fed / Float(flock.count),
                    ids.map { index in
                        let (from, to, at) = (before[index], after[index], places[index])
                        return (
                            SIMD3(at.x, at.y, at.z), SIMD3(from.x, from.y, from.z),
                            SIMD3(to.x, to.y, to.z)
                        )
                    })
            }
        }
    }

    /// The cell of the grid `place` is in, with the canvas as it is by default.
    private static func cell(_ place: SIMD4<Float>) -> Int {
        let side = TemperField.cells
        let at = (0..<3).map { axis in
            let share = place[axis] / TemperField.halfWidth * 0.5 + 0.5
            return min(max(Int(share * Float(side)), 0), side - 1)
        }
        return at[0] + side * (at[1] + side * at[2])
    }

    /// The length of the first three values of each texel of `texture`.
    private static func lengths(_ texture: MTLTexture, _ made: FlockRenderer) throws -> [Float] {
        let side = texture.width
        let read = try #require(
            made.device.makeBuffer(length: 8 * side * side * side, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: side, height: side, depth: side), to: read,
            destinationOffset: 0, destinationBytesPerRow: 8 * side,
            destinationBytesPerImage: 8 * side * side)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let halves = read.contents().bindMemory(
            to: SIMD4<UInt16>.self, capacity: side * side * side)
        return (0..<(side * side * side)).map { texel in
            simd_length(
                SIMD3(
                    SwarmRendererTests.float(fromHalf: halves[texel].x),
                    SwarmRendererTests.float(fromHalf: halves[texel].y),
                    SwarmRendererTests.float(fromHalf: halves[texel].z)))
        }
    }

    private static func going(
        _ fed: Float,
        _ ways: [(at: SIMD3<Float>, before: SIMD3<Float>, after: SIMD3<Float>)]
    ) -> Going {
        let turning = Dictionary(grouping: ways) { SIMD3<Int>(($0.at / 0.4).rounded(.down)) }
            .values.reduce(Float(0)) { sum, near in
                sum
                    + simd_length(
                        near.reduce(SIMD3<Float>.zero) {
                            $0 + simd_cross(simd_normalize($1.before), simd_normalize($1.after))
                        })
            }
        let sum = ways.reduce(SIMD3<Float>.zero) { $0 + $1.after }
        let speeds = ways.reduce(Float(0)) { $0 + simd_length($1.after) }
        return Going(
            fed: fed, turning: turning / Float(ways.count), along: simd_length(sum) / speeds)
    }

    /// The turning is stronger in the large flock than in the small, whose particles go one way more; the
    /// large one's turn with those near them more than at 0; and in silence it dies. Fails if a flock's
    /// size changes nothing, if the turning reaches no particle, or if it keeps itself going.
    @Test func aLargeFlockTurnsASmallOneStreamsAndSilenceEndsIt() throws {
        let (runs, off) = (try Self.played(amount: 1), try Self.played(amount: 0))
        let (large, small, still) = (runs[0][0], runs[0][1], runs[1][0])
        #expect(large.fed > 0.15 && large.fed > 1.5 * small.fed, "\(runs)")
        #expect(small.along > large.along + 0.15, "\(runs)")
        #expect(large.turning > 1.3 * off[0][0].turning, "\(runs) \(off)")
        #expect(still.fed < 0.1 * large.fed && still.turning < large.turning, "\(runs)")
    }

    /// At Circling Flocks 0, and at Many Flocks 0, soft music feeds it nothing and nothing is made; at 1
    /// the same music steps it.
    @Test func atZeroNothingRuns() throws {
        for (lever, runs) in [(Tune.circlingFlocks, false), (.manyFlocks, false), (nil, true)] {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
            if let lever { made.tuning[lever] = 0 }
            made.follow(
                track: VisualizedTrack(title: "Circling", artist: "Test", genre: "Techno"), seed: 7)
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<120 {
                made.encodeStep(features: Self.quiet, dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(made.swarmGrid.circling.isMade == runs)
            #expect((made.direction?.circling == Circling.Frame()) == !runs)
        }
    }
}
