import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Where a new form takes up the flock, on the GPU (`FormSpreadField`, ADR 0639).
@Suite(.serialized, .largeStack) struct FormSpreadWiringTests {
    private static let quiet = LiveFeatures(
        bands: SIMD16(repeating: 0.3), level: 0.3, onsets: .zero, isTapped: true)

    /// How soon the form takes each particle, 0 first to 1 last, half a second after a hit pushed out
    /// those past 0.4 of the body's reach along `way`, with where they were as it landed.
    /// On a `fast` display the flock steps in parts and the grid in every other step.
    private static func order(hit way: SIMD3<Float>, fast: Bool) throws -> (
        places: [SIMD3<Float>], order: [Float]
    ) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        if fast { made.halfSteer.least = 1 }
        let rate = fast ? 2 : 1
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
        made.follow(
            track: VisualizedTrack(title: "Spread", artist: "Test", genre: "Techno"), seed: 7)
        var frame = 0
        made.directing = { direction in
            direction.mingle.isActive = frame >= 60 * rate
            direction.mingle.share = 0.02
            (direction.mingle.patch.spread, direction.mingle.patch.change) = (1, 1)
        }
        func step(_ count: Int) throws {
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<(count * rate) {
                made.encodeStep(features: quiet, dt: 1 / Float(60 * rate), on: commands)
                frame += 1
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        try step(120)
        #expect(made.lastStep?.minglePatch.1.w == 1)
        try made.restoreOrder()
        let reach = try #require(made.lastStep).reach.x
        let places = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) / reach }
        let struck = places.indices.filter { simd_dot(places[$0], way) > 0.4 }
        for _ in 0..<3 {
            try push(struck, on: made)
            try step(5)
            try made.restoreOrder()
        }
        try step(15)
        try made.restoreOrder()
        let grid = try orders(made)
        let side = FormSpreadField.side
        return (
            places,
            try made.readPositions().map { p in
                let at = SIMD3(p.x, p.y, p.z) / reach / (2 * FormSpreadField.halfWidth) + 0.5
                let cell = simd_clamp(at * Float(side), .zero, .init(repeating: Float(side) - 0.5))
                return grid[Int(cell.x) + side * (Int(cell.y) + side * Int(cell.z))]
            }
        )
    }

    /// Pushes `struck` out from the middle.
    private static func push(_ struck: [Int], on made: FlockRenderer) throws {
        let places = try made.readPositions()
        var velocities = try made.readVelocities()
        for id in struck {
            let out = simd_normalize(SIMD3(places[id].x, places[id].y, places[id].z))
            velocities[id] += SIMD4(out, 0)
        }
        let length = velocities.count * MemoryLayout<SIMD4<Float>>.stride
        let pushed = try #require(
            made.device.makeBuffer(bytes: velocities, length: length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: pushed, sourceOffset: 0, to: made.velocities, destinationOffset: 0, size: length)
        blit.endEncoding()
        commands.commit()
    }

    /// The order's texture, read back.
    private static func orders(_ made: FlockRenderer) throws -> [Float] {
        let texture = try #require(made.swarmGrid.formSpread.order)
        let side = FormSpreadField.side
        let read = try #require(
            made.device.makeBuffer(length: 2 * side * side * side, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: side, height: side, depth: side), to: read,
            destinationOffset: 0, destinationBytesPerRow: 2 * side,
            destinationBytesPerImage: 2 * side * side)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let values = read.contents().bindMemory(to: Float16.self, capacity: side * side * side)
        return (0..<(side * side * side)).map { Float(values[$0]) }
    }

    /// The form takes the side a hit landed on before the rest, whichever that is, and every place has a
    /// turn, so it reaches them all. Fails if it starts by the noise, or all over at once.
    @Test func itStartsWhereAHitLandsAndReachesTheRest() throws {
        for (way, fast) in [
            (SIMD3<Float>(1, 0, 0), false), (SIMD3(-1, 0, 0), true), (SIMD3(0, 1, 0), false),
        ] {
            let (places, order) = try Self.order(hit: way, fast: fast)
            func mean(_ range: ClosedRange<Float>) -> Float {
                let ids = places.indices.filter {
                    range.contains(simd_dot(places[$0], way)) && simd_length(places[$0]) < 1.2
                }
                return ids.reduce(0) { $0 + order[$1] } / Float(ids.count)
            }
            let (hit, beside, far) = (mean(0.5...1.2), mean(-0.1...0.3), mean(-1.2...(-0.5)))
            #expect(hit + 0.1 < min(beside, far), "\(way): \(hit) \(beside) \(far)")
            let first = Float(order.filter { $0 < 0.5 }.count) / Float(order.count)
            #expect(first > 0.35 && first < 0.65, "\(first) in the first half")
            #expect(order.allSatisfy { $0 >= 0 && $0 <= 1 })
        }
    }

    /// A mingle runs by the grid at Spreading Form 1, and at 0 by the patches' noise as before, with
    /// nothing run or made.
    @Test func aMingleRunsByItAndAtZeroByTheNoise() async throws {
        try await FlockPipelines.accentsBuilt()
        for lever in [0.0, 1] {
            let made = try Self.mingled(lever)
            let step = try #require(made.lastStep)
            #expect(step.mingle.y > 0 && step.minglePatch.0.x > 0, "no mingle at \(lever)")
            #expect((step.minglePatch.1.w > 0) == (lever > 0))
            #expect((made.swarmGrid.formSpread.order != nil) == (lever > 0))
        }
    }

    /// A second in quiet, most of it into a mingle, at Spreading Form `lever`.
    private static func mingled(_ lever: Double) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        made.tuning[.formSpread] = lever
        made.follow(
            track: VisualizedTrack(title: "Spread", artist: "Test", genre: "Techno"), seed: 7)
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<60 {
            if frame == 10 {
                made.director.changeLook(
                    .hand, over: 10, base: made.tuning, among: [.lattice], mingle: true)
            }
            made.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return made
    }
}
