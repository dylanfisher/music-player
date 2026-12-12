/// The HDR accents (ADR 0257, 99t6): the light a hit adds to a particle, carried to the last
/// pass in the scene's alpha, and the orbs' light, rolled off on a curve of their own toward
/// the screen's headroom less a margin, above the flock's, which keeps `highlightRoom`. Spliced
/// into `FlockShaders.source` before the drawing passes, which use it.
extension FlockShaders {
    static let accents = """
        constant float highlightRoom = \(FlockRenderer.highlightRoom);
        constant float accentShoulder = \(FlockRenderer.accentShoulder);
        constant float accentReach = \(FlockRenderer.accentReach);
        constant float accentHeldFrom = \(FlockRenderer.accentHeld.lowerBound);
        constant float accentHeldAt = \(FlockRenderer.accentHeld.upperBound);

        // The share of a struck particle's light that the hit adds: a hit multiplies its light
        // by 1 + hits.z times `struck` (the comets' glow, which isn't kept, stays with the
        // mass).
        static float accentShare(half struck, constant FlockUniforms &u) {
            float added = u.hits.z * float(struck);
            return added / (1.0 + added);
        }

        // The accent light a particle's `color` adds to a pixel's alpha: its share of the
        // color's mean channel. Added up over the particles a pixel holds, the alpha is the
        // pixel's accent light, in the same units as its color, not a share.
        static half accentOf(half3 color, half struck, constant FlockUniforms &u) {
            float3 rgb = float3(color);
            return half(accentShare(struck, u) * (rgb.r + rgb.g + rgb.b) * (1.0 / 3.0));
        }

        // The highest the flock's light rolls off toward: two units over the knee, never past
        // the headroom.
        static float flockCap(float knee, float headroom) {
            return min(headroom, knee + highlightRoom);
        }

        // The highest an accent rolls off toward: the headroom less `margin`, never under the
        // knee plus `highlightRoom`, never past the headroom.
        static float accentPeak(float knee, float headroom, float margin) {
            return min(headroom, max(knee + highlightRoom, headroom - margin));
        }

        // `accent` added to `light`, the flock's light already rolled off: unchanged up to
        // `accentShoulder` under the accent's peak (or the knee, or where the flock's light
        // already is, whichever is highest), then a curve with slope 1 there that nears the
        // peak. `held`, 0 to 1, brings the peak down to the flock's cap and the curve's start
        // to the knee, where a pixel's surroundings are lit by accents as much as it is, so a
        // hit across the whole flock adds no area at the accents' peak.
        static float3 accented(float3 light, float3 accent, float knee, float headroom,
                               float margin, float held) {
            float top = mix(accentPeak(knee, headroom, margin), flockCap(knee, headroom), held);
            float3 sum = light + accent;
            float brightest = max(sum.r, max(sum.g, sum.b));
            float from = max(max(light.r, max(light.g, light.b)),
                             max(knee, mix(top - accentShoulder, knee, held)));
            if (brightest <= from) return sum;
            float room = top - from;
            float rolled = room > 1e-4 ? from + room * (1.0 - exp(-(brightest - from) / room))
                                       : from;
            // Held under the peak where the product rounds past it.
            return min(sum * (rolled / brightest), float3(top));
        }

        // How far a pixel's accent is held to the flock's curve: by the accent light around
        // it, at eight points `accentReach` of the frame's height away, each the mean of four
        // pixels, against its own `accent`. A line of lightning or a few struck particles
        // light two of the eight at most and are not held; inside a hit across the flock all
        // eight are lit and it is.
        static float accentHeld(float accent, float2 pixel, float2 at,
                                texture2d<float, access::sample> scene,
                                texture2d<float, access::sample> tiled,
                                constant FlockUniforms &u) {
            constexpr sampler boxSampler(coord::pixel, filter::linear,
                                         address::clamp_to_zero);
            // Whole pixels, then a half, from a pixel's center: a corner of four pixels, which
            // the linear sample averages.
            float reach = max(floor(accentReach * u.view.y), 1.0);
            float around = 0.0;
            for (uint index = 0; index < 8u; index++) {
                float turn = float(index) * 0.78539816;
                float2 offset = round(float2(cos(turn), sin(turn)) * reach) + 0.5;
                if (u.raster.x > 0.5) around += tiled.sample(boxSampler, pixel + offset).a;
                if (u.raster.y > 0.5) {
                    around += scene.sample(boxSampler, at + offset * u.tone.z).a;
                }
            }
            return smoothstep(accentHeldFrom, accentHeldAt, around / (8.0 * accent));
        }
        """
}
