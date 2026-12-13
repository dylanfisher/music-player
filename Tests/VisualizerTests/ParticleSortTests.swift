import Fixtures
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The particles sorted by cell (ADR 0251) step and draw to the bit as unsorted ones.
@Suite(.largeStack) struct ParticleSortTests {
    static let particles = 65_536

    /// A flock with every part that reads a particle's number on: a shape, lit by its normal,
    /// wiping into another over a share of the flock, the noise, the cells' blasts, the slow
    /// trails from a sliding start, the bursts and shocks.
    private func renderer(sortSteps: Int) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        made.tuning[.director] = 0
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .torusKnot)!)
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = 0.5
        ambience.trailStart = 0.3
        made.ambience = ambience
        made.sortSteps = sortSteps
        made.steerUniforms = { u in
            u.shapeKinds.z = Float(ShapeKind.torus.rawValue)
            u.shapeWeights.y = 0.6 * u.shapeWeights.x
        }
        return made
    }

    /// Each value's bits, in order: copied whole rather than value by value, which keeps
    /// the tests inside their GPU budget.
    private func bits(_ values: [Float]) -> [UInt32] { Self.words(values) }
    private func bits(_ values: [SIMD4<Float>]) -> [UInt32] { Self.words(values) }
    private static func words<T: BitwiseCopyable>(_ values: [T]) -> [UInt32] {
        values.withUnsafeBytes { bytes in
            [UInt32](unsafeUninitializedCapacity: bytes.count / 4) { words, count in
                UnsafeMutableRawBufferPointer(words).copyMemory(from: bytes)
                count = bytes.count / 4
            }
        }
    }

    /// Sorted every third step against never, through the lines drawn in tiles and as lines,
    /// the sprites, the slow trails, a cut of the count drawn and its return, and steps of
    /// zero: the same frames, the same slow trails, and the same particles by identity, to the
    /// bit. The sorted flock's sums in the tiles are in another order, but of whole numbers.
    /// Each sort is ranked a step before it moves the particles, and a sort in a step of zero,
    /// which keeps the last streaks, moves their previous positions too.
    @Test func aSortedFlockStepsAndDrawsAsAnUnsortedOne() throws {
        let sorted = try renderer(sortSteps: 3)
        let unsorted = try renderer(sortSteps: 0)
        let targets = try [sorted, unsorted].map { try $0.makeTarget(width: 480, height: 270) }
        for frame in 0..<72 {
            // The last three steps are of zero, one of them a sort, whatever the steps before.
            let dt: Float = frame >= 69 ? 0 : 1.0 / 60
            for renderer in [sorted, unsorted] {
                switch frame {
                case 18: renderer.draw(count: Self.particles * 3 / 4)
                case 30:
                    renderer.tuning[.streaks] = Double(
                        StreakMode.allCases.firstIndex(of: .sprites)!)
                case 42:
                    renderer.tuning[.streaks] = TuningValues()[.streaks]
                    renderer.rasterizes = false
                case 54: renderer.draw(count: Self.particles)
                // Frame 56 ranks for the sort at 57, which the cut makes in one frame.
                case 57: renderer.draw(count: Self.particles / 2)
                default: break
                }
                if frame % 12 == 0 { renderer.fire(.burst) }
                if frame % 12 == 6 { renderer.fire(.shock) }
            }
            var frames: [[UInt32]] = []
            for (renderer, target) in zip([sorted, unsorted], targets) {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.loud, dt: dt, headroom: 1,
                    on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                if frame % 6 == 5 { frames.append(bits(try renderer.pixels(of: target))) }
            }
            if let first = frames.first {
                #expect(first == frames[1], "frame \(frame)")
                #expect(first.contains { $0 != 0 }, "frame \(frame) is black")
            }
        }
        #expect(sorted.particlesSorted)
        #expect(!unsorted.particlesSorted)
        #expect(bits(try sorted.readSlowTrails()) == bits(try unsorted.readSlowTrails()))
        #expect(bits(try sorted.readPositions()) == bits(try unsorted.readPositions()))
        #expect(bits(try sorted.readVelocities()) == bits(try unsorted.readVelocities()))
        #expect(
            bits(try sorted.readPreviousPositions()) == bits(try unsorted.readPreviousPositions()))
        #expect(bits(try sorted.readLights()) == bits(try unsorted.readLights()))
    }

    /// A sort's step moves the particles in the splat, from the ranks the step before made:
    /// no pass of its own, and the particles lie sorted after it.
    @Test func theSplatMovesTheParticlesOnASortsStep() throws {
        let renderer = try renderer(sortSteps: 2)
        let passTimes = PassTimes()
        renderer.passTimes = passTimes
        let target = try renderer.makeTarget(width: 64, height: 36)
        var passes: [Set<String>] = []
        for _ in 0..<2 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            passes.append(Set(passTimes.drain().keys))
        }
        #expect(passes[0].contains("cell rank"))
        #expect(!passes[1].contains("cell sort"))
        #expect(renderer.particlesSorted)
    }

    /// One sort of particles spread over every block of cells the scan adds up, a quarter of
    /// them crowded into a few cells, and a quarter not drawn: they come out in order of cell,
    /// the ones not drawn last, and none lost or doubled.
    @Test func theSortLaysTheParticlesOutByCell() throws {
        let device = try FlockRenderer.systemDevice()
        let count = 200_000
        let drawn = count * 3 / 4
        let side = FlockRenderer.gridCells
        // Seeded, so a failure repeats.
        var generator = SplitMix64(seed: 0x5047)
        // Each particle at its cell's middle, so the cell it's sorted into isn't in doubt.
        let cells = (0..<count).map { index in
            index % 4 == 0
                ? Int.random(in: 0..<8, using: &generator) * 37_000
                : Int.random(in: 0..<ParticleSort.cells, using: &generator)
        }
        let positions = cells.map { cell -> SIMD4<Float> in
            let at = SIMD3(Float(cell % side), Float(cell / side % side), Float(cell / side / side))
            let p = ((at + 0.5) / Float(side) - 0.5) * 2 * FlockSpace.gridHalfWidth
            return SIMD4(p, 0)
        }
        func buffer(_ values: [SIMD4<Float>]) throws -> MTLBuffer {
            try #require(
                device.makeBuffer(
                    bytes: values, length: values.count * MemoryLayout<SIMD4<Float>>.stride,
                    options: .storageModeShared))
        }
        let lights = try #require(
            device.makeBuffer(
                length: count * 4 * MemoryLayout<UInt16>.size, options: .storageModeShared))
        let sort = try ParticleSort(
            device: device, pipelines: FlockPipelines.forDevice(device).sort, capacity: count)
        let commands = try #require(device.makeCommandQueue()?.makeCommandBuffer())
        // Each particle's identity, its index, as the seed leaves it.
        let numbers = count * MemoryLayout<UInt32>.size
        let seeded = try #require(
            device.makeBuffer(
                bytes: Array(UInt32(0)..<UInt32(count)), length: numbers,
                options: .storageModeShared))
        let seed = try #require(commands.makeBlitCommandEncoder())
        seed.copy(
            from: seeded, sourceOffset: 0, to: sort.identities, destinationOffset: 0, size: numbers)
        seed.endEncoding()
        let made = try #require(
            sort.encodeSort(
                (try buffer(positions), try buffer(positions), try buffer(positions), lights),
                drawn: drawn, previous: true, on: commands))
        let read = try [(made.positions, count * 16), (sort.identities, numbers)].map {
            from, length in
            let to = try #require(device.makeBuffer(length: length, options: .storageModeShared))
            let blit = try #require(commands.makeBlitCommandEncoder())
            blit.copy(from: from, sourceOffset: 0, to: to, destinationOffset: 0, size: length)
            blit.endEncoding()
            return to
        }
        commands.commit()
        commands.waitUntilCompleted()
        let sorted = Array(
            UnsafeBufferPointer(
                start: read[1].contents().assumingMemoryBound(to: UInt32.self), count: count)
        ).map { Int($0) }
        let order = sorted.map { $0 < drawn ? cells[$0] : ParticleSort.cells }
        #expect(zip(order, order.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(sorted.sorted() == Array(0..<count))
        let moved = Array(
            UnsafeBufferPointer(
                start: read[0].contents().assumingMemoryBound(to: SIMD4<Float>.self), count: count))
        #expect(bits(moved) == bits(sorted.map { positions[$0] }))
    }
}
