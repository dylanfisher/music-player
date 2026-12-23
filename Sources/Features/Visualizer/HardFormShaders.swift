import Choreography
import Metal
import simd

/// Hard forms in Metal (ADR 0514, `HardForms`): a pass after the steer in which some of the
/// particles beside an unseen face settle on it. Each eases its velocity toward the face,
/// slides along it toward one of its hard edges at a pace of its own and stops there, a little
/// back from the last, so the edge piles up. How far off a particle feels a face, when it
/// first does and when it lets go are its own, by its number, so grains come and go through
/// the showing and none move as one. A noise of place leaves parts of a face bare and tears
/// every side that isn't hard, so no whole rectangle shows. Nothing is drawn.
///
/// The lanes are the pass's own, not `FlockUniforms`', and it runs only during a showing.
enum HardFormShaders {
    /// The amount under which the pass doesn't run.
    static let least: Float = 1e-3
    /// The pass's buffer, the split's, which binds its own lanes at each of its dispatches.
    static let index = CellSplitShaders.index
    /// The share of the flock that settles on a face at all.
    static let share: Float = 0.9
    /// How far off a face a particle feels it, in body radii.
    static let reaches: ClosedRange<Float> = 0.1...0.65
    /// How fast a settled particle takes the face's velocity, a second, and one at the reach's
    /// end, and the most it moves toward the face, in body radii a second.
    static let grip: Float = 70
    static let farGrip: Float = 25
    static let approach: Float = 0.8
    /// How fast a particle slides toward an edge, in body radii a second, the share that do,
    /// and how deep the pile along the edge is, in body radii.
    static let slides: ClosedRange<Float> = 0.04...0.3
    static let slideShare: Float = 0.7
    static let pile: Float = 0.05
    /// How far off a face's plane its grains rest, in body radii.
    static let thick: Float = 0.012
    /// A particle's time on a face and off it, in seconds, and the share of it on.
    static let turns: ClosedRange<Float> = 9...22
    static let onShare: Float = 0.86
    /// The noise's cells a body radius over a face.
    static let patch: Float = 2.6
    /// The share of the grains a kick shakes loose.
    static let shaken: Float = 0.15

    /// The pass's lanes for the director's `frame`: the amount, the clock, the seed and the
    /// count of faces; the kick's shake and its count; then each face's corner and how far it
    /// is in, its way in from the hard edge and its size that way, the same along the edge, and
    /// its fill and whether its end is hard too.
    static func lanes(_ frame: HardForms.Frame) -> [SIMD4<Float>] {
        let faces = frame.faces.prefix(HardForms.mostFaces)
        var lanes = [
            SIMD4(frame.amount, frame.clock, frame.seed, Float(faces.count)),
            SIMD4(frame.shake, Float(frame.shakes % 4096), 0, 0),
        ]
        for face in faces {
            let open = min(max((frame.amount - face.late) / (1 - face.late), 0), 1)
            lanes += [
                SIMD4(face.corner, open), SIMD4(face.across, face.size.x),
                SIMD4(face.along, face.size.y), SIMD4(face.fill, face.hardEnd ? 1 : 0, 0, 0),
            ]
        }
        return lanes
    }

    /// Whether the pass runs for the director's `frame`.
    static func runs(_ frame: HardForms.Frame?) -> Bool {
        guard let frame else { return false }
        return frame.amount > least && !frame.faces.isEmpty
    }

    static let source = """
        // The pass: each particle but a swimmer, a step of the nearest face's forces on it at
        // the place the steer moved it to.
        kernel void hardFormParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            constant float4 *forms [[buffer(\(index))]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            uint identity = identities[id];
            if (random01(identity * 43u + 1301u) >= \(share)) return;
            if (u.swim.x > 0.0 && swims(identity, u)) return;
            float4 stored = positions[id];
            float reach = max(u.reach.x, 1e-3);
            float3 d = (stored.xyz - u.thrown.xyz) / reach;
            float own = random01(identity * 31u + 8101u);
            float feels = mix(\(reaches.lowerBound), \(reaches.upperBound), own);
            // The nearest face it is beside: how far off it, and how far in from the hard edge
            // and along it.
            float best = feels;
            float off = 0.0;
            float2 at = float2(0.0);
            uint face = 0u;
            bool found = false;
            uint count = min(uint(forms[0].w), \(HardForms.mostFaces)u);
            for (uint index = 0; index < count; index++) {
                constant float4 *lane = forms + 2u + 4u * index;
                if (lane[0].w <= 0.0) continue;
                float3 o = d - lane[0].xyz;
                float2 place = float2(dot(o, lane[1].xyz), dot(o, lane[2].xyz));
                if (place.x < -0.04 || place.y < -0.04 || place.x > lane[1].w
                    || place.y > lane[2].w) continue;
                float s = dot(o, cross(lane[1].xyz, lane[2].xyz));
                if (abs(s) >= best) continue;
                best = abs(s);
                off = s;
                at = place;
                face = index;
                found = true;
            }
            if (!found) return;
            constant float4 *lane = forms + 2u + 4u * face;
            float when = random01(identity * 37u + 2203u);
            float slip = random01(identity * 41u + 3307u);
            float deep = random01(identity * 47u + 4409u);
            // How far it has settled: a time of its own within the showing's rise and fall, and
            // on and off through it.
            float held = smoothstep(0.7 * when, 0.7 * when + 0.3, lane[0].w);
            float turn = fract(forms[0].y / mix(\(turns.lowerBound), \(turns.upperBound), slip)
                               + 7.0 * when);
            held *= smoothstep(0.0, 0.08, turn)
                * (1.0 - smoothstep(\(onShare), \(onShare) + 0.1, turn));
            if (forms[1].x > 0.0
                && random01(identity * 53u + uint(forms[1].y) * 7919u) < \(shaken)) {
                held *= 1.0 - forms[1].x;
            }
            // Where the face is bare, and how its open sides are torn.
            uint seed = uint(forms[0].z) + 977u * face;
            float noise = saturate(0.5 + 2.2 * (partNoise(float3(at, 0.3) * \(patch), seed) - 0.5));
            float2 far = at / max(float2(lane[1].w, lane[2].w), 1e-3) + 0.55 * (noise - 0.5);
            float torn = (1.0 - smoothstep(0.7, 1.0, far.x)) * (1.0 - smoothstep(0.7, 1.0, far.y));
            float hardEnd = lane[3].y;
            if (hardEnd <= 0.0) torn *= smoothstep(-0.05, 0.35, far.y);
            float taken = lane[3].x * (0.45 + 1.1 * noise);
            held *= torn * smoothstep(-0.05, 0.1, taken - deep);
            held *= 1.0 - smoothstep(0.5 * feels, feels, best);
            if (held <= 0.0) return;
            // The velocity it takes: onto the face, and along it to an edge, where it stops.
            float3 across = lane[1].xyz;
            float3 along = lane[2].xyz;
            float3 normal = cross(across, along);
            float rest = \(thick) * (2.0 * own - 1.0);
            float3 aim = clamp(-5.0 * (off - rest), -\(approach), \(approach)) * normal;
            float pace = mix(\(slides.lowerBound), \(slides.upperBound), deep);
            float stop = \(pile) * slip * slip;
            float slides = random01(identity * 59u + 5501u);
            float toEnd = hardEnd > 0.0 && slides < 0.4 * \(slideShare) ? 1.0 : 0.0;
            float moves = slides < \(slideShare) ? 1.0 : 0.0;
            float2 slide = -float2(moves * (1.0 - toEnd), moves * toEnd) * pace;
            slide = max(slide, 6.0 * (stop - at));
            // Over the edge by a little, it is drawn back to it.
            if (hardEnd <= 0.0) slide.y = moves * 0.02 * (2.0 * own - 1.0);
            slide = min(slide, \(approach));
            if (moves <= 0.0 && at.x > 0.0) slide.x = 0.0;
            if (moves <= 0.0 && at.y > 0.0) slide.y = 0.0;
            aim += slide.x * across + slide.y * along;
            float near = 1.0 - smoothstep(0.02, 0.12, best);
            float grip = held * mix(\(farGrip), \(grip), near);
            float3 v = velocities[id].xyz;
            float3 change = (1.0 - exp(-grip * dt)) * (reach * aim - v);
            velocities[id].xyz = v + change;
            positions[id] = float4(stored.xyz + change * dt, stored.w);
        }

        """
}

extension CellSplitShaders {
    /// The split's, the cannon's and the hard forms' source, one piece of the steer pass's for
    /// the reason `withCannon` is.
    static let withHardForms = withCannon + HardFormShaders.source
}

extension FlockRenderer {
    /// The hard forms' pass (`HardFormShaders`), last after the steer on its encoder.
    func encodeHardForms(_ encoder: MTLComputeCommandEncoder) {
        guard let frame = direction?.hardForms, HardFormShaders.runs(frame) else { return }
        let lanes = HardFormShaders.lanes(frame)
        lanes.withUnsafeBytes {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: HardFormShaders.index)
        }
        encoder.setComputePipelineState(pipelines.hardFormPipeline)
        dispatch(encoder, pipelines.hardFormPipeline)
    }
}
