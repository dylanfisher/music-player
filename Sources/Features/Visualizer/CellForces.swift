import Choreography
import Metal

/// What the steer reads of the flow, the orbs and a hit's place, worked out once a grid cell
/// instead of once a particle (ADR 0510): the flow, the orbs' pull and the hue they give, and
/// where the snare's part and the stereo sides lie, each a function of the place alone that
/// turns over many cells. At 2M particles there are eight a cell. The swimmers read the same, and
/// the orbs' spin round their axes, whose three parts lie in the alphas (ADR 0586).
final class CellForces {
    /// The flow, the orbs' pull, their hue and the hits' place, 3D textures on the
    /// density grid's cells.
    private let fields: [MTLTexture]
    /// The swimmers' shapes and their axes, one texel a place's corner (`SwimmerShape`).
    private let shapes: [MTLTexture]

    init(_ device: MTLDevice) throws {
        fields = try (0..<4).map { _ in
            guard let made = FlockRenderer.gridTexture(device) else {
                throw VisualizerError(description: "The GPU couldn't hold the cells' forces.")
            }
            return made
        }
        shapes = try (0..<2).map { _ in
            guard let made = SwimmerShape.texture(device) else {
                throw VisualizerError(description: "The GPU couldn't hold the swimmers' shapes.")
            }
            return made
        }
    }

    /// The first of the textures' indices in the steer's kernels, and the rest after it.
    static let index = 9

    /// The textures as a kernel that reads them takes them.
    static let arguments = """
        texture3d<float, access::sample> cellFlow [[texture(\(index))]],
        texture3d<float, access::sample> cellPull [[texture(\(index + 1))]],
        texture3d<float, access::sample> cellHue [[texture(\(index + 2))]],
        texture3d<float, access::sample> cellHit [[texture(\(index + 3))]],
        """

    func bind(to encoder: MTLComputeCommandEncoder) {
        for (at, field) in fields.enumerated() {
            encoder.setTexture(field, index: Self.index + at)
        }
        for (at, shape) in shapes.enumerated() {
            encoder.setTexture(shape, index: SwimmerShape.textureIndex + at)
        }
    }

    static let source = """
        // The flow, the orbs' pull, their hue and the hits' place at the middle of
        // each cell of the density grid, as it lies this step.
        kernel void fillCellForces(texture3d<float, access::write> flow [[texture(\(index))]],
                                   texture3d<float, access::write> pull [[texture(\(index + 1))]],
                                   texture3d<float, access::write> hue [[texture(\(index + 2))]],
                                   texture3d<float, access::write> hit [[texture(\(index + 3))]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   constant Orb *orbs [[buffer(3)]],
                                   uint3 cell [[thread_position_in_grid]]) {
            float3 center = canvasOut(((float3(cell) - u.gridShift.xyz + 0.5) / u.grid.x * 2.0
                                       - 1.0) * u.grid.z, u);
            bool swum = u.swim.x > 0.0 && u.swimMusic.x > 0.0;
            float3 pulled = 0.0;
            float3 spun = 0.0;
            for (uint orb = 0; orb < uint(u.orbShape.z); orb++) {
                float3 one = orbAcceleration(center, orbs[orb], u);
                pulled += one;
                if (!swum) continue;
                float3 offset = center - orbs[orb].center.xyz;
                float3 round = cross(orbs[orb].axis.xyz, offset / max(length(offset), 1e-6));
                spun += dot(one, round) / max(dot(round, round), 1e-6) * round;
            }
            flow.write(float4(flowAt(center, u.motion.w, u.flock.y), spun.x), cell);
            pull.write(float4(pulled, spun.y), cell);
            if (swum || orbsHued(u) > 0u) {
                hue.write(float4(orbsHued(u) > 0u ? orbHue(center, u, orbs) : 0.0, spun.z), cell);
            }
            if (hitPlaced(u)) hit.write(float4(hitPlaceOf(center, u), 0.0, 0.0), cell);
        }

        """
}

extension FlockRenderer {
    /// Fills the steer's `cellForces` for `steering`, the steer's own uniforms.
    func encodeCellForces(_ steering: FlockUniforms, on commands: MTLCommandBuffer) {
        pass("cell forces", commands) { commands in
            guard let encoder = commands.makeComputeCommandEncoder() else { return }
            var steering = steering
            encoder.setBytes(&steering, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            setOrbs(encoder.setBytes, index: 3)
            cellForces.bind(to: encoder)
            encoder.setComputePipelineState(pipelines.cellForcesPipeline)
            let side = 4
            let groups = Self.gridCells / side
            encoder.dispatchThreadgroups(
                MTLSize(width: groups, height: groups, depth: groups),
                threadsPerThreadgroup: MTLSize(width: side, height: side, depth: side))
            encoder.endEncoding()
        }
    }
}
