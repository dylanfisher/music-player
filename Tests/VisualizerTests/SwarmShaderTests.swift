import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The swarm's kernels and functions (ADR 0259), run on their own: the shaders' source with
/// small probe kernels that call one function each, and the per-cell kernels over textures
/// the test fills and reads.
struct SwarmHarness {
    let device: MTLDevice
    let library: MTLLibrary
    let queue: MTLCommandQueue
    let renderer: FlockRenderer

    static let probes = """

        // Whether the escape field lets a particle numbered `places[id].w` at `places[id].xyz`
        // from the bound's centre go: 1 by the steer's test, plus 2 by the passes' after it.
        kernel void probeStrands(constant FlockUniforms &u [[buffer(0)]],
                                 const device float4 *places [[buffer(1)]],
                                 device float *out [[buffer(2)]],
                                 uint id [[thread_position_in_grid]]) {
            float4 at = places[id];
            out[id] = strandAt(at.xyz, length(at.xyz), at.w, u).y
                + (strandFrees(at.xyz, at.w, u) ? 2.0 : 0.0);
        }

        kernel void probeKick(constant FlockUniforms &u [[buffer(0)]],
                              constant Orb *orbs [[buffer(1)]],
                              constant float *distances [[buffer(2)]],
                              device float *out [[buffer(3)]],
                              uint id [[thread_position_in_grid]]) {
            out[id] = kickAt(distances[id], orbs[0], u);
        }

        kernel void probeGravity(constant FlockUniforms &u [[buffer(0)]],
                                 constant Orb *orbs [[buffer(1)]],
                                 constant float4 *points [[buffer(2)]],
                                 constant float4 *velocities [[buffer(3)]],
                                 device float4 *out [[buffer(4)]],
                                 uint id [[thread_position_in_grid]]) {
            out[id] = float4(gravityAt(points[id].xyz, velocities[id].xyz, orbs[0], u), 0.0);
        }

        kernel void probeMacro(constant FlockUniforms &u [[buffer(0)]],
                               device float4 *out [[buffer(1)]],
                               uint id [[thread_position_in_grid]]) {
            out[id] = float4(macroTarget(random01(id * 7919u + 13u), u), 0.0);
        }

        kernel void probeWave(constant FlockUniforms &u [[buffer(0)]],
                              constant float4 *cells [[buffer(1)]],
                              device float4 *out [[buffer(2)]],
                              uint id [[thread_position_in_grid]]) {
            out[id] = waveFront(cells[id].w, cells[id].xyz, u);
        }

        kernel void probeBlast(constant float4 *gradients [[buffer(0)]],
                               device float4 *out [[buffer(1)]],
                               uint id [[thread_position_in_grid]]) {
            out[id] = float4(blastWay(gradients[id].xyz, uint(gradients[id].w)), 0.0);
        }

        kernel void probeBolt(constant FlockUniforms &u [[buffer(0)]],
                              constant float4 *lights [[buffer(1)]],
                              device float4 *out [[buffer(2)]],
                              uint id [[thread_position_in_grid]]) {
            float3 light = lights[id].xyz;
            out[id] = float4(boltLight(light, max(light.r, max(light.g, light.b)), lights[id].w, u),
                             0.0);
        }

        kernel void probeSpecies(constant FlockUniforms &u [[buffer(0)]],
                                 device uint *out [[buffer(1)]],
                                 uint id [[thread_position_in_grid]]) {
            out[id] = speciesOf(random01(id * 7919u + 13u), u);
        }

        kernel void probeDensity(constant FlockUniforms &u [[buffer(0)]],
                                 constant float4 *points [[buffer(1)]],
                                 texture3d<float, access::sample> grid [[texture(0)]],
                                 device float4 *out [[buffer(2)]],
                                 uint id [[thread_position_in_grid]]) {
            out[id] = densityAt(points[id].xyz, grid, u);
        }

        // The soft limits' ceiling over the top speed (ADR 0294) of the particle numbered
        // `random01(id)`, with the top lifted by `lifts[id]`.
        kernel void probeSoftCeiling(constant FlockUniforms &u [[buffer(0)]],
                                     constant float *lifts [[buffer(1)]],
                                     device float4 *out [[buffer(2)]],
                                     uint id [[thread_position_in_grid]]) {
            out[id] = float4(softCeiling(random01(id * 7919u + 13u), lifts[id], u), 0.0, 0.0, 0.0);
        }

        // The light of a particle numbered 0.5 at the origin moving at `velocities[id]`.
        kernel void probeLight(constant FlockUniforms &u [[buffer(0)]],
                               constant Orb *orbs [[buffer(1)]],
                               constant float4 *velocities [[buffer(2)]],
                               device float4 *out [[buffer(3)]],
                               uint id [[thread_position_in_grid]]) {
            out[id] = float4(particleLight(float4(0.0, 0.0, 0.0, 0.5), velocities[id], 1.0, u,
                                           orbHue(float3(0.0), u, orbs)), 0.0);
        }

        // Steps a particle under the soft limits (ADR 0294): from `starts[id].xyz` with a
        // steady acceleration `pushes[id].xyz`, `pushes[id].w` steps of `starts[id].w` each,
        // its top speed and lowest `limits[id].xy`, its ceiling `limits[id].z`, or Speed
        // Headroom at 0, and how strongly a hit lights it `limits[id].w`.
        kernel void probeSoftSpeed(constant FlockUniforms &u [[buffer(0)]],
                                   constant float4 *starts [[buffer(1)]],
                                   constant float4 *pushes [[buffer(2)]],
                                   constant float4 *limits [[buffer(3)]],
                                   device float4 *out [[buffer(4)]],
                                   uint id [[thread_position_in_grid]]) {
            float3 v = starts[id].xyz;
            for (uint step = 0; step < uint(pushes[id].w); step++) {
                v = softSpeed(v, pushes[id].xyz, float3(0.0), limits[id].x, limits[id].y,
                              limits[id].z > 0.0 ? limits[id].z : u.limits.x, limits[id].w,
                              starts[id].w, u);
            }
            out[id] = float4(v, length(v));
        }
        """

    init() throws {
        device = try FlockRenderer.systemDevice()
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        let source = FlockShaders.source + Self.probes
        library = try device.makeLibrary(source: source, options: options)
        queue = try #require(device.makeCommandQueue())
        renderer = try FlockRenderer(device: device, particleCount: 64)
    }

    /// The uniforms of a quiet step of `dt`, which the tests then set the swarm's values on.
    func uniforms(dt: Float = 1 / 60) -> FlockUniforms {
        var uniforms = renderer.makeUniforms(
            FlockRendererTests.quiet, dt: dt, headroom: 1, width: 64, height: 64)
        uniforms.order = .zero
        uniforms.wave = .zero
        uniforms.cells = .zero
        uniforms.orbit = .zero
        uniforms.species = .zero
        uniforms.macro = .zero
        uniforms.motion.x = dt
        return uniforms
    }

    func buffer<T>(_ values: [T]) throws -> MTLBuffer {
        try #require(
            values.withUnsafeBytes {
                device.makeBuffer(
                    bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
            })
    }

    /// Runs `kernel` over `count` threads with `bind` setting its arguments.
    func run(_ kernel: String, count: Int, bind: (MTLComputeCommandEncoder) -> Void) throws {
        // A pass after the steer is that kernel's set of one, as the app builds it.
        let pipeline =
            try AfterSteer.passes.first { $0.kernel.rawValue == kernel }
            .map {
                try KernelsOnAsk<AfterSteer>.build(AfterSteer.name, $0.pass.code, device, library)
            }
            ?? device.makeComputePipelineState(
                function: FlockRenderer.function(kernel, in: library))
        let commands = try #require(queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        bind(encoder)
        encoder.dispatchThreads(
            MTLSize(width: count, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
    }

    func floats(_ count: Int, kernel: String, bind: (MTLComputeCommandEncoder, MTLBuffer) -> Void)
        throws -> [Float]
    {
        let out = try buffer([Float](repeating: 0, count: count))
        try run(kernel, count: count) { bind($0, out) }
        let pointer = out.contents().bindMemory(to: Float.self, capacity: count)
        return Array(UnsafeBufferPointer(start: pointer, count: count))
    }

    func vectors(_ count: Int, kernel: String, bind: (MTLComputeCommandEncoder, MTLBuffer) -> Void)
        throws -> [SIMD4<Float>]
    {
        let out = try buffer([SIMD4<Float>](repeating: .zero, count: count))
        try run(kernel, count: count) { bind($0, out) }
        let pointer = out.contents().bindMemory(to: SIMD4<Float>.self, capacity: count)
        return Array(UnsafeBufferPointer(start: pointer, count: count))
    }

    /// An orb at `center` with radius 0.07, strength 1 and spin about +z.
    static func orb(at center: SIMD3<Float> = .zero, ripple: SIMD4<Float> = .zero, kick: Float = 0)
        -> Orb
    {
        Orb(
            center: SIMD4(center, 0.07), axis: SIMD4(0, 0, 1, 1), color: .zero,
            screen: SIMD4(0, 0, 0, kick), ripple: ripple)
    }

    // MARK: Atlas textures

    static let cells = FlockRenderer.gridCells
    static let columns = FlockRenderer.atlasColumns

    /// A float texture the size of the atlas.
    func atlas() throws -> MTLTexture {
        let side = Self.cells * Self.columns
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: side, height: side, mipmapped: false)
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        descriptor.usage = [.shaderRead, .shaderWrite]
        return try #require(device.makeTexture(descriptor: descriptor))
    }

    /// A float 3D texture of the grid's cells, `bands` grids deep, as the steer pass reads.
    func grid(bands: Int = 1) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = .rgba32Float
        descriptor.width = Self.cells
        descriptor.height = Self.cells
        descriptor.depth = Self.cells * bands
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        descriptor.usage = [.shaderRead, .shaderWrite]
        return try #require(device.makeTexture(descriptor: descriptor))
    }

    /// What the 3D `texture` holds, one value a cell, read by `value`; z runs on through the
    /// bands.
    func readGrid(_ texture: MTLTexture) throws -> (_ x: Int, _ y: Int, _ z: Int) -> SIMD4<Float> {
        if texture.storageMode == .managed {
            let commands = try #require(queue.makeCommandBuffer())
            let blit = try #require(commands.makeBlitCommandEncoder())
            blit.synchronize(resource: texture)
            blit.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
        }
        let side = Self.cells
        var data = [SIMD4<Float>](repeating: .zero, count: side * side * texture.depth)
        data.withUnsafeMutableBytes {
            texture.getBytes(
                $0.baseAddress!, bytesPerRow: side * 16, bytesPerImage: side * side * 16,
                from: MTLRegionMake3D(0, 0, 0, side, side, texture.depth), mipmapLevel: 0,
                slice: 0)
        }
        return { x, y, z in data[(z * side + y) * side + x] }
    }

    static func pixel(_ x: Int, _ y: Int, _ z: Int) -> (x: Int, y: Int) {
        (z % columns * cells + x, z / columns * cells + y)
    }

    /// Fills `texture` with `value(x, y, z)` for every cell.
    func fill(_ texture: MTLTexture, _ value: (Int, Int, Int) -> SIMD4<Float>) {
        let side = Self.cells * Self.columns
        var data = [SIMD4<Float>](repeating: .zero, count: side * side)
        for z in 0..<Self.cells {
            for y in 0..<Self.cells {
                for x in 0..<Self.cells {
                    let at = Self.pixel(x, y, z)
                    data[at.y * side + at.x] = value(x, y, z)
                }
            }
        }
        data.withUnsafeBytes {
            texture.replace(
                region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0,
                withBytes: $0.baseAddress!, bytesPerRow: side * 16)
        }
    }

    /// What `texture` holds, one value a cell, read by `value`.
    func read(_ texture: MTLTexture) throws -> (_ x: Int, _ y: Int, _ z: Int) -> SIMD4<Float> {
        if texture.storageMode == .managed {
            let commands = try #require(queue.makeCommandBuffer())
            let blit = try #require(commands.makeBlitCommandEncoder())
            blit.synchronize(resource: texture)
            blit.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
        }
        let width = texture.width
        var data = [SIMD4<Float>](repeating: .zero, count: width * texture.height)
        data.withUnsafeMutableBytes {
            texture.getBytes(
                $0.baseAddress!, bytesPerRow: width * 16,
                from: MTLRegionMake2D(0, 0, width, texture.height), mipmapLevel: 0)
        }
        return { x, y, z in
            let at = Self.pixel(x, y, z)
            return data[at.y * width + at.x]
        }
    }

    /// The world position of cell `(x, y, z)`'s center.
    static func world(_ x: Int, _ y: Int, _ z: Int) -> SIMD3<Float> {
        ((SIMD3(Float(x), Float(y), Float(z)) + 0.5) / Float(cells) * 2 - 1)
            * FlockSpace.gridHalfWidth
    }
}

@Suite(.largeStack) struct SwarmShaderTests {
    static func rounded(_ vector: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(vector.x.rounded(), vector.y.rounded(), vector.z.rounded())
    }

    @Test func aKickReachesAParticleAfterItsDistanceOverTheRippleSpeed() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        // An onset 0.1 s ago, a ripple at 2 u/s: it has reached 0.2 u and not 0.3 u.
        let orbs = try harness.buffer([SwarmHarness.orb(ripple: SIMD4(0.1, 1, 0, 0), kick: 0.5)])
        let distances = try harness.buffer([0.05, 0.1, 0.3, 0.5] as [Float])
        func kicks(ripples: Float) throws -> [Float] {
            uniforms.order = SIMD4(0, 0, ripples, 2)
            return try harness.floats(4, kernel: "probeKick") { encoder, out in
                encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(orbs, offset: 0, index: 1)
                encoder.setBuffer(distances, offset: 0, index: 2)
                encoder.setBuffer(out, offset: 0, index: 3)
            }
        }
        // With no ripples every particle takes the pulse as it is.
        #expect(try kicks(ripples: 0) == [0.5, 0.5, 0.5, 0.5])
        let rippled = try kicks(ripples: 1)
        #expect(rippled[0] > 0.5 && rippled[1] > 0.5, "\(rippled)")
        #expect(rippled[0] < rippled[1], "the nearer one's has fallen further")
        #expect(rippled[2] == 0 && rippled[3] == 0, "it hasn't reached them: \(rippled)")
    }

    @Test func gravityPullsInHoldsACircleFlattensAndDrawsToRings() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.orbit = SIMD4(
            1, FlockRenderer.ringSpacing, FlockRenderer.planetFlatten, FlockRenderer.ringPull)
        let orbs = try harness.buffer([SwarmHarness.orb()])
        func accelerations(_ cases: [(SIMD3<Float>, SIMD3<Float>)]) throws -> [SIMD3<Float>] {
            let points = try harness.buffer(cases.map { SIMD4($0.0, 0) })
            let velocities = try harness.buffer(cases.map { SIMD4($0.1, 0) })
            return try harness.vectors(cases.count, kernel: "probeGravity") { encoder, out in
                encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(orbs, offset: 0, index: 1)
                encoder.setBuffer(points, offset: 0, index: 2)
                encoder.setBuffer(velocities, offset: 0, index: 3)
                encoder.setBuffer(out, offset: 0, index: 4)
            }.map { SIMD3($0.x, $0.y, $0.z) }
        }
        let radius: Float = 0.07
        // Between the first rings, at rest: pulled toward the orb's center, and in the ring's
        // direction, which is where the nearest ring is.
        let rings = (0...3).map { 3 + FlockRenderer.ringSpacing * Float($0) }
        let atRing = SIMD3<Float>(rings[1] * radius, 0, 0)
        let rest = try accelerations([
            (atRing, .zero),
            // Outward at 1 u/s: slowed down.
            (atRing, SIMD3(1, 0, 0)),
            // Around at the circular speed, nothing to turn.
            (atRing, SIMD3(0, 0.3, 0)),
            (atRing, SIMD3(0, -0.3, 0)),
            // Off the equator: pushed back toward it.
            (atRing + SIMD3(0, 0, 0.05), .zero),
            // Half a spacing past a ring: drawn back to it.
            (SIMD3((rings[1] + 0.5 * FlockRenderer.ringSpacing * 0.6) * radius, 0, 0), .zero),
            // Far from the orb, nothing.
            (SIMD3(50 * radius, 0, 0), .zero),
        ])
        #expect(rest[0].x < 0, "pulled in: \(rest[0])")
        #expect(rest[1].x < rest[0].x, "outward speed is damped: \(rest[1])")
        // Around the axis (+y at +x for a spin about +z) at about the circular speed, nothing
        // turns it; the other way round it is turned back with a hard pull.
        #expect(abs(rest[2].y) < 0.2 && rest[3].y > 0.5, "\(rest[2]) \(rest[3])")
        #expect(rest[4].z < 0, "flattened: \(rest[4])")
        #expect(abs(rest[6].x) < 1e-3 * abs(rest[0].x), "gives out with distance: \(rest[6])")
        // Rings: the same point, with the ring pull off, is pulled less inward when the ring
        // is inside it.
        uniforms.orbit.w = 0
        let without = try accelerations([
            (SIMD3((rings[1] + 0.5 * FlockRenderer.ringSpacing * 0.6) * radius, 0, 0), .zero)
        ])
        #expect(rest[5].x < without[0].x, "the ring beneath draws it in: \(rest[5]) \(without)")
    }

    @Test(arguments: MacroEvents.Kind.allCases)
    func eachMacroShapeHoldsEveryParticleInsideItsExtent(_ kind: MacroEvents.Kind) throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        let radius: Float = kind == .grid ? 0.8 : 0.3
        uniforms.macro = SIMD4(
            1, Float(kind.rawValue), kind == .split || kind == .shatter ? 1 : 0, radius)
        uniforms.macroAt = SIMD4(3, 0, 0, 0)
        let count = 4000
        let targets = try harness.vectors(count, kernel: "probeMacro") { encoder, out in
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(out, offset: 0, index: 1)
        }.map { SIMD3($0.x, $0.y, $0.z) }
        let reach = targets.map(simd_length).max()!
        switch kind {
        case .sphere:
            #expect(reach <= radius + 1e-4, "\(reach)")
        case .block:
            // No flat side: a box's outer tenths along an axis hold a fifth of it.
            #expect(reach <= 2.8 * radius, "\(reach)")
            for axis in 0..<3 {
                let along = targets.map { $0[axis] }
                let (low, high) = (along.min()!, along.max()!)
                let edge = 0.1 * (high - low)
                let outer = along.filter { $0 < low + edge || $0 > high - edge }.count
                #expect(outer < count / 10, "\(outer) at the ends of axis \(axis)")
            }
        case .split:
            // Fully parted, three daughters, each its own cluster away from the center.
            let near = targets.filter { simd_length($0) < 0.1 }.count
            #expect(near < count / 20, "\(near) at the middle")
            var centers: [Int: Int] = [:]
            for target in targets {
                let way = target.x > 0.05 ? 1 : (target.x < -0.05 ? 2 : 0)
                centers[way, default: 0] += 1
            }
            #expect(centers.count >= 2)
        case .grid:
            // Small spheres off the lattice's points, most of what is held near none of them.
            #expect(reach <= 2.8 * radius, "\(reach)")
            let near = targets.filter { target in
                simd_length(target - Self.rounded(target / radius) * radius) <= 0.25 * radius
            }.count
            #expect(near < count / 2, "\(near) of \(count) on a lattice point")
        case .shatter:
            // Thrown fully apart, three small clumps far from the center and from each other.
            let near = targets.filter { simd_length($0) < 0.3 }.count
            #expect(near == 0, "\(near) at the middle")
            #expect(reach <= 0.85 + 0.32 * radius + 1e-4, "\(reach)")
            let ways = Set(
                targets.map {
                    simd_normalize($0).z > 0.5 ? 1 : (simd_normalize($0).z < -0.5 ? -1 : 0)
                })
            #expect(ways.count == 3, "\(ways)")
        case .bands:
            // Upright, three bands through the ball, each a slab with black between them.
            let heights = (0..<3).map { 1.15 * radius * 0.85 * ((Float($0) + 0.5) / 3 * 2 - 1) }
            let held = targets.filter { target in
                heights.contains { abs(target.y - $0) <= 1.15 * radius * 0.7 / 6 + 1e-4 }
            }.count
            #expect(held == count, "\(held) of \(count) in a band")
            // A band's thickness reaches a little past the ball at its top and bottom.
            #expect(reach <= 1.25 * radius, "\(reach)")
        case .shockwave:
            // With its front not started, the ball; with it at 1.5 radii from its point on the
            // surface, every particle ahead of it (past 1.5 radii, the ripple's most) is where
            // the ball has it, and most well behind it have moved, none far past the ball.
            #expect(reach <= radius + 1e-4, "\(reach)")
            uniforms.macro.z = 0.375
            uniforms.macroAt.x = 0.25
            let moved = try harness.vectors(count, kernel: "probeMacro") { encoder, out in
                encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(out, offset: 0, index: 1)
            }.map { SIMD3($0.x, $0.y, $0.z) }
            let point = radius * SIMD3<Float>(0, 0.35, 1)
            let far = targets.map { simd_length($0 - point) / radius }
            let shifted = zip(targets, moved).map { simd_length($1 - $0) > 1e-4 }
            let ahead = far.indices.filter { far[$0] > 1.5 }
            let behind = far.indices.filter { far[$0] < 1.3 }
            #expect(!ahead.isEmpty && ahead.allSatisfy { !shifted[$0] })
            let share = Float(behind.filter { shifted[$0] }.count) / Float(behind.count)
            #expect(share > 0.8, "\(share) of those behind moved")
            #expect(
                moved.map(simd_length).max()! <= 1.5 * radius, "\(moved.map(simd_length).max()!)")
        }
    }

    /// A bursting cell throws its particles out, down its density's slope, each its own way
    /// but none back into the cell.
    @Test func aBurstThrowsParticlesOutOfTheirCell() throws {
        let harness = try SwarmHarness()
        let gradients = (0..<500).map { SIMD4<Float>(4, 0, 0, Float($0)) }
        let input = try harness.buffer(gradients)
        let ways = try harness.vectors(gradients.count, kernel: "probeBlast") { encoder, out in
            encoder.setBuffer(input, offset: 0, index: 0)
            encoder.setBuffer(out, offset: 0, index: 1)
        }
        #expect(ways.allSatisfy { $0.x < -0.4 }, "\(ways.map(\.x).max()!)")
        let aside = Set(ways.map { ($0.y * 4).rounded() })
        #expect(aside.count > 2, "each its own way: \(aside)")
    }

    /// A strike's flash leans to white-violet and brightens, but keeps half its color and
    /// stays within twice the particle's light.
    @Test func aFlashKeepsColorAndStaysNearTheParticlesLight() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.tint.x = 0
        let lights: [SIMD4<Float>] = [
            SIMD4(0.2, 0.4, 0.8, 1), SIMD4(0.05, 0.1, 0.2, 1), SIMD4(0.2, 0.4, 0.8, 0),
        ]
        let input = try harness.buffer(lights)
        let out = try harness.vectors(lights.count, kernel: "probeBolt") { encoder, out in
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(input, offset: 0, index: 1)
            encoder.setBuffer(out, offset: 0, index: 2)
        }
        for (light, flashed) in zip(lights.prefix(2), out) {
            let top = max(light.x, light.y, light.z)
            let high = max(flashed.x, flashed.y, flashed.z)
            let low = min(flashed.x, flashed.y, flashed.z)
            #expect(high > top * 1.3 && high <= 2 * top + 1e-4, "\(light) to \(flashed)")
            #expect(low < 0.85 * high, "not white: \(flashed)")
            #expect(flashed.z >= flashed.x && flashed.x >= flashed.y, "violet: \(flashed)")
        }
        #expect(abs(out[2].x - 0.2) < 1e-5 && abs(out[2].z - 0.8) < 1e-5, "no flash: \(out[2])")
    }

    @Test func aSplitMovesItsDaughtersApartAsItDivides() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        func spread(divide: Float) throws -> Float {
            uniforms.macro = SIMD4(1, Float(MacroEvents.Kind.split.rawValue), divide, 0.2)
            uniforms.macroAt = SIMD4(4, 0, 0, 0)
            let targets = try harness.vectors(2000, kernel: "probeMacro") { encoder, out in
                encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(out, offset: 0, index: 1)
            }
            return targets.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.reduce(0, +)
                / Float(targets.count)
        }
        let before = try spread(divide: 0)
        let after = try spread(divide: 1)
        #expect(after > before + 0.1, "\(before) to \(after)")
    }

    @Test func theSpeciesAreTheirNumbersThirds() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.species = SIMD4(1, 3, 1, 0.6)
        let out = try harness.buffer([UInt32](repeating: 0, count: 6000))
        try harness.run("probeSpecies", count: 6000) { encoder in
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(out, offset: 0, index: 1)
        }
        let bound = out.contents().bindMemory(to: UInt32.self, capacity: 6000)
        let species = Array(UnsafeBufferPointer(start: bound, count: 6000))
        for kind in 0..<3 {
            let share = Float(species.filter { $0 == UInt32(kind) }.count) / 6000
            #expect(abs(share - 1.0 / 3) < 0.04, "species \(kind): \(share)")
        }
    }

    // MARK: The per-cell kernels

    /// Steps `swarmField` `steps` times from clear over `density(x, y, z)`, with the orbs as
    /// given (an orb's ripple age is advanced by a step each time), and gives each step's
    /// states and the last slopes.
    func stepWaves(
        _ harness: SwarmHarness, uniforms base: FlockUniforms, steps: Int,
        density: (Int, Int, Int) -> Float, orb: Orb,
        each: (Int, (Int, Int, Int) -> SIMD4<Float>) throws -> Void
    ) throws -> (slime: (Int, Int, Int) -> SIMD4<Float>, wave: (Int, Int, Int) -> SIMD4<Float>) {
        let atlas = try harness.atlas()
        harness.fill(atlas) { SIMD4(0, 0, 0, density($0, $1, $2)) }
        var states = [try harness.atlas(), try harness.atlas()]
        let slime = try harness.grid()
        let wave = try harness.grid()
        let pipeline = try harness.device.makeComputePipelineState(
            function: FlockRenderer.function("swarmField", in: harness.library))
        var orb = orb
        var uniforms = base
        let densest = try harness.buffer([UInt32(0)])
        for step in 0..<steps {
            uniforms.waveGrid.y = step == 0 ? 1 : 0
            let orbs = try harness.buffer([orb])
            let commands = try #require(harness.queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(atlas, index: 0)
            encoder.setTexture(states[0], index: 1)
            encoder.setTexture(states[1], index: 2)
            encoder.setTexture(slime, index: 3)
            encoder.setTexture(wave, index: 4)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(orbs, offset: 0, index: 1)
            encoder.setBuffer(densest, offset: 0, index: 2)
            encoder.dispatchThreads(
                MTLSize(width: atlas.width, height: atlas.height, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            states.swapAt(0, 1)
            orb.ripple.x += uniforms.motion.x
            try each(step, try harness.read(states[0]))
        }
        return (try harness.readGrid(slime), try harness.readGrid(wave))
    }

    /// A kick's excitation crosses a line of dense cells as a front, and stops at a gap, and a
    /// cell it has crossed rests behind it.
    @Test func aFrontCrossesDenseCellsAndStopsAtAGap() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        // A cell a step at 60 a second; occupied from a density of 1.
        uniforms.wave = SIMD4(1, 60, 0, 1)
        uniforms.waveGrid = SIMD4(FlockRenderer.restSeconds, 0, 0, 0)
        uniforms.hits.w = 1
        uniforms.orbShape.z = 1
        // A line of dense cells along x from 5 to 30 and from 45 to 60, a gap between.
        func density(_ x: Int, _ y: Int, _ z: Int) -> Float {
            y == 32 && z == 32 && ((5...30).contains(x) || (45...60).contains(x)) ? 3 : 0
        }
        let orb = SwarmHarness.orb(at: SwarmHarness.world(6, 32, 32), ripple: SIMD4(0, 1, 0, 0))
        var farthest = 0
        var beyond: Float = 0
        var passed: Float = 0
        _ = try stepWaves(
            harness, uniforms: uniforms, steps: 60, density: density, orb: orb
        ) { step, state in
            for x in 5...60 where state(x, 32, 32).x > 0.3 { farthest = max(farthest, x) }
            for x in 45...60 { beyond = max(beyond, state(x, 32, 32).x) }
            if step == 40 { passed = state(12, 32, 32).y }
        }
        #expect(farthest >= 29, "the front reached cell \(farthest)")
        #expect(beyond == 0, "nothing crossed the gap: \(beyond)")
        #expect(passed > 0.4, "a cell the front crossed rests: \(passed)")
    }

    @Test func aFrontDoesNotRunBackOverCellsThatRest() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.wave = SIMD4(1, 60, 0, 1)
        uniforms.waveGrid = SIMD4(FlockRenderer.restSeconds, 0, 0, 0)
        uniforms.hits.w = 1
        uniforms.orbShape.z = 1
        func density(_ x: Int, _ y: Int, _ z: Int) -> Float {
            y == 32 && z == 32 && (5...50).contains(x) ? 3 : 0
        }
        let orb = SwarmHarness.orb(at: SwarmHarness.world(25, 32, 32), ripple: SIMD4(0, 1, 0, 0))
        var lit: [Int] = []
        _ = try stepWaves(
            harness, uniforms: uniforms, steps: 100, density: density, orb: orb
        ) { step, state in
            // After the front has gone out each way, no cell in the middle is lit again.
            if step == 70 { lit = (5...50).filter { state($0, 32, 32).x > 0.3 } }
        }
        #expect(lit.isEmpty, "still lit after the front passed: \(lit)")
    }

    /// How far a front from an orb at x 6 has gone along a line of dense cells after `seconds`
    /// in steps of `dt`, at `cellsPerSecond`.
    func frontReach(cellsPerSecond: Float, dt: Float, seconds: Float) throws -> Int {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms(dt: dt)
        uniforms.wave = SIMD4(1, cellsPerSecond, 0, 1)
        uniforms.waveGrid = SIMD4(FlockRenderer.restSeconds, 0, 0, 0)
        uniforms.hits.w = 1
        uniforms.orbShape.z = 1
        let orb = SwarmHarness.orb(at: SwarmHarness.world(6, 32, 32), ripple: SIMD4(0, 1, 0, 0))
        var farthest = 0
        _ = try stepWaves(
            harness, uniforms: uniforms, steps: Int((seconds / dt).rounded()),
            density: { x, y, z in y == 32 && z == 32 && (2...62).contains(x) ? 3 : 0 }, orb: orb,
            each: { _, state in
                farthest = (6...62).last { state($0, 32, 32).x > 0.3 } ?? farthest
            })
        return farthest
    }

    /// A front keeps the Ripple Speed whatever the frame rate: it had gone a cell a step at
    /// any speed past about 15 cells a second.
    @Test func aFrontTravelsAtTheRippleSpeedAtAnyFrameRate() throws {
        let slow60 = try frontReach(cellsPerSecond: 20, dt: 1 / 60, seconds: 0.5)
        let slow120 = try frontReach(cellsPerSecond: 20, dt: 1 / 120, seconds: 0.5)
        let fast60 = try frontReach(cellsPerSecond: 40, dt: 1 / 60, seconds: 0.5)
        let fast120 = try frontReach(cellsPerSecond: 40, dt: 1 / 120, seconds: 0.5)
        #expect(abs(slow60 - slow120) <= 1, "20 cells/s: \(slow60) at 60 Hz, \(slow120) at 120")
        #expect(abs(fast60 - fast120) <= 1, "40 cells/s: \(fast60) at 60 Hz, \(fast120) at 120")
        // From the orb's excited cells, about 10 and 20 cells on.
        #expect(abs(Float(slow60 - 6) - 10) <= 3, "\(slow60)")
        #expect(fast60 - slow60 >= 8, "twice the speed: \(slow60) against \(fast60)")
    }

    /// Behind a front and at its edge, the push points on, out from the orb, and the light is
    /// only at the edge: the cells it reached a third of a second ago are dark.
    @Test func aFrontPushesOutwardAndLightsOnlyItsEdge() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.wave = SIMD4(1, 30, 0, 1)
        uniforms.waveGrid = SIMD4(FlockRenderer.restSeconds, 0, 0, 0)
        uniforms.hits.w = 1
        uniforms.orbShape.z = 1
        let orb = SwarmHarness.orb(at: SwarmHarness.world(6, 32, 32), ripple: SIMD4(0, 1, 0, 0))
        var excite = [Float](repeating: 0, count: SwarmHarness.cells)
        let result = try stepWaves(
            harness, uniforms: uniforms, steps: 40,
            density: { x, y, z in y == 32 && z == 32 && (2...62).contains(x) ? 3 : 0 }, orb: orb,
            each: { step, state in
                if step == 39 { excite = (0..<SwarmHarness.cells).map { state($0, 32, 32).x } }
            })
        let front = try #require((6...62).last { excite[$0] > 0.3 })
        let tail = Array(12...front)
        let cells = tail.map { x in
            let onward = result.wave(x, 32, 32)
            return SIMD4(onward.x, onward.y, onward.z, excite[x])
        }
        let input = try harness.buffer(cells)
        let fronts = try harness.vectors(cells.count, kernel: "probeWave") { encoder, out in
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(input, offset: 0, index: 1)
            encoder.setBuffer(out, offset: 0, index: 2)
        }
        for (x, push) in zip(tail, fronts) where push.w > 1e-3 {
            #expect(push.x > 0, "cell \(x) of a front at \(front) pushes \(push)")
        }
        #expect(fronts.last!.w > 0.5, "the edge lights: \(fronts.last!)")
        // 0.33 s behind, at 30 cells a second, 10 cells back.
        let behind = fronts[tail.firstIndex(of: front - 10)!]
        #expect(behind.w < 0.05, "the tail is dark: \(behind)")
    }

    @Test func theSlimeRisesWithTheDensityAndFadesAfterItWithTheSlopeTowardIt() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        let seconds: Float = 1
        uniforms.wave = SIMD4(0, 0, 1, exp(-uniforms.motion.x / seconds))
        uniforms.waveGrid = SIMD4(1, 0, 1 / seconds, 0)
        uniforms.steer.z = 2
        uniforms.orbShape.z = 0
        func box(_ x: Int, _ y: Int, _ z: Int) -> Float {
            (20...40).contains(x) && (20...40).contains(y) && (20...40).contains(z) ? 2 : 0
        }
        var grown: Float = 0
        let result = try stepWaves(
            harness, uniforms: uniforms, steps: 240, density: box, orb: SwarmHarness.orb()
        ) { step, state in
            if step == 239 { grown = state(30, 30, 30).z }
        }
        // Density over the settling density, one: the slime settles near it.
        #expect(abs(grown - 1) < 0.1, "\(grown)")
        // Outside the box on its low side the slope points in, along +x.
        #expect(result.slime(18, 30, 30).x > 0.05, "\(result.slime(18, 30, 30))")
        #expect(result.slime(42, 30, 30).x < -0.05)
        // With the particles gone it fades over its seconds.
        var faded: Float = 0
        let observe: (Int, (Int, Int, Int) -> SIMD4<Float>) -> Void = { step, state in
            if step == 239 { faded = state(30, 30, 30).z }
        }
        _ = try stepWaves(
            harness, uniforms: uniforms, steps: 240,
            density: { _, _, _ in 0 },
            orb: SwarmHarness.orb(), each: observe)
        #expect(faded < 1e-3, "\(faded)")
    }

    /// The slime spreads to its neighbors by the second, not by the step: at 120 Hz it reaches
    /// as far past a dense box as at 60 Hz.
    @Test func theSlimeSpreadsAsFarAtAnyFrameRate() throws {
        func spread(dt: Float) throws -> (inside: Float, outside: Float) {
            let harness = try SwarmHarness()
            var uniforms = harness.uniforms(dt: dt)
            uniforms.wave = SIMD4(0, 0, 1, exp(-dt / 2))
            uniforms.waveGrid = SIMD4(1, 0, 0.5, 0)
            uniforms.steer.z = 2
            uniforms.orbShape.z = 0
            var inside: Float = 0
            var outside: Float = 0
            let steps = Int((0.5 / dt).rounded())
            _ = try stepWaves(
                harness, uniforms: uniforms, steps: steps,
                density: { x, y, z in
                    (28...36).contains(x) && (28...36).contains(y) && (28...36).contains(z)
                        ? 2 : 0
                },
                orb: SwarmHarness.orb(),
                each: { step, state in
                    if step == steps - 1 {
                        inside = state(32, 32, 32).z
                        outside = state(39, 32, 32).z
                    }
                })
            return (inside, outside)
        }
        let at60 = try spread(dt: 1 / 60)
        let at120 = try spread(dt: 1 / 120)
        let share60 = at60.outside / at60.inside
        let share120 = at120.outside / at120.inside
        #expect(share60 > 0.01, "it spreads: \(at60)")
        #expect(abs(share120 / share60 - 1) < 0.2, "60 Hz \(at60), 120 Hz \(at120)")
    }

    /// The slime, which keeps its grid's place, gathers where the moved density grid's
    /// density lies: a dense cell of the density grid moved 0.7 of a cell along each axis lies
    /// over the slime's cells 0.7 lower, so its slime is the cell below's on each axis. Read
    /// at its own cell's index, the slime gathers a step up the diagonal, and the flock that
    /// follows it creeps that way.
    @Test func theSlimeGathersWhereTheMovedGridsDensityLies() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.wave = SIMD4(0, 0, 1, exp(-uniforms.motion.x))
        uniforms.waveGrid = SIMD4(1, 0, 1, 0)
        uniforms.steer.z = 2
        uniforms.orbShape.z = 0
        uniforms.gridShift = SIMD4(0.7, 0.7, 0.7, 0)
        var most = (cell: SIMD3<Int>.zero, slime: Float(0))
        _ = try stepWaves(
            harness, uniforms: uniforms, steps: 20,
            density: { x, y, z in x == 30 && y == 30 && z == 30 ? 2 : 0 },
            orb: SwarmHarness.orb(),
            each: { step, state in
                guard step == 19 else { return }
                for z in 27...33 {
                    for y in 27...33 {
                        for x in 27...33 where state(x, y, z).z > most.slime {
                            most = (SIMD3(x, y, z), state(x, y, z).z)
                        }
                    }
                }
            })
        #expect(most.cell == SIMD3(29, 29, 29), "the slime is most at \(most)")
    }

    /// The occupancy counts a cell of the moved density grid where it lies: a dense cell whose
    /// index's center lies outside the sphere, but whose place, 0.7 of a cell lower along x,
    /// lies inside it, counts.
    @Test func theOccupancyCountsACellOfTheMovedGridWhereItLies() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.gridShift = SIMD4(0.7, 0, 0, 0)
        uniforms.hits.w = 1
        let atlas = try harness.atlas()
        harness.fill(atlas) { x, y, z in SIMD4(0, 0, 0, x == 58 && y == 32 && z == 32 ? 2 : 0) }
        // Between the index's center, 0.828 of the half width out, and its place, 0.806.
        uniforms.bounds.x = 0.817 * uniforms.grid.z
        let occupied = try harness.buffer([UInt32(0)])
        let screen = try harness.buffer([UInt32](repeating: 0, count: OccupancyCount.screenCells))
        let radii = try harness.buffer([UInt32](repeating: 0, count: OccupancyCount.reachBins))
        let pipeline = try harness.device.makeComputePipelineState(
            function: FlockRenderer.function("countOccupied", in: harness.library))
        let commands = try #require(harness.queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        encoder.setBuffer(occupied, offset: 0, index: 1)
        encoder.setBuffer(screen, offset: 0, index: 2)
        encoder.setBuffer(radii, offset: 0, index: 3)
        encoder.dispatchThreads(
            MTLSize(width: atlas.width, height: atlas.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let count = occupied.contents().load(as: UInt32.self)
        #expect(count == 1, "\(count) cells counted")
    }

    @Test func aSpeciesChasesTheOneAheadAndFleesTheOneBehind() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.species = SIMD4(1, 3, 1, 0.6)
        let atlas = try harness.atlas()
        // Species 0 in a block at x 20 to 24, species 1 at 40 to 44, each its own channel.
        harness.fill(atlas) { x, y, z in
            guard (28...36).contains(y), (28...36).contains(z) else { return .zero }
            return SIMD4(
                (20...24).contains(x) ? 4 : 0, (40...44).contains(x) ? 4 : 0, 0, 0)
        }
        let forces = try harness.grid(bands: 3)
        let pipeline = try harness.device.makeComputePipelineState(
            function: FlockRenderer.function("speciesField", in: harness.library))
        let commands = try #require(harness.queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setTexture(forces, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        encoder.dispatchThreads(
            MTLSize(width: atlas.width, height: atlas.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        // Each species' forces are in its own band of slices.
        let grid = try harness.readGrid(forces)
        func force(_ species: Int, _ x: Int) -> SIMD4<Float> {
            grid(x, 32, 32 + species * SwarmHarness.cells)
        }
        // Species 0 beside species 1's block, species 1 beside species 0's, species 2 too.
        let chases = force(0, 38)
        let flees = force(1, 26)
        let toward = force(2, 26)
        #expect(chases.x > 0.5, "0 chases 1: \(chases)")
        #expect(flees.x > 0.5, "1 flees 0 (+x, away): \(flees)")
        #expect(toward.x < -0.5, "2 chases 0 (-x, toward): \(toward)")
        // Far from any block, a species feels nothing.
        #expect(abs(force(0, 4).x) < 1e-3)
    }

    /// Steps `swarmField` `steps` times from clear with a strike from `origin` looking `reach`
    /// for its densest cell over `density(x, y, z)`, and gives each step's states to `each`.
    func strike(
        _ harness: SwarmHarness, origin: SIMD3<Float>, reach: Float, steps: Int,
        dt: Float = 1 / 60, density: (Int, Int, Int) -> Float,
        each: (Int, (Int, Int, Int) -> SIMD4<Float>) throws -> Void
    ) throws {
        var uniforms = harness.uniforms(dt: dt)
        uniforms.hits.w = 1
        uniforms.lightning = SIMD4(1, ChainLightning.frontCellsPerSecond, 0.25, 0)
        uniforms.lightningOrigin = SIMD4(origin, 0.7)
        let atlas = try harness.atlas()
        harness.fill(atlas) { SIMD4(0, 0, 0, density($0, $1, $2)) }
        var states = [try harness.atlas(), try harness.atlas()]
        let slime = try harness.grid()
        let wave = try harness.grid()
        let densest = try harness.buffer([UInt32(0)])
        let pipeline = try harness.device.makeComputePipelineState(
            function: FlockRenderer.function("swarmField", in: harness.library))
        for step in 0..<steps {
            uniforms.waveGrid.y = step == 0 ? 1 : 0
            uniforms.lightning.w = step == 0 ? reach : (step == 1 ? -1 : 0)
            let orbs = try harness.buffer([SwarmHarness.orb()])
            let commands = try #require(harness.queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(atlas, index: 0)
            encoder.setTexture(states[0], index: 1)
            encoder.setTexture(states[1], index: 2)
            encoder.setTexture(slime, index: 3)
            encoder.setTexture(wave, index: 4)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(orbs, offset: 0, index: 1)
            encoder.setBuffer(densest, offset: 0, index: 2)
            encoder.dispatchThreads(
                MTLSize(width: atlas.width, height: atlas.height, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            states.swapAt(0, 1)
            try each(step, try harness.read(states[0]))
        }
    }

    @Test func lightningFrontReachesCellsInDistanceOrderAndStopsAtAGap() throws {
        let harness = try SwarmHarness()
        // Dense slab 6...30 (y 30...34, z 30...34) and separated slab 45...60 across an empty gap.
        func density(_ x: Int, _ y: Int, _ z: Int) -> Float {
            (30...34).contains(y) && (30...34).contains(z)
                && ((6...30).contains(x) || (45...60).contains(x)) ? 3 : 0
        }
        var peakStep = [Int: Int]()
        var beyond: Float = 0
        try strike(
            harness, origin: SwarmHarness.world(8, 32, 32), reach: ChainLightning.nearReach,
            steps: 45, density: density
        ) { step, state in
            for x in [10, 14, 18, 22] where peakStep[x] == nil {
                if (30...34).contains(where: { y in state(x, y, 32).w > 0.2 }) {
                    peakStep[x] = step
                }
            }
            for x in 45...60 {
                for y in 30...34 { beyond = max(beyond, state(x, y, 32).w) }
            }
        }
        let s10 = try #require(peakStep[10])
        let s14 = try #require(peakStep[14])
        let s18 = try #require(peakStep[18])
        let s22 = try #require(peakStep[22])
        #expect(s10 <= s14 && s14 <= s18 && s18 <= s22 && s10 < s22, "\(peakStep)")
        #expect(beyond == 0, "lightning crossed an empty gap: \(beyond)")
    }

    /// A strike's front crosses cells at `ChainLightning.frontCellsPerSecond` whatever the
    /// frame rate: it had gone a cell a step, 60 cells a second at 60 Hz and 120 at 120.
    @Test func aStrikeTravelsAtItsSpeedAtAnyFrameRate() throws {
        func slab(_ x: Int, _ y: Int, _ z: Int) -> Float {
            (30...34).contains(y) && (30...34).contains(z) && (2...62).contains(x) ? 3 : 0
        }
        func reach(dt: Float) throws -> Int {
            let harness = try SwarmHarness()
            var farthest = 0
            try strike(
                harness, origin: SwarmHarness.world(6, 32, 32), reach: ChainLightning.nearReach,
                steps: Int((0.3 / dt).rounded()), dt: dt, density: slab
            ) { _, state in
                farthest = max(
                    farthest,
                    (2...62).last { x in (30...34).contains { y in state(x, y, 32).w > 0.2 } }
                        ?? 0)
            }
            return farthest
        }
        let at60 = try reach(dt: 1 / 60)
        let at120 = try reach(dt: 1 / 120)
        print("strike reach in 0.3 s: \(at60) at 60 Hz, \(at120) at 120")
        #expect(abs(at60 - at120) <= 2, "\(at60) at 60 Hz, \(at120) at 120")
        // From the seed's cells, 0.28 s at the front's speed at most, less the way round the
        // cells its branching leaves dark.
        let most = ChainLightning.frontCellsPerSecond * (0.3 - 1.0 / 60)
        let share = Float(at60 - 8) / most
        #expect(share > 0.6 && share < 1.05, "\(at60 - 8) cells against \(most)")
    }

    /// With no orb showing, a strike from an empty middle still starts: at the densest cell,
    /// wherever it is, which lights the step after the strike begins.
    @Test func aStrikeWithNoOrbStartsAtTheDensestCell() throws {
        let harness = try SwarmHarness()
        // A thin slab at x 40...51 and a denser knot at x 52...54, nothing near the middle.
        func density(_ x: Int, _ y: Int, _ z: Int) -> Float {
            guard (30...34).contains(y), (30...34).contains(z) else { return 0 }
            if (52...54).contains(x) { return 6 }
            return (40...51).contains(x) ? 2 : 0
        }
        var firstLit: [Int] = []
        var reached = 60
        try strike(
            harness, origin: .zero, reach: ChainLightning.anywhere, steps: 12, density: density
        ) { step, state in
            let lit = (36...60).filter { x in
                (30...34).contains { y in (30...34).contains { z in state(x, y, z).w > 0.5 } }
            }
            if step == 1 { firstLit = lit }
            reached = min(reached, lit.min() ?? reached)
        }
        #expect(!firstLit.isEmpty && firstLit.allSatisfy { (51...56).contains($0) }, "\(firstLit)")
        #expect(reached <= 46, "the front went on from it into the slab: \(reached)")
    }
}
