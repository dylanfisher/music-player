/// The HDR accents (ADR 0257, 99t6): the light a hit adds to a particle, carried to the last
/// pass in the scene's alpha, and the orbs' light, rolled off on a curve of their own toward
/// the screen's headroom less a margin, above the flock's, which keeps `highlightRoom`. Spliced
/// into `FlockShaders.source` before the drawing passes, which use it. Only the library
/// compiled with `accentMacro` at 1 runs any of it (`FlockPipelines.accented`).
extension FlockShaders {
    /// The preprocessor macro that compiles the accents' code in, 1, or leaves it out, 0.
    static let accentMacro = "DRAW_ACCENTS"

    static let accents = """
        // Whether this library draws the accents. A screen with no room for them runs the
        // library compiled without, where every line that reads it is left out, so its draw,
        // tile and tone passes are the ones from before the accents.
        #ifndef \(accentMacro)
        #define \(accentMacro) 0
        #endif
        constant bool drawAccents = \(accentMacro);
        constant float accentEase = \(FlockRenderer.accentEase);
        constant float highlightRoom = \(FlockRenderer.highlightRoom);
        constant float accentShoulder = \(FlockRenderer.accentShoulder);
        constant float accentReach = \(FlockRenderer.accentReach);
        constant float accentHeldFrom = \(FlockRenderer.accentHeld.lowerBound);
        constant float accentHeldAt = \(FlockRenderer.accentHeld.upperBound);

        // The share of a struck particle's light that the hit adds: a hit multiplies its light
        // by 1 + hits.z times `struck` (the comets' glow, which isn't kept, stays with the
        // mass).
        static float accentShare(half struck, constant FlockUniforms &u) {
            if (!drawAccents) return 0.0;
            float added = u.hits.z * float(struck);
            return added / (1.0 + added);
        }

        // The accent light a particle's `color` adds to a pixel's alpha: its share of the
        // color's mean channel. Added up over the particles a pixel holds, the alpha is the
        // pixel's accent light, in the same units as its color, not a share.
        static half accentOf(half3 color, half struck, constant FlockUniforms &u) {
            if (!drawAccents) return 0.0h;
            float3 rgb = float3(color);
            return half(accentShare(struck, u) * (rgb.r + rgb.g + rgb.b) * (1.0 / 3.0));
        }

        // The highest the flock's light rolls off toward: two units over the knee, and `extra`
        // more while little of the frame is bright (u.ceiling.z), never past the headroom.
        static float flockCap(float knee, float headroom, float extra = 0.0) {
            return min(headroom, knee + highlightRoom + extra);
        }

        // The highest an accent rolls off toward: the headroom less `margin`, never under the
        // knee plus `highlightRoom`, never past the headroom.
        static float accentPeak(float knee, float headroom, float margin) {
            return min(headroom, max(knee + highlightRoom, headroom - margin));
        }

        // How much of the accents goes on their own curve at u.tone's headroom and knee: none
        // where their peak is the flock's cap (`FlockRenderer.accentRoom`), all once it is
        // `accentEase` past it, so the switch to the accents' pipelines at the cap changes
        // nothing.
        static float accentSplit(constant FlockUniforms &u) {
            float room = accentPeak(u.tone.y, u.tone.x, u.raster.z)
                - flockCap(u.tone.y, u.tone.x, u.ceiling.z);
            return smoothstep(0.0, accentEase, room);
        }

        // `accent` added to `light`, the flock's light already rolled off: unchanged up to
        // `accentShoulder` under the accent's peak (or the knee, or where the flock's light
        // already is, whichever is highest), then a curve with slope 1 there that nears the
        // peak. `held`, 0 to 1, brings the peak down to the flock's cap and the curve's start
        // to the knee, where a pixel's surroundings are lit by accents as much as it is, so a
        // hit across the whole flock adds no area at the accents' peak. With the flock's cap
        // raised by `extra` the held peak stays the usual cap, or the flock's own light there.
        static float3 accented(float3 light, float3 accent, float knee, float headroom,
                               float margin, float held, float extra = 0.0) {
            float flock = max(light.r, max(light.g, light.b));
            float cap = flockCap(knee, headroom);
            if (extra > 0.0) cap = max(cap, flock);
            float top = mix(accentPeak(knee, headroom, margin), cap, held);
            float3 sum = light + accent;
            float brightest = max(sum.r, max(sum.g, sum.b));
            float from = max(flock, max(knee, mix(top - accentShoulder, knee, held)));
            if (brightest <= from) return sum;
            float room = top - from;
            float rolled = room > 1e-4 ? from + room * (1.0 - exp(-(brightest - from) / room))
                                       : from;
            // Held under the peak where the product rounds past it.
            return min(sum * (rolled / brightest), float3(top));
        }

        // The eight ways `accentHeld` looks, a turn of 45 degrees apart.
        constant float2 accentRing[8] = {
            float2(1.0, 0.0), float2(0.70710678, 0.70710678), float2(0.0, 1.0),
            float2(-0.70710678, 0.70710678), float2(-1.0, 0.0), float2(-0.70710678, -0.70710678),
            float2(0.0, -1.0), float2(0.70710678, -0.70710678)
        };

        // The mean accent light of `texture` at the points `offsets` from `from` that lie on
        // it, each the mean of four pixels, clamped below half float's largest as the color
        // is; with none on it, 0.
        static float accentAround(texture2d<float, access::sample> texture, float2 from,
                                  float2 offsets[8]) {
            constexpr sampler boxSampler(coord::pixel, filter::linear,
                                         address::clamp_to_edge);
            float2 size = float2(texture.get_width(), texture.get_height());
            float sum = 0.0;
            float count = 0.0;
            for (uint index = 0; index < 8u; index++) {
                float2 at = from + offsets[index];
                if (any(at < 0.0) || any(at > size)) continue;
                sum += min(texture.sample(boxSampler, at).a, 60000.0);
                count += 1.0;
            }
            return count > 0.0 ? sum / count : 0.0;
        }

        // How far a pixel's accent is held to the flock's curve: by the accent light around
        // it, at eight points `accentReach` of the frame's height away, against its own
        // `accent`. A line of lightning or a few struck particles light two of the eight at
        // most and are not held; inside a hit across the flock all eight are lit and it is.
        // Only the points on the frame count, so a hit is held at the frame's edge as inside.
        // `tiled` is the accent light around it in the tiles, `lookAround`'s; the scene's drawn
        // by the hardware is read here, at `at`.
        static float accentHeld(float accent, float tiled, float2 at,
                                texture2d<float, access::sample> scene,
                                constant FlockUniforms &u) {
            // Whole pixels, then a half, from a pixel's center: a corner of four pixels, which
            // the linear sample averages.
            float reach = max(floor(accentReach * u.view.y), 1.0);
            float around = tiled;
            if (u.raster.y > 0.5) {
                float2 scaled[8];
                for (uint index = 0; index < 8u; index++) {
                    scaled[index] = (round(accentRing[index] * reach) + 0.5) * u.tone.z;
                }
                around += accentAround(scene, at, scaled);
            }
            return smoothstep(accentHeldFrom, accentHeldAt,
                              around / max(min(accent, 60000.0), 1e-6));
        }
        """
}
