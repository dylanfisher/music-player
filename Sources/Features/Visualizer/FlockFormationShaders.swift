/// The shape library's pull in Metal (ADR 0260), which `FlockShaders` puts beside the swarm's
/// functions. One function serves every 99u formation: a spring from each particle to its own
/// place on up to two shapes, by its own number, at the weights in `u.shapeWeights`. At weight
/// 0 it returns at once, so no shape costs anything while none is up.
enum FlockFormationShaders {
    static let source = """
        constant float shapeTau = 6.2831853;
        // The torus knots a variant indexes, as (p, q).
        constant float2 shapeKnots[5] = {
            float2(2.0, 3.0), float2(3.0, 2.0), float2(2.0, 5.0), float2(3.0, 4.0),
            float2(3.0, 5.0)
        };

        // How far `p` is from its place on shape `kind` in variant `variant`, in the frame of
        // the axis `a`, `b`, `c`: `h` is the particle's four hashes, `u.shapeWeights.z` the
        // shape's radius, `u.shapeParams` the phase, twist, pump and spin the music moves.
        static float3 shapeDelta(uint kind, float variant, float3 p, float4 h, float3 a,
                                 float3 b, float3 c, constant FlockUniforms &u) {
            float R = u.shapeWeights.z;
            float4 P = u.shapeParams;
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c));
            float3 target = local;
            if (kind == 1u) {
                // Helix: strands wound about the axis, the twist's turns along its length.
                float n = max(round(variant), 1.0);
                float strand = floor(h.x * n);
                float x = (2.0 * h.y - 1.0) * 1.1 * R;
                float angle = shapeTau * strand / n + P.y * shapeTau * (x / (2.2 * R)) + P.x;
                float r = 0.32 * R + 0.04 * R * (h.z - 0.5);
                target = float3(x, r * cos(angle), r * sin(angle));
            } else if (kind == 2u) {
                // Torus knot: the (p, q) the variant indexes, on a tube about the torus's core.
                float2 knot = shapeKnots[clamp(int(variant + 0.5), 0, 4)];
                float along = shapeTau * h.x;
                float rho = 0.5 * R + 0.22 * R * cos(knot.y * along);
                float turn = knot.x * along + P.w;
                target = float3(0.22 * R * sin(knot.y * along), rho * cos(turn), rho * sin(turn))
                    + 0.04 * R * float3(h.y - 0.5, h.z - 0.5, h.y - h.z);
            } else if (kind == 3u) {
                // Galaxy: arms winding out from the center, the twist's turns by the radius.
                float n = max(round(variant), 1.0);
                float s = sqrt(h.y);
                float angle = shapeTau * floor(h.x * n) / n + P.y * shapeTau * s + P.w
                    + 0.35 * (h.w - 0.5) * (1.0 - 0.5 * s);
                float r = R * s;
                target = float3(0.08 * R * (1.0 - s) * (h.z - 0.5), r * cos(angle), r * sin(angle));
            } else if (kind == 4u) {
                // Sphere: its lobes' swell, the kick's pump on its radius.
                float z = 2.0 * h.x - 1.0;
                float phi = shapeTau * h.y;
                float s = sqrt(max(1.0 - z * z, 0.0));
                float lobes = variant > 0.5 ? 1.0 + 0.15 * cos(variant * phi) * s : 1.0;
                float radius = R * (0.55 + 0.3 * P.z) * lobes;
                target = radius * float3(z, s * cos(phi), s * sin(phi));
            } else if (kind == 5u) {
                // Torus, turning by the spin.
                float angle = shapeTau * h.x + P.w;
                float phi = shapeTau * h.y;
                float ring = 0.55 * R + 0.2 * R * cos(phi);
                target = float3(0.2 * R * sin(phi), ring * cos(angle), ring * sin(angle));
            } else if (kind == 6u) {
                // Möbius strip, turning by the spin.
                float angle = shapeTau * h.x + P.w;
                float width = (h.y - 0.5) * 0.4 * R;
                float ring = 0.55 * R + width * cos(0.5 * angle);
                target = float3(width * sin(0.5 * angle), ring * cos(angle), ring * sin(angle));
            } else if (kind == 7u) {
                // Tunnel: held to a radius about the axis, at the angle the particle is at, and
                // to the nearest of rings a spacing apart that the phase scrolls along the
                // axis; one turn of the phase moves them a spacing, so the wrap is seamless.
                float2 across = local.yz;
                float2 out = across / max(length(across), 1e-4);
                float spacing = u.fold.w;
                float scroll = P.x / shapeTau * spacing;
                float x = spacing * rint((local.x - scroll) / spacing) + scroll;
                target = float3(x, 0.45 * R * out);
            } else {
                return float3(0.0);
            }
            float3 d = target - local;
            return d.x * a + d.y * b + d.z * c;
        }

        // The pull of the shape library's formations (ADR 0260) on a particle of number
        // `number` at `p`, each of the mix's two shapes a spring at its weight.
        static float3 shapePull(float3 p, float number, constant FlockUniforms &u) {
            if (u.shapeWeights.x == 0.0 && u.shapeWeights.y == 0.0) return float3(0.0);
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float4 h = float4(fract(number * 37.13), fract(number * 193.7),
                              fract(number * 1091.3), fract(number * 53.7));
            float3 pull = float3(0.0);
            if (u.shapeWeights.x > 0.0) {
                pull += u.shapeWeights.x * shapeDelta(uint(u.shapeKinds.x + 0.5), u.shapeKinds.y,
                                                      p, h, a, b, c, u);
            }
            if (u.shapeWeights.y > 0.0) {
                pull += u.shapeWeights.y * shapeDelta(uint(u.shapeKinds.z + 0.5), u.shapeKinds.w,
                                                      p, h, a, b, c, u);
            }
            return pull;
        }


        """
}
