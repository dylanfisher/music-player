import Choreography
import Log
import Metal
import simd

private let logger = moduleLogger()

/// A flock that holds itself (item 27, slice 2, `SelfHold`): the bound's spring and band give
/// way by Self-held's share, and a particle on the flock's outskirts climbs the density's slope
/// as the flock looks from Hold Range away. That slope is the density gradient's grid averaged
/// over a cube as wide as the range: a mip level of a copy of it (`SelfHeldField`), read once,
/// so the pull costs one more sample a particle and a copy and mip chain of a 64³ grid a step.
/// It points toward the nearest body of particles around a particle, not toward the centre, so
/// a lobe or a split part holds itself where it is.
enum SelfHeld {
    /// The pull on an empty cell's particle, times the top speed, falling to none at the
    /// settling density, where the flock's own cohesion and separation already balance.
    static let pull: Float = 3
    /// The slope, in the settling density a radius, the pull is half its strength at: a
    /// thinner slope, far from any body, pulls less.
    static let halfSlope: Float = 0.25
    /// The highest level the steer pass reads: 2 cells a side, a body's half at most.
    static let topLevel: Float = 5

    /// The level of the field that averages over `range` radii, a cell's width a level 0.
    static func level(range: Float) -> Float {
        let cell = 2 * FlockSpace.gridHalfWidth / Float(FlockRenderer.gridCells)
        return min(max(log2(max(range / cell, 1)), 0), topLevel)
    }

    /// The steer pass's lane for the director's `frame`: all 0 at a share of 0.
    static func uniform(_ frame: SelfHold.Frame?) -> SIMD4<Float> {
        guard let frame, frame.share > 0 else { return .zero }
        return SIMD4(frame.share, level(range: frame.range), 0, 0)
    }

    static let source = """
        constant float selfHeldPullScale = \(pull);
        constant float selfHeldHalfSlope = \(halfSlope);
        constexpr sampler selfHeldSampler(filter::linear, mip_filter::linear,
                                          address::clamp_to_edge);

        // The pull of the flock on a particle at `q` in a cell of `density`, toward where the
        // flock is densest Hold Range around it: whole in an empty cell, none at `settle`.
        static float3 selfHeldPull(float3 q, float density, float settle,
                                   texture3d<float, access::sample> hold,
                                   constant FlockUniforms &u) {
            float3 cell = clamp(densityCellOf(q, u), 0.0, u.grid.x - 1.0);
            float3 slope = hold.sample(selfHeldSampler, (cell + 0.5) / u.grid.x,
                                       level(u.selfHold.y)).rgb;
            float thin = 1.0 - smoothstep(0.0, settle, density);
            float halfway = selfHeldHalfSlope * settle / max(u.reach.x, 1e-3);
            return u.selfHold.x * selfHeldPullScale * u.motion.y * thin * slope
                / (length(slope) + halfway);
        }

        // One level of the field from the one over it, the mean of the eight cells under each:
        // a sample at their corner. Level 0 is the gradient's own cells, sampled at their
        // centres.
        kernel void holdLevel(texture3d<float, access::sample> above [[texture(0)]],
                              texture3d<float, access::write> level [[texture(1)]],
                              uint3 cell [[thread_position_in_grid]]) {
            uint side = level.get_width();
            if (any(cell >= side)) return;
            constexpr sampler corners(filter::linear, address::clamp_to_edge);
            level.write(above.sample(corners, (float3(cell) + 0.5) / float(side)), cell);
        }

        """
}

/// The density gradient's grid with its mip chain, the slope the flock holds itself by: copied
/// from the gradient pass's grid each step while Self-held is above 0, and made at the first.
final class SelfHeldField {
    private let device: MTLDevice
    private let kernel: MTLComputePipelineState?
    private(set) var field: MTLTexture?
    /// The field's levels the steer and the split read, each a texture of its own.
    private var levels: [MTLTexture] = []

    init(device: MTLDevice, kernel: MTLComputePipelineState?) {
        (self.device, self.kernel) = (device, kernel)
    }

    /// Copies `gradient` into the field's level 0 and averages it down its levels; false if
    /// the GPU couldn't make the field. By a kernel: `generateMipmaps` of a 3D texture took 0.8 ms
    /// on average on an M1 Max, and up to 5.3 (ADR 0536).
    func encode(from gradient: MTLTexture, on commands: MTLCommandBuffer) -> Bool {
        if field == nil {
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = .type3D
            descriptor.pixelFormat = gradient.pixelFormat
            descriptor.width = gradient.width
            descriptor.height = gradient.height
            descriptor.depth = gradient.depth
            descriptor.mipmapLevelCount = Int(SelfHeld.topLevel) + 1
            descriptor.storageMode = .private
            descriptor.usage = [.shaderRead, .shaderWrite]
            guard let made = device.makeTexture(descriptor: descriptor) else { return false }
            levels = (0..<made.mipmapLevelCount).compactMap {
                made.makeTextureView(
                    pixelFormat: made.pixelFormat, textureType: .type3D,
                    levels: $0..<$0 + 1,
                    slices: 0..<1)
            }
            guard levels.count == made.mipmapLevelCount else { return false }
            field = made
        }
        guard let kernel, let encoder = commands.makeComputeCommandEncoder() else { return false }
        encoder.setComputePipelineState(kernel)
        let group = MTLSize(width: 4, height: 4, depth: 4)
        var above = gradient
        for level in levels {
            encoder.setTexture(above, index: 0)
            encoder.setTexture(level, index: 1)
            let groups = (level.width + group.width - 1) / group.width
            encoder.dispatchThreadgroups(
                MTLSize(width: groups, height: groups, depth: groups), threadsPerThreadgroup: group)
            above = level
        }
        encoder.endEncoding()
        return true
    }
}

extension FlockRenderer {
    /// The grids made from the density's after its gradient: the travelling kick's fronts, the
    /// order a form spreads in (ADR 0639) and the field the flock, and the pieces of a split body
    /// (`CellSplitShaders`), hold themselves by.
    func encodeGridFields(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        encodeHitFronts(&uniforms, on: commands)
        encodeFormSpread(&uniforms, on: commands)
        guard uniforms.selfHold.x > 0 || splitsBody else { return }
        pass("self held", commands) { commands in
            if !swarmGrid.hold.encode(from: field, on: commands) {
                logger.error("the GPU couldn't hold the flock's hold field")
                director.note("the flock's hold off: the GPU couldn't make its field")
                uniforms.selfHold = .zero
            }
        }
    }
}
