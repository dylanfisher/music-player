import Choreography
import simd

/// A solo piano's notes in Metal (ADR 0593, `NoteLead`): a pass after the steer that drives what is
/// round a swell's or a press's place out and then back, as forces (rule 17). The steer's own push
/// is held by the flock's top speed, by the pull of the form and by the rest that quiet music brings,
/// so there a loud note moved its place less than the flock moves by itself. The place is a column
/// along the line of sight on the side of the body toward the eye, its edge torn by a noise, each
/// particle takes its own share and some hold still, and what lies round it goes a little the other
/// way, so no part moves as a sheet. A swell goes out from the body, a press across it and in.
/// It runs only while a piano leads.
enum NoteLeadShaders {
    /// How fast the place goes at a note of size 1 at the most common strength, in body radii a
    /// second; how fast a particle takes it, a second; and the share of it that goes back after.
    static let pace: Float = 2.5
    static let grip: Float = 40
    static let backPace: Float = 0.38
    /// How many times as wide the place is as it comes back.
    static let backWider: Float = 1.5
    /// The seconds it goes out, and those by which it is back.
    static let outSeconds: Float = 0.26
    static let backSeconds: Float = 0.95
    /// The seconds after a note by which its place rests again as quiet music has it.
    static let wakeSeconds: Float = 1.6
    /// The place's radius in body radii, for the softest note and what a size of 1 adds.
    static let radius: Float = 0.32
    static let radiusBySize: Float = 0.12
    /// The share of what is round it that goes the other way, and of the particles that hold still.
    static let round: Float = 0.25
    static let still: Float = 0.1
    static let mostSize: Float = 1.6

    static func runs(_ u: FlockUniforms) -> Bool {
        guard u.riftPunch.w > 0 else { return false }
        return zip([u.notes.0, u.notes.1, u.notes.2, u.notes.3], 0..<4).contains { note, lane in
            note.w > 0 && u.noteAnswers[lane] >= 4
                && u.noteAnswers[lane].truncatingRemainder(dividingBy: 4) < backSeconds
        }
    }

    static let source = """
        // How far the notes a solo piano sounds wake the place `p`, 0 to 1, from the rest quiet music
        // brings (ADR 0548), which would hold what they drive: until it has come back and slowed.
        static float noteWakes(float3 p, constant FlockUniforms &u) {
            if (!steerRare || u.riftPunch.w <= 0.0) return 0.0;
            float wakes = 0.0;
            #pragma clang loop unroll(disable)
            for (uint index = 0u; index < 4u; index++) {
                float4 note = u.notes[index];
                float answer = u.noteAnswers[index];
                if (note.w <= 0.0 || answer < 4.0) continue;
                float age = answer - 4.0 * floor(answer * 0.25);
                float3 aside = p - note.xyz;
                aside -= dot(aside, u.noteShape.xyz) * u.noteShape.xyz;
                float far = length(aside) / max(u.reach.x, 1e-3);
                float size = min(note.w / noteLight, \(mostSize));
                wakes = max(wakes, (1.0 - smoothstep(1.2, 2.2, far
                                        / (\(radius) + \(radiusBySize) * size)))
                                       * (1.0 - smoothstep(\(backSeconds), \(wakeSeconds), age)));
            }
            return u.riftPunch.w * wakes;
        }

        // A step of a solo piano's notes on particle `identity`, at the place the steer moved it to.
        static void noteDriven(thread float3 &place, thread float3 &v, uint identity,
                               constant FlockUniforms &u) {
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            float own = random01(identity * 67u + 5939u);
            if (own < \(still)) return;
            float reach = max(u.reach.x, 1e-3);
            float3 centre = u.thrown.xyz;
            float3 q = (canvasIn(place, u) - canvasIn(centre, u)) / reach;
            float3 look = u.noteShape.xyz;
            // The side toward the eye, and how far out each may be driven.
            float facing = smoothstep(-0.35, 0.15, -dot(q, look));
            float limit = 0.9 + 0.7 * random01(identity * 17u + 11u);
            float room = 1.0 - smoothstep(limit - 0.2, limit + 0.3, length(q));
            float3 change = float3(0.0);
            #pragma clang loop unroll(disable)
            for (uint index = 0u; index < 4u; index++) {
                float4 note = u.notes[index];
                float answer = u.noteAnswers[index];
                if (note.w <= 0.0 || answer < 4.0) continue;
                uint kind = uint(answer * 0.25);
                float age = max(answer - 4.0 * float(kind) - 0.5 * dt, 0.0);
                if (age >= \(backSeconds)) continue;
                float size = min(note.w / noteLight, \(mostSize));
                float3 at = (note.xyz - centre) / reach;
                at -= dot(at, look) * look;
                bool goesBack = age > \(outSeconds);
                // What went out lies past the place's edge, so it is brought back from wider.
                float3 o = (q - dot(q, look) * look - at)
                    / ((\(radius) + \(radiusBySize) * size) * (goesBack ? \(backWider) : 1.0));
                float far = length(o);
                if (far > 2.6) continue;
                float phase = 9.0 * (at.x + 1.7 * at.y + 2.3 * at.z);
                float3 out = o / max(far, 1e-4);
                float side = clamp(1.0 + 0.4 * organicWave(1.7 * out, 0.0, phase)
                                       + 0.25 * organicWave(4.1 * out, 1.0, phase + 2.0), 0.45, 1.8);
                float reached = far / side;
                float lift = facing * exp(-1.4 * reached * reached);
                float round = facing * smoothstep(0.9, 1.3, reached)
                    * (1.0 - smoothstep(1.4, 1.9, reached));
                // Out from the body where the place is off its middle, and toward the eye.
                float3 way = at + 0.35 * o - 0.45 * look;
                if (kind == 4u) {
                    float3 across = cross(look, at + 0.05 * u.noteShape.zxy);
                    way = normalize(across + 1e-5) * (sin(phase) < 0.0 ? -1.0 : 1.0)
                        - 0.6 * at + 0.2 * o;
                }
                way = normalize(way + 0.45 * organicWave3(2.3 * o + phase, 0.0) + 1e-5);
                float goes = smoothstep(0.0, 0.05, age + 0.5 * dt)
                    * (1.0 - smoothstep(\(outSeconds * 0.6), \(outSeconds), age));
                float returns = smoothstep(\(outSeconds), \(outSeconds + 0.15), age)
                    * (1.0 - smoothstep(\(backSeconds * 0.6), \(backSeconds), age));
                float pace = \(pace) * reach * size * (0.35 + 1.15 * own)
                    * (lift * (goesBack ? 1.0 : room) - \(round) * round)
                    * (goesBack ? -\(backPace) : 1.0);
                float take = u.riftPunch.w * max(goes, returns) * max(lift, round)
                    * (1.0 - exp(-\(grip) * dt));
                float more = pace - dot(v + change, way);
                more = pace > 0.0 ? max(more, 0.0) : min(more, 0.0);
                change += take * more * way;
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}
