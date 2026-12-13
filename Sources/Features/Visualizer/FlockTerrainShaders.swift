/// The terrains' plate bent in 3D in Metal (ADR 0289), which `FlockFormationShaders` puts
/// before the audio-reactive shapes, whose terrains' places it bends, and the terrains' field
/// round their free particles, which it gathers to the bent sheet. The plate, in the frame of
/// the formations' axis from where the form stands, is x along the axis and yz across it. Its
/// diameter along `u.terrainBend.y`'s way curls through the angle `u.terrainBend.x` on a
/// cylinder (a trough, a half-pipe, a nearly closed tube), the way across it curves by
/// `u.terrainBend.z` of that (a bowl or a saddle), and the two ends turn about the way across
/// by `u.terrainBend.w` (a twist). The bent sheet's middle stays where the flat plate stood.
/// With the bend and the twist both 0 no caller runs it. Here too the song's pulls (ADR 0293),
/// wells the spectrum's bands feed, which take a terrain's held particles off their rings.
enum FlockTerrainShaders {
    static let source = """
        // sin(x) / x, 1 at 0.
        static float terrainSinc(float x) {
            return abs(x) < 1e-4 ? 1.0 : sin(x) / x;
        }

        // Whether the plate is bent or twisted at all.
        static bool terrainBends(constant FlockUniforms &u) {
            return u.terrainBend.x != 0.0 || u.terrainBend.w != 0.0;
        }

        // How far along the axis the bent plate's middle has moved, for a plate of radius
        // `W` bent through `theta`: the mean lift of its diameter, which is taken off so the
        // body stays where the flat plate stood.
        static float terrainSag(float theta, float W) {
            return theta < 1e-3 ? W * theta / 12.0
                                : 2.0 * W / theta * (1.0 - terrainSinc(0.5 * theta));
        }

        // The ways across the plate the bend's diameter and the line across it run.
        static void terrainWays(constant FlockUniforms &u, thread float2 &e1, thread float2 &e2) {
            e1 = float2(cos(u.terrainBend.y), sin(u.terrainBend.y));
            e2 = float2(-e1.y, e1.x);
        }

        // The place on the plate of radius `W` at `at` across the axis and `height` along
        // it, whose surface slopes by `slope`, bent: the place and, in `n`, its normal.
        static float3 terrainBent(float2 at, float height, float2 slope, float W,
                                  constant FlockUniforms &u, thread float3 &n) {
            float4 B = u.terrainBend;
            float2 e1, e2;
            terrainWays(u, e1, e2);
            float pu = dot(at, e1);
            float pv = dot(at, e2);
            // The curve along the bend's diameter, per unit, and the other way's.
            float k = B.x / (2.0 * W);
            float across = B.z * k;
            float h = height + 0.5 * across * pv * pv;
            // The flat normal as (along the axis, along the bend, across it).
            float3 flat = normalize(float3(1.0, -dot(slope, e1), -dot(slope, e2) - across * pv));
            float a = k * pu;
            float sa = sin(a);
            float ca = cos(a);
            // The point of the arc at `pu`, its radius 1 / k, lifted along its normal.
            float Pu = pu * terrainSinc(a) - h * sa;
            float Pn = pu * sin(0.5 * a) * terrainSinc(0.5 * a) + h * ca - terrainSag(B.x, W);
            float Nu = flat.y * ca - flat.x * sa;
            float Nn = flat.y * sa + flat.x * ca;
            // The twist turns the bend's plane about the way across.
            float t = B.w * pv / (2.0 * W);
            float st = sin(t);
            float ct = cos(t);
            float2 P = float2(ct * Pu - st * Pn, st * Pu + ct * Pn);
            float2 N = float2(ct * Nu - st * Nn, st * Nu + ct * Nn);
            n = float3(N.y, N.x * e1 + flat.z * e2);
            return float3(P.y, P.x * e1 + pv * e2);
        }

        // A point `q` near the bent plate of radius `W`, unbent: its height from the sheet
        // and its place across the axis as if the plate were flat; in `up` and `along` the
        // bent sheet's ways there that the flat plate's axis and the bend's diameter take, so
        // a way worked out on the flat plate is turned onto the sheet (`terrainOnto`).
        static float3 terrainUnbent(float3 q, float W, constant FlockUniforms &u,
                                    thread float3 &up, thread float3 &along) {
            float4 B = u.terrainBend;
            float2 e1, e2;
            terrainWays(u, e1, e2);
            float pv = dot(q.yz, e2);
            float t = B.w * pv / (2.0 * W);
            float st = sin(t);
            float ct = cos(t);
            float qu = dot(q.yz, e1);
            float pu = ct * qu + st * q.x;
            float pn = -st * qu + ct * q.x + terrainSag(B.x, W);
            float k = B.x / (2.0 * W);
            float a;
            float height;
            float u0;
            if (k < 1e-3) {
                // Nearly flat, where the circle's radius would lose the float's precision.
                a = k * pu;
                height = pn - 0.5 * k * pu * pu;
                u0 = pu;
            } else {
                float rho = 1.0 / k;
                a = atan2(pu, rho - pn);
                height = rho - length(float2(pu, rho - pn));
                u0 = rho * a;
            }
            float sa = sin(a);
            float ca = cos(a);
            float2 U = float2(ca, sa);
            float2 N = float2(-sa, ca);
            U = float2(ct * U.x - st * U.y, st * U.x + ct * U.y);
            N = float2(ct * N.x - st * N.y, st * N.x + ct * N.y);
            up = float3(N.y, N.x * e1);
            along = float3(U.y, U.x * e1);
            // Off the bowl or saddle the way across curves by.
            height -= 0.5 * B.z * k * pv * pv;
            return float3(height, u0 * e1 + pv * e2);
        }

        // A way `w` worked out on the flat plate turned onto the bent sheet, with the ways
        // `terrainUnbent` gave.
        static float3 terrainOnto(float3 w, float3 up, float3 along, constant FlockUniforms &u) {
            float2 e1, e2;
            terrainWays(u, e1, e2);
            return w.x * up + dot(w.yz, e1) * along + dot(w.yz, e2) * float3(0.0, e2);
        }

        // The song's pulls on a terrain (ADR 0293): seven wells, each fed by its own band,
        // the second, fourth, and so on to the fourteenth, drifting round the plate each its
        // own way at this many radians a second.
        constant int terrainWells = 7;
        constant float terrainWellDrift = 0.07;
        // How far out the wells stand, how wide each pulls, in plate radii, and the share of
        // its distance a particle at a well's middle is drawn in by at the band's full level.
        constant float terrainWellOut = 0.8;
        constant float terrainWellWidth = 0.32;
        constant float terrainWellDraw = 0.2;
        // How far a well raises or sinks the sheet, in plate radii, at no level and at full.
        constant float terrainWellRest = 0.1;
        constant float terrainWellLift = 0.5;

        // The song's pulls at `q` on the flat plate of radius `W`: in `move` how far across
        // the plate they draw a particle there, toward the wells its bands feed; returned how
        // far they raise it, every other well a column up and the rest a well down, each by
        // its band's level, and in `slope` that height's slope.
        static float terrainPulls(float2 q, float W, constant FlockUniforms &u,
                                  thread float2 &move, thread float2 &slope) {
            float t = u.shapeParams.x;
            move = float2(0.0);
            slope = float2(0.0);
            float lift = 0.0;
            float width = terrainWellWidth * W;
            for (int i = 0; i < terrainWells; i++) {
                float fi = float(i);
                float side = i % 2 == 0 ? 1.0 : -1.0;
                float angle = 2.39996 * fi + side * terrainWellDrift * t;
                float2 center = terrainWellOut * W * sqrt(fract(0.618034 * (fi + 0.5)))
                    * float2(cos(angle), sin(angle));
                uint band = uint(2 * i + 1);
                float level = u.shapeBands[band >> 2u][band & 3u];
                float2 off = center - q;
                float near = exp(-dot(off, off) / (width * width));
                move += terrainWellDraw * level * near * off;
                float height = side * W * (terrainWellRest + terrainWellLift * level) * near;
                lift += height;
                slope += height * 2.0 * off / (width * width);
            }
            return lift;
        }

        // The share of the way back to its even place on the plate a pulled particle is
        // drawn each step, so the wells gather the sheet without emptying the rest of it.
        constant float terrainHome = 0.05;

        // A terrain's held particle at `local`, from where the plate of radius `W` stands,
        // under the song's pulls (ADR 0293): no longer on its ring but where it is on the
        // sheet, raised or sunk by the wells and drawn toward them, the sheet's own height
        // and slope there (the wave terrain's waves, or the landscape's bands from the middle
        // out, eased between rings), and the whole bent as the plate is. Mixed with its ring
        // place at `at` and `height`, sloping by `slope`, by `u.terrainWave.z`; in `n` the
        // normal, mixed alike. `h` is the particle's numbers.
        static float3 terrainPulled(uint kind, float2 at, float height, float2 slope, float4 h,
                                    float3 local, float W, constant FlockUniforms &u,
                                    thread float3 &n) {
            bool bends = terrainBends(u);
            float3 ringN = normalize(float3(1.0, -slope));
            float3 ring = bends ? terrainBent(at, height, slope, W, u, ringN)
                                : float3(height, at);
            float3 up;
            float3 along;
            float3 q = bends ? terrainUnbent(local, W, u, up, along) : local;
            float r = length(q.yz);
            float2 even = W * sqrt(h.y) * float2(cos(shapeTau * h.x), sin(shapeTau * h.x));
            float2 rise;
            float lift;
            if (kind == 9u) {
                float A = W * (0.06 + 0.22 * u.shapeExtra.w) * u.terrainWave.x;
                float k = shapeTau / (0.8 * W) * u.terrainWave.y;
                float wa = k * q.y - u.shapeParams.x;
                float wc = 0.7 * k * q.z + 1.3 * u.shapeParams.x;
                lift = A * (sin(wa) + 0.6 * sin(wc));
                rise = A * float2(k * cos(wa), 0.42 * k * cos(wc));
            } else {
                float x = clamp(r / W * 16.0 - 0.5, 0.0, 15.0);
                uint i0 = uint(x);
                uint i1 = min(i0 + 1u, 15u);
                float l0 = u.shapeBands[i0 >> 2u][i0 & 3u];
                float l1 = u.shapeBands[i1 >> 2u][i1 & 3u];
                lift = W * (-0.25 + 0.6 * mix(l0, l1, fract(x)));
                rise = 0.6 * (l1 - l0) * 16.0 * q.yz / max(r, 1e-4);
            }
            float2 move;
            float2 wells;
            lift += terrainPulls(q.yz, W, u, move, wells);
            rise += wells;
            float2 across = q.yz + move + terrainHome * (even - q.yz);
            float3 pulledN = normalize(float3(1.0, -rise));
            float3 pulled = bends ? terrainBent(across, lift, rise, W, u, pulledN)
                                  : float3(lift, across);
            float s = saturate(u.terrainWave.z);
            n = normalize(mix(ringN, pulledN, s));
            return mix(ring, pulled, s);
        }

        // The terrains' field round a free particle at `local`, from where the plate of
        // radius `W` stands, on the bent plate: in `d` how far it is from the sheet or past
        // its rim, in `n` the way out from it, and in `tangent` the way its field streams:
        // round the axis on a flat plate, across the bend on a curled one, so in a tube it
        // streams round through it, the two ways' sides kept so they never cancel.
        static void terrainAround(float3 local, float W, constant FlockUniforms &u,
                                  thread float &d, thread float3 &n, thread float3 &tangent) {
            float3 up;
            float3 along;
            float3 q = terrainUnbent(local, W, u, up, along);
            float r = length(q.yz);
            float2 out = q.yz / max(r, 1e-4);
            float3 off = float3(q.x, max(r - W, 0.0) * out);
            d = length(off);
            float2 e1, e2;
            terrainWays(u, e1, e2);
            float2 round = float2(-out.y, out.x);
            float2 way = float2(dot(round, e1), dot(round, e2));
            float2 across = float2(way.x >= 0.0 ? 1.0 : -1.0, 0.0);
            way = normalize(mix(way, across, saturate(u.terrainBend.x / M_PI_F)));
            tangent = terrainOnto(float3(0.0, way.x * e1 + way.y * e2), up, along, u);
            n = terrainOnto(off / max(d, 1e-4), up, along, u);
        }

        """
}
