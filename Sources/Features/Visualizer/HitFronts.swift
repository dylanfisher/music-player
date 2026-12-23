import Choreography
import Log
import Metal
import simd

private let logger = moduleLogger()

/// The travelling kick's fronts on the grid (ADR 0445): for each of `KickTravel`'s two slots,
/// each cell holds the distance in radii the front goes from the kick's entry to reach it,
/// through the cells, each step into a cell counting its length times the cell's cost: a cell
/// at the flock's settling density 1, a denser one down to `fastest`, a thinner one up to
/// `slowest`, an empty one `emptyCost`. So the front runs ahead along the form's dense parts,
/// lags in its thin ones, goes round a hole rather than across it, and reaches a stray particle
/// in the empty space last: no two kicks on two bodies, or two parts of one body, cross alike.
/// A kick's entry is the body's cell nearest the point its run aims at (`hitFrontEntry`): the
/// wave's centre for a kick at the core, a point well outside the body for one at the edge. The
/// body's cells are those with `bodyShare` round them: a stray particle past the edge is nearer
/// the aim than the edge is, and a front from it spends its time crossing the empty gap. From
/// it the distances relax a cell a pass (`hitFront`), a few passes a step, enough to keep ahead
/// of the front's speed, so the field is right where the front has reached, and the rest wait
/// at `KickTravel.reach`. The field is made only while a travelling kick runs, and costs
/// nothing otherwise.
final class HitFronts {
    /// The fronts' two compute pipelines, compiled with the rest in `FlockPipelines`, off the
    /// main actor. Metal compute pipeline states are immutable once created.
    struct Pipelines: @unchecked Sendable {
        let entry: MTLComputePipelineState
        let relax: MTLComputePipelineState

        init(device: MTLDevice, library: MTLLibrary) throws {
            entry = try device.makeComputePipelineState(
                function: try FlockRenderer.function("hitFrontEntry", in: library))
            relax = try device.makeComputePipelineState(
                function: try FlockRenderer.function("hitFront", in: library))
        }
    }

    /// How many times its length a step into an empty cell costs the front: a gap a few cells
    /// wide is crossed, a hole as wide as the form is gone round.
    static let emptyCost: Float = 4
    /// The cost of the densest and the thinnest occupied cells, against 1 at the settling
    /// density.
    static let fastest: Float = 0.5
    static let slowest: Float = 2
    /// The least mean density over a cell and its 26 neighbours, as a share of the settling
    /// density, for a kick to enter there, while any cell has it.
    static let bodyShare: Float = 0.25
    /// The most passes a step: at 60 frames a second, a front of up to about 27 radii a second,
    /// Hit Speed 3 at 175 BPM on the fastest look's pace.
    static let mostPasses = 10

    private let device: MTLDevice
    private let pipelines: Pipelines
    /// The field, two of them so a pass reads the last one's.
    private var fields: [MTLTexture] = []
    private var latest = 0
    /// Each slot's entry cell, as the rank of its place and its index (`hitFrontEntry`).
    private let found: MTLBuffer
    /// Whether the field holds nothing yet: its first pass starts both slots from nothing.
    private var isClear = true

    init(device: MTLDevice, pipelines: Pipelines) throws {
        self.device = device
        self.pipelines = pipelines
        guard
            let found = device.makeBuffer(
                length: 2 * MemoryLayout<UInt32>.size, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the fronts' entries.") }
        self.found = found
    }

    /// The pass's own values, as the kernels' `HitFrontStep` holds them.
    struct Step {
        /// Each slot's aim, the point its entry is the occupied cell nearest, w 1 for a slot to
        /// start from nothing at its entry in this pass, 2 from nothing at all, 0 to carry on.
        var ways: (SIMD4<Float>, SIMD4<Float>) = (.zero, .zero)
        /// x a cell's width in radii, y `emptyCost`, z `KickTravel.reach`, w `bodyShare`; the
        /// occupied cells' costs are `fastest` and `slowest`, in the kernel.
        var costs = SIMD4<Float>.zero
    }

    /// The field the steer pass reads, nil until made.
    var field: MTLTexture? { fields.isEmpty ? nil : fields[latest] }

    /// The passes a step of `dt` seconds needs for a front of `speed` radii a second, a cell a
    /// pass and one to spare.
    static func passes(speed: Float, dt: Float) -> Int {
        let cell = 2 * FlockSpace.gridHalfWidth / Float(FlockRenderer.gridCells)
        return min(Int((speed * dt / cell).rounded(.up)) + 1, mostPasses)
    }

    /// Steps the field on `commands` over `atlas`'s density: the slots in `seeds` start from
    /// the occupied cell nearest their aim, then `passes` passes relax both. False if the GPU
    /// couldn't hold the field or encode the passes.
    func encode(
        on commands: MTLCommandBuffer, uniforms: inout FlockUniforms, atlas: MTLTexture,
        seeds: [SIMD3<Float>?], passes: Int
    ) -> Bool {
        if fields.isEmpty {
            guard let first = FlockRenderer.gridTexture(device),
                let second = FlockRenderer.gridTexture(device)
            else { return false }
            fields = [first, second]
        }
        var step = Step()
        step.costs = SIMD4(
            2 * FlockSpace.gridHalfWidth / Float(FlockRenderer.gridCells), Self.emptyCost,
            KickTravel.reach, Self.bodyShare)
        // A starting slot's entry is found from nothing, cleared on the GPU in the order of
        // the steps, since a test encodes many steps before any runs.
        if seeds.contains(where: { $0 != nil }), let blit = commands.makeBlitCommandEncoder() {
            for (slot, aim) in seeds.enumerated() where aim != nil {
                blit.fill(
                    buffer: found, range: (slot * 4)..<(slot * 4 + 4), value: 0)
            }
            blit.endEncoding()
        }
        for (slot, aim) in seeds.enumerated() {
            guard let aim else { continue }
            let lane = SIMD4(aim, 1)
            if slot == 0 { step.ways.0 = lane } else { step.ways.1 = lane }
        }
        guard let encoder = commands.makeComputeCommandEncoder() else { return false }
        defer { encoder.endEncoding() }
        let cells = FlockRenderer.gridCells
        let group = MTLSize(width: 8, height: 8, depth: 4)
        let groups = MTLSize(
            width: cells / group.width, height: cells / group.height, depth: cells / group.depth)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        encoder.setBuffer(found, offset: 0, index: 2)
        encoder.setTexture(atlas, index: 2)
        let starts = step.ways.0.w > 0 || step.ways.1.w > 0 || isClear
        if step.ways.0.w > 0 || step.ways.1.w > 0 {
            encoder.setComputePipelineState(pipelines.entry)
            encoder.setBytes(&step, length: MemoryLayout<Step>.stride, index: 1)
            encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: group)
        }
        if isClear {
            if step.ways.0.w == 0 { step.ways.0.w = 2 }
            if step.ways.1.w == 0 { step.ways.1.w = 2 }
            isClear = false
        }
        encoder.setComputePipelineState(pipelines.relax)
        for pass in 0..<max(passes, starts ? 1 : 0) {
            if pass == 1 {
                step.ways.0.w = 0
                step.ways.1.w = 0
            }
            encoder.setBytes(&step, length: MemoryLayout<Step>.stride, index: 1)
            encoder.setTexture(fields[latest], index: 0)
            encoder.setTexture(fields[1 - latest], index: 1)
            encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: group)
            latest = 1 - latest
        }
        return true
    }

    static let source = """
        struct HitFrontStep {
            float4 ways[2];
            float4 costs;
        };

        // The cell index of `cell` in a grid of `cells` a side, as the entry's word holds it.
        static uint frontIndex(int3 cell, int cells) {
            return uint(cell.x + cells * (cell.y + cells * cell.z));
        }

        // A cell's center, in radii.
        static float3 frontCenter(int3 cell, constant FlockUniforms &u) {
            return ((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
        }

        // For each slot starting, the body's cell nearest its aim, or with no such cell the
        // occupied one: the most of whether it is the body's, its nearness's rank and its index,
        // as the lightning finds its densest cell (`swarmField`).
        kernel void hitFrontEntry(texture2d<float, access::read> atlas [[texture(2)]],
                                  constant FlockUniforms &u [[buffer(0)]],
                                  constant HitFrontStep &step [[buffer(1)]],
                                  device atomic_uint *found [[buffer(2)]],
                                  uint3 position [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int3 cell = int3(position);
            float density = densityIn(int3(round(float3(cell) + u.gridShift.xyz)), atlas, cells,
                                      int(u.grid.y));
            if (density < max(u.hits.w, 1e-3)) return;
            float around = 0.0;
            for (int z = -1; z <= 1; z++) {
                for (int y = -1; y <= 1; y++) {
                    for (int x = -1; x <= 1; x++) {
                        around += densityIn(
                            int3(round(float3(cell + int3(x, y, z)) + u.gridShift.xyz)), atlas,
                            cells, int(u.grid.y));
                    }
                }
            }
            uint body = around / 27.0 >= step.costs.w * u.steer.z ? 8192u : 0u;
            float3 center = frontCenter(cell, u);
            for (uint slot = 0; slot < 2u; slot++) {
                if (step.ways[slot].w != 1.0) continue;
                float away = length(center - step.ways[slot].xyz);
                uint rank = body + uint(saturate(1.0 - away / 8.0) * 8191.0);
                atomic_fetch_max_explicit(&found[slot], (rank << 18) | frontIndex(cell, cells),
                                          memory_order_relaxed);
            }
        }

        // One pass of the fronts' distances: a cell's is the least of its own and each of its
        // 26 neighbours' plus the step from it, the step's length times the cell's cost. A
        // slot whose way's w is 1 starts from nothing at its entry, 2 from nothing at all.
        kernel void hitFront(texture3d<float, access::read> before [[texture(0)]],
                             texture3d<float, access::write> after [[texture(1)]],
                             texture2d<float, access::read> atlas [[texture(2)]],
                             constant FlockUniforms &u [[buffer(0)]],
                             constant HitFrontStep &step [[buffer(1)]],
                             device uint *found [[buffer(2)]],
                             uint3 position [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int3 cell = int3(position);
            float reach = step.costs.z;
            float2 starts = float2(step.ways[0].w, step.ways[1].w);
            float2 here = before.read(position).xy;
            float density = densityIn(int3(round(float3(cell) + u.gridShift.xyz)), atlas, cells,
                                      int(u.grid.y));
            float cost = step.costs.x * (density >= max(u.hits.w, 1e-3)
                ? clamp(u.steer.z / density, \(fastest), \(slowest)) : step.costs.y);
            float2 best = min(here, reach);
            for (int z = -1; z <= 1; z++) {
                for (int y = -1; y <= 1; y++) {
                    for (int x = -1; x <= 1; x++) {
                        int3 next = cell + int3(x, y, z);
                        if (any(next < 0) || any(next >= cells) || (x == 0 && y == 0 && z == 0)) {
                            continue;
                        }
                        float2 there = before.read(uint3(next)).xy;
                        best = min(best, there + cost * length(float3(x, y, z)));
                    }
                }
            }
            for (uint slot = 0; slot < 2u; slot++) {
                if (starts[slot] == 0.0) continue;
                uint word = found[slot];
                bool entry = starts[slot] == 1.0 && word != 0u
                    && (word & 0x3FFFFu) == frontIndex(cell, cells);
                best[slot] = entry ? 0.0 : reach;
            }
            after.write(float4(best, 0.0, 0.0), position);
        }

        """
}

extension FlockRenderer {
    /// Steps the travelling kick's fronts while a travelling throw runs, after the density's
    /// grid; a failure to make the field is logged and the throw goes at once for the step.
    func encodeHitFronts(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        guard kickPush.travel.running, uniforms.kickTravel.x > 0 else { return }
        uniforms.kickFront = kickPush.travel.waveSlots(
            FlockWaveShaders.uniform(events.shapes.shocks))
        let seeds = kickPush.travel.seeds()
        let passes = HitFronts.passes(speed: kickPush.travel.speed, dt: uniforms.motion.x)
        pass("hit fronts", commands) { commands in
            if !swarmGrid.fronts.encode(
                on: commands, uniforms: &uniforms, atlas: atlas, seeds: seeds, passes: passes)
            {
                logger.error("the GPU couldn't hold the kick's fronts")
                director.note("the kick's travel off: the GPU couldn't hold its fronts")
                uniforms.kickTravel = .zero
                uniforms.kickRuns = .zero
                uniforms.kickFront = SIMD4(repeating: -1)
            }
        }
    }
}
