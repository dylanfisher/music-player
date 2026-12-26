import Metal

/// What brings a lost particle back. A particle whose place is once not a number stays so: it
/// adds nothing to the density grid, draws nothing, and nothing steers it back. One step with one
/// such value in the uniforms, the kick's thump among them, does it to every particle, and the
/// picture is then black for good. So the splat, which reads every place, counts those that are
/// not finite, and when it found any, a pass before the steer puts them back where they were
/// before the step that lost them, at rest. The pass is dispatched by the count itself, so a
/// step that lost none runs no thread of it, and the steer's own code is untouched. The count
/// goes to the frame journal (ADR 0423), since each is some force's fault. Places are tested by
/// their bits: fast math takes `isfinite` as true.
final class FiniteFlock {
    /// The buffer's place in the splat.
    static let index = 25
    private static let groupThreads = 64

    private let pipeline: MTLComputePipelineState
    /// The pass's threadgroups, three words, x 0 while none is lost; then the particles lost
    /// since the flock was made.
    let lost: MTLBuffer
    /// What the last steps gave the shaders, for the journal to name a lost particle's cause.
    var steps = LostSteps()

    init(device: MTLDevice, pipeline: MTLComputePipelineState) throws {
        self.pipeline = pipeline
        let words: [UInt32] = [0, 1, 1, 0]
        guard
            let lost = device.makeBuffer(
                bytes: words, length: words.count * MemoryLayout<UInt32>.stride,
                options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't count the lost particles.") }
        self.lost = lost
    }

    /// How many times a particle was lost since the flock was made, as far as the GPU has got.
    var count: Int {
        Int(lost.contents().load(fromByteOffset: 3 * MemoryLayout<UInt32>.stride, as: UInt32.self))
    }

    /// Starts a splat's count over.
    func clear(_ blit: MTLBlitCommandEncoder) {
        blit.fill(buffer: lost, range: 0..<MemoryLayout<UInt32>.stride, value: 0)
    }

    /// The pass on the steer's encoder, its buffers bound, before the steer.
    func encode(_ encoder: MTLComputeCommandEncoder) {
        encoder.setComputePipelineState(pipeline)
        encoder.dispatchThreadgroups(
            indirectBuffer: lost, indirectBufferOffset: 0,
            threadsPerThreadgroup: MTLSize(width: Self.groupThreads, height: 1, depth: 1))
    }

    static let source = """
        static bool notFinite(float3 x) {
            return any((as_type<uint3>(x) & 0x7F800000u) == 0x7F800000u);
        }

        // Notes a particle the splat found lost, of `drawn`, and asks for the pass.
        static void noteLost(device atomic_uint *lost, uint drawn) {
            atomic_store_explicit(&lost[0], (drawn + \(groupThreads - 1)u) / \(groupThreads)u,
                                  memory_order_relaxed);
            atomic_fetch_add_explicit(&lost[3], 1u, memory_order_relaxed);
        }

        // A place in the body of a lost particle's own.
        static float3 mendedPlace(uint identity) {
            uint seed = identity * 11u;
            return 0.5 * inBall(random01(seed + 1u), random01(seed + 2u), random01(seed + 3u));
        }

        // Puts each lost particle back at its place before the step that lost it, at rest, or at
        // one of its own in the body if that is lost too. On a step that sorts, `previous` holds
        // another particle's place, which is in the body as well.
        kernel void mendParticles(device float4 *positions [[buffer(0)]],
                                  device float4 *velocities [[buffer(1)]],
                                  constant FlockUniforms &u [[buffer(2)]],
                                  const device float4 *previous [[buffer(4)]],
                                  const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                  uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w) || !notFinite(positions[id].xyz)) return;
            float3 before = previous[id].xyz;
            positions[id].xyz = notFinite(before) ? mendedPlace(identities[id]) : before;
            velocities[id] = 0.0;
        }

        """
}
