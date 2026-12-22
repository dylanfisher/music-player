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

        """
}

/// The density gradient's grid with its mip chain, the slope the flock holds itself by: copied
/// from the gradient pass's grid each step while Self-held is above 0, and made at the first.
final class SelfHeldField {
    private let device: MTLDevice
    private(set) var field: MTLTexture?

    init(device: MTLDevice) {
        self.device = device
    }

    /// Copies `gradient` into the field's level 0 and averages it down its levels; false if
    /// the GPU couldn't make the field or the blit.
    func encode(from gradient: MTLTexture, on commands: MTLCommandBuffer) -> Bool {
        if field == nil {
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = .type3D
            descriptor.pixelFormat = gradient.pixelFormat
            descriptor.width = gradient.width
            descriptor.height = gradient.height
            descriptor.depth = gradient.depth
            descriptor.mipmapLevelCount =
                Int.bitWidth - max(gradient.width, gradient.depth).leadingZeroBitCount
            descriptor.storageMode = .private
            descriptor.usage = .shaderRead
            field = device.makeTexture(descriptor: descriptor)
        }
        guard let field, let blit = commands.makeBlitCommandEncoder() else { return false }
        blit.copy(
            from: gradient, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(
                width: gradient.width, height: gradient.height,
                depth: gradient.depth),
            to: field, destinationSlice: 0, destinationLevel: 0,
            destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
        blit.generateMipmaps(for: field)
        blit.endEncoding()
        return true
    }
}

extension FlockRenderer {
    /// The grids made from the density's after its gradient: the travelling kick's fronts and
    /// the field the flock, and the pieces of a split body (`CellSplitShaders`), hold
    /// themselves by.
    func encodeGridFields(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        encodeHitFronts(&uniforms, on: commands)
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
