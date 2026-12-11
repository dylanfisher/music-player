/// The shape library's audio-reactive formations in Metal (ADR 0260, wave 2), which
/// `FlockFormationShaders` puts before its own source: `shapeDelta` hands every kind from 8 up
/// to `shapeMusicDelta`, so the wave-1 kinds and no shape at all never reach this code. Places
/// (cymatics, the terrains, the nova, the sub-flocks, the hovering share of the streams) are
/// springs, as wave 1's are; flows (the attractor, the streams) steer the velocity instead,
/// and a stream that leaves the bottom re-enters at its top or its mouth (`shapeWrap`).
enum FlockMusicShaders {
    static let source = """
        // A flow's steering toward its velocity, per second, and a fountain's gravity, both
        // over the formations' default pull, which `shapeHold` multiplies them by: 10 a
        // second at the default, so a particle lags the flow by under 0.05 R at its fastest
        // and doesn't cut the attractor's corners into smaller loops.
        constant float shapeFlowRate = 0.5;
        constant float shapePerPull = 0.025;
        // The Chladni modes a cymatics variant indexes, as (n, m): the simplest first.
        constant float2 shapeModes[12] = {
            float2(1.0, 2.0), float2(1.0, 3.0), float2(2.0, 3.0), float2(1.0, 4.0),
            float2(2.0, 5.0), float2(3.0, 4.0), float2(1.0, 5.0), float2(3.0, 5.0),
            float2(2.0, 7.0), float2(4.0, 5.0), float2(3.0, 7.0), float2(5.0, 6.0)
        };
        // The terrains' rings, which snap the radius so ridgelines show from any side: the
        // wave terrain's, and the landscape's, one a band.
        constant float shapeRings = 12.0;
        constant float shapeBandRings = 16.0;
        // The streams' wrap, the rain's cloud and the fountain's pool, and its mouth, along the
        // axis in radii.
        constant float shapeBottom = -0.9;
        constant float shapeCloud = 0.85;
        constant float shapeMouth = -0.85;
        // What the spring to a line is multiplied by, cymatics' and the terrains' rings: a
        // line has no width to hold, and the floor speed swings a particle about its place by
        // that speed over the spring's rate, past a pixel at 1080p with a surface's spring.
        constant float shapeLineSpring = 3.0;

        // The square plate's figure at `q`, -1 to 1 each way, for mode (n, m), and its gradient.
        static float shapeChladni(float2 q, float2 mode, thread float2 &gradient) {
            float2 a = M_PI_F * mode.x * q;
            float2 b = M_PI_F * mode.y * q;
            float f = cos(a.x) * cos(b.y) - cos(b.x) * cos(a.y);
            gradient = M_PI_F * float2(
                -mode.x * sin(a.x) * cos(b.y) + mode.y * sin(b.x) * cos(a.y),
                -mode.y * cos(a.x) * sin(b.y) + mode.x * cos(b.x) * sin(a.y));
            return f;
        }

        // A place in the disc of radius `r` across the axis, even by area, its radius snapped
        // to the nearest of `rings` rings; `ring` takes the ring's index.
        static float2 shapeRing(float2 h, float r, float rings, thread float &ring) {
            ring = min(floor(sqrt(h.y) * rings), rings - 1.0);
            return r * (ring + 0.5) / rings * float2(cos(shapeTau * h.x), sin(shapeTau * h.x));
        }

        // Band `index`'s level, eased.
        static float shapeBand(uint index, constant FlockUniforms &u) {
            return u.shapeBands[index >> 2u][index & 3u];
        }

        // The attractor's field at `q`, in its own coordinates, for variant 0 Lorenz, 1 Aizawa,
        // 2 Thomas.
        static float3 shapeAttractor(float variant, float3 q) {
            if (variant < 0.5) {
                return float3(10.0 * (q.y - q.x), q.x * (28.0 - q.z) - q.y,
                              q.x * q.y - (8.0 / 3.0) * q.z);
            }
            if (variant < 1.5) {
                float zb = q.z - 0.7;
                return float3(zb * q.x - 3.5 * q.y, 3.5 * q.x + zb * q.y,
                              0.6 + 0.95 * q.z - q.z * q.z * q.z / 3.0
                                  - (q.x * q.x + q.y * q.y) * (1.0 + 0.25 * q.z)
                                  + 0.1 * q.z * q.x * q.x * q.x);
            }
            return float3(sin(q.y) - 0.208 * q.x, sin(q.z) - 0.208 * q.y,
                          sin(q.x) - 0.208 * q.z);
        }

        // Each attractor's scale, its coordinates per radius, and the center it is moved to,
        // its third coordinate along the axis.
        static float4 shapeAttractorFrame(float variant) {
            if (variant < 0.5) return float4(28.0, 0.0, 0.0, 25.0);
            if (variant < 1.5) return float4(1.6, 0.0, 0.0, 0.7);
            return float4(4.8, 0.0, 0.0, 0.0);
        }

        // The audio-reactive kinds' `shapeDelta`: for a place, how far `p` is from it, in world
        // units; for a flow, its steering over the pull. `top` takes the speed the shape needs
        // past the flock's top speed, 0 for none.
        static float3 shapeMusicDelta(uint kind, float variant, float3 p, float3 v, float4 h,
                                      float3 a, float3 b, float3 c, constant FlockUniforms &u,
                                      thread float3 &normal, thread float &top) {
            float R = u.shapeWeights.z;
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c));
            float3 target = local;
            float3 n = float3(1.0, 0.0, 0.0);
            if (kind == 8u) {
                // Cymatics: a place on the plate's nodal lines, found from an even place on
                // the plate by Newton's steps along the figure's gradient, so the lines hold
                // the particles evenly and none stall where the plate swings most.
                float2 mode = shapeModes[clamp(int(variant + 0.5), 0, 11)];
                float2 q = 0.95 * (2.0 * h.xy - 1.0);
                for (int step = 0; step < 6; step++) {
                    float2 gradient;
                    float f = shapeChladni(q, mode, gradient);
                    float2 move = f * gradient / max(dot(gradient, gradient), 1e-3);
                    float far = length(move);
                    q = clamp(q - move * min(1.0, 0.15 / max(far, 1e-6)), -1.0, 1.0);
                }
                // A line's stiffer spring: see `shapeLineSpring`.
                float3 d = shapeLineSpring * (float3(0.0, R * q) - local);
                normal = a;
                if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                return d.x * a + d.y * b + d.z * c;
            } else if (kind == 9u || kind == 10u) {
                // The terrains: a place in the disc on a ring, at a height the low band
                // ripples, or the ring's band raises, the lowest band in the middle.
                float ring;
                float2 slope;
                float height;
                float2 at;
                if (kind == 9u) {
                    at = shapeRing(h.xy, R, shapeRings, ring);
                    float A = R * (0.06 + 0.22 * u.shapeExtra.w);
                    float k = shapeTau / (0.8 * R);
                    float along = k * at.x - u.shapeParams.x;
                    float across = 0.7 * k * at.y + 1.3 * u.shapeParams.x;
                    height = A * (sin(along) + 0.6 * sin(across));
                    slope = A * float2(k * cos(along), 0.42 * k * cos(across));
                } else {
                    at = shapeRing(h.xy, R, shapeBandRings, ring);
                    uint band = uint(ring);
                    float level = shapeBand(band, u);
                    float next = shapeBand(min(band + 1u, 15u), u);
                    height = R * (-0.25 + 0.6 * level);
                    float rise = 0.6 * (next - level) * shapeBandRings;
                    slope = rise * at / max(length(at), 1e-4);
                }
                n = normalize(float3(1.0, -slope));
                normal = n.x * a + n.y * b + n.z * c;
                if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                float3 d = shapeLineSpring * (float3(height, at) - local);
                return d.x * a + d.y * b + d.z * c;
            } else if (kind == 11u) {
                // The attractor: the velocity steered along its field at the flows' speed,
                // even along it, so its slow parts don't crowd to white, and a soft spring
                // back inside 1.15 radii, past the farthest of its loops.
                float4 frame = shapeAttractorFrame(variant);
                float3 q = float3(local.y, local.z, local.x) * (frame.x / R) + frame.yzw;
                float3 field = shapeAttractor(variant, q);
                float3 along = float3(field.z, field.x, field.y);
                along /= max(length(along), 1e-4);
                float3 t = along.x * a + along.y * b + along.z * c;
                float speed = u.shapeExtra.y * R;
                top = 1.2 * speed;
                float out = max(length(local) - 1.15 * R, 0.0);
                // Lit between a thread turned to the camera and the solid it fills, outward
                // from its center, a third of the way: its far side is turned partly from the light,
                // for depth, but not into the dark, where its strands would go unseen.
                float3 view = u.noteShape.xyz;
                float3 facing = dot(view, t) * t - view;
                normal = normalize(0.6 * p / max(length(p), 1e-4)
                                   + facing / max(length(facing), 1e-4) + 1e-4);
                return shapeFlowRate * (speed * t - v) - shapePerPull * 4.0 * out * p / max(length(p), 1e-4);
            } else if (kind == 12u) {
                // The nova: a shell at the radius its timer sets.
                float z = 2.0 * h.x - 1.0;
                float phi = shapeTau * h.y;
                float s = sqrt(max(1.0 - z * z, 0.0));
                n = float3(z, s * cos(phi), s * sin(phi));
                target = R * (0.12 + 0.88 * u.shapeExtra.x) * (0.9 + 0.2 * h.z) * n;
            } else if (kind == 13u) {
                // Rain or a fountain: a share falls in streams, the rest hovers in a disc, the
                // rain's cloud or the fountain's pool.
                float2 home = 0.7 * R * sqrt(h.y) * float2(cos(shapeTau * h.w), sin(shapeTau * h.w));
                bool rain = variant < 0.5;
                if (h.x < u.shapeExtra.z) {
                    float speed = u.shapeExtra.y * R;
                    // Lit outward from the axis, so a stream's far side is turned from the
                    // light.
                    float2 out = local.yz / max(length(local.yz), 1e-4);
                    normal = out.x * b + out.y * c;
                    if (rain) {
                        top = 1.2 * speed;
                        float2 aside = 0.3 * (home - local.yz);
                        return shapeFlowRate * (-speed * a - v) + aside.x * b + aside.y * c;
                    }
                    top = 2.2 * R;
                    return shapePerPull * (-1.2 * R * a - 0.2 * v);
                }
                target = float3(R * (rain ? shapeCloud : shapeBottom) + 0.06 * R * (h.z - 0.5),
                                home);
                // A weak spring, so the disc stays loose.
                float3 d = 0.3 * (target - local);
                normal = a;
                if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                return d.x * a + d.y * b + d.z * c;
            } else {
                // The sub-flocks: a place in the ball of the slot the particle keeps.
                uint slot = min(uint(h.w * 6.0), 5u);
                float4 center = u.shapeCenters[slot];
                float z = 2.0 * h.x - 1.0;
                float phi = shapeTau * h.y;
                float s = sqrt(max(1.0 - z * z, 0.0));
                float3 out = float3(z, s * cos(phi), s * sin(phi));
                normal = out.x * a + out.y * b + out.z * c;
                float3 place = R * (center.xyz + center.w * pow(h.z, 1.0 / 3.0) * out);
                return place.x * a + place.y * b + place.z * c - p;
            }
            normal = n.x * a + n.y * b + n.z * c;
            // A plate and a terrain show the side the camera is on.
            if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
            float3 d = target - local;
            return d.x * a + d.y * b + d.z * c;
        }

        // A stream particle of rain or a fountain held at 0.5 or more that has left the bottom
        // re-enters: the rain at the top with the same place across, the fountain at its mouth
        // with its launch. True when it did, so the kernel moves its last position too, and
        // no streak or trail draws the jump. Its identity stays: only `p` and `v` change.
        static bool shapeWrap(thread float3 &p, thread float3 &v, uint id,
                              constant FlockUniforms &u) {
            bool first = uint(u.shapeKinds.x + 0.5) == 13u;
            bool second = uint(u.shapeKinds.z + 0.5) == 13u;
            if (!first && !second) return false;
            float total = u.shapeWeights.x + u.shapeWeights.y;
            float slot = first ? u.shapeWeights.x : u.shapeWeights.y;
            if (u.shapeLook.w * slot < 0.5 * total) return false;
            float4 h = shapeNumbers(id);
            if (h.x >= u.shapeExtra.z) return false;
            float R = u.shapeWeights.z;
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float along = dot(p, a);
            if (along >= shapeBottom * R) return false;
            float variant = first ? u.shapeKinds.y : u.shapeKinds.w;
            if (variant < 0.5) {
                p += (-shapeBottom * R - along) * a;
                return true;
            }
            float2 out = float2(cos(shapeTau * h.y), sin(shapeTau * h.y));
            float2 at = 0.05 * R * sqrt(h.z) * out;
            p = shapeMouth * R * a + at.x * b + at.y * c;
            v = R * (1.4 + 0.3 * h.w) * a + 0.25 * R * (out.x * b + out.y * c);
            return true;
        }

        """
}
