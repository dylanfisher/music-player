import Choreography
import Metal

/// The flock split into its swimmers and its body, so each steps in a kernel run over its own
/// particles alone (ADR 0508). A SIMD group runs what any of its lanes runs, and the swimmers are
/// picked by hash, so with a tenth of the flock released almost every group ran both kernels
/// whole. A pass before the steer writes the particles' indices, the swimmers' from the front of
/// the list and the body's from its back; the order within either changes nothing, since a
/// particle's step reads only the grids and itself.
enum PackedFlock {
    static let index = 23
    /// The list's first words: the swimmers and the body's particles written so far.
    static let header = 2

    static func buffer(_ device: MTLDevice, capacity: Int) throws -> MTLBuffer {
        guard
            let made = device.makeBuffer(
                length: (header + capacity) * MemoryLayout<UInt32>.stride,
                options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the list of the flock.") }
        return made
    }

    /// The threads that cover a `share` of `count` particles picked by hash: its mean and eight
    /// standard deviations. The kernel stops at how many there are.
    static func threads(share: Float, of count: Int) -> Int {
        let (share, count) = (Double(min(max(share, 0), 1)), Double(count))
        return Int(min(count, share * count + 8 * (share * (1 - share) * count).squareRoot() + 1))
    }

    static let source = """
        kernel void clearPacked(device uint *packed [[buffer(\(index))]],
                                uint id [[thread_position_in_grid]]) {
            if (id < \(header)u) packed[id] = 0u;
        }

        // Each SIMD group takes its swimmers' and its body's places in the list at once.
        kernel void packFlock(device atomic_uint *counts [[buffer(\(index))]],
                              constant FlockUniforms &u [[buffer(2)]],
                              const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                              uint id [[thread_position_in_grid]]) {
            device uint *list = reinterpret_cast<device uint *>(counts) + \(header);
            uint drawn = uint(u.grid.w);
            bool held = id < drawn;
            bool swimmer = held && swims(identities[id], u);
            uint2 one = uint2(swimmer, held && !swimmer);
            uint2 before = uint2(simd_prefix_exclusive_sum(one.x), simd_prefix_exclusive_sum(one.y));
            uint2 all = uint2(simd_sum(one.x), simd_sum(one.y));
            uint2 base = 0u;
            if (simd_is_first()) {
                if (all.x > 0u)
                    base.x = atomic_fetch_add_explicit(&counts[0], all.x, memory_order_relaxed);
                if (all.y > 0u)
                    base.y = atomic_fetch_add_explicit(&counts[1], all.y, memory_order_relaxed);
            }
            base = simd_broadcast_first(base) + before;
            if (swimmer) list[base.x] = id;
            else if (held) list[drawn - 1u - base.y] = id;
        }

        """
}

extension FlockRenderer {
    /// The body's step on the steer's encoder, its buffers bound; when any swim, after the list.
    func encodeBodyStep(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        splat.finite.encode(encoder)
        encodePacked(encoder, steering)
        let held = steerKernel?(pipelines, steering).map { ($0, false) }
        let (kernel, isPacked) = held ?? pipelines.leanSteer(for: steering)
        encoder.setComputePipelineState(kernel)
        let share = 1 - steering.swim.x
        dispatch(
            encoder, kernel,
            threads: isPacked
                ? PackedFlock.threads(share: share, of: Int(steering.grid.w)) : nil)
    }

    private func encodePacked(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard steering.swim.x > 0 else { return }
        encoder.setBuffer(packed, offset: 0, index: PackedFlock.index)
        encoder.setComputePipelineState(pipelines.clearPackedPipeline)
        dispatch(encoder, pipelines.clearPackedPipeline, threads: PackedFlock.header)
        encoder.setComputePipelineState(pipelines.packPipeline)
        dispatch(encoder, pipelines.packPipeline)
    }
}
