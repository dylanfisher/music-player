import Choreography
import Metal
import simd

/// Where a chain's dense pockets are (ADR 0540, `Detonation`): as a pocket starts to gather, a
/// kernel over the density grid finds the best cell for it, one denser than its surroundings, off
/// the pockets before it and a hop from the last, by a lot of its own, so a chain wanders, and
/// likelier on the eye's side of the body, where a blast isn't hidden behind it. The cell stays on
/// the GPU, where the next pass reads it in the same step. It runs only in the step a pocket is
/// asked for.
final class DensePockets {
    /// The buffers of the cells found, and of what the kernel is asked.
    static let index = 27
    static let findIndex = 26
    static let eyeIndex = 28
    static let atlasIndex = 3
    /// The best cell of each of `Detonation.places`, as its rank and index, 0 for none.
    let places: MTLBuffer
    private var pipelines: FlockOptionalPipelines

    init(device: MTLDevice, pipelines: FlockOptionalPipelines) throws {
        guard
            let places = device.makeBuffer(
                length: Detonation.places * MemoryLayout<UInt32>.stride,
                options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the pockets.") }
        (self.places, self.pipelines) = (places, pipelines)
    }

    /// Finds with `pipelines`' kernel from now on.
    func use(_ pipelines: FlockOptionalPipelines) { self.pipelines = pipelines }

    /// Finds `find` over the density `atlas` on the steer's encoder, its uniforms bound.
    func encode(
        _ encoder: MTLComputeCommandEncoder, _ find: Detonation.Find, atlas: MTLTexture,
        toEye: SIMD3<Float>,
        overAtlas: (MTLComputeCommandEncoder) -> Void
    ) {
        guard let kernel = pipelines[.findPocket] else { return }
        // No step before this one still reads it: `places` is more than twice a chain's.
        places.contents().storeBytes(
            of: 0, toByteOffset: find.place * MemoryLayout<UInt32>.stride, as: UInt32.self)
        let asked =
            [UInt32(find.place), UInt32(find.earlier.count), find.seed]
            + find.earlier.map { UInt32($0) }
        encoder.setComputePipelineState(kernel)
        encoder.setTexture(atlas, index: Self.atlasIndex)
        encoder.setBuffer(places, offset: 0, index: Self.index)
        encoder.setBytes(asked, length: asked.count * 4, index: Self.findIndex)
        var toEye = toEye
        encoder.setBytes(&toEye, length: MemoryLayout<SIMD3<Float>>.size, index: Self.eyeIndex)
        overAtlas(encoder)
    }

    /// The middle of the cell found for `place`, in the flock's own space, nil for none, for the
    /// tests and stills.
    func middle(_ place: Int) -> SIMD3<Float>? {
        let found = places.contents().load(fromByteOffset: place * 4, as: UInt32.self)
        guard found > 0 else { return nil }
        let (cells, index) = (FlockRenderer.gridCells, Int(found & 0x3FFFF))
        let cell = SIMD3(index % cells, index / cells % cells, index / (cells * cells))
        return ((SIMD3<Float>(cell) + 0.5) / Float(cells) * 2 - 1) * FlockSpace.gridHalfWidth
    }

    static let source = """
        // The middle of the cell `found`, in the flock's own space.
        static float3 pocketMiddle(uint found, constant FlockUniforms &u) {
            uint cells = uint(u.grid.x);
            uint index = found & 0x3FFFFu;
            float3 cell = float3(uint3(index % cells, index / cells % cells,
                                       index / (cells * cells)));
            return ((cell + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
        }

        kernel void findPocket(texture2d<float, access::read> atlas [[texture(\(atlasIndex))]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant uint *asked [[buffer(\(findIndex))]],
                               constant float3 &toEye [[buffer(\(eyeIndex))]],
                               device atomic_uint *places [[buffer(\(index))]],
                               uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            float reach = max(u.reach.x, 1e-3);
            float3 middle = ((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
            float3 off = (middle - canvasIn(u.thrown.xyz, u)) / reach;
            float out = length(off);
            if (out > 1.15) return;
            int3 at = int3(round(float3(cell) + u.gridShift.xyz));
            float near = densityIn(at, atlas, cells, columns);
            float far = 0.0;
            for (int axis = 0; axis < 3; axis++) {
                int3 way = int3(axis == 0, axis == 1, axis == 2);
                near += densityIn(at + way, atlas, cells, columns)
                    + densityIn(at - way, atlas, cells, columns);
                far += densityIn(at + 5 * way, atlas, cells, columns)
                    + densityIn(at - 5 * way, atlas, cells, columns);
            }
            near /= 7.0 * max(u.hits.w, 1e-3);
            far /= 6.0 * max(u.hits.w, 1e-3);
            if (near < 0.3) return;
            uint block = uint(cell.x / 5) + 13u * uint(cell.y / 5) + 169u * uint(cell.z / 5);
            float score = sqrt(min(near, 64.0)) * (0.5 + min(near / (far + 0.2), 3.0))
                * (0.25 + 0.75 * random01(block * 7919u + asked[2]))
                * (1.0 - smoothstep(0.75, 1.15, out))
                * (0.45 + 0.55 * smoothstep(-0.3, 0.4, dot(off, toEye)));
            uint earlier = asked[1];
            // The first is off the middle.
            if (earlier == 0u) score *= 0.2 + 0.8 * smoothstep(0.2, 0.5, out);
            for (uint index = 0u; index < earlier; index++) {
                uint found = atomic_load_explicit(&places[asked[3u + index]],
                                                  memory_order_relaxed);
                if (found == 0u) continue;
                float hop = length(middle - pocketMiddle(found, u)) / reach;
                score *= smoothstep(0.25, 0.55, hop);
                if (index == 0u) score *= 1.0 - 0.9 * smoothstep(0.65, 1.15, hop);
            }
            uint rank = uint(min(score * 256.0, 16383.0));
            if (rank == 0u) return;
            uint index = uint(cell.x) + uint(cells) * (uint(cell.y) + uint(cells) * uint(cell.z));
            atomic_fetch_max_explicit(&places[asked[0]], (rank << 18) | index,
                                      memory_order_relaxed);
        }

        """
}

/// The chain's push in Metal (ADR 0540): a pass after the steer that draws each pocket's
/// particles in toward it, then throws them out of it, each by its own strength and as far as a
/// noise of its side of the pocket lets it, so the front is ragged and a few fly out as shreds,
/// and then holds the hollow open while it closes slowly under the flock's own forces. What a
/// blast throws presses on the pocket gathering next to it. It moves no particle outside its
/// pockets, and runs only during a chain.
enum DetonationShaders {
    static let index = 26
    /// How fast a pocket draws in and its blast throws, at the most common strength, in pocket
    /// radii a second, and how fast a particle takes each, and the hollow's push, a second.
    static let gatherPace: Float = 6.5
    static let blastPace: Float = 12
    static let hollowPace: Float = 1.6
    static let gatherGrip: Float = 26
    static let blastGrip: Float = 40
    static let hollowGrip: Float = 7
    /// The share of the pocket's particles that are shreds, thrown this many times as fast.
    static let shreds: Float = 0.12
    static let shredPace: Float = 2.1

    /// Whether the pass runs for `frame`.
    static func runs(_ frame: Detonation.Frame) -> Bool {
        !frame.pockets.isEmpty || frame.find != nil
    }

    /// The pass's lanes for `frame`: how many pockets, then two for each: its force and radius,
    /// in body radii; its place among the cells found, and its seed. For the half of the flock
    /// that `u` steers over two steps, the force is the mean of theirs.
    static func lanes(_ frame: Detonation.Frame, _ u: FlockUniforms) -> [SIMD4<Float>] {
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        var lanes = [SIMD4(Float(frame.pockets.count), 0, 0, 0)]
        for pocket in frame.pockets {
            let (now, before) = (pocket.force, pocket.before)
            lanes.append(
                SIMD4(
                    now.gather + (before.gather - now.gather) * earlier,
                    now.blast + (before.blast - now.blast) * earlier,
                    now.hollow + (before.hollow - now.hollow) * earlier, pocket.radius))
            lanes.append(SIMD4(Float(pocket.place), pocket.seed, 0, 0))
        }
        return lanes
    }

    static let source = """
        \(DensePockets.source)
        // A step of the chain's forces on particle `identity`, at the place the steer moved it to.
        static void detonated(thread float3 &place, thread float3 &v, uint identity,
                              constant FlockUniforms &u, constant float4 *pockets,
                              const device uint *places) {
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            float3 change = float3(0.0);
            // How far out each may be thrown: a blast on the body's edge would else pile what
            // it throws on the bound, whose edge then shows as an arc.
            float3 off = canvasIn(place, u) - canvasIn(u.thrown.xyz, u);
            float limit = 0.75 + 0.6 * random01(identity * 13u + 5u);
            float room = 1.0 - smoothstep(limit - 0.2, limit + 0.2,
                                          length(off) / max(u.reach.x, 1e-3));
            uint count = uint(pockets[0].x);
            for (uint index = 0u; index < count; index++) {
                float4 force = pockets[1u + 2u * index];
                float4 drawn = pockets[2u + 2u * index];
                uint found = places[uint(drawn.x)];
                if (found == 0u) continue;
                float radius = force.w * max(u.reach.x, 1e-3);
                float3 away = place - canvasOut(pocketMiddle(found, u), u);
                float far = length(away) / radius;
                if (far > 3.0) continue;
                float3 out = away / max(far * radius, 1e-4);
                uint key = identity * 31u + uint(drawn.y) * 7919u;
                float own = random01(key);
                float turns = random01(key + 1u);
                // How far this side of the pocket reaches: broad lobes, and tongues on them.
                float phase = drawn.y * 0.37;
                float side = clamp(1.0 + 0.5 * organicWave(1.9 * out, 0.0, phase)
                                       + 0.35 * organicWave(5.7 * out, 1.0, phase + 3.0),
                                   0.3, 2.1);
                float reached = far / side;
                float along = dot(v + change, out);
                if (force.x > 0.0) {
                    float pull = smoothstep(0.15 + 0.3 * turns, 0.5 + 0.4 * turns, far)
                        * (1.0 - smoothstep(1.4, 2.3, reached));
                    float take = force.x * pull * (1.0 - exp(-\(gatherGrip) * dt));
                    float pace = -\(gatherPace) * radius * (0.3 + 1.1 * own);
                    change += take * min(pace - along, 0.0) * out;
                }
                if (force.y > 0.0) {
                    float inside = 1.0 - smoothstep(0.8, 1.7, reached);
                    float3 bent = organicWave3(2.4 * away / radius + phase, 0.0);
                    float3 way = normalize(out + 0.5 * bent + 1e-4);
                    float pace = \(blastPace) * room * radius * side * (0.25 + 1.3 * own * own)
                        * (turns < \(shreds) ? \(shredPace) : 1.0);
                    float take = force.y * inside * (1.0 - exp(-\(blastGrip) * dt));
                    change += take * max(pace - dot(v + change, way), 0.0) * way;
                }
                if (force.z > 0.0 && own > 0.1) {
                    float inside = 1.0 - smoothstep(0.7, 1.15, reached);
                    float take = force.z * inside * (1.0 - exp(-\(hollowGrip) * dt));
                    change += take * max(\(hollowPace) * radius * (0.4 + own) - along, 0.0) * out;
                }
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

extension FlockRenderer {
    /// The chain of detonations now: the director's, or by hand with it off.
    var detonation: Detonation.Frame { direction?.detonation ?? director.detonation.frame }
}
