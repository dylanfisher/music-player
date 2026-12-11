import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The organic treatment on the GPU (ADR 0276): what it leaves alone stays as it was, a field
/// form draws finite, its fades are continuous for the flock and for each particle, and its
/// skeleton holds alike at any frame rate.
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

    /// The older formations draw bit for bit the same with the treatment on or off: untuned,
    /// it loosened them past their own tests, and run only with the shapes' kernel it switched
    /// in a frame as a shape of the library came or went.
    @Test(arguments: [Formation.sheets, .lattice, .rings, .columns])
    func anOlderFormationIsTheSameOnOrOff(_ formation: Formation) throws {
        let on = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let off = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: false)
        #expect(try #require(on.lastStep).organicA.x > 0)
        #expect(try on.readPositions() == off.readPositions())
    }

    /// The steer kernel carries the fields' code exactly when `shapeHold` would run it: a field
    /// form in either slot with the prominence over 0. Without it, its registers cost every
    /// particle of a shape of places (ADR 0251).
    @Test func onlyAFieldFormRunsTheKernelWithTheFields() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        let pipelines = try FlockPipelines.forDevice(made.device)
        let base = made.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
        for first in ShapeKind.allCases where first != .none {
            for second in ShapeKind.allCases {
                for prominence: Float in [0, 0.5] {
                    var u = base
                    u.shapeWeights = SIMD4(1, second == .none ? 0 : 0.5, 1, 1)
                    u.shapeKinds = SIMD4(Float(first.rawValue), 0, Float(second.rawValue), 0)
                    u.organicA.x = prominence
                    let field = prominence > 0 && (first.organicField || second.organicField)
                    let music = [first, second].contains {
                        $0.rawValue >= ShapeKind.cymatics.rawValue
                    }
                    let expected =
                        music
                        ? (field ? pipelines.musicFieldSteerPipeline : pipelines.musicSteerPipeline)
                        : (field ? pipelines.fieldSteerPipeline : pipelines.shapeSteerPipeline)
                    #expect(
                        pipelines.steer(for: u) === expected,
                        "\(first), \(second), prominence \(prominence)")
                }
            }
        }
    }

    /// The largest difference between `a` and `b`, element by element.
    static func farthest(_ a: [SIMD4<Float>], _ b: [SIMD4<Float>]) -> Float {
        zip(a, b).reduce(Float(0)) { max($0, simd_reduce_max(simd_abs($1.0 - $1.1))) }
    }

    /// How far two steer kernels' particles may be apart after a step from the same particles,
    /// for kernels compiled from the same code with a branch they don't take removed: the
    /// compiler rounds them differently. Measured: 3.0e-8 at most (velocities, the spectrum
    /// landscape), a few units in the last place of values near 1, and 0 for the lights.
    static let rounding: Float = 1e-6
    /// The lights are half floats: one unit in their last place at 2.
    static let lightRounding: Float = 2e-3

    /// With the prominence at 0 the kernel with the fields' code steps as the one without it,
    /// from the same particles, to the rounding (ADR 0251): this stands in for the picture's
    /// digests, which the two don't keep bit for bit.
    @Test(arguments: [Formation.helix, .landscape])
    func theFieldKernelStepsAsThePlainOneWithNoProminence(_ formation: Formation) throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(
                formation, frames: 60, particles: Self.particles, organic: false)
        }
        #expect(try #require(made[0].lastStep).organicA.x == 0)
        #expect(try made[0].readPositions() == made[1].readPositions())
        made[0].steerKernel = { pipelines, u in
            pipelines.steer(for: u) === pipelines.musicSteerPipeline
                ? pipelines.musicFieldSteerPipeline : pipelines.fieldSteerPipeline
        }
        made[1].steerKernel = { pipelines, u in
            pipelines.steer(for: u) === pipelines.musicSteerPipeline
                ? pipelines.musicSteerPipeline : pipelines.shapeSteerPipeline
        }
        for renderer in made { try Self.step(renderer, frames: 1) }
        let positions = Self.farthest(try made[0].readPositions(), try made[1].readPositions())
        let velocities = Self.farthest(
            try made[0].readVelocities(), try made[1].readVelocities())
        let lights = Self.farthest(try made[0].readLights(), try made[1].readLights())
        let apart = "positions \(positions), velocities \(velocities), lights \(lights)"
        #expect(positions <= Self.rounding && velocities <= Self.rounding, "\(apart)")
        #expect(lights <= Self.lightRounding, "\(apart)")
    }

    /// The knot's share of the fade `theKernelSwitchIsInvisibleInAFade` plays at `frame`: whole
    /// and alone for 15 frames, the helix in over 20 from a weight above 0, whole for 5, out
    /// over 20 to a weight above 0, and the knot alone again.
    static func knotShare(_ frame: Int) -> Float {
        let f = Float(frame)
        if f < 15 { return 1 }
        if f < 35 { return 1 - (f - 14) / 20 }
        if f < 40 { return 0 }
        return min((f - 39) / 20, 1)
    }

    /// The pick of the steer kernel is invisible: through a fade from a shape of places into the
    /// helix and back, the kernels picked step every particle as the fields' kernel does
    /// throughout, to the rounding, and no frame's mean change of velocity stands out from its
    /// neighbours'. A pick a frame late, the knot's kernel for the frame the helix enters,
    /// put a particle 0.066 apart in that frame; one keyed to the first slot alone did the
    /// same, 6.9 apart three frames on, and as the helix left the first slot the mean jumped
    /// 2.7 times its neighbours'.
    @Test func theKernelSwitchIsInvisibleInAFade() throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.helix, frames: 30, particles: 4_096, organic: true)
        }
        let clock = Clock()
        for renderer in made {
            renderer.steerUniforms = { u in
                let knot = Self.knotShare(clock.frame)
                let pull = u.shapeWeights.x + u.shapeWeights.y
                Self.trade(&u, share: knot, pull: pull)
                if knot >= 1 {
                    u.shapeKinds = SIMD4(Float(ShapeKind.torusKnot.rawValue), 2, 0, 0)
                    (u.shapeWeights.x, u.shapeWeights.y) = (pull, 0)
                }
            }
        }
        made[1].steerKernel = { pipelines, _ in pipelines.fieldSteerPipeline }
        var last = try made[0].readVelocities()
        var changes: [Float] = []
        for frame in 0..<70 {
            for renderer in made { try Self.step(renderer, frames: 1) }
            clock.frame += 1
            let now = try made[0].readVelocities()
            let apart = Self.farthest(now, try made[1].readVelocities())
            #expect(apart <= Self.rounding, "frame \(frame): \(apart) from the fields' kernel")
            let change = zip(now, last).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            changes.append(change / Float(now.count))
            last = now
        }
        // From frame 10, past the settling from the helix alone to the knot alone.
        for frame in 10..<(changes.count - 4) {
            let around = (Array(changes[(frame - 4)..<frame]) + changes[(frame + 1)...(frame + 4)])
                .sorted()
            let neighbours = (around[3] + around[4]) / 2
            #expect(
                changes[frame] < 2 * neighbours,
                "frame \(frame): \(changes[frame]) against \(neighbours) around it")
        }
    }

    /// The frame a step is on, for a fade the steer uniforms play.
    final class Clock { var frame = 0 }

    /// `u`'s shapes the helix and `other`, `other` at `share` of the shapes' `pull`, the
    /// stronger in the first slot, as `ShapeMix` puts them: the slots swap halfway.
    static func trade(
        _ u: inout FlockUniforms, to other: ShapeKind = .torusKnot, share: Float, pull: Float
    ) {
        let helix = SIMD2(Float(ShapeKind.helix.rawValue), u.shapeKinds.y)
        let next = SIMD2(Float(other.rawValue), 2)
        let nextLeads = share > 0.5
        u.shapeKinds = SIMD4(
            lowHalf: nextLeads ? next : helix, highHalf: nextLeads ? helix : next)
        let weights = SIMD2(pull * (1 - share), pull * share)
        u.shapeWeights.x = nextLeads ? weights.y : weights.x
        u.shapeWeights.y = nextLeads ? weights.x : weights.y
    }

    /// The largest frame's change in the particles' velocities while the helix and the knot
    /// trade weights over 2 s, leaving the helix or `entering` it, against the median frame's:
    /// a field form falling back to its places, or switching on in a frame, jumps every
    /// particle at once. A field that fell back to its places in the second slot measured
    /// 11.5 times the median leaving the helix. 5,000 particles after 2 s settle as 20,000
    /// after 5 s do for this, in under half the time.
    static let fadeParticles = 5_000
    static func jump(entering: Bool) throws -> (most: Float, median: Float) {
        let made = try FlockShapeTests.live(
            .helix, frames: 120, particles: Self.fadeParticles, organic: true)
        let clock = Clock()
        clock.frame = -120
        made.steerUniforms = { u in
            let t = min(max(Float(clock.frame) / 120, 0), 1)
            let knot = entering ? 1 - t : t
            let pull = u.shapeWeights.x + u.shapeWeights.y
            Self.trade(&u, share: knot, pull: pull)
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

    /// The organic shaders' functions alone, for particles at fixed places and velocities.
    static let probes = """

        kernel void probeShapeHold(constant FlockUniforms &u [[buffer(0)]],
                                   constant float4 *points [[buffer(1)]],
                                   constant float4 *velocities [[buffer(2)]],
                                   device float4 *out [[buffer(3)]],
                                   uint id [[thread_position_in_grid]]) {
            ShapeHold hold = shapeHold(points[id].xyz, velocities[id].xyz, id, u);
            out[2 * id] = float4(hold.pull, hold.bound);
            out[2 * id + 1] = float4(hold.give, 0.0, 0.0, 0.0);
        }

        kernel void probeHelixField(constant FlockUniforms &u [[buffer(0)]],
                                    constant float4 *points [[buffer(1)]],
                                    constant float4 *velocities [[buffer(2)]],
                                    device float4 *out [[buffer(3)]],
                                    uint id [[thread_position_in_grid]]) {
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            ShapeHold hold = organicField(points[id].xyz, velocities[id].xyz, id, 1u, 1.0,
                                          u.shapeWeights.x + u.shapeWeights.y, a, b, cross(a, b), u);
            out[id] = float4(hold.pull, 0.0);
        }

        kernel void probeOrganicLight(constant FlockUniforms &u [[buffer(0)]],
                                      constant float4 *points [[buffer(1)]],
                                      constant float4 *velocities [[buffer(2)]],
                                      device float4 *out [[buffer(3)]],
                                      uint id [[thread_position_in_grid]]) {
            ShapeHold hold = shapeHold(points[id].xyz, velocities[id].xyz, id, u);
            out[id] = float4(organicLight(float3(1.0), hold, id, 2.0, 1.0, u), hold.organic);
        }
        """

    /// A kernel of `probes` over 4,096 particles at fixed places and velocities, in balls of
    /// 1.2 and 0.5 shape radii, with the helix's uniforms from the panel, the treatment in.
    struct Probe {
        static let count = 4_096
        var u: FlockUniforms
        let pipeline: MTLComputePipelineState
        let queue: MTLCommandQueue
        let points: MTLBuffer
        let velocities: MTLBuffer
        let out: MTLBuffer
        let outputs: Int

        init(kernel: String, outputs: Int) throws {
            let count = Self.count
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: count)
            renderer.tuning[.director] = 0
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
            for _ in 0..<2 {
                _ = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
            }
            u = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
            u.organicA.x = 1
            let radius = u.shapeWeights.z
            var random = SeededRandom(seed: 11)
            func ball(_ radius: Float) -> SIMD4<Float> {
                while true {
                    let p = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
                    if simd_length(p) <= 1 { return SIMD4(p * radius, 0) }
                }
            }
            let device = renderer.device
            let options = MTLCompileOptions()
            options.languageVersion = .version2_4
            let library = try device.makeLibrary(
                source: FlockShaders.source + OrganicShapeTests.probes, options: options)
            let values = MTLFunctionConstantValues()
            var (shapes, music, field) = (true, false, true)
            values.setConstantValue(&shapes, type: .bool, index: FlockPipelines.steerShapesIndex)
            values.setConstantValue(&music, type: .bool, index: FlockPipelines.steerMusicIndex)
            values.setConstantValue(&field, type: .bool, index: FlockPipelines.steerFieldIndex)
            pipeline = try device.makeComputePipelineState(
                function: library.makeFunction(name: kernel, constantValues: values))
            queue = try #require(device.makeCommandQueue())
            func buffer(_ values: [SIMD4<Float>]) throws -> MTLBuffer {
                try #require(
                    values.withUnsafeBytes {
                        device.makeBuffer(
                            bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
                    })
            }
            points = try buffer((0..<count).map { _ in ball(1.2 * radius) })
            velocities = try buffer((0..<count).map { _ in ball(0.5 * radius) })
            out = try buffer([SIMD4<Float>](repeating: .zero, count: outputs * count))
            self.outputs = outputs
        }

        /// The kernel's `outputs` values for each particle, one after another, under `u`.
        func run() throws -> [SIMD4<Float>] {
            var u = u
            let commands = try #require(queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(points, offset: 0, index: 1)
            encoder.setBuffer(velocities, offset: 0, index: 2)
            encoder.setBuffer(out, offset: 0, index: 3)
            encoder.dispatchThreads(
                MTLSize(width: Self.count, height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            let total = outputs * Self.count
            let pointer = out.contents().bindMemory(to: SIMD4<Float>.self, capacity: total)
            return Array(UnsafeBufferPointer(start: pointer, count: total))
        }
    }

    /// Each particle's hold from the shapes, at a fixed place and velocity, while the helix
    /// and `other` trade weights over 300 steps, leaving the helix or `entering` it, at
    /// `prominence`. The wipe hands each particle from one shape to the other over 15% of the
    /// fade, so its pull, how bound it is and how much of its steering it gives up move by at
    /// most a fifth of their largest in a step. A field that ignored its share would let go of
    /// a particle in one step at the wipe's end, and one that fell back to its places in the
    /// second slot, when the slots swap. From the helix to the sphere, a field in both slots,
    /// a give set by the second slot alone stepped from the prominence to 1 at the wipe's
    /// start, the whole of its largest. The field's give is the prominence, so the step shows
    /// only under 1.
    @Test(arguments: [
        (ShapeKind.torusKnot, false, Float(1)), (.torusKnot, true, 1), (.sphere, false, 0.5),
        (.sphere, true, 0.5),
    ])
    func eachParticlesHoldFollowsItsShare(
        _ other: ShapeKind, _ entering: Bool, _ prominence: Float
    ) throws {
        var probe = try Probe(kernel: "probeShapeHold", outputs: 2)
        probe.u.organicA.x = prominence
        let count = Probe.count
        let pull = probe.u.shapeWeights.x + probe.u.shapeWeights.y
        // Each particle's pull, how bound it is and how much of its steering it keeps, 1 less
        // its give: their largest and their largest step.
        func sizes(_ out: [SIMD4<Float>], _ id: Int) -> SIMD3<Float> {
            let hold = out[2 * id]
            return SIMD3(simd_length(SIMD3(hold.x, hold.y, hold.z)), hold.w, 1 - out[2 * id + 1].x)
        }
        var largest = [SIMD3<Float>](repeating: .zero, count: count)
        var steps = [SIMD3<Float>](repeating: .zero, count: count)
        var last: [SIMD4<Float>]?
        let fade = 300
        for index in 0...fade {
            let t = Float(index) / Float(fade)
            Self.trade(&probe.u, to: other, share: entering ? 1 - t : t, pull: pull)
            let now = try probe.run()
            for id in 0..<count {
                largest[id] = simd_max(largest[id], sizes(now, id))
                guard let before = last else { continue }
                let moved = now[2 * id] - before[2 * id]
                let kept = abs(sizes(now, id) - sizes(before, id))
                steps[id] = simd_max(
                    steps[id], SIMD3(simd_length(SIMD3(moved.x, moved.y, moved.z)), kept.y, kept.z))
            }
            last = now
        }
        let floor = 1e-3 * (largest.map(\.x).max() ?? 0)
        let worst = zip(steps, largest).reduce(SIMD3<Float>.zero) { worst, pair in
            let (step, size) = pair
            return simd_max(
                worst,
                SIMD3(
                    size.x > floor ? step.x / size.x : 0, size.y > 1e-3 ? step.y / size.y : 0,
                    size.z > 1e-3 ? step.z / size.z : 0))
        }
        #expect(
            worst.x < 0.2 && worst.y < 0.2 && worst.z < 0.2, "a step moved \(worst) of the largest")
    }

    /// The helix field's pull on particles at fixed places and velocities as the strand count
    /// grows from 1.9 to 2.1 in steps of 0.001: the mean change of pull in the steps around a
    /// new strand's birth, at 2.001, stays within a few times the median step's. Every step
    /// moves a few particles across the line between two strands, from one's pull to the
    /// other's; one such particle lifted a step elsewhere to 3.7 times the median, so the test
    /// reads only the birth's steps. A new strand is born on the first, so the particles that
    /// find it nearer keep their pull; one weighted by its fraction took it from them there,
    /// 183 times the median.
    @Test func aNewStrandKeepsItsParticlesPull() throws {
        var probe = try Probe(kernel: "probeHelixField", outputs: 1)
        var changes: [Float] = []
        var last: [SIMD4<Float>]?
        for index in 0...200 {
            probe.u.organicE.w = 1.9 + Float(index) * 0.001
            let now = try probe.run()
            if let last {
                let change = zip(now, last).reduce(Float(0)) { sum, pair in
                    sum
                        + simd_length(
                            SIMD3(pair.0.x, pair.0.y, pair.0.z)
                                - SIMD3(pair.1.x, pair.1.y, pair.1.z))
                }
                changes.append(change / Float(now.count))
            }
            last = now
        }
        // The steps from 1.998 to 2.005, where the count's whole number changes.
        let birth = changes[98..<105].max()!
        let median = changes.sorted()[changes.count / 2]
        #expect(birth < 4 * median, "\((birth, median))")
    }

    /// The free flock's light, 2 world units from the lens with no depth dimming, with the
    /// form fully present: 0.08 of its own with the camera outside, so the form has black
    /// round it, and raised to `organicFreeLightInside`'s 0.6 with the camera inside or close,
    /// where the flock round the camera is the frame's depth and not grain round an object.
    @Test func theFreeFlockLightsUpWithTheCameraInside() throws {
        var probe = try Probe(kernel: "probeOrganicLight", outputs: 1)
        probe.u.organicE.y = 0
        func freeLight(inward: Float) throws -> Float {
            probe.u.organicE.z = inward
            let free = try probe.run().filter { $0.w == 0 }
            #expect(free.count > 100)
            return free.map(\.x).reduce(0, +) / Float(max(free.count, 1))
        }
        let outside = try freeLight(inward: 0)
        let inside = try freeLight(inward: 1)
        #expect(abs(outside - 0.08) < 0.01, "outside \(outside)")
        #expect(inside > 0.55, "inside \(inside)")
    }

    /// The mean linear light, of 255, of a field form seen from `view` with the director off,
    /// which hears no calm: the frame drawn after 2.5 s, at 5,000 particles and 160 by 90.
    static func viewLight(_ formation: Formation, _ view: ShapeOrganic.View) throws -> Float {
        let (renderer, target) = try ShapeLegibilityTests.shown(
            formation, particles: 5000, frames: 150, width: 160, height: 90,
            organic: true, configure: { $0.restingShapes.organic.heldView = view })
        let pixels = try renderer.pixels(of: target)
        var light: Float = 0
        for pixel in 0..<(pixels.count / 4) {
            let rgb = SIMD3(pixels[4 * pixel], pixels[4 * pixel + 1], pixels[4 * pixel + 2])
            light += min(simd_dot(rgb, SIMD3(0.2126, 0.7152, 0.0722)), 1)
        }
        return 255 * light / Float(pixels.count / 4)
    }

    /// On music that isn't calm the inside views aren't black. With the camera going in to
    /// 0.35 of the form's radii, its light set for 1.5, a galaxy and a torus from inside
    /// measured 0.86 and 1.57 of 255 here, a helix from among its strands 0.31 (0.19, 0.59
    /// and 0.09 once all the way in, after 4 s at 20,000). Standing at the view along the
    /// form, with the near light, they measure 1.86, 3.66 and 0.52.
    @Test(arguments: [
        (Formation.galaxy, ShapeOrganic.View.inside, Float(1.2)), (.torus, .inside, 2.5),
        (.helix, .among, 0.4),
    ])
    func anInsideViewOnMusicThatIsntCalmIsLit(
        _ formation: Formation, _ view: ShapeOrganic.View, _ floor: Float
    ) throws {
        let light = try Self.viewLight(formation, view)
        #expect(light >= floor, "\(formation) \(view): \(light) of 255")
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
