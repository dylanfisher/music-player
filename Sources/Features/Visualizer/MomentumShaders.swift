import Choreography
import simd

/// The flock's spin in Metal (ADR 0546, `Momentum`), in the pass of a drop's act: each particle
/// slower round the formations' axis than the spin is brought up to it, by a share of its own and
/// more where a noise of its place says, so streams overtake each other and nothing turns as a
/// sheet. It pushes along the way round only. The form's pull is what bends the path into a ring:
/// where that is too weak for the speed, a particle's own flight takes it wider and, past the
/// pull's reach, off, so the ring widens, thins and sheds of itself. While the form slips, the
/// particles in the weak places are let run on straight, and the rest are not.
enum MomentumShaders {
    /// How firmly a particle is brought up to the spin, a second, against the steer, which draws it
    /// back to its own speed each step, and how much of the flight straight on a slip adds.
    static let grip: Float = 45
    static let flight: Float = 1.6
    /// The spin under which nothing runs, in radians a second.
    static let least: Float = 0.02

    static func runs(_ frame: MomentumFrame?) -> Bool {
        frame.map { max(abs($0.spin), abs($0.before)) > least } == true
    }

    /// The lanes for `frame`, after the act's: the spin, the slip and the seed.
    static func lanes(_ frame: MomentumFrame?, _ u: FlockUniforms) -> [SIMD4<Float>] {
        guard let frame, runs(frame) else { return [.zero] }
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        return [
            SIMD4(
                frame.spin + (frame.before - frame.spin) * earlier, frame.slip, frame.seed, 0)
        ]
    }

    static let source = """
        // A step of the flock's spin on particle `identity`, at the place the steer moved it to.
        static void spunRound(thread float3 &place, thread float3 &v, uint identity,
                              constant FlockUniforms &u, constant float4 &spin) {
            float dt = u.motion.x;
            if (dt <= 0.0 || spin.x == 0.0) return;
            float reach = max(u.reach.x, 1e-3);
            float3 axis = u.axis.xyz;
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float along = dot(p, axis);
            float3 off = p - along * axis;
            float round = length(off);
            if (round < 0.03) return;
            float3 out = off / round;
            float3 turn = (spin.x < 0.0 ? -1.0 : 1.0) * cross(axis, out);
            float own = random01(identity * 41u + 6007u);
            float phase = spin.z * 0.0137;
            float lobe = organicWave(1.9 * p, 0.0, phase);
            float fine = organicWave(5.1 * p, 0.0, phase + 3.0);
            // What each takes of it, and how fast it goes: the inner ones go round sooner.
            float take = clamp(0.75 + 0.5 * lobe + 0.35 * fine, 0.1, 1.5) * (0.25 + 1.05 * own);
            float pace = abs(spin.x) * round * (1.35 - 0.45 * min(round, 1.2)) * (0.6 + 0.8 * own);
            // Each is driven out to a distance of its own only, so none pile up on the bound.
            float limit = 1.0 + 0.9 * random01(identity * 13u + 77u);
            float room = 1.0 - smoothstep(limit - 0.3, limit + 0.3, length(p));
            float grip = 1.0 - exp(-\(grip) * dt);
            float3 change = grip * take * room * max(reach * pace - dot(v, turn), 0.0) * turn;
            // Where the hold is weak, on straight: away along the way it goes and out.
            float weak = smoothstep(0.05, 0.75, lobe + 0.5 * fine + 0.35 * (own - 0.5));
            float loose = spin.y * weak * (0.3 + 0.7 * own) * room;
            if (loose > 0.0) {
                float3 away = normalize(out + 0.8 * turn + 0.5 * organicWave3(2.3 * p, phase));
                float want = reach * \(flight) * (0.35 + abs(spin.x)) * min(round + 0.25, 1.0);
                change += grip * loose * max(want - dot(v + change, away), 0.0) * away;
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}
