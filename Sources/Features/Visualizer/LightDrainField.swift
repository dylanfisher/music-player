import Choreography
import Metal
import simd

/// The light a hard kick takes from the body, cell by cell (`LightDrain`, ADR 0607): a small grid
/// of its own in which the cells near the kick, and a few dense ones round it, lose their light
/// and each passes its loss on to the dense cells beside it, after a wait of its own and less
/// each time, and a pass over the flock's lights that takes it. A drop's strobe (`DropVerbs`)
/// darkens it the same way. Both run only while some cell is dark, the pass before the hit's
/// flash, which so keeps its peak. Light only: it moves nothing.
final class LightDrainField {
    /// The cells a side, each two of the flock's grid.
    static let cells = 32
    /// The seconds after a kick that some cell may still be dark.
    static let life: Float = 1.1
    /// What a kick's dark and a strobe's are: the share of the dense cells that start it, the
    /// seconds a cell takes to be lit again by 1/e, the power of the time it does so by, and the
    /// loss it starts with. A strobe's starts at fewer places, runs further, and holds and then
    /// is back at once, before the next flash.
    private static let kick = SIMD4<Float>(0.035, 0.2, 1, 1)
    private static let strobe = SIMD4<Float>(0.006, 0.12, 2, 2.6)
    /// The share of its loss a cell passes on where the body is thin, a kick's and a strobe's.
    private static let thin = (kick: Float(0.5), strobe: Float(0.8))
    private var passes = thin.kick
    /// The slots, free of everything the steer's encoder binds.
    static let lanesIndex = 8
    static let (atlasIndex, beforeIndex, afterIndex) = (20, 21, 22)

    private var states: [MTLTexture] = []
    private var latest = 0
    private var since = Float.infinity
    /// Which kick's dark runs, from 1 on.
    private var count: UInt32 = 0
    /// What the dark that runs is, and the one before it.
    private var (now, last) = (kick, kick)

    /// Whether a step of `dt` with a drain of `size` runs.
    private func isRunning(_ size: Float) -> Bool { size > 0 || since < Self.life }

    /// Steps the grid on the steer's `encoder` and takes the light, `kick` the place of a kick
    /// and how much it drains, 0 for none, and `strobe` a strobe's, which comes first, its place
    /// in body radii; `whole` is the whole step's uniforms and `steering` a part's, bound at the
    /// end.
    func encode(
        _ encoder: MTLComputeCommandEncoder, _ renderer: FlockRenderer, atlas: MTLTexture,
        steering: FlockUniforms, whole: FlockUniforms, kick: SIMD4<Float>, strobe: SIMD4<Float>
    ) {
        let isStrobe = strobe.w > 0
        let size = isStrobe ? strobe.w : kick.w
        guard isRunning(size), whole.motion.x > 0,
            let field = renderer.pipelines.optional[.drainField],
            renderer.pipelines.optional[.drainParticles] != nil, make(atlas.device)
        else { return }
        let isClear = since >= Self.life
        since = size > 0 ? 0 : since + whole.motion.x
        let (own, reach) = (isStrobe ? Self.strobe : Self.kick, whole.reach.x)
        if size > 0 {
            (count, now, last) = (count % 2048 + 1, own, now)
            passes = isStrobe ? Self.thin.strobe : Self.thin.kick
        }
        let lanes = [
            (isStrobe ? strobe * SIMD4(reach, reach, reach, 1) : kick) * SIMD4(1, 1, 1, own.w),
            SIMD4(isClear ? 1 : 0, Float(count), passes, 0), now, last,
        ]
        FlockRenderer.bind(whole, encoder)
        lanes.withUnsafeBytes {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: Self.lanesIndex)
        }
        encoder.setTexture(atlas, index: Self.atlasIndex)
        encoder.setTexture(states[latest], index: Self.beforeIndex)
        encoder.setTexture(states[1 - latest], index: Self.afterIndex)
        encoder.setComputePipelineState(field)
        encoder.dispatchThreadgroups(
            MTLSize(width: Self.cells / 8, height: Self.cells / 8, depth: Self.cells / 4),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 4))
        latest = 1 - latest
        FlockRenderer.bind(steering, encoder)
        encoder.setTexture(states[latest], index: Self.beforeIndex)
        renderer.encodePass(
            .drainParticles, encoder,
            threads: steering.dense.w > 0 ? PackedFlock.threads(share: 1, of: steering) : nil)
    }

    private func make(_ device: MTLDevice) -> Bool {
        guard states.isEmpty else { return true }
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = FlockRenderer.pixelFormat
        (descriptor.width, descriptor.height, descriptor.depth) = (
            Self.cells, Self.cells, Self.cells
        )
        descriptor.storageMode = .private
        descriptor.usage = [.shaderRead, .shaderWrite]
        guard let first = device.makeTexture(descriptor: descriptor),
            let second = device.makeTexture(descriptor: descriptor)
        else { return false }
        states = [first, second]
        return true
    }

    static let source = """
        // The light that drains (`LightDrainField`, ADR 0607). The seconds a cell takes to pass its
        // loss to the next and to go dark.
        constant float drainCrossing = 0.016;
        constant float drainFalls = 0.03;
        // The least loss passed on, and the most of its light a particle gives up.
        constant float drainLeast = 0.1;
        constant float drainMost = 0.92;
        // The loss from which a cell gives up the most, so a dark patch is dark through and its edge
        // soft.
        constant float drainWhole = 0.55;

        // One thread a cell: x the loss that reached it, y the seconds since, z the light it lacks
        // now, w the kick it came of. A cell takes the most of what the cells round it pass on, each
        // after a wait of its own, once a kick, so no dark runs round and back; a dense one passes
        // most of it on and a thin one half, so it runs along the body's masses and dies in the
        // gaps.
        kernel void drainField(texture2d<float, access::read> atlas [[texture(\(atlasIndex))]],
                               texture3d<float, access::read> before [[texture(\(beforeIndex))]],
                               texture3d<float, access::write> after [[texture(\(afterIndex))]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant float4 *lanes [[buffer(\(lanesIndex))]],
                               uint3 at [[thread_position_in_grid]]) {
            int columns = int(u.grid.y);
            int cells = int(u.grid.x);
            int3 cell = int3(at);
            float density = 0.0;
            for (int corner = 0; corner < 8; corner++) {
                int3 fine = 2 * cell + int3(corner & 1, corner >> 1 & 1, corner >> 2);
                fine = clamp(int3(round(float3(fine) + u.gridShift.xyz)), int3(0), int3(cells - 1));
                density += atlas.read(uint2(fine.z % columns * cells + fine.x,
                                            fine.z / columns * cells + fine.y)).a;
            }
            float crowd = 0.125 * density / max(u.hits.w, 1e-3);
            float dt = u.motion.x;
            bool clear = lanes[1].x > 0.5;
            float4 here = clear ? float4(0.0, 9.0, 0.0, 0.0) : before.read(at);
            here.y = min(here.y + dt, 9.0);
            float kick = lanes[1].y;
            if (here.w != kick) {
                float taken = 0.0;
                float fresh = 0.0;
                uint index = at.x + \(cells)u * (at.y + \(cells)u * at.z);
                for (uint way = 0; way < 27u && !clear && crowd > 0.15; way++) {
                    int3 step = int3(int(way % 3u), int(way / 3u % 3u), int(way / 9u)) - 1;
                    int3 from = cell + step;
                    if (way == 13u || any(from < 0) || any(from >= \(cells))) continue;
                    float4 there = before.read(uint3(from));
                    if (there.x < drainLeast || there.w != kick) continue;
                    uint roll = hash((index * 32u + way) ^ hash(uint(there.x * 4096.0)));
                    float wait = drainCrossing * length(float3(step))
                        * (0.6 + 1.1 * float(roll & 1023u) * (1.0 / 1023.0));
                    float reached = there.y + dt - wait;
                    if (reached < 0.0) continue;
                    float given = there.x * mix(lanes[1].z, 0.92, saturate(crowd))
                        * (0.8 + 0.2 * float(roll >> 10 & 1023u) * (1.0 / 1023.0));
                    if (given > taken) {
                        taken = given;
                        fresh = min(reached, dt);
                    }
                }
                if (lanes[0].w > 0.0 && crowd > 0.15) {
                    float3 p = canvasOut(((float3(cell) + 0.5) / \(cells).0 * 2.0 - 1.0) * u.grid.z, u);
                    uint own = hash(index ^ hash(uint(lanes[1].y)));
                    float away = length(p - lanes[0].xyz) / (0.4 * u.reach.x)
                        * (0.7 + 0.6 * float(own & 1023u) * (1.0 / 1023.0));
                    float struck = lanes[0].w * exp(-away * away);
                    // A few of the body's dense cells further off go with it, so the dark also
                    // starts where the body is, when the kick lands in a gap of it.
                    float seed = exp(-0.07 * away * away) * smoothstep(0.4, 1.2, crowd);
                    if (float(own >> 10 & 4095u) * (1.0 / 4096.0) < lanes[2].x * seed)
                        struck = max(struck, lanes[0].w * (0.6 + 0.4 * float(own >> 22) * (1.0 / 1023.0)));
                    if (struck > max(taken, drainLeast)) {
                        taken = struck;
                        fresh = 0.0;
                    }
                }
                if (taken > drainLeast) here = float4(taken, fresh, 0.0, kick);
            }
            float4 lasts = here.w == kick ? lanes[2] : lanes[3];
            here.z = here.x * smoothstep(0.0, drainFalls, here.y)
                * exp(-pow(max(here.y - drainFalls, 0.0) / lasts.y, lasts.z));
            after.write(here, at);
        }

        // Takes it from the light the steer gave each particle in its turn, read at a place moved
        // by a smooth noise, so no cell shows its edges.
        kernel void drainParticles(const device float4 *positions [[buffer(0)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   device half4 *lights [[buffer(5)]],
                                   const device uint *packed [[buffer(\(PackedFlock.index))]],
                                   texture3d<float, access::sample> field
                                       [[texture(\(beforeIndex))]],
                                   uint index [[thread_position_in_grid]]) {
            uint drawn = uint(u.grid.w);
            uint id = u.dense.w > 0.0 ? listedAt(index, packed, drawn) : index;
            if (id >= drawn) return;
            float3 at = cellOf(positions[id].xyz, u);
            at += 0.9 * sin(at.yzx * 0.8 + 1.3 * sin(at.zxy * 0.55) + float3(0.0, 1.7, 4.1));
            float dark = field.sample(gridSampler, (at + 0.5) / u.grid.x).z;
            if (dark > 0.004) lights[id].rgb *= half(1.0 - drainMost * smoothstep(0.0, drainWhole, dark));
        }

        """
}
