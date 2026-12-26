/// Dense light (ADR 0285, ADR 0579): where the light around a pixel passes the knee, as in a dense
/// body of the flock, the pixel is lit by how it stands against that light, so the body's folds,
/// strands and gradients show in the range the screen has instead of all at the roll-off's cap.
/// Spliced into `FlockShaders.source` after the accents, whose ring and cap it uses.
extension FlockShaders {
    /// For the last pass's vertices, which come before the rest.
    static let denseNear = """
        // Whether the light around some pixel of tile `number` may pass the knee, by the most
        // `lookAround` noted for it and the tiles beside it, whose blocks a pixel at its edge reads
        // too: the half drawn's in `bare` and the held one's. A hundredth less, for the halves they
        // are kept in.
        static bool denseNear(const device uint *bare, const device uint *held, uint number,
                              uint across, constant FlockUniforms &u) {
            uint2 tiles = uint2(across, (uint(u.view.y) + \(LineTiles.tileSide - 1)u)
                                    / \(LineTiles.tileSide)u);
            uint2 tile = uint2(number % across, number / across);
            uint2 low = max(tile, 1u) - 1u;
            uint2 high = min(tile + 1u, tiles - 1u);
            half2 most = 0.0h;
            for (uint y = low.y; y <= high.y; y++) {
                for (uint x = low.x; x <= high.x; x++) {
                    uint at = y * across + x;
                    most = max(most, half2(as_type<half>(ushort(bare[at] >> 16u)),
                                           as_type<half>(ushort(held[at] >> 16u))));
                }
            }
            float around = float(most.x) + (u.raster.x > 1.5 ? float(most.y) : 0.0);
            return u.dense.x > 0.0 && around * u.ceiling.y > 0.99 * u.tone.y;
        }

        """

    static let denseLight = """
        constant float denseReach = \(FlockRenderer.denseReach);
        constant float denseWhite = \(FlockRenderer.denseWhite);
        constant float denseRise = \(FlockRenderer.denseRise);
        constant float denseContrast = \(FlockRenderer.denseContrast);
        constant float denseUsual = \(FlockRenderer.denseUsual);
        constant float denseLevel = \(FlockRenderer.denseLevel);
        constant float densePale = \(FlockRenderer.densePale);

        // The mean brightest channel of the flock's light at the eight points of `accentRing`,
        // `denseReach` of the frame's height from `pixel`, the dimmer half of the eight only, in
        // the scene drawn by the hardware, at `at`, each the mean of four pixels; the tiles'
        // is `lookAround`'s. A convex knot
        // beside the pixel holds four of them at most, so it raises no level round itself,
        // where the mean of all eight cut a halo scalloped by them into the body there.
        // Points off the frame don't count, and as many fewer are left out; with none on it,
        // 0. In the scene's units, before the ceiling. Each pixel turns the ring and sets its
        // radius by its own hash, the same every frame: with one ring for all, the steps as
        // points cross a knot's edge drew an eight-pointed star inside it, and so they break
        // into grain.
        static float denseAround(float2 pixel, float2 at, texture2d<float, access::sample> scene,
                                 constant FlockUniforms &u) {
            constexpr sampler boxSampler(coord::pixel, filter::linear, address::clamp_to_edge);
            uint seed = hash(uint(pixel.x) + (uint(pixel.y) << 14));
            // A turn of up to an eighth, the ring's own step, at 0.75 to 1.25 of the reach.
            float turn = float(seed >> 16) * (M_PI_F / 4.0 / 65536.0);
            float reach = max(denseReach * u.view.y
                                  * (0.75 + float(seed & 0xffffu) * (0.5 / 65536.0)), 1.0);
            float2 way = float2(cos(turn), sin(turn)) * reach;
            float2 sceneSize = float2(scene.get_width(), scene.get_height());
            float sum = 0.0;
            uint count = 0u;
            float4 high = float4(0.0); // the four brightest so far, the brightest first
            for (uint index = 0; index < 8u; index++) {
                float2 ring = accentRing[index];
                float2 offset = round(float2(ring.x * way.x - ring.y * way.y,
                                             ring.x * way.y + ring.y * way.x));
                // A corner of four pixels, which the linear sample averages.
                float2 point = at + (offset + 0.5) * u.tone.z;
                if (any(point < 0.0) || any(point > sceneSize)) continue;
                float3 light = clamp(scene.sample(boxSampler, point).rgb, 0.0, 60000.0);
                float brightest = max(light.r, max(light.g, light.b));
                sum += brightest;
                count++;
                high = max(high, min(float4(60000.0, high.xyz), brightest));
            }
            uint left = count / 2u;
            for (uint index = 0; index < left; index++) sum -= high[index];
            return count > 0u ? max(sum, 0.0) / float(count - left) : 0.0;
        }

        // `light` shaded by its share of the light `around` it, where that passes the knee: a
        // body's usual pixel lands `denseLevel` rooms over the knee and `denseRise` more for each
        // factor of e `around` passes it by, and one under or over it by the ratio to the power
        // `denseContrast`, under the knee too, so a gap or the shaded side of a fold is dark.
        // Never brighter than it was, and eased in from an `around` at the knee to one e times it.
        // Its white, the least channel, comes down less than its color (`denseWhite`) for the
        // area, then with the pixel's own shade: a fold's dark side is the richer in color and its
        // crest the paler, so the shading isn't gray. All to the power `strength`. A pixel whose
        // surroundings are under the knee (a spark, a line, a small hit) is unchanged.
        static float3 denser(float3 light, float around, float knee, float headroom,
                             float strength) {
            float brightest = max(light.r, max(light.g, light.b));
            if (strength <= 0.0 || around <= knee || brightest <= 0.0) return light;
            float room = max(flockCap(knee, headroom) - knee, 1e-4);
            float passed = log(around / knee);
            float share = strength * smoothstep(0.0, 1.0, passed);
            float level = knee + room * (denseLevel + denseRise * passed);
            float usual = denseUsual * around;
            float shade = pow(brightest / usual, denseContrast);
            float top = brightest * pow(min(level * shade / brightest, 1.0), share);
            float low = max(min(light.r, min(light.g, light.b)), 0.0);
            float white = pow(mix(1.0, min(level / usual, 1.0), share), denseWhite)
                * min(mix(1.0, shade, share), densePale);
            white = min(low * white, brightest);
            return (light - low + white) * (top / max(brightest - low + white, 1e-6));
        }
        """
}
