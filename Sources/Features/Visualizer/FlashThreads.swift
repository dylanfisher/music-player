import Log
import Metal

private let logger = moduleLogger()

/// The flash's threads (`FlashField`, ADR 0537): a thin line along each arm of a chain, drawn from
/// particle to particle, so an arm is a thread however few particles a cell holds. Each cell the
/// flash reaches starts a piece of thread from the cell it came from, and for each of its joints
/// takes the particle nearest a place along the way. From then on the joint is that particle's own
/// place, which it writes each step, so the thread bends and travels with the flock and nothing is
/// moved for it. The lines are drawn at the end of the last pass, in its own encoder, over the
/// picture as it is shown: a pixel takes the brighter of the two, so a thread never adds to what it
/// crosses. Nothing here runs or is drawn but while a flash may be lit.
final class FlashThreads {
    /// The pieces of thread held at once, a power of two, the oldest given up for a new one, and
    /// the joints of each. A joint's number fits the bits a particle's flash has for it.
    static let arms = 4096
    static let joints = 3
    /// The buffer index the kernels take the threads at.
    static let index = 10
    /// The bit of `flashOrigin.w` that says the threads run.
    static let flag: Float = 4
    /// The buffer's length: `FlashThreads` in the shaders, whose arms and joints are 52 and 32
    /// bytes.
    static let cells = FlockRenderer.gridCells * FlockRenderer.gridCells * FlockRenderer.gridCells
    static let armBytes = 52
    static let jointBytes = 32
    static let length = 32 + cells * 4 + arms * (armBytes + joints * (jointBytes + 4))

    private let device: MTLDevice
    private let settle: MTLComputePipelineState?
    private(set) var buffer: MTLBuffer?
    /// Whether the last step ran a flash, so the frame draws its threads.
    var isLit = false

    init(device: MTLDevice, pipelines: FlockOptionalPipelines) {
        self.device = device
        settle = pipelines[.settleThreads]
    }

    /// Makes the threads' buffer the first time a flash runs; false if the GPU couldn't, or
    /// couldn't build their kernel, and the flash then goes without them.
    func make() -> Bool {
        guard settle != nil else { return false }
        if buffer == nil {
            buffer = device.makeBuffer(length: Self.length, options: .storageModePrivate)
        }
        return buffer != nil
    }

    /// On the steer's encoder, before the field's step: gives the joints the last step chose to
    /// their particles in `held`, or with `fresh`, a new flock's flashes, forgets every thread.
    func encode(_ encoder: MTLComputeCommandEncoder, held: MTLBuffer?, fresh: Bool) {
        guard let settle, let buffer else { return }
        var forget: UInt32 = 2
        encoder.setComputePipelineState(settle)
        encoder.setBuffer(buffer, offset: 0, index: Self.index)
        encoder.setBuffer(held, offset: 0, index: FlashField.heldIndex)
        encoder.setBytes(&forget, length: 4, index: Self.index + 1)
        let group = MTLSize(width: 64, height: 1, depth: 1)
        encoder.dispatchThreadgroups(
            MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: group)
        forget = fresh ? 1 : 0
        encoder.setBytes(&forget, length: 4, index: Self.index + 1)
        encoder.dispatchThreadgroups(
            MTLSize(width: Self.arms / 64, height: 1, depth: 1), threadsPerThreadgroup: group)
    }

    /// Draws the threads over the last pass's picture, on its encoder.
    func draw(
        _ encoder: MTLRenderCommandEncoder, _ uniforms: FlockUniforms,
        with pipeline: MTLRenderPipelineState?
    ) {
        guard isLit, let buffer, let pipeline else { return }
        var uniforms = uniforms
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.drawPrimitives(
            type: .triangleStrip, indirectBuffer: buffer, indirectBufferOffset: 16)
    }

    /// The lines' pipeline: a pixel keeps the brighter of the picture and the thread.
    static func pipeline(in library: MTLLibrary, device: MTLDevice) throws
        -> MTLRenderPipelineState
    {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = try FlockRenderer.function("threadVertex", in: library)
        descriptor.fragmentFunction = try FlockRenderer.function("threadFragment", in: library)
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = FlockRenderer.pixelFormat
        color.isBlendingEnabled = true
        color.rgbBlendOperation = .max
        color.alphaBlendOperation = .max
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// `pipeline`, or nil if this GPU can't build it, which leaves the threads out.
    static func built(in library: MTLLibrary, device: MTLDevice) -> MTLRenderPipelineState? {
        do { return try pipeline(in: library, device: device) } catch {
            logger.error("the flash's threads can't be drawn: \(error, privacy: .public)")
            return nil
        }
    }

    /// The buffer, its field's half and its particles', which `FlashField.source` calls.
    static let source = """
        constant uint threadArms = \(arms)u;
        constant uint threadJoints = \(joints)u;
        constant uint threadNone = 0xFFFFFFFFu;
        // An arm's joint in `key`: how far its particle was from its place in the high bits, and
        // the particle's identity in these low ones.
        constant uint threadIdentity = (1u << 22) - 1u;
        // `held`'s flag for a particle that is a joint, whose number is above its age.
        constant uint threadHeld = 1u << 31;

        // A piece of thread, from the cell `from` into the cell `cell`: `serial` its number from
        // 1, 0 for none, `parent` the serial of the piece it goes on from. `stage` 1 while its
        // particles are being chosen, 2 once they are. `light` is the flash there, `noted` for a
        // note's, `hue` how far along the chain its color has turned, and `strength` how bright
        // and wide it is drawn, less at each fork.
        struct ThreadArm {
            atomic_uint key[threadJoints];
            uint serial;
            uint parent;
            uint cell;
            uint from;
            uint stage;
            float age;
            float light;
            float strength;
            float hue;
            // Its own number, for what it does by chance: from its cell and its flash, as the
            // serials' order isn't the same from run to run.
            uint own;
        };
        struct ThreadJoint {
            // Its place, and 1 once its particle has written it.
            float4 place;
            float4 light;
        };
        struct FlashThreads {
            atomic_uint next;
            uint spare[3];
            // The draw's arguments, and the pieces to draw, joints by number.
            uint vertices;
            atomic_uint drawn;
            uint first;
            uint base;
            // The last arm of each cell, by serial, flagged on the step it starts.
            atomic_uint of[\(cells)];
            ThreadArm arms[threadArms];
            ThreadJoint joints[threadArms * threadJoints];
            uint shown[threadArms * threadJoints];
        };
        constant uint threadFresh = 1u << 31;

        static bool threadsRun(constant FlockUniforms &u) {
            return (uint(u.flashOrigin.w) & \(Int(flag))u) != 0u;
        }

        // The cell at `index` of the field reached by a flash of light `flash` from the cell
        // `from`, itself for the seed's middle.
        static void threadStarted(device FlashThreads &threads, uint index, uint from, float flash,
                                  float age, float seed, float steps) {
            uint serial = atomic_fetch_add_explicit(&threads.next, 1u, memory_order_relaxed)
                % (threadFresh - 1u) + 1u;
            device ThreadArm &arm = threads.arms[serial % threadArms];
            for (uint joint = 0; joint < threadJoints; joint++) {
                atomic_store_explicit(&arm.key[joint], threadNone, memory_order_relaxed);
            }
            arm.serial = serial;
            arm.parent = 0u;
            arm.cell = index;
            arm.from = from;
            arm.stage = 1u;
            arm.age = age;
            arm.light = seed >= \(FlashField.noteSeeds) ? -flash : flash;
            arm.strength = steps;
            arm.hue = 0.0;
            arm.own = hash(index ^ hash(uint(seed)));
            atomic_store_explicit(&threads.of[index], serial | threadFresh, memory_order_relaxed);
        }

        static float3 threadCell(uint index) {
            uint cells = \(FlockRenderer.gridCells)u;
            return float3(float(index % cells), float(index / cells % cells),
                          float(index / (cells * cells)));
        }

        // Where a chain passes through a cell, in cells: a place of its own in it, so no thread
        // runs along the grid.
        static float3 threadNode(uint index) {
            uint key = hash(index ^ 0x0460537u);
            float3 own = float3(uint3(key, key >> 10, key >> 20) & 1023u) * (1.0 / 1023.0);
            return threadCell(index) + 0.5 + 0.6 * (own - 0.5);
        }

        // A particle at `at`, in cells, offers itself for the joints of the thread that started
        // in its cell on this step.
        static void threadOffered(device FlashThreads &threads, float3 at, uint identity) {
            float cells = \(FlockRenderer.gridCells).0;
            if (any(at < 0.0) || any(at >= cells)) return;
            uint3 in = uint3(at);
            uint index = in.x + uint(cells) * (in.y + uint(cells) * in.z);
            uint of = atomic_load_explicit(&threads.of[index], memory_order_relaxed);
            if ((of & threadFresh) == 0u) return;
            device ThreadArm &arm = threads.arms[(of & ~threadFresh) % threadArms];
            float3 to = threadNode(index);
            float3 from = threadNode(arm.from);
            for (uint joint = 0; joint < threadJoints; joint++) {
                // From the cell's face to its own place, each a little off the straight line.
                float s = 0.5 + 0.5 * float(joint) / float(threadJoints - 1u);
                uint key = hash(index * threadJoints + joint);
                float3 kink = float3(uint3(key, key >> 10, key >> 20) & 1023u) * (1.0 / 1023.0);
                float3 place = mix(from, to, s) + (joint + 1u < threadJoints ? 0.25 : 0.0)
                    * (kink - 0.5);
                float away = length(at - place);
                uint rank = uint(min(away * 512.0, 1022.0)) << 22 | identity;
                atomic_fetch_min_explicit(&arm.key[joint], rank, memory_order_relaxed);
            }
        }

        // Whether `identity` is still the particle of the joint numbered `joint`. An arm lets its
        // particles go when its time is up, or they could catch no other flash.
        static bool threadHas(device FlashThreads &threads, uint joint, uint identity) {
            device ThreadArm &arm = threads.arms[joint / threadJoints];
            uint key = atomic_load_explicit(&arm.key[joint % threadJoints], memory_order_relaxed);
            return arm.serial != 0u && arm.stage == 2u && key != threadNone
                && (key & threadIdentity) == identity;
        }

        constant float threadLife = 0.7;
        // The weakest thread drawn, and the straight pieces a line between two joints is bent in.
        constant float threadLeast = 0.2;
        constant uint threadBends = 6u;
        // Gives the last step's new arms their particles, their joints packed to the front, and
        // takes every arm `dt` older.
        kernel void settleThreads(constant FlockUniforms &u [[buffer(2)]],
                                  device uint *held [[buffer(\(FlashField.heldIndex))]],
                                  device FlashThreads &threads [[buffer(\(index))]],
                                  constant uint &forget [[buffer(\(index + 1))]],
                                  uint id [[thread_position_in_grid]]) {
            if (forget == 2u) {
                if (id > 0u) return;
                threads.vertices = 2u * threadBends + 2u;
                atomic_store_explicit(&threads.drawn, 0u, memory_order_relaxed);
                threads.first = 0u;
                threads.base = 0u;
                return;
            }
            device ThreadArm &arm = threads.arms[id];
            if (forget != 0u || (uint(u.flashOrigin.w) & 1u) != 0u) {
                arm.serial = 0u;
                arm.stage = 0u;
                return;
            }
            if (arm.serial == 0u) return;
            if (arm.stage == 1u) {
                uint kept = 0u;
                for (uint joint = 0; joint < threadJoints; joint++) {
                    uint key = atomic_load_explicit(&arm.key[joint], memory_order_relaxed);
                    bool twice = false;
                    for (uint other = 0; other < kept; other++) {
                        uint had = atomic_load_explicit(&arm.key[other], memory_order_relaxed);
                        twice = twice || ((had ^ key) & threadIdentity) == 0u;
                    }
                    if (key == threadNone || twice) continue;
                    atomic_store_explicit(&arm.key[kept], key, memory_order_relaxed);
                    uint number = id * threadJoints + kept;
                    threads.joints[number].place = float4(0.0);
                    held[key & threadIdentity] = threadHeld | number << 13;
                    kept++;
                }
                for (uint joint = kept; joint < threadJoints; joint++) {
                    atomic_store_explicit(&arm.key[joint], threadNone, memory_order_relaxed);
                }
                // The steps from the seed came in the strength's place.
                float steps = arm.strength;
                bool noted = arm.light < 0.0;
                uint last = atomic_load_explicit(&threads.of[arm.from], memory_order_relaxed);
                uint of = last & ~threadFresh;
                device ThreadArm &before = threads.arms[of % threadArms];
                // An arm that started on the same step settles beside this one, so it is read only
                // for the seed's middle, and only for what settling doesn't change.
                bool beside = (last & threadFresh) != 0u;
                bool joined = arm.from != arm.cell && of != 0u && before.serial == of
                    && beside == (steps == 0.0);
                float roll = float(arm.own >> 8) * (1.0 / 16777216.0);
                // An arm that comes out of a cell with no particle to hold it is not drawn, nor
                // what goes on from it, or it would start in the dark.
                bool holds = joined && atomic_load_explicit(&before.key[0], memory_order_relaxed)
                    != threadNone;
                float strength = holds || steps == 0.0 ? 1.0 : 0.0;
                if (holds) {
                    arm.parent = of;
                    // One way on in a few keeps the thread's light; the rest are twigs.
                    if (steps > 0.0) {
                        strength = before.strength * (steps <= 1.0 ? 1.0 : roll < 0.45
                            ? (noted ? 0.93 : 0.97) : 0.5);
                    }
                }
                // Of a hit's seed a few cells are joined to its middle, or it is a knot. A note's
                // has few to join, and without them it is loose dashes.
                if (steps == 0.0 && arm.from != arm.cell && !noted && roll > 0.35) strength = 0.0;
                arm.strength = strength;
                arm.hue = steps / (steps + (noted ? 6.0 : 10.0));
                arm.stage = 2u;
            }
            arm.age += u.motion.x;
            if (arm.age > threadLife) arm.serial = 0u;
            if (arm.serial == 0u || arm.strength < threadLeast) return;
            for (uint joint = arm.parent == 0u ? 1u : 0u; joint < threadJoints; joint++) {
                if (atomic_load_explicit(&arm.key[joint], memory_order_relaxed) == threadNone) {
                    break;
                }
                uint at = atomic_fetch_add_explicit(&threads.drawn, 1u, memory_order_relaxed);
                threads.shown[at] = id * threadJoints + joint;
            }
        }

        // How bright a thread is `since` seconds after the front came by: a quick first firing,
        // and a smaller one behind it on some.
        static float threadFired(float since, uint number) {
            if (since < 0.0) return 0.0;
            float fired = exp(-since / 0.11);
            uint own = hash(number);
            float again = since - 0.2 - 0.1 * float(own >> 8 & 255u) * (1.0 / 255.0);
            if ((own & 3u) == 0u && again > 0.0) fired += 0.4 * exp(-again / 0.05);
            return fired;
        }

        """

    /// The lines' vertex and fragment, after the camera's.
    static let drawing = """
        struct ThreadPoint {
            float4 position [[position]];
            float3 color [[center_no_perspective]];
            // Pixels from the line's middle, and half its width.
            float aside [[center_no_perspective]];
            float half_width [[flat]];
        };

        // The joints of the arm numbered `arm`.
        static uint threadCount(const device FlashThreads &threads, uint arm) {
            uint count = 0u;
            while (count < threadJoints
                   && atomic_load_explicit(&threads.arms[arm].key[count],
                                           memory_order_relaxed) != threadNone) {
                count++;
            }
            return count;
        }

        // The joint before the one numbered `joint` on its thread, the last of the arm it goes on
        // from for an arm's first; `threadNone` for none.
        static uint threadBefore(const device FlashThreads &threads, uint joint) {
            if (joint % threadJoints > 0u) return joint - 1u;
            uint serial = threads.arms[joint / threadJoints].parent;
            uint parent = serial % threadArms;
            if (serial == 0u || threads.arms[parent].serial != serial) return threadNone;
            uint count = threadCount(threads, parent);
            return count > 0u ? parent * threadJoints + count - 1u : threadNone;
        }

        // The way a thread runs through the joint numbered `joint`: the same for the piece that
        // ends there and those that start there, so a fork leaves along its thread.
        static float3 threadWay(const device FlashThreads &threads, uint joint, float3 other) {
            uint before = threadBefore(threads, joint);
            float3 at = threads.joints[joint].place.xyz;
            float3 from = before == threadNone || threads.joints[before].place.w == 0.0
                ? other : threads.joints[before].place.xyz;
            uint own = joint % threadJoints;
            bool runsOn = own + 1u < threadCount(threads, joint / threadJoints);
            float3 to = runsOn && threads.joints[joint + 1u].place.w > 0.0
                ? threads.joints[joint + 1u].place.xyz : at;
            return to - from;
        }

        // A piece of a thread, from the joint before it, as a strip a pixel wider than the line on
        // each side, bent through both joints.
        vertex ThreadPoint threadVertex(const device FlashThreads &threads [[buffer(0)]],
                                        constant FlockUniforms &u [[buffer(2)]],
                                        uint corner [[vertex_id]], uint shown [[instance_id]]) {
            ThreadPoint out;
            out.position = float4(2.0, 2.0, 0.0, 1.0);
            out.color = float3(0.0);
            out.aside = 0.0;
            out.half_width = 0.0;
            uint id = threads.shown[shown];
            const device ThreadArm &arm = threads.arms[id / threadJoints];
            float4 to = threads.joints[id].place;
            uint back = threadBefore(threads, id);
            if (to.w == 0.0 || back == threadNone) return out;
            float4 from = threads.joints[back].place;
            if (from.w == 0.0) return out;
            // A thread the flow has pulled apart fades out, and a joint that jumped away, as a
            // particle made anew does, draws nothing.
            float cell = 2.0 * u.grid.z / u.grid.x;
            float3 span = to.xyz - from.xyz;
            float chord = length(span);
            // In the flock's own space, whose cells a wide canvas stretches (ADR 0538): the draws
            // keep the narrow library, where `canvasIn` is the place itself.
            float3 apart = span - u.wide[0].w * dot(span, u.wide[0].xyz) * u.wide[0].xyz;
            float whole = 1.0 - smoothstep(1.0, 1.7, length(apart) / cell);
            bool noted = arm.light < 0.0;
            float crossing = 1.0 / max(u.flash.y, 1e-3);
            float t = float(corner / 2u) * (1.0 / float(threadBends));
            float since = arm.age - crossing * (float(id % threadJoints) + t) / float(threadJoints);
            float level = noted
                ? saturate(4.0 * -arm.light) : u.flash.x * saturate(4.0 * arm.light);
            float fired = threadFired(since, arm.own) * whole * level;
            float3 m0 = threadWay(threads, back, 2.0 * from.xyz - to.xyz);
            float3 m1 = threadWay(threads, id, from.xyz);
            m0 *= 0.9 * chord / max(length(m0), 1e-6);
            m1 *= 0.9 * chord / max(length(m1), 1e-6);
            // Its bends, and a tremble that is nothing at the joints.
            uint own = hash(id % threadJoints ^ arm.own);
            float3 shake = float3(uint3(own, own >> 10, own >> 20) & 1023u) * (2.0 / 1023.0) - 1.0;
            float wave = sin(M_PI_F * t) * sin(3.0 * M_PI_F * t + shake.x * 3.0);
            float t2 = t * t;
            float t3 = t2 * t;
            float3 place = (2.0 * t3 - 3.0 * t2 + 1.0) * from.xyz + (t3 - 2.0 * t2 + t) * m0
                + (3.0 * t2 - 2.0 * t3) * to.xyz + (t3 - t2) * m1
                + 0.06 * chord * wave * shake;
            float3 way = (6.0 * t2 - 6.0 * t) * (from.xyz - to.xyz)
                + (3.0 * t2 - 4.0 * t + 1.0) * m0 + (3.0 * t2 - 2.0 * t) * m1;
            float4 a = u.viewProjection * float4(place, 1.0);
            float4 b = u.viewProjection * float4(place + 0.01 * way, 1.0);
            // The whole piece goes with an end by the eye, or its strip would tear.
            float nearest = min((u.viewProjection * float4(from.xyz, 1.0)).w,
                                (u.viewProjection * float4(to.xyz, 1.0)).w);
            if (whole <= 0.0 || nearest < 2.0 * nearW) return out;
            a.w = max(a.w, nearW);
            b.w = max(b.w, nearW);
            float2 size = u.view.xy / u.tone.z;
            float2 at = a.xy / a.w * 0.5 * size;
            float2 run = b.xy / b.w * 0.5 * size - at;
            float pixels = length(run);
            run = pixels > 1e-4 ? run / pixels : float2(1.0, 0.0);
            // As wide on any screen, thinner in the twigs.
            float half_width = size.y / 1080.0 * mix(0.35, 1.0, arm.strength);
            float reach = half_width + 0.5;
            float side = (corner & 1u) != 0u ? 1.0 : -1.0;
            at += side * reach * float2(-run.y, run.x);
            out.position = float4(at / (0.5 * size), 0.0, 1.0);
            out.aside = side * reach;
            out.half_width = half_width;
            float3 body = threads.joints[id].light.rgb;
            float bright = max(body.r, max(body.g, body.b));
            float3 hue = bright > 1e-4 ? saturated(body / bright) : float3(1.0);
            // White as it fires and at the seed, its own hue as it fades and along the arm.
            float turned = saturate(max(u.tint.x, arm.hue) * (1.2 - saturate(1.4 * fired)));
            float3 color = mix(float3(1.0), mix(float3(1.0), hue, 0.85), turned);
            // As bright as the screen shows, over what the picture keeps to.
            out.color = color * (min(1.4 * fired, 1.0) * mix(0.7, 1.0, arm.strength)
                                 * mix(1.0, u.tone.x, 0.6));
            return out;
        }

        fragment float4 threadFragment(ThreadPoint in [[stage_in]]) {
            float cover = saturate(in.half_width + 0.5 - abs(in.aside));
            return float4(in.color * min(cover, 2.0 * in.half_width), 1.0);
        }

        """
}
