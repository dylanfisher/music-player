import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A chain of detonations (ADR 0540, 0594) on this Mac's GPU, fired by hand: it blows at once,
/// where the flock is denser than its middling, and each pocket is emptied, whole, steered by
/// halves or over the wide canvas (ADR 0538). It dies in a thin flock and goes on in a dense one,
/// and one seed gives one chain. At the lever's 0 the flock is the same to the bit as with none
/// asked for.
@Suite(.serialized, .largeStack) struct DetonationWiringTests {
    static let count = 65536
    enum Way: CaseIterable { case whole, halves, wide }

    static func flock(lever: Double = 1, _ way: Way = .whole) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        made.tuning[.chainDetonation] = lever
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .directorComet] {
            made.tuning[held] = 0
        }
        (made.halfSteer.least, made.halfSteer.isOff) = (1, way != .halves)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        // The music's own kicks throw the pockets about, more so by the drums' floor.
        made.tuning[.drumPresence] = 0
        // So do its bass notes, a part of the body each (ADR 0542).
        made.tuning[.bassNotes] = 0
        // And their pushes on what hears them (ADR 0640).
        made.tuning[.listeningAreas] = 0
        // And an act on a drop the music's rise sets off (ADR 0543).
        made.tuning[.dropActs] = 0
        made.tuning[.momentum] = 0
        (made.tuning[.swellStir], made.tuning[.wobbleRock]) = (0, 0)
        made.tuning[.shapeMemory] = 0
        if way == .wide { (made.canvas.compilesNow, made.drawnSize) = (true, (5120, 1498)) }
        return made
    }

    static func step(_ made: FlockRenderer, _ frame: Int, fps: Double) throws {
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(
            features: DirectorTests.hard(Double(frame) / fps), dt: Float(1 / fps), on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
    }

    @Test(arguments: Way.allCases) func aChainBlowsAtOnceAndEmptiesItsPockets(_ way: Way)
        async throws
    {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let made = try Self.flock(way)
        let begins = Int((way == .wide ? 8 : 4) * fps)
        for frame in 0..<begins { try Self.step(made, frame, fps: fps) }
        #expect(made.canvas.isOn == (way == .wide))
        made.fire(.detonation)
        struct Seen {
            var middle: SIMD3<Float>
            var radius: Float
            var blew: Int
            var full: Int
            var left: Int?
        }
        var seen: [Float: Seen] = [:]
        for frame in begins..<(begins + Int(2 * fps)) {
            let before = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            try Self.step(made, frame, fps: fps)
            let at = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            func inside(_ one: Seen, _ at: [SIMD3<Float>]) -> Int {
                at.reduce(0) { $0 + (simd_distance($1, one.middle) < 0.7 * one.radius ? 1 : 0) }
            }
            let step = try #require(made.lastStep)
            let axis = SIMD3(step.wide.0.x, step.wide.0.y, step.wide.0.z)
            for pocket in made.swarmGrid.pockets.pockets {
                guard let since = pocket.since else { continue }
                if since == 0 {
                    let middle =
                        pocket.middle + step.wide.1.x * simd_dot(pocket.middle, axis) * axis
                    var one = Seen(
                        middle: middle, radius: pocket.radius * step.reach.x, blew: frame, full: 0)
                    one.full = inside(one, before)
                    seen[pocket.seed] = one
                } else if since >= 0.15, var one = seen[pocket.seed], one.left == nil {
                    one.left = inside(one, at)
                    seen[pocket.seed] = one
                }
            }
        }
        let chain = seen.values.sorted { $0.blew < $1.blew }
        for one in chain { print("detonation \(way): \(one)") }
        let first = try #require(chain.first)
        #expect(first.blew == begins, "the first blast waits")
        let stretch = 1 + (made.lastStep?.wide.1.x ?? 0)
        #expect(Float(first.full) > Float(Self.count) * pow(0.7 * first.radius, 3) / stretch)
        #expect(first.left ?? .max < first.full * 2 / 3)
    }

    /// The blasts of a chain of `seed` over a flock of an even `density`, in the settling
    /// density, that stirs, with a drum every 0.15 s: the seconds each blew at.
    static func blows(_ made: FlockRenderer, density: Float, seed: UInt32) throws -> [Int] {
        let (cells, columns) = (FlockRenderer.gridCells, FlockRenderer.atlasColumns)
        let side = cells * columns
        var step = try #require(made.lastStep)
        var texels = [SIMD4<Float16>](repeating: .zero, count: side * side)
        for index in texels.indices {
            let block = UInt32(index % side / 4 + index / side / 4 * 997)
            var random = SeededRandom(seed: block)
            let way = SIMD3(random.next() - 0.5, random.next() - 0.5, random.next() - 0.5)
            let held = density * step.steer.z
            texels[index] = SIMD4<Float16>(SIMD4(held * 3 * step.reach.x * way, held))
        }
        let row = side * MemoryLayout<SIMD4<Float16>>.stride
        let source = try #require(
            made.device.makeBuffer(bytes: texels, length: row * side, options: .storageModeShared))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: side, height: side, mipmapped: false)
        descriptor.storageMode = .private
        let atlas = try #require(made.device.makeTexture(descriptor: descriptor))
        let pockets = try DensePockets(device: made.device, pipelines: made.pipelines.optional)
        var chain = Detonation()
        chain.fire()
        var blows: [Int] = []
        for frame in 0..<180 {
            let commands = try #require(made.makeCommandBuffer())
            if frame == 0, let blit = commands.makeBlitCommandEncoder() {
                blit.copy(
                    from: source, sourceOffset: 0, sourceBytesPerRow: row,
                    sourceBytesPerImage: row * side,
                    sourceSize: MTLSize(width: side, height: side, depth: 1), to: atlas,
                    destinationSlice: 0, destinationLevel: 0,
                    destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
                blit.endEncoding()
            }
            chain.step(hit: frame % 9 == 0 ? 0.9 : 0, seed: seed, beat: 0.5, lever: 1, dt: 1 / 60)
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setBytes(&step, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            let was = pockets.counts.blown
            pockets.encode(
                encoder, chain.frame, dt: 1 / 60, atlas: atlas, toEye: SIMD3(0, 0, 1),
                overAtlas: {
                    $0.dispatchThreadgroups(
                        MTLSize(width: side / 16, height: side / 16, depth: 1),
                        threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
                })
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            let more = pockets.counts.blown - (chain.frame.starts ? 0 : was)
            blows += Array(repeating: frame, count: more)
        }
        return blows
    }

    /// A chain's course follows the flock it finds: thin, it is one blast; dense, it goes on, each
    /// its own way; and the same seed gives the same one.
    @Test func aThinFlockEndsAChainAndADenseOneCarriesIt() throws {
        let made = try Self.flock()
        for frame in 0..<30 { try Self.step(made, frame, fps: 60) }
        let thin = try (UInt32(1)...8).map { try Self.blows(made, density: 0.3, seed: $0) }
        let dense = try (UInt32(1)...8).map { try Self.blows(made, density: 1.6, seed: $0) }
        print("detonation chains: thin \(thin.map(\.count)) dense \(dense)")
        #expect(thin.allSatisfy { $0 == [0] })
        #expect(dense.filter { $0.count >= 3 }.count >= 6)
        #expect(Set(dense).count >= 7)
        #expect(try Self.blows(made, density: 1.6, seed: 3) == dense[2])
    }

    @Test func atZeroNothingChanges() throws {
        let made = [try Self.flock(lever: 0), try Self.flock(lever: 0)]
        for frame in 0..<120 {
            if frame == 30 { made[1].fire(.detonation) }
            for flock in made { try Self.step(flock, frame, fps: 60) }
            #expect(made[1].detonation == .init())
            #expect(!made[1].passesAfterSteer(try #require(made[1].lastStep)).contains(.detonation))
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
    }
}
