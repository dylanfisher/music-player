/// The terrains' plate bent in 3D in Metal (ADR 0289), which `FlockFormationShaders` puts
/// before the audio-reactive shapes, whose terrains' places it bends, and the terrains' field
/// round their free particles, which it gathers to the bent sheet. The plate, in the frame of
/// the formations' axis from where the form stands, is x along the axis and yz across it. Its
/// diameter along `u.terrainBend.y`'s way curls through the angle `u.terrainBend.x` on a
/// cylinder (a trough, a half-pipe, a nearly closed tube), the way across it curves by
/// `u.terrainBend.z` of that (a bowl or a saddle), and the two ends turn about the way across
/// by `u.terrainBend.w` (a twist). The bent sheet's middle stays where the flat plate stood.
/// With the bend and the twist both 0 no caller runs it.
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
