import Choreography
import Metal
import simd

/// The world past the flock's old edge in Metal (ADR 0573, `LargerWorld`): a second, coarser grid
/// round the first over `reaches` times its half width, and a step of their own for the particles
/// out there. The body's kernels, its bound, brake and guard keep the rest as before.
///
/// **Who may leave.** `LargerWorld.most` of the particles, by their own numbers, so the body can
/// never thin by more. One of them inside the old edge is let go while a hit lights it and it moves
/// out fast (`worldTakes`); past `border` of the grid's reach, where the old brake began, it stays
/// out there whatever it does, until it comes back in.
///
/// **What moves it.** No bound. It coasts, slowing by its own drag, reads the fine grid's flock
/// inside the border and the coarse grid's past it, eased between: it turns with the others near
/// it, gathers toward them and parts where they crowd, on a large slow flow. A shock and a kick's
/// wave that travel that far push it and light it. Each comes home by turns, by its own number;
/// how far it roams leans to one side.
///
/// **The coarse grid** holds only them. Each step adds the particles it steps, a part of the flock
/// at a time (ADR 0558), and lets the older sums fade over `memory` seconds, so no step takes
/// them all.
///
/// Everything here reads places in the flock's own space (`canvasIn`), so a wide canvas stretches
/// both grids alike.
final class LargerWorldGrid {
    static let cells = 48
    static let reaches: Float = 4
    /// Where the outside starts, as a share of the first grid's half width.
    static let border = FlockSpeedShaders.edgeBrakeStart
    static let memory: Float = 0.2
    /// The least outward speed that lets a lit particle go, in body reaches a second, and where
    /// from, in body reaches.
    static let escape: Float = 0.5
    static let inside: Float = 0.55
    /// The outer cells' density at which one particle in `LargerWorld.most` stands if all are out
    /// and spread evenly over a ball of this radius, in body radii: the unit the settling density
    /// is given in.
    static let evenOver: Float = 3
    static let lanesIndex = 10
    static let addsIndex = 11
    static let sumsIndex = 13
    static let gridTextureIndex = 3
    static let scale: Float = 4096

    private let device: MTLDevice
    private var adds: MTLBuffer?
    private var sums: MTLBuffer?
    private(set) var grid: MTLTexture?
    /// Whether the sums hold a world from before, or start from nothing.
    private var isClear = true

    init(device: MTLDevice) { self.device = device }

    /// Forgets what is out there: the next step starts from nothing.
    func rest() { isClear = true }

    fileprivate func make() -> Bool {
        if grid != nil { return true }
        let count = Self.cells * Self.cells * Self.cells
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = FlockRenderer.pixelFormat
        (descriptor.width, descriptor.height, descriptor.depth) = (
            Self.cells, Self.cells, Self.cells
        )
        descriptor.storageMode = .private
        descriptor.usage = [.shaderRead, .shaderWrite]
        guard
            let adds = device.makeBuffer(
                length: count * MemoryLayout<SIMD4<Int32>>.stride, options: .storageModePrivate),
            let sums = device.makeBuffer(
                length: count * MemoryLayout<SIMD4<Float>>.stride, options: .storageModePrivate),
            let grid = device.makeTexture(descriptor: descriptor)
        else { return false }
        (self.adds, self.sums, self.grid) = (adds, sums, grid)
        isClear = true
        return true
    }

    /// The lanes of `worldParticles`: the side and how far it counts; the reach's furthest, the
    /// settling density, the gathering's pull and the cruise; the seconds, what the sums keep, a
    /// particle's weight in them and the world's weight.
    fileprivate func lanes(_ world: LargerWorld.Frame, _ u: FlockUniforms) -> [SIMD4<Float>] {
        let keep = isClear ? 0 : exp(-(u.motion.x - u.dense.z) / Self.memory)
        isClear = false
        let cell = 2 * Self.reaches * FlockSpace.gridHalfWidth / Float(Self.cells)
        let ball = 4 / 3 * Float.pi * pow(Self.evenOver, 3) / (cell * cell * cell)
        let even = LargerWorld.most * u.grid.w / ball
        let parts = 1 / HalfSteer.share(u)
        let lean = FlockSpace.sphereRadius
        return [
            SIMD4(world.side, world.lean),
            SIMD4(
                world.far * lean, 1.5 + 5 * world.gather,
                (0.5 + 0.9 * world.gather) * (1 - 0.95 * world.wake),
                0.6 * u.motion.y),
            SIMD4(u.motion.w, keep, max(1 - keep, 0.05) * parts / even, world.weight),
        ]
    }

    /// Steps the coarse grid and the particles out there, on the steer's encoder, before the steer.
    fileprivate func encode(
        _ encoder: MTLComputeCommandEncoder, _ world: LargerWorld.Frame, _ u: FlockUniforms,
        settle: MTLComputePipelineState, step: (MTLComputeCommandEncoder) -> Void
    ) {
        var lanes = lanes(world, u)
        encoder.setBytes(
            &lanes, length: lanes.count * MemoryLayout<SIMD4<Float>>.stride,
            index: Self.lanesIndex)
        encoder.setBuffer(adds, offset: 0, index: Self.addsIndex)
        encoder.setBuffer(sums, offset: 0, index: Self.sumsIndex)
        encoder.setTexture(grid, index: Self.gridTextureIndex)
        encoder.setComputePipelineState(settle)
        encoder.dispatchThreadgroups(
            MTLSize(width: Self.cells / 4, height: Self.cells / 4, depth: Self.cells / 4),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        step(encoder)
    }

    /// Whether a particle is out there, for the passes that leave it alone. Before the list of
    /// the flock (`PackedFlock`) in the source.
    static let membership = """
        // Whether `identity` is one of those that may ever leave the body.
        static bool worldRoams(uint identity) {
            return random01((identity * 0x9E3779B9u) ^ 0x0573A11Fu) < \(LargerWorld.most);
        }

        // Its own number among them, 0 to 1: the lower leave first.
        static float worldOwn(uint identity) {
            return random01((identity * 0x9E3779B9u) ^ 0x0573A11Fu) / \(LargerWorld.most);
        }

        // Whether it is past the old edge, at `p`.
        static bool worldFar(uint identity, float3 p, constant FlockUniforms &u) {
            return worldRoams(identity)
                && length(canvasIn(p, u)) > \(border) * u.grid.z;
        }

        // Whether it is past the old edge, or one of those that may leave now on its way out fast.
        static bool worldGoes(uint identity, float3 p, float3 v, constant FlockUniforms &u) {
            if (!worldRoams(identity)) return false;
            float3 q = canvasIn(p, u);
            float r = length(q);
            if (r > \(border) * u.grid.z) return true;
            return r >= \(inside) * u.reach.x && worldOwn(identity) < u.world.y
                && dot(canvasIn(v, u), q) > \(escape) * u.reach.x * r;
        }

        // Whether the outer world steps particle `id` in place of the flock's own passes: one
        // still inside only while a hit lights it.
        static bool worldTakes(uint identity, const device float4 *positions,
                               const device float4 *velocities, const device half4 *lights,
                               uint id, constant FlockUniforms &u) {
            if (!worldRoams(identity)) return false;
            float3 p = positions[id].xyz;
            return worldGoes(identity, p, velocities[id].xyz, u)
                && (lights[id].a > 0.1h || worldFar(identity, p, u));
        }

        """

    static let source = """
        constexpr sampler worldSampler(filter::linear, address::clamp_to_edge);
        constant float worldReach = \(reaches * FlockSpace.gridHalfWidth);
        constant int worldCells = \(cells);
        constant float worldScale = \(scale);

        // What stands in the coarse grid, faded, with the last step's particles added.
        kernel void worldSettle(device int4 *adds [[buffer(\(addsIndex))]],
                                device float4 *sums [[buffer(\(sumsIndex))]],
                                constant float4 *world [[buffer(\(lanesIndex))]],
                                texture3d<float, access::write> grid
                                    [[texture(\(gridTextureIndex))]],
                                uint3 cell [[thread_position_in_grid]]) {
            uint at = (cell.z * uint(worldCells) + cell.y) * uint(worldCells) + cell.x;
            float keep = world[2].y;
            float4 sum = keep > 0.0
                ? sums[at] * keep + float4(adds[at]) * (1.0 / worldScale) : float4(0.0);
            adds[at] = int4(0);
            sums[at] = sum;
            grid.write(sum, cell);
        }

        static float4 worldAt(float3 q, texture3d<float, access::sample> grid) {
            return grid.sample(worldSampler, q / worldReach * 0.5 + 0.5);
        }

        // How far a particle roams on the unit way `way`, by its own number and the side.
        static float worldLimit(float3 way, float own, constant float4 *world, float inner) {
            float facing = 0.5 + 0.5 * dot(way, world[0].xyz);
            float leaned = mix(1.0, facing * facing, world[0].w);
            return inner + max(world[1].x - inner, 0.0) * leaned * (0.25 + 0.75 * own);
        }

        kernel void worldParticles(device float4 *positions [[buffer(0)]],
                                   device float4 *velocities [[buffer(1)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   constant Orb *orbs [[buffer(3)]],
                                   device float4 *previous [[buffer(4)]],
                                   device half4 *lights [[buffer(5)]],
                                   constant Shock *shocks [[buffer(6)]],
                                   constant float4 *world [[buffer(\(lanesIndex))]],
                                   device atomic_int *adds [[buffer(\(addsIndex))]],
                                   texture3d<float, access::sample> atlas [[texture(0)]],
                                   texture3d<float, access::sample> field [[texture(1)]],
                                   texture3d<float, access::sample> grid
                                       [[texture(\(gridTextureIndex))]],
                                   const device uint *identities
                                       [[buffer(\(ParticleSort.identitiesIndex))]],
                                   uint id [[thread_position_in_grid]]) {
            id = turnsAt(id, u);
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            if (!worldTakes(identity, positions, velocities, lights, id, u)) return;
            float4 stored = positions[id];
            float3 p = stored.xyz;
            float3 v = velocities[id].xyz;
            float dt = u.motion.x;
            if (dt > 0.0) previous[id] = stored;
            float3 q = canvasIn(p, u);
            float r = length(q);
            float3 way = q / max(r, 1e-4);
            float number = stored.w;
            float one = fract(number * 7411.0);
            float two = fract(number * 1931.0);
            float edge = \(border) * u.grid.z;
            float out = smoothstep(edge, u.grid.z, r);

            // The outer flock round it: its density, its mean way and where it thickens.
            float4 here = worldAt(q, grid);
            float step = 2.0 * worldReach / float(worldCells);
            float3 slope = float3(
                worldAt(q + float3(step, 0, 0), grid).a - worldAt(q - float3(step, 0, 0), grid).a,
                worldAt(q + float3(0, step, 0), grid).a - worldAt(q - float3(0, step, 0), grid).a,
                worldAt(q + float3(0, 0, step), grid).a - worldAt(q - float3(0, 0, step), grid).a)
                / (2.0 * step);
            float density = here.a;
            float3 mean = here.rgb / max(density, 1e-3);
            float settle = world[1].y;
            float crowd = (settle - density) / max(settle, density);
            float3 a = saturate(3.0 * density) * (0.6 + 1.2 * one) * (mean - v);
            a += (crowd > 0.0 ? 1.0 : 2.5) * world[1].z * crowd * slope / (density + 0.5);
            // A large slow flow, felt unevenly, so they draw out in streams.
            float cruise = world[1].w * (0.4 + 1.2 * two);
            a += (0.5 + 0.8 * two) * (cruise * flowAt(p, u.motion.w, 1.7) - v)
                * (1.0 - 0.7 * smoothstep(cruise, 4.0 * cruise + 0.1, length(v)));
            a *= out;

            // Inside the border it still goes with the body near it.
            if (out < 1.0) {
                float4 near = densityAt(p, atlas, u);
                a += (1.0 - out) * 0.5 * (near.rgb / max(near.a, 1e-3) - v)
                    * (1.0 - float(lights[id].a));
            }

            // Out: pushed on while the hit lasts. Home by turns, those past the share now, and all
            // of them as the world closes; past its own limit, back.
            float turn = fract(u.motion.w / (24.0 + 30.0 * one) + two);
            float home = max(smoothstep(0.62, 0.7, turn) * (1.0 - smoothstep(0.96, 1.0, turn)),
                             smoothstep(u.world.y, u.world.y + 0.05, worldOwn(identity)));
            home = max(home, 1.0 - world[2].w) * out;
            float limit = worldLimit(way, one, world, u.grid.z);
            float outward = dot(v, way);
            float lit = float(lights[id].a);
            a += lit * (1.0 - out) * 5.0 * u.reach.x * (0.4 + two) * way;
            a -= home * (0.5 * outward + 0.3 + 0.2 * two) * way;
            a -= (0.5 * max(r - limit, 0.0)
                  + smoothstep(0.7 * limit, limit, r) * 0.6 * max(outward, 0.0)) * way;

            // What of the music travels this far.
            float hit = 0.0;
            a += 0.6 * shockPush(p, identity, shocks, hit) + 0.5 * wavePush(p, u).xyz;
            float glow = waveGlow(p, u);
            float struck = max(float(lights[id].a) * u.hits.x, saturate(hit));

            v += a * dt;
            float speed = length(v);
            v *= min(speed, 9.0) / max(speed, 1e-4);
            p += v * (dt - u.dense.z);
            float3 inWorld = canvasIn(p, u);
            float far = length(inWorld);
            if (far > gridEdge * worldReach) {
                p = canvasOut(inWorld / far * gridEdge * worldReach, u);
                v -= max(dot(v, inWorld / far), 0.0) * inWorld / far;
            }
            positions[id] = float4(p, number);
            // The heat of its color reads the body's density: as in the body's thin parts.
            velocities[id] = float4(v, 0.6 * u.steer.z);

            // To one of the cells round it, by its nearness to each, drawn anew each step: counted
            // whole in its own, the flocks took straight edges along the cells.
            uint draw = hash(identity ^ hash(as_type<uint>(world[2].x)));
            float3 spread = float3(draw & 1023u, (draw >> 10u) & 1023u, (draw >> 20u) & 1023u)
                * (1.0 / 1024.0);
            float3 cell = floor((canvasIn(p, u) / worldReach * 0.5 + 0.5) * float(worldCells)
                                - 0.5 + spread);
            uint3 inCell = uint3(clamp(cell, 0.0, float(worldCells - 1)));
            uint to = ((inCell.z * uint(worldCells) + inCell.y) * uint(worldCells) + inCell.x) * 4u;
            float4 add = float4(v, 1.0) * world[2].z * worldScale
                * smoothstep(0.9 * edge, u.grid.z, far);
            for (uint value = 0; value < 4u; value++) {
                atomic_fetch_add_explicit(&adds[to + value], int(rint(add[value])),
                                          memory_order_relaxed);
            }

            float depth = (u.viewProjection * float4(p, 1.0)).w;
            float3 light = particleLight(positions[id], velocities[id], depth, u,
                                         orbHue(p, u, orbs));
            float brightest = max(light.r, max(light.g, light.b));
            light = washed(light, saturate(u.flock.w * struck + 0.25 * glow), u.tint.x,
                           float3(brightest), false)
                * (1.0 + u.hits.z * struck + glow);
            // Brighter one by one than in the body, whose crowd adds up; dark close to the eye,
            // where one would cross the frame in a stroke.
            light *= mix(1.0, \(gain), out) * smoothstep(0.35, 1.1, depth);
            lights[id] = half4(half3(light), half(struck));
        }

        """

    static let gain: Float = 4.5
}

extension FlockRenderer {
    /// Whether a step of the uniforms `u` has a world past the old edge.
    static func hasWorld(_ u: FlockUniforms) -> Bool { u.world.x > 0 }

    /// The world's lane from the direction, none with the director off, or without its kernels, the
    /// list's or its grid, or with the steer's kernel held to one over the whole flock: x its
    /// weight, y the share that may be out now, zw unused.
    func encodeWorldLane(_ uniforms: inout FlockUniforms) {
        guard let world = direction?.largerWorld, world.weight > 0,
            pipelines.optional[.worldSettle] != nil, pipelines.optional[.worldParticles] != nil,
            pipelines.optional[.packFlock] != nil, pipelines.optional[.clearPacked] != nil,
            steerKernel == nil, pipelines.plainPacked != nil, largerWorld.make()
        else { return largerWorld.rest() }
        uniforms.world = SIMD4(world.weight, world.share, 0, 0)
    }

    /// Steps the outer world on the steer's encoder, after the list of the flock and before the
    /// steer, which leaves its particles alone.
    func encodeWorld(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard Self.hasWorld(steering), steering.motion.x > 0, let world = direction?.largerWorld,
            let settle = pipelines.optional[.worldSettle]
        else { return }
        largerWorld.encode(encoder, world, steering, settle: settle) {
            encodePass(.worldParticles, $0, threads: HalfSteer.partThreads(steering))
        }
        encodeFlybyWorld(encoder, steering)
    }
}
