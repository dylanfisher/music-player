import Choreography
import Metal
import simd

/// A body dividing in Metal (ADR 0509, `CellSplit`): a pass after the steer that pushes each
/// particle beside a cut away from it. A cut is the zero of a coordinate across the body bent
/// by three low waves, so it curves and the pieces are uneven; how far it has opened runs over
/// the body as a dissolve through a noise of place, so it parts here before there; and each
/// particle takes its own share of the push by its number, so a piece deforms as it leaves and
/// none moves as one. A particle heading back through an open cut has that part of its speed
/// bled, so the flock's own turning runs round each piece instead of through the cut. Each
/// piece then holds itself: its thin outskirts climb the density's slope as seen from about a
/// piece's size away (`SelfHeldField`), a wider look round once the pieces gather.
///
/// The particles the swimmers take next pass a cut toward the piece that goes as swimmers and
/// the others drift out of it, so that piece is made of them by the time they swim.
///
/// The lanes are the pass's own, not `FlockUniforms`', and it runs only while a body splits,
/// so no other frame carries any of it.
enum CellSplitShaders {
    /// The push beside a cut at amount 1, in u/s², and the share of it that reaches past the
    /// cut's width and carries the pieces apart.
    static let push: Float = 5
    static let carry: Float = 0.45
    /// The bleed of a speed back through a cut, a second.
    static let bleed: Float = 5
    /// The pull that sorts the particles of the pieces that go as swimmers, in u/s².
    static let sort: Float = 0.8
    /// How far the waves bend a cut, in body radii, and their ways' lengths in 1/radius.
    static let bend: Float = 0.62
    /// The place noise's cells a body radius, and how far one place opens before another.
    static let patch: Float = 1.7
    static let uneven: Float = 1.4
    /// How far the same noise moves a cut's edge, in body radii, so it is ragged close to.
    static let ragged: Float = 0.36
    /// How far round it a piece's particle sees its piece, in body radii, and once they gather.
    static let range: Float = 0.3
    static let gatherRange: Float = 1.2
    /// The least and the span of a particle's own share of the push.
    static let ownLeast: Float = 0.5
    static let ownSpan: Float = 1
    /// The amount under which the pass doesn't run.
    static let least: Float = 1e-3
    /// The pass's buffer, past the steer's own.
    static let index = 30

    /// The pass's lanes for the director's `frame`: the amount, the place noise's seed, the
    /// hold's level and the sorted share; then each cut's way and offset, its phases and how
    /// far it is open, and its parent (-1 for none), side, width and whether it dissolves.
    static func lanes(_ frame: CellSplit.Frame, reach: Float) -> [SIMD4<Float>] {
        let round = range + (gatherRange - range) * frame.gather
        var lanes = [
            SIMD4(
                frame.amount, frame.seed, SelfHeld.level(range: round * reach), frame.sorted)
        ]
        for index in 0..<CellSplit.mostCuts {
            guard index < frame.cuts.count else {
                lanes += [SIMD4(1, 0, 0, 0), .zero, SIMD4(-1, 0, 1, 0)]
                continue
            }
            let cut = frame.cuts[index]
            lanes += [
                SIMD4(cut.way, cut.offset), SIMD4(cut.phases, cut.open),
                SIMD4(Float(cut.parent), cut.side, cut.width, cut.dissolves ? 1 : 0),
            ]
        }
        return lanes
    }

    /// Whether the pass runs for the director's `frame`.
    static func runs(_ frame: CellSplit.Frame?) -> Bool {
        guard let frame else { return false }
        return frame.amount > least && frame.cuts.contains { $0.open > 0 }
    }

    static let source = """
        // How far `d`, in body radii from the body's centre, is past cut `cut`, toward its
        // smaller piece, and in `way` the way across the cut there.
        static float cutAcross(float3 d, constant float4 *cut, thread float3 &way) {
            constexpr float3 a = float3(1.3, 2.1, -0.9);
            constexpr float3 b = float3(-2.6, 0.8, 1.7);
            constexpr float3 c = float3(1.9, -2.4, 3.2);
            float3 wave = float3(dot(d, a), dot(d, b), dot(d, c)) + cut[1].xyz;
            float3 turn = cos(wave);
            constexpr float each = \(bend) / 3.0;
            float s = dot(d, cut[0].xyz) - cut[0].w
                + each * (sin(wave.x) + sin(wave.y) + sin(wave.z));
            float3 slope = cut[0].xyz + each * (turn.x * a + turn.y * b + turn.z * c);
            float steep = max(length(slope), 0.3);
            way = slope / steep;
            return s / steep;
        }

        // The pass: each particle but a swimmer, a step of the split's forces on it at the
        // place the steer moved it to.
        kernel void splitParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            constant float4 *split [[buffer(\(index))]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            texture3d<float, access::sample> holdField [[texture(8)]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            uint identity = identities[id];
            if (u.swim.x > 0.0 && swims(identity, u)) return;
            float4 stored = positions[id];
            float4 moving = velocities[id];
            float3 v = moving.xyz;
            float reach = max(u.reach.x, 1e-3);
            float3 d = (stored.xyz - u.thrown.xyz) / reach;
            float noise = saturate(0.5 + 2.0 * (partNoise(d * \(patch), uint(split[0].y)) - 0.5));
            float own = \(ownLeast) + \(ownSpan) * random01(identity * 31u + 5099u);
            bool leaves = random01((identity * 0x9E3779B9u) ^ \(Swimmers.salt)u) < split[0].w;
            float across[\(CellSplit.mostCuts)];
            float3 force = float3(0.0);
            float apart = 0.0;
            float loose = 0.0;
            for (uint index = 0; index < \(CellSplit.mostCuts)u; index++) {
                constant float4 *cut = split + 1u + 3u * index;
                across[index] = 0.0;
                if (cut[1].w <= 0.0) continue;
                float3 way;
                float s = cutAcross(d, cut, way) + \(ragged) * (noise - 0.5);
                across[index] = s;
                // Whole in the piece it divides, and none past that piece's own cut.
                float inside = 1.0;
                if (cut[2].x >= 0.0) {
                    inside = smoothstep(0.0, 0.15, cut[2].y * across[uint(cut[2].x)]);
                    if (inside <= 0.0) continue;
                }
                float open = inside
                    * saturate(cut[1].w * (1.0 + \(uneven)) - \(uneven) * noise);
                float width = cut[2].z * (0.4 + 0.6 * open);
                // Held short of where a fast `tanh` overflows.
                float x = clamp(s / width, -8.0, 8.0);
                float side = tanh(3.0 * x);
                float near = exp(-x * x);
                float sorting = 0.0;
                if (cut[2].w > 0.0) {
                    // A particle on the wrong side of the cut crosses it.
                    sorting = leaves ? 1.0 : -1.0;
                    if (sorting * side < 0.0) near *= 0.15;
                    loose = max(loose, open * smoothstep(0.0, 1.0, x));
                }
                force += open * own * \(push) * (near + \(carry) * exp(-abs(s) * 2.0)) * side * way;
                force += cut[1].w * inside * \(sort) * sorting
                    * (1.0 - smoothstep(0.0, 0.5, sorting * s)) * way;
                float back = min(dot(v, way) * side, 0.0) * side;
                force -= open * near * \(bleed) * back * way;
                apart = max(apart, open);
            }
            if (apart <= 0.0 && dot(force, force) <= 0.0) return;
            // Each piece's hold on itself, let go where a piece goes as swimmers.
            float3 cell = clamp(densityCellOf(stored.xyz, u), 0.0, u.grid.x - 1.0);
            float3 slope = holdField.sample(selfHeldSampler, (cell + 0.5) / u.grid.x,
                                            level(split[0].z)).rgb;
            float settle = u.steer.z;
            float thin = 1.0 - smoothstep(0.0, settle, moving.w);
            force += apart * (1.0 - loose) * own * selfHeldPullScale * u.motion.y * thin * slope
                / (length(slope) + selfHeldHalfSlope * settle / reach);
            float3 change = split[0].x * force * dt;
            velocities[id].xyz = v + change;
            positions[id] = float4(stored.xyz + change * dt, stored.w);
        }

        """
}

extension FlockRenderer {
    /// Whether the body splits on this step.
    var splitsBody: Bool { CellSplitShaders.runs(direction?.cellSplit) }

    /// The split's pass (`CellSplitShaders`), after the steer on its encoder.
    func encodeCellSplit(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard splitsBody, swarmGrid.hold.field != nil, let frame = direction?.cellSplit
        else { return }
        let lanes = CellSplitShaders.lanes(frame, reach: steering.reach.x)
        lanes.withUnsafeBytes {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: CellSplitShaders.index)
        }
        encoder.setComputePipelineState(pipelines.splitPipeline)
        dispatch(encoder, pipelines.splitPipeline)
    }
}
