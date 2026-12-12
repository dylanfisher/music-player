/// A form and the field around it as one body in Metal (ADR 0282). `FlockFormationShaders` puts
/// `source` before the audio-reactive shapes and the organic treatment, which call it, and
/// `around` before `shapeHold`, which calls it. A form's pull reaches the whole flock with a
/// long tail, so the field thickens toward the form and streams along and round it; the form's
/// stroke swells, frays and regathers along its length; and light goes by how near the form a
/// particle is, not by whether the form holds it. `u.oneBody.x`, the Form and Field lever,
/// scales all of it: at 0 no caller runs it, and the forces are the old ones.
enum FlockOneBodyShaders {
    static let source = """
        // How far a form's reach goes, in shape radii: a particle that far from its guide
        // feels half of it, and one three times as far a tenth.
        constant float oneBodyReach = 1.2;
        // The gather toward the form, against the shapes' pull, and how far out it stops
        // growing, in shape radii.
        constant float oneBodyGather = 0.04;
        constant float oneBodyGatherOut = 1.0;
        // The speeds the field around a form eases to, along it and round it, in shape radii
        // a second at the music's level 0, and how fast, per second.
        constant float oneBodyStream = 0.5;
        constant float oneBodySwirl = 0.35;
        constant float oneBodyRate = 1.5;
        // The share of a form's tight particles let go where its stroke frays.
        constant float oneBodyFray = 0.8;

        // How near a particle `d` from a form's guide is, 1 on it, with a long tail, so the
        // field's density and light rise toward the form from anywhere on screen.
        static float oneBodyNear(float d, float R) {
            float s = d / (oneBodyReach * R);
            return 1.0 / (1.0 + s * s);
        }

        // The force on a particle `d` from a form's guide, `n` the way out from it, `tangent`
        // the way along it: the particle's motion along the form and round it eased toward a
        // stream whose way along is `way` and whose speed grows with the music's level, and
        // a gather toward the form at `pull`, all by its nearness and the lever.
        static float3 oneBodyStreamForce(float3 v, float3 n, float3 tangent, float d, float way,
                                         float R, float pull, constant FlockUniforms &u) {
            float3 round = cross(tangent, n);
            float pace = R * (1.0 + u.oneBody.y);
            float3 force = tangent * (oneBodyStream * pace * way - dot(v, tangent))
                + round * (oneBodySwirl * pace - dot(v, round));
            force = oneBodyRate * force - n * oneBodyGather * pull * min(d, oneBodyGatherOut * R);
            return u.oneBody.x * oneBodyNear(d, R) * force;
        }

        // A form's stroke at `x`, in shape radii, at the treatment's time `t`: x what its
        // width is multiplied by, which swells and thins along it and more with the music's
        // level, and y how much of its tight share it lets go, 0 to the lever, where it frays.
        static float2 oneBodyStroke(float3 x, float t, constant FlockUniforms &u) {
            float lever = u.oneBody.x;
            float level = u.oneBody.y;
            float swell = 0.45 * organicWave(x * 1.9, 1.6 * t, 19.0)
                + 0.35 * level * organicWave(x * 3.1, 2.3 * t, 23.0);
            float fray = smoothstep(0.4, 1.4, organicWave(x * 2.3, 2.0 * t, 29.0) + 0.6 * level);
            return float2(exp(lever * swell), lever * fray);
        }

        // A terrain's place moved off its even ring `ring` of `rings`: the rings bunch and
        // spread where a slow wave pushes them; each thickens and thins along its length,
        // more with the music's level; and in its gaps the spring eases, so the particles
        // there drift into the field. Each stays near enough its even ring that the share
        // still reads as the terrain from its framing camera (`MusicLegibilityTests`).
        // `h` is the particle's numbers. Returns what the line's spring is multiplied by.
        static float oneBodyRing(thread float2 &at, thread float &height, float ring, float rings,
                                 float4 h, float R, constant FlockUniforms &u) {
            float lever = u.oneBody.x;
            float t = u.shapeParams.x;
            float r = length(at);
            float2 out = at / max(r, 1e-4);
            float spacing = R / rings;
            float3 x = float3(at / R, 0.0);
            float bunch = organicWave(x * 1.7 + float3(0.0, 0.0, 0.37 * ring), 0.5 * t, 31.0);
            float swell = saturate(0.45 + 0.35 * organicWave(x * 3.3, 0.8 * t, 37.0)
                                   + 0.5 * u.oneBody.y);
            float gap = smoothstep(0.9, 1.5,
                                   organicWave(x * 2.4 + float3(0.0, 0.0, 0.61 * ring), 0.6 * t,
                                               41.0));
            r += lever * spacing * (0.25 * bunch + 0.8 * swell * (h.z - 0.5));
            height += lever * spacing * 1.2 * swell * (h.w - 0.5);
            at = out * max(r, 0.0);
            return 1.0 - 0.4 * lever * gap;
        }

        """

    /// The terrains' field round their free particles, after `ShapeHold`, which it fills.
    static let around = """
        // A free particle near a terrain (ADR 0282), which holds none of it: streamed round
        // the axis along its rings and gathered toward its disc by its nearness, lit by it,
        // and kept out of the calm haze's drift as near as it is. Any other shape leaves
        // `hold` as it is.
        static ShapeHold oneBodyAround(float3 p, float3 v, ShapeHold hold,
                                       constant FlockUniforms &u) {
            if (!steerMusic || u.oneBody.x <= 0.0) return hold;
            float weight = 0.0;
            for (uint slot = 0; slot < 2; slot++) {
                uint kind = uint((slot == 0 ? u.shapeKinds.x : u.shapeKinds.z) + 0.5);
                if (kind == 9u || kind == 10u) weight += u.shapeWeights[slot];
            }
            if (weight <= 0.0) return hold;
            float R = u.shapeWeights.z;
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c));
            float r = length(local.yz);
            float2 out = local.yz / max(r, 1e-4);
            // From the disc: along the axis, and past its rim.
            float3 off = float3(local.x, max(r - R, 0.0) * out);
            float d = length(off);
            float3 n = off / max(d, 1e-4);
            float3 tangent = float3(0.0, -out.y, out.x);
            float3 force = oneBodyStreamForce(float3(dot(v, a), dot(v, b), dot(v, c)), n, tangent,
                                              d, 1.0, R, weight, u);
            float near = oneBodyNear(d, R) * saturate(u.shapeLook.w);
            hold.pull = force.x * a + force.y * b + force.z * c;
            hold.light = mix(1.0, 0.3 + 0.9 * near, u.oneBody.x);
            // Out of the calm haze's drift as near the terrain as it is.
            hold.organic = near;
            return hold;
        }

        """
}
