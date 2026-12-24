import Choreography
import simd

/// What hits left in the flock in Metal (ADR 0551, `ShapeMemory`), in the pass of a drop's act, as
/// pushes against the form's hold (rule 17), which close the mark of themselves as they weaken.
/// A dent keeps a hollow open in the body's side, a tear holds two sides apart, and a
/// piece is drawn into a lump that goes out and comes back. The edges are torn by noise, each
/// particle has a rest of its own and some take no part, so threads cross a tear. It heals in
/// patches: each place lets go at a depth of its own.
enum ShapeMemoryShaders {
    static let grip: Float = 24

    static func runs(_ frame: ShapeMemoryFrame?) -> Bool {
        frame?.marks.contains { $0.depth > 0.01 || $0.before > 0.01 } == true
    }

    static let source = """
        // A step of the flock's marks on particle `identity`, at the place the steer moved it to.
        static void markKept(thread float3 &place, thread float3 &v, uint identity,
                             constant FlockUniforms &u, constant float4 *marks) {
            float dt = u.motion.x;
            uint count = uint(marks[0].x);
            if (dt <= 0.0 || count == 0u) return;
            float own = random01(identity * 43u + 5081u);
            // These take no part.
            if (own < 0.1) return;
            float reach = max(u.reach.x, 1e-3);
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float grip = 1.0 - exp(-\(grip) * dt);
            float3 change = float3(0.0);
            for (uint index = 0u; index < count; index++) {
                float4 at = marks[1u + 3u * index];
                float4 way = marks[2u + 3u * index];
                float4 more = marks[3u + 3u * index];
                uint kind = uint(more.x);
                float phase = more.y * 0.0137;
                float3 o = p - at.xyz;
                float far = length(o) / way.w;
                if (far > 1.7) continue;
                float torn = organicWave(2.4 * p, 0.0, phase);
                float fine = organicWave(7.1 * p, 0.0, phase + 3.0);
                float lets = clamp(0.42 + 0.3 * organicWave(3.6 * p, 0.0, phase + 7.0), 0.04, 0.8);
                float open = smoothstep(lets - 0.12, lets + 0.18, at.w);
                if (open <= 0.0) continue;
                float3 to;
                float pace;
                if (kind == \(ShapeMemoryFrame.Kind.dent.rawValue)u) {
                    // From a point toward the outside, so the side goes in and is not blown out.
                    float3 from = o - 0.45 * way.w * way.xyz;
                    float off = length(from);
                    to = from / max(off, 1e-3);
                    float rest = way.w * (1.05 + 0.32 * torn + 0.16 * fine) * (0.72 + 0.5 * own)
                        * (0.55 + 0.45 * at.w);
                    pace = clamp(7.0 * (rest - off), 0.0, 2.0);
                } else if (kind == \(ShapeMemoryFrame.Kind.tear.rawValue)u) {
                    float3 across = normalize(way.xyz + 0.7 * organicWave3(1.9 * p + phase, 0.0));
                    float off = dot(o, across) + 0.12 * torn;
                    float gap = (0.05 + 0.2 * at.w) * (0.45 + 0.9 * own) * (1.0 + 0.4 * fine)
                        * (1.0 - smoothstep(0.45, 1.05 + 0.25 * torn, far * (0.85 + 0.4 * own)));
                    to = off < 0.0 ? -across : across;
                    pace = clamp(8.0 * (gap - abs(off)), 0.0, 1.5);
                } else {
                    float off = far * way.w;
                    to = -o / max(off, 1e-3);
                    float rest = way.w * (0.15 + 0.75 * own) * (1.0 + 0.4 * torn);
                    pace = clamp(6.0 * (off - rest), 0.0, 1.7)
                        * (1.0 - smoothstep(0.95, 1.6, far + 0.25 * torn));
                }
                change += open * grip * max(reach * pace - dot(v + change, to), 0.0)
                    * (pace > 0.0 ? 1.0 : 0.0) * to;
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

/// The marks' places in the flock's space: each taken from the view as it is made and turned with
/// the shape after, so the camera's own move doesn't carry it.
struct ShapeMemoryView {
    private var seen: [Int: (seed: Float, facing: simd_float3x3)] = [:]

    /// The lanes for `frame`: how many marks, then three for each: its middle and depth; its way
    /// and radius; its kind and seed. For the half of the flock that `u` steers over two
    /// steps, the depth is the mean of theirs. `facing` is the camera's right, up and back.
    mutating func lanes(
        _ frame: ShapeMemoryFrame?, _ u: FlockUniforms, facing: simd_float3x3?
    ) -> [SIMD4<Float>] {
        guard let frame, ShapeMemoryShaders.runs(frame) else { return [.zero] }
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        let axis = SIMD3(u.axis.x, u.axis.y, u.axis.z)
        var lanes = [SIMD4<Float>.zero]
        for (index, mark) in frame.marks.enumerated() where max(mark.depth, mark.before) > 0.01 {
            var from = seen[index] ?? (0, matrix_identity_float3x3)
            if from.seed != mark.seed { from = (mark.seed, facing ?? from.facing) }
            seen[index] = from
            let turn = simd_quatf(angle: mark.turned, axis: axis)
            let way = turn.act(from.facing * mark.way)
            let place = turn.act(from.facing * mark.place)
            let out = place + mark.out * simd_normalize(place + 1e-4)
            lanes.append(SIMD4(out, mark.depth + (mark.before - mark.depth) * earlier))
            lanes.append(SIMD4(way, mark.radius))
            lanes.append(SIMD4(Float(mark.kind.rawValue), mark.seed, 0, 0))
        }
        lanes[0].x = Float((lanes.count - 1) / 3)
        return lanes
    }
}
