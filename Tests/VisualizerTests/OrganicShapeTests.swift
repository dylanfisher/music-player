import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The organic treatment on the GPU (ADR 0276): what it leaves alone stays as it was, a field
/// form and an older formation under it draw finite, its fades are continuous for the flock
/// and for each particle, and its skeleton holds alike at any frame rate.
@Suite(.serialized) struct OrganicShapeTests {
    static let particles = 20_000

    static func step(_ made: FlockRenderer, frames: Int, dt: Float = 1.0 / 60) throws {
        for _ in 0..<frames {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(features: .untapped, dt: dt, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
    }

    /// The shapes held by places draw bit for bit the same with the treatment on or off.
    @Test(arguments: [Formation.torusKnot, .mobius])
    func aShapeOfPlacesIsTheSameOnOrOff(_ formation: Formation) throws {
        let on = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let off = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: false)
        #expect(try on.readPositions() == off.readPositions())
    }

    /// A field form under the treatment keeps every particle somewhere.
    @Test(arguments: [Formation.helix, .galaxy, .sphere, .torus])
    func aFieldFormDrawsFinite(_ formation: Formation) throws {
        let made = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let positions = try made.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// The older formations under the treatment (`organicHold`) on their own, with no shape
    /// of the library in the mix: it runs, moving the flock from where it is untreated, keeps
    /// every particle somewhere, and the flock still gathers, its occupancy between the hard
    /// soak's collapse line and its tight bound. Untreated, they measured 0.11 to 0.13 and
    /// treated at the least prominence 0.19 to 0.21.
    @Test(arguments: [Formation.sheets, .lattice, .rings, .columns])
    func anOlderFormationKeepsItsPlacesUnderTheTreatment(_ formation: Formation) throws {
        let on = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let off = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: false)
        let positions = try on.readPositions()
        #expect(try #require(on.lastStep).organicA.x > 0)
        #expect(positions != (try off.readPositions()), "the treatment didn't run")
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let occupancy = try #require(on.occupancy)
        #expect(occupancy > 0.05 && occupancy < 0.3, "occupancy \(occupancy)")
    }

    /// The frame a step is on, for a fade the steer uniforms play.
    final class Clock { var frame = 0 }

    /// `u`'s shapes the helix and the knot, the knot at `knot` of the shapes' `pull`, the
    /// stronger in the first slot, as `ShapeMix` puts them: the slots swap halfway.
    static func trade(_ u: inout FlockUniforms, knot: Float, pull: Float) {
        let helix = SIMD2(Float(ShapeKind.helix.rawValue), u.shapeKinds.y)
        let torusKnot = SIMD2(Float(ShapeKind.torusKnot.rawValue), 2)
        let knotLeads = knot > 0.5
        u.shapeKinds = SIMD4(
            lowHalf: knotLeads ? torusKnot : helix, highHalf: knotLeads ? helix : torusKnot)
        let weights = SIMD2(pull * (1 - knot), pull * knot)
        u.shapeWeights.x = knotLeads ? weights.y : weights.x
        u.shapeWeights.y = knotLeads ? weights.x : weights.y
    }

    /// The largest frame's change in the particles' velocities while the helix and the knot
    /// trade weights over 2 s, leaving the helix or `entering` it, against the median frame's:
    /// a field form falling back to its places, or switching on in a frame, jumps every
    /// particle at once. A field that fell back to its places in the second slot measured
    /// 11.5 times the median leaving the helix.
    static func jump(entering: Bool) throws -> (most: Float, median: Float) {
        let made = try FlockShapeTests.live(
            .helix, frames: 300, particles: Self.particles, organic: true)
        let clock = Clock()
        clock.frame = -120
        made.steerUniforms = { u in
            let t = min(max(Float(clock.frame) / 120, 0), 1)
            let knot = entering ? 1 - t : t
            let pull = u.shapeWeights.x + u.shapeWeights.y
            Self.trade(&u, knot: knot, pull: pull)
        }
        try step(made, frames: 120)
        clock.frame = 0
        var last = try made.readVelocities()
        var changes: [Float] = []
        for _ in 0..<150 {
            try Self.step(made, frames: 1)
            clock.frame += 1
            let now = try made.readVelocities()
            let change = zip(now, last).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            changes.append(change / Float(now.count))
            last = now
        }
        let sorted = changes.sorted()
        return (sorted.last!, sorted[sorted.count / 2])
    }

    @Test(arguments: [false, true])
    func aFieldFormsFadeIsContinuous(_ entering: Bool) throws {
        let jump = try Self.jump(entering: entering)
        #expect(jump.most < 4 * jump.median, "\(jump)")
    }

    /// `shapeHold` alone, for particles at fixed places and velocities.
    static let probe = """

        kernel void probeShapeHold(constant FlockUniforms &u [[buffer(0)]],
                                   constant float4 *points [[buffer(1)]],
                                   constant float4 *velocities [[buffer(2)]],
                                   device float4 *out [[buffer(3)]],
                                   uint id [[thread_position_in_grid]]) {
            ShapeHold hold = shapeHold(points[id].xyz, velocities[id].xyz, id, u);
            out[id] = float4(hold.pull, hold.bound);
        }
        """

    /// Each particle's hold from the shapes, at a fixed place and velocity, while the helix
    /// and the knot trade weights over 300 steps, leaving the helix or `entering` it. The
    /// wipe hands each particle from one shape to the other over 15% of the fade, so its
    /// pull and how bound it is move by at most a fifth of their largest in a step. A field
    /// that ignored its share would let go of a particle in one step at the wipe's end, and
    /// one that fell back to its places in the second slot, when the slots swap.
    @Test(arguments: [false, true])
    func eachParticlesHoldFollowsItsShare(_ entering: Bool) throws {
        let count = 4_096
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
        for _ in 0..<2 {
            _ = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
        }
        var u = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
        u.organicA.x = 1
        let pull = u.shapeWeights.x + u.shapeWeights.y
        let radius = u.shapeWeights.z
        var random = SeededRandom(seed: 11)
        func ball(_ radius: Float) -> SIMD4<Float> {
            while true {
                let p = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
                if simd_length(p) <= 1 { return SIMD4(p * radius, 0) }
            }
        }
        let points = (0..<count).map { _ in ball(1.2 * radius) }
        let velocities = (0..<count).map { _ in ball(0.5 * radius) }
        let device = renderer.device
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        let library = try device.makeLibrary(
            source: FlockShaders.source + Self.probe, options: options)
        let values = MTLFunctionConstantValues()
        var (shapes, music) = (true, false)
        values.setConstantValue(&shapes, type: .bool, index: FlockPipelines.steerShapesIndex)
        values.setConstantValue(&music, type: .bool, index: FlockPipelines.steerMusicIndex)
        let pipeline = try device.makeComputePipelineState(
            function: library.makeFunction(name: "probeShapeHold", constantValues: values))
        let queue = try #require(device.makeCommandQueue())
        func buffer(_ values: [SIMD4<Float>]) throws -> MTLBuffer {
            try #require(
                values.withUnsafeBytes {
                    device.makeBuffer(
                        bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
                })
        }
        let (pointsBuffer, velocitiesBuffer) = (try buffer(points), try buffer(velocities))
        let out = try buffer([SIMD4<Float>](repeating: .zero, count: count))
        var largest = [SIMD2<Float>](repeating: .zero, count: count)
        var steps = [SIMD2<Float>](repeating: .zero, count: count)
        var last: [SIMD4<Float>]?
        let fade = 300
        for index in 0...fade {
            let t = Float(index) / Float(fade)
            Self.trade(&u, knot: entering ? 1 - t : t, pull: pull)
            let commands = try #require(queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(pointsBuffer, offset: 0, index: 1)
            encoder.setBuffer(velocitiesBuffer, offset: 0, index: 2)
            encoder.setBuffer(out, offset: 0, index: 3)
            encoder.dispatchThreads(
                MTLSize(width: count, height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            let pointer = out.contents().bindMemory(to: SIMD4<Float>.self, capacity: count)
            let now = Array(UnsafeBufferPointer(start: pointer, count: count))
            for (id, hold) in now.enumerated() {
                let size = SIMD2(simd_length(SIMD3(hold.x, hold.y, hold.z)), hold.w)
                largest[id] = simd_max(largest[id], size)
                guard let before = last?[id] else { continue }
                let moved = hold - before
                steps[id] = simd_max(
                    steps[id], SIMD2(simd_length(SIMD3(moved.x, moved.y, moved.z)), abs(moved.w)))
            }
            last = now
        }
        let floor = 1e-3 * (largest.map(\.x).max() ?? 0)
        let worst = zip(steps, largest).reduce(SIMD2<Float>.zero) { worst, pair in
            let (step, size) = pair
            return simd_max(
                worst,
                SIMD2(size.x > floor ? step.x / size.x : 0, size.y > 1e-3 ? step.y / size.y : 0))
        }
        #expect(worst.x < 0.2 && worst.y < 0.2, "a step moved \(worst) of the largest")
    }

    /// The helix's skeleton held 6 s at 10 to 120 frames a second turns its particles
    /// about as hard, its mean acceleration over a step: one that chattered across its line at
    /// a slow frame rate would throw them back and forth each step there.
    @Test func itsSkeletonHoldsAtAnyFrameRate() throws {
        func speed(_ fps: Float) throws -> Float {
            let made = try FlockShapeTests.live(
                .helix, frames: 1, particles: Self.particles, organic: true)
            // Every particle on the skeleton, at full prominence.
            made.steerUniforms = { u in u.organicA = SIMD4(1, 1, u.organicA.z, u.organicA.w) }
            try Self.step(made, frames: Int(6 * fps), dt: 1 / fps)
            let before = try made.readVelocities()
            try Self.step(made, frames: 1, dt: 1 / fps)
            let after = try made.readVelocities()
            let change = zip(after, before).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            return change / Float(after.count) * fps
        }
        let speeds = try [10, 15, 30, 60, 120].map { try speed(Float($0)) }
        #expect(speeds.max()! < 1.25 * speeds.min()!, "\(speeds)")
    }
}
