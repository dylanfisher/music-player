import Choreography
import simd

/// A drop's act on the look that is there in Metal (ADR 0543, `DropActs`): a pass after the
/// steer that eases each particle's speed toward a flow of its own, pulled in, drawn out, pushed
/// or turned, uneven by a noise of its place and a number of its own, so no part of the flock
/// moves as one. It is worked out in the ball the wide canvas is stretched from (ADR 0538), and
/// runs only while an act lasts.
enum DropActShaders {
    static let index = 25

    /// How firmly the flow takes the speed, a second, at the act's height.
    static let grip: Float = 14
    /// How far off the body's middle a quick run's gust takes hold, on the side it comes from, how
    /// far it reaches, in body radii, and how much more of it the particles it takes get.
    static let from: Float = 0.4
    static let wide: Float = 0.95
    static let more: Float = 3

    static func runs(_ frame: DropActs.Frame?) -> Bool {
        frame.map { $0.amount > 0 || $0.before > 0 } == true
    }

    static let source =
        MomentumShaders.source + SwellSoundShaders.source + ShapeMemoryShaders.source + """
            // How much of a quick run's push (`Gesture`) particle `identity` at `p`, in body radii,
            // takes, 0 to 1.2: some whole, most in the dense places and in uneven patches, and the
            // rest hardly any, so no part of the body is bent as one piece.
            static float gestureTaken(float3 p, float density, uint identity, float phase,
                                      constant FlockUniforms &u) {
                float crowd = smoothstep(1.0, 6.0, density / max(u.hits.w, 1e-3));
                float uneven = organicWave(2.7 * p, 0.0, phase + 7.0);
                float lean = 0.5 * random01(identity * 37u + 4211u) + 0.3 * crowd + 0.2 * uneven;
                return 0.04 + 1.16 * smoothstep(0.34, 0.72, lean);
            }

            // A step of a drop's act on particle `identity`, at the place the steer moved it to.
            static void dropActed(thread float3 &place, thread float3 &v, float density,
                                  uint identity,
                                  constant FlockUniforms &u, constant float4 *act) {
                float dt = u.motion.x;
                spunRound(place, v, identity, u, act[2]);
                swellMoved(place, v, identity, u, act + 3);
                markKept(place, v, identity, u, act + 5);
                if (dt <= 0.0 || act[0].w <= 0.0) return;
                float reach = max(u.reach.x, 1e-3);
                float3 line = act[0].xyz;
                uint kind = uint(act[1].x);
                float phase = act[1].y * 0.0137;
                float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
                float far = length(p);
                uint key = identity * 29u + uint(act[1].y) * 7919u;
                float own = random01(key);
                float turns = random01(key + 1u);
                float lobe = organicWave(1.7 * p, 0.0, phase);
                float fine = organicWave(4.3 * p, 0.0, phase + 5.0);
                float3 bent = organicWave3(1.5 * p + phase, 0.0);
                // What each side and each particle takes of it.
                float take = clamp(0.8 + 0.7 * lobe + 0.35 * fine, 0.1, 1.6) * (0.35 + 0.9 * own);
                float held = 1.0;
                if (act[1].z > 0.0) {
                    float near = 1.0 - smoothstep(
                        0.35, 1.0, length(p + \(from) * line) / (\(wide) * (1.0 + 0.35 * lobe)));
                    held = mix(1.0, near * gestureTaken(p, density, identity, phase, u), act[1].z);
                    take *= held * mix(1.0, \(more), act[1].z);
                }
                // Each stops at a distance of its own, or the flock's bound would stop them all at one
                // and show as an edge.
                float room = 1.0 - smoothstep(0.75 + 0.6 * turns, 1.1 + 0.7 * turns,
                                              far * (1.0 - 0.25 * lobe));
                float3 flow;
                if (kind == \(DropActs.Act.pull.rawValue)u) {
                    // To a place off the middle, each to its own depth, curling in.
                    float3 to = p - 0.3 * line;
                    float off = length(to);
                    float3 out = to / max(off, 1e-3);
                    float rest = (0.08 + 0.42 * turns * turns) * (1.0 + 0.6 * lobe);
                    flow = out * clamp(8.0 * (rest - off), -4.2, 0.8)
                        + 1.2 * smoothstep(0.1, 0.6, off) * cross(line, out);
                } else if (kind == \(DropActs.Act.stretch.rawValue)u) {
                    float3 bend = normalize(line + 0.55 * bent);
                    float along = dot(p, bend);
                    float ends = smoothstep(0.0, 0.25, abs(along)) * sign(along);
                    flow = room * (0.5 + 1.6 * abs(along)) * 2.2 * ends * bend
                        - 2.8 * (p - along * bend);
                } else if (kind == \(DropActs.Act.push.rawValue)u) {
                    // The side it comes from takes most of it.
                    float side = 0.35 + 0.65 * smoothstep(0.7, -0.7, dot(p, line));
                    flow = 6.0 * room * side * normalize(line + 0.5 * bent + 1e-4);
                } else {
                    float3 axis = normalize(line + 0.25 * bent);
                    float3 off = p - dot(p, axis) * axis;
                    float round = length(off);
                    float3 out = off / max(round, 1e-3);
                    flow = 4.2 * round / (0.25 + round * round) * cross(axis, out)
                        - 0.8 * out * smoothstep(0.5, 1.2, round);
                }
                float hold = act[0].w * (1.0 - exp(-\(grip) * dt)) * (0.3 + 0.7 * min(take, 1.0))
                    * min(held, 1.0);
                float3 change = hold * (canvasOut(reach * take * flow, u) - v);
                v += change;
                place += change * (dt - u.dense.z);
            }

            """
}

/// The act's line in the flock's space, taken from the view as the act starts and kept, so the
/// camera's own move doesn't turn it.
struct DropActView {
    private var seed: Float = 0
    private var way = SIMD3<Float>(1, 0, 0)
    private var memory = ShapeMemoryView()

    /// The pass's lanes for `frame`, the act's line and how hard it holds, then its kind, its
    /// lobes' seed and how far it is one of a quick run, then the flock's `spin` and the swell's `sound` and
    /// the `marks` hits left. For a part of the flock,
    /// steered over a few steps, the hold is between the last two's. `facing` is the camera's right, up and back.
    mutating func lanes(
        _ frame: DropActs.Frame, spin: MomentumFrame? = nil, sound: SwellSoundFrame? = nil,
        marks: ShapeMemoryFrame? = nil, _ u: FlockUniforms, facing: simd_float3x3?
    ) -> [SIMD4<Float>] {
        if frame.seed != seed {
            (seed, way) = (frame.seed, facing.map { $0 * frame.way } ?? frame.way)
        }
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        let amount = frame.amount + (frame.before - frame.amount) * earlier
        return [SIMD4(way, amount), SIMD4(Float(frame.act.rawValue), frame.lobes, frame.quick, 0)]
            + MomentumShaders.lanes(spin, u) + SwellSoundShaders.lanes(sound, u)
            + memory.lanes(marks, u, facing: facing)
    }
}
