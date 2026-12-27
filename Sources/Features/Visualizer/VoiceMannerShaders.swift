import Choreography
import simd

/// How a voice's way of singing shapes the strands it reaches out with, and the room its rests make, in
/// Metal (ADR 0660, `VoiceManner`): in the leading line's pass (`LeadPartShaders`), as forces (rule 17).
/// Only what is on the part, or where the next line will leave the body, feels any of it.
enum VoiceMannerShaders {
    /// Where its lanes start in the pass's, and how many: the room, then how smooth and how noisy the
    /// part is at each place.
    static let first = 4 + LeadPart.places
    static let count = 1 + LeadPart.places
    /// How firmly a particle takes it in a step, whatever the step's length, as a puff's is.
    static let grip: Float = 1.2
    /// How fast a smooth part draws its strands to their ridges, and how fast it runs along them, in body
    /// radii a second: slowly, so they lie even from end to end and don't pile up at the grid's edge.
    static let gathers: Float = 0.9
    static let runs: Float = 0.35
    /// How much finer a smooth part's strands are than the part's own.
    static let finer: Float = 3
    /// How fast a noisy one throws its particles off the strands.
    static let scatters: Float = 1.8
    /// What the light is multiplied by on a smooth strand's ridge, between two, and on a noisy grain.
    static let ridge: Float = 1.6
    static let gap: Float = 0.45
    static let grain: Float = 2.4
    /// How wide the room is where it is whole, of the part's width, how deep into the body it goes, in
    /// body radii, and how fast the body gives way.
    static let roomWidth: Float = 1.2
    static let deep: ClosedRange<Float> = -0.45...0
    static let givesWay: Float = 2.2

    static func lanes(_ frame: VoiceManner.Frame) -> [SIMD4<Float>] {
        [SIMD4(frame.room, frame.isNone ? 0 : 1, 0, 0)]
            + (0..<LeadPart.places).map { SIMD4(frame.smooth[$0], frame.noisy[$0], 0, 0) }
    }

    static let source = """
        // A step of how the voice sings on a particle at `limb` on its part: drawn to its strand's ridge
        // and along it by an open, held sound, and thrown off it by a noisy one.
        static void sungShaped(thread float3 &place, thread float3 &v, thread half4 &light,
                               LimbPlace limb, uint identity, constant FlockUniforms &u,
                               constant float4 *lead, float puffed) {
            constant float4 *sung = lead + \(first);
            if (sung[0].y <= 0.0) return;
            uint at = min(uint(limb.at), \(LeadPart.places - 2)u);
            float2 here = mix(sung[1u + at].xy, sung[2u + at].xy, saturate(limb.at - float(at)));
            // Outside the body more than in it, so the body keeps its hold on what is its own.
            float on = limb.part * limb.edge * smoothstep(-0.2, 0.5, limb.along) * (1.0 - puffed);
            here *= on;
            if (max(here.x, here.y) < 0.01) return;
            float reach = max(u.reach.x, 1e-3);
            float3 way = lead[1].xyz;
            float3 rise = lead[2].xyz;
            float3 now = canvasIn(v, u) / reach;
            float3 tangent = normalize(way + (2.0 * \(LeadPartShaders.lift) * limb.bent.x * limb.s) * rise
                                       + limb.swing);
            float3 aside = now - dot(now, tangent) * tangent;
            float3 change = float3(0.0);
            float ridge = 0.0;
            if (here.x > 0.01) {
                float seed = lead[3].w * 0.37;
                float3 over = cross(way, rise);
                float3 cell = \(finer) * limb.cell;
                float strand = limbStrand(cell, seed);
                float2 slope = float2(limbStrand(cell + 0.1 * rise, seed) - strand,
                                      limbStrand(cell + 0.1 * over, seed) - strand) * 10.0;
                float3 up = (slope.x * rise + slope.y * over) / (0.5 + length(slope));
                ridge = smoothstep(-0.3, 0.7, strand);
                float take = 1.0 - exp(-\(grip) * here.x);
                change += take * (\(gathers) * (1.0 - 0.8 * ridge) * up - aside);
                float runs = \(runs) * (1.0 - smoothstep(limb.end - 0.2, limb.end + 0.1, limb.along));
                change += take * (runs - dot(now, tangent)) * tangent;
            }
            if (here.y > 0.01) {
                // Each its own way, some hardly.
                float3 thrown = throwTurn(identity * 61u + 3501u);
                float gone = 0.3 + 0.7 * random01(identity * 61u + 3502u);
                change += (1.0 - exp(-\(grip) * here.y * gone))
                    * (\(scatters) * gone * thrown - now);
            }
            change = canvasOut(reach * change, u);
            v += change;
            place += change * (u.motion.x - u.dense.z);
            bool grain = random01(identity * 61u + 3503u) < 0.25;
            float lit = mix(1.0, mix(\(gap), \(Self.ridge), ridge), here.x)
                * mix(1.0, grain ? \(grain) : \(gap), here.y);
            light.rgb *= half(lit);
        }

        // The body gives way where the next line will leave it, up to an uneven edge.
        static void roomMade(thread float3 &place, thread float3 &v, uint identity,
                             constant FlockUniforms &u, constant float4 *lead) {
            float room = lead[\(first)].x;
            float dt = u.motion.x;
            if (dt <= 0.0 || room <= 0.0) return;
            float reach = max(u.reach.x, 1e-3);
            float3 way = lead[1].xyz;
            float3 q = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach - lead[0].xyz;
            float along = dot(q, way);
            float into = smoothstep(\(deep.lowerBound), \(deep.upperBound), along);
            if (into <= 0.0) return;
            float3 across = q - along * way;
            float off = length(across);
            // It opens outward, and no two sides alike.
            float wide = room * \(roomWidth) * lead[3].x * into * (0.8 + 0.35 * max(along, 0.0))
                * (1.0 + 0.3 * organicWave(2.4 * q, 0.0, lead[3].w * 0.37))
                * (0.85 + 0.3 * random01(identity * 61u + 3504u));
            float inside = 1.0 - off / max(wide, 1e-3);
            if (inside <= 0.0) return;
            float3 out = across / max(off, 1e-3) - 0.25 * way;
            float3 now = canvasIn(v, u) / reach;
            float pace = \(givesWay) * min(3.0 * inside, 1.0);
            float take = 1.0 - exp(-\(grip) * saturate(4.0 * inside));
            float3 change = canvasOut(reach * take * max(pace - dot(now, out), 0.0) * out, u);
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}
