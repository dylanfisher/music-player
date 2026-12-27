import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The tempers the particles hand on and the flocks those part, on the GPU (ADR 0629).
@Suite(.serialized, .largeStack) struct TemperWiringTests {
    /// Ten seconds of hard music, half of the flock let out at a lever over 0.
    private static func played(_ lever: Double, fast: Bool = false) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.tuning[.manyFlocks] = lever
        made.follow(
            track: VisualizedTrack(title: "Tempers", artist: "Test", genre: "Techno"), seed: 7)
        if lever > 0 { made.directing = { $0.tempers.most = 0.5 } }
        if fast { made.halfSteer.least = 1 }
        let fps = fast ? 120 : 60
        for second in 0..<10 {
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<fps {
                made.encodeStep(
                    features: DirectorTests.hard(Double(second) + Double(frame) / Double(fps)),
                    dt: 1 / Float(fps), on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        try made.restoreOrder()
        return made
    }

    /// Each particle's temper by identity, 0 the body's.
    static func tempers(_ made: FlockRenderer) throws -> [UInt32] {
        let held = try #require(made.sorter.marks[.temper])
        let read = try #require(
            made.device.makeBuffer(length: held.length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(from: held, sourceOffset: 0, to: read, destinationOffset: 0, size: held.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let words = read.contents().bindMemory(to: UInt32.self, capacity: made.particleCount)
        return (0..<made.particleCount).map { words[$0] }
    }

    /// Half of a flock of four million's turns vote in the coarse grid and each vote counts for two, so it
    /// holds as much of the flock as one of a million's does, whose turns all vote (mutation: `whole`
    /// without the lane).
    @Test func aBigFlocksGridHoldsAsMuchOfIt() throws {
        #expect([1e6, 4e6].map { TemperField.voters($0, asTheyLie: true) } == [1, 2])
        let held = try [1_000_000, 4_000_000].map { count -> Float in
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
            made.tuning[.manyFlocks] = 1
            made.tuning[.largerWorld] = 0
            for frame in 0..<180 {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(
                    features: DirectorTests.hard(Double(frame) / 120), dt: 1.0 / 120, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            let grids = try [made.swarmGrid.tempers.like, made.swarmGrid.tempers.going].map {
                try Self.densities(try #require($0), made)
            }
            let cell = 2 * TemperField.halfWidth / Float(TemperField.cells)
            return grids.joined().reduce(0, +) * cell * cell * cell / (4 / 3 * .pi)
        }
        print("of a flock in its coarse grid:", held)
        #expect(held[0] > 0.8 && abs(held[1] / held[0] - 1) < 0.05, "\(held)")
    }

    /// The density in each cell of a coarse grid.
    private static func densities(_ grid: MTLTexture, _ made: FlockRenderer) throws -> [Float] {
        let side = TemperField.cells
        let count = side * side * side * 4
        let read = try #require(
            made.device.makeBuffer(length: count * 2, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: grid, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: side, height: side, depth: side), to: read,
            destinationOffset: 0, destinationBytesPerRow: side * 8,
            destinationBytesPerImage: side * side * 8)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let values = try FlockRenderer.widen(read, count: count)
        return stride(from: 3, to: count, by: 4).map { max(values[$0], 0) }
    }

    /// Patches with a temper of their own spread, no further than may be out; those near each other
    /// share theirs; and they lie farther from the body than the same particles do at 0, where
    /// nothing runs and nothing is made.
    /// On a fast display in parts too, where the tempers and the pigments take turns.
    @Test(arguments: [false, true]) func whatDiffersPartsFromTheBody(fast: Bool) throws {
        let off = try Self.played(0, fast: fast)
        #expect(off.sorter.marks[.temper] == nil && off.lastStep?.waveGrid.w == 0)
        let on = try Self.played(1, fast: fast)
        #expect(on.lastStep?.waveGrid.w == 1)
        let held = try Self.tempers(on)
        let free = held.indices.filter { held[$0] != 0 }
        let share = Double(free.count) / Double(held.count)
        #expect(share > 0.05 && share < 0.65, "\(share)")
        // The count finds how many have left, and the body no smaller for it.
        let (whole, counts) = (try off.readCounts(), try on.readCounts())
        #expect(whole.parted == 0 && whole.body == whole.occupancy)
        #expect(abs(Double(counts.parted) - share) < 0.05, "\(counts.parted) of \(share)")
        #expect(counts.body > counts.occupancy, "\(counts)")
        let (stayed, parted) = (try off.readPositions(), try on.readPositions())
        let velocities = try on.readVelocities()
        #expect(parted.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        #expect(velocities.allSatisfy { simd_length(SIMD3($0.x, $0.y, $0.z)) < 20 })
        func away(_ places: [SIMD4<Float>]) -> Float {
            free.reduce(0) { $0 + simd_length(SIMD3(places[$1].x, places[$1].y, places[$1].z)) }
                / Float(free.count)
        }
        #expect(away(parted) > away(stayed) + 0.3, "\(away(parted)) \(away(stayed))")
        var cells: [SIMD3<Int>: [UInt32]] = [:]
        for id in free {
            let place = SIMD3(parted[id].x, parted[id].y, parted[id].z)
            cells[SIMD3<Int>((place / 0.12).rounded(.down)), default: []].append(held[id])
        }
        var (alike, all) = (0, 0)
        for near in cells.values where near.count >= 8 {
            alike += Dictionary(grouping: near) { $0 }.values.map(\.count).max()!
            all += near.count
        }
        // Dealt out by chance a quarter would be alike. In parts no two runs are the same: over 30 it
        // was 0.57 to 0.83, with the turns as without (over 60 seeds 0.01 less, give or take 0.015).
        #expect(all > 0 && Double(alike) / Double(all) > (fast ? 0.5 : 0.7), "\(alike) of \(all)")
    }
}
