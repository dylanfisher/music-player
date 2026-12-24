import Choreography

/// The shape library's audio-reactive formations in Metal (ADR 0260, wave 2), which
/// `FlockFormationShaders` puts before its own source: `shapeDelta` hands every kind from 8 up
/// to `shapeMusicDelta`, so the wave-1 kinds and no shape at all never reach this code. Places
/// (cymatics, the terrains, the nova, the sub-flocks, the hovering share of the streams) are
/// springs, as wave 1's are; flows (the attractor, the rain) steer the velocity instead,
/// and a stream that leaves the bottom re-enters at its top (`shapeWrap`).
enum FlockMusicShaders {
    static let source = """
        // A flow's steering toward its velocity, per second at the shape's full weight,
        // whatever the formation pull: a particle lags the flow by under 0.05 R at its
        // fastest and doesn't cut the attractor's corners into smaller loops. `shapeHold`
        // multiplies a delta by the pull, which a flow divides out (`perPull`).
        constant float shapeFlowRate = 10.0;
        // The attractor's spring back inside, per second per radius past it.
        constant float shapeInside = 4.0;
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
        // The rain's wrap and its cloud, along the axis in radii.
        constant float shapeBottom = -0.9;
        constant float shapeCloud = 0.85;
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

        // The attractor's field at `q`, in its own coordinates, for variant 0 Lorenz, 1 Aizawa.
        // A showing's Lorenz flow (ADR 0303) takes its ρ and σ as offsets in `form`, z and w;
        // at 0 the textbook flow's own line runs, so it rounds as it did.
        static float3 shapeAttractor(float variant, float3 q, float4 form) {
            if (variant < 0.5 && (form.z != 0.0 || form.w != 0.0)) {
                float sigma = 10.0 + form.w;
                float rho = 28.0 + form.z;
                return float3(sigma * (q.y - q.x), q.x * (rho - q.z) - q.y,
                              q.x * q.y - (8.0 / 3.0) * q.z);
            }
            if (variant < 0.5) {
                return float3(10.0 * (q.y - q.x), q.x * (28.0 - q.z) - q.y,
                              q.x * q.y - (8.0 / 3.0) * q.z);
            }
            float zb = q.z - 0.7;
            return float3(zb * q.x - 3.5 * q.y, 3.5 * q.x + zb * q.y,
                          0.6 + 0.95 * q.z - q.z * q.z * q.z / 3.0
                              - (q.x * q.x + q.y * q.y) * (1.0 + 0.25 * q.z)
                              + 0.1 * q.z * q.x * q.x * q.x);
        }

        // Each attractor's scale, its coordinates per radius, and the center it is moved to,
        // its third coordinate along the axis.
        // A showing's Lorenz flow scales by its ρ and centers 3 under it, so its figure keeps
        // its size in the shape's radius as the wings open.
        static float4 shapeAttractorFrame(float variant, float4 form) {
            if (variant < 0.5 && form.z != 0.0) {
                float rho = 28.0 + form.z;
                return float4(rho, 0.0, 0.0, rho - 3.0);
            }
            if (variant < 0.5) return float4(28.0, 0.0, 0.0, 25.0);
            return float4(1.6, 0.0, 0.0, 0.7);
        }

        // The audio-reactive kinds' `shapeDelta`: for a place, how far `p` is from it, in world
        // units; for a flow, its steering over the pull. `top` takes the speed the shape needs
        // past the flock's top speed, 0 for none.
        static float3 shapeMusicDelta(uint kind, float variant, float3 p, float3 v, float4 h,
                                      float3 a, float3 b, float3 c, constant FlockUniforms &u,
                                      thread float3 &normal, thread float &top) {
            if (steerOneField) kind = steerFieldKind;
            float R = u.shapeWeights.z;
            // The pull `shapeHold` multiplies a delta by is the shapes' weight times the
            // formation pull: a flow's delta is over the pull alone, so it keeps its rate.
            float perPull = u.shapeLook.w / max(u.shapeWeights.x + u.shapeWeights.y, 1e-4);
            // A stream's speed past the top comes and goes with the shapes' weight, as its pull
            // does, so a fade slows it over the fade, not in the frame the weight reaches 0
            // (rule 4).
            float weight = saturate(u.shapeLook.w);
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
                // ripples, or the ring's band raises, the lowest band in the middle. The disc
                // stands where the organic treatment puts the form (ADR 0287) and bends as its
                // showing draws (ADR 0289); the wave terrain's waves are its showing's too.
                local -= R * u.organicF.xyz;
                float ring;
                float2 slope;
                float height;
                float2 at;
                if (kind == 9u) {
                    at = shapeRing(h.xy, R, shapeRings, ring);
                    float A = R * (0.06 + 0.22 * u.shapeExtra.w) * u.terrainWave.x;
                    float k = shapeTau / (0.8 * R) * u.terrainWave.y;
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
                // The form and its field as one body (ADR 0282): uneven rings, with gaps.
                float spring = u.oneBody.x > 0.0
                    ? oneBodyRing(at, height, ring, kind == 9u ? shapeRings : shapeBandRings, h,
                                  R, u)
                    : 1.0;
                if (u.terrainWave.z > 0.0) {
                    // The song's pulls raise its relief and gather its particles (ADR 0293),
                    // off the rings, and off their gaps' spring too, which goes ring by ring.
                    float3 place = terrainPulled(kind, h, local, R, u, n);
                    normal = n.x * a + n.y * b + n.z * c;
                    if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                    float3 d = shapeLineSpring * (place - local);
                    return d.x * a + d.y * b + d.z * c;
                }
                if (terrainBends(u)) {
                    float3 place = terrainBent(at, height, slope, R, u, n);
                    normal = n.x * a + n.y * b + n.z * c;
                    if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                    float3 d = spring * shapeLineSpring * (place - local);
                    return d.x * a + d.y * b + d.z * c;
                }
                n = normalize(float3(1.0, -slope));
                normal = n.x * a + n.y * b + n.z * c;
                if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                float3 d = spring * shapeLineSpring * (float3(height, at) - local);
                return d.x * a + d.y * b + d.z * c;
            } else if (kind == 11u) {
                // The attractor: the velocity steered along its field at the flows' speed,
                // even along it, so its slow parts don't crowd to white, and a soft spring
                // back inside 1.15 radii, past the farthest of its loops.
                float4 frame = shapeAttractorFrame(variant, u.shapeForm);
                float3 q = float3(local.y, local.z, local.x) * (frame.x / R) + frame.yzw;
                float3 field = shapeAttractor(variant, q, u.shapeForm);
                float3 along = float3(field.z, field.x, field.y);
                along /= max(length(along), 1e-4);
                float3 t = along.x * a + along.y * b + along.z * c;
                float speed = u.shapeExtra.y * R;
                top = 1.2 * speed * weight;
                float out = max(length(local) - 1.15 * R, 0.0);
                // Lit between a thread turned to the camera and the solid it fills, outward
                // from its center, a third of the way: its far side is turned partly from the light,
                // for depth, but not into the dark, where its strands would go unseen.
                float3 view = u.noteShape.xyz;
                float3 facing = dot(view, t) * t - view;
                normal = normalize(0.6 * p / max(length(p), 1e-4)
                                   + facing / max(length(facing), 1e-4) + 1e-4);
                return perPull * (shapeFlowRate * (speed * t - v)
                                  - shapeInside * out * p / max(length(p), 1e-4));
            } else if (kind == 12u) {
                // The nova: a shell at the radius its timer sets (`ShapeKind.novaRadius`), as
                // thin as the sphere's.
                float z = 2.0 * h.x - 1.0;
                float phi = shapeTau * h.y;
                float s = sqrt(max(1.0 - z * z, 0.0));
                n = float3(z, s * cos(phi), s * sin(phi));
                float shell = \(ShapeKind.novaRadii.rest)
                    + \(ShapeKind.novaRadii.full - ShapeKind.novaRadii.rest) * u.shapeExtra.x;
                target = R * shell * (0.9 + 0.2 * h.z) * n;
            } else if (kind == 13u && variant >= 0.5) {
                // The fountain: its jets (ADR 0283) move it, in `fountainAround`, from the
                // normal and the top speed set here: the streams' share lit outward from the
                // axis, with room to 2.2 radii a second, the rest across it, as rain's are.
                if (h.x < u.shapeExtra.z) {
                    float2 out = local.yz / max(length(local.yz), 1e-4);
                    normal = out.x * b + out.y * c;
                    top = 2.2 * R * weight;
                } else {
                    normal = a;
                    if (dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
                }
                return float3(0.0);
            } else if (kind == 13u) {
                // Rain: a share falls in streams, the rest hovers in a disc, the rain's cloud.
                float2 home = 0.7 * R * sqrt(h.y) * float2(cos(shapeTau * h.w), sin(shapeTau * h.w));
                // A drop that leaves the streams as their share falls keeps falling, to
                // re-enter at the top, instead of springing up through the rain to the cloud.
                bool falling = local.x < R * (shapeCloud - 0.1);
                // Each drop at its own speed, 0.6 to 1.4 of the rain's, so drops that left the
                // cloud together spread down the columns instead of falling in bands.
                float speed = u.shapeExtra.y * R * (0.6 + 0.8 * h.z);
                if (h.x < u.shapeExtra.z || falling) {
                    // Lit outward from the axis, so a stream's far side is turned from the
                    // light.
                    float2 out = local.yz / max(length(local.yz), 1e-4);
                    normal = out.x * b + out.y * c;
                    top = 1.2 * speed * weight;
                    float2 aside = 0.3 * (home - local.yz);
                    return perPull * shapeFlowRate * (-speed * a - v) + aside.x * b
                        + aside.y * c;
                }
                target = float3(R * shapeCloud + 0.06 * R * (h.z - 0.5), home);
                // A drop that re-entered above the cloud comes in at its stream's speed: it
                // keeps what it has past the top, up to that speed, losing it at the soft
                // limits' rate past their ceiling, so it slows into the cloud over a few frames
                // and doesn't stop dead in the frame it enters it (rule 4). Not by the weight:
                // what it carries already eases.
                top = min(1.2 * speed,
                          length(v) * exp(-\(FlockSpeedShaders.ceilingRate) * u.motion.x));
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
            // The nova's shell, lit outward, so its far side is turned from the light.
            normal = n.x * a + n.y * b + n.z * c;
            float3 d = target - local;
            return d.x * a + d.y * b + d.z * c;
        }

        // A held particle on rain, its own wipe on the streams' slot and the shape past the
        // particle's own weight, that has left the bottom (a stream's or a drop's still falling
        // from one) re-enters at the top with the same place across. True when it did, so the
        // kernel moves its last position too, and no streak or trail draws the jump. Its
        // identity stays: only `p` changes. Each particle's weight, 0.1 to 0.9 by its own
        // number, spreads the start across the fade in, so drops appear in the cloud a few at
        // a time and not as a sheet in one frame (rule 4); a fade out stops them the same way.
        // The fountain's jets (ADR 0283) carry their particles round without a jump.
        static bool shapeWrap(thread float3 &p, thread float3 &v, uint id,
                              constant FlockUniforms &u) {
            if (!steerMusic || (steerOneField && steerFieldKind != 13u)) return false;
            bool first = uint(u.shapeKinds.x + 0.5) == 13u;
            bool second = uint(u.shapeKinds.z + 0.5) == 13u;
            if (!first && !second) return false;
            if (u.shapeLook.w < 0.1 + 0.8 * random01(id * 7u + 203u)) return false;
            float4 h = shapeNumbers(id);
            float onSecond = shapeSecond(h, id, p, 1.0, u);
            if (!(onSecond < 0.5 ? first : second)) return false;
            float variant = onSecond >= 0.5 ? u.shapeKinds.w : u.shapeKinds.y;
            if (variant >= 0.5) return false;
            float R = u.shapeWeights.z;
            float3 a = u.axis.xyz;
            float along = dot(p, a);
            if (along >= shapeBottom * R) return false;
            p += (-shapeBottom * R - along) * a;
            return true;
        }

        """
}
