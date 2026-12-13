/// Dense light (ADR 0285): where a pixel and the light around it are both far over the knee, as
/// in a dense core of the flock, its light over the knee is brought down before the roll-off,
/// so the core's streaks and gradients land on the curve's slope instead of all at its cap, a
/// denser area still above a thinner one.
/// Spliced into `FlockShaders.source` after the accents, whose ring and cap it uses.
extension FlockShaders {
    static let denseLight = """
        constant float denseReach = \(FlockRenderer.denseReach);
        constant float denseWhite = \(FlockRenderer.denseWhite);
        constant float denseRise = \(FlockRenderer.denseRise);

        // The mean brightest channel of the flock's light at the eight points of `accentRing`,
        // `denseReach` of the frame's height from `pixel`: in the tiles one pixel each, in the
        // scene, at `at`, the mean of four. Points off the frame don't count; with none on it,
        // 0. In the scene's units, before the ceiling.
        template <typename Tiled>
        static float denseAround(float2 pixel, float2 at, texture2d<float, access::sample> scene,
                                 Tiled tiled, constant FlockUniforms &u) {
            constexpr sampler boxSampler(coord::pixel, filter::linear, address::clamp_to_edge);
            float reach = max(floor(denseReach * u.view.y), 1.0);
            float2 sceneSize = float2(scene.get_width(), scene.get_height());
            float2 tiledSize = float2(tiled.get_width(), tiled.get_height());
            float sum = 0.0;
            float count = 0.0;
            for (uint index = 0; index < 8u; index++) {
                float2 offset = round(accentRing[index] * reach);
                float3 light = float3(0.0);
                bool on = false;
                if (u.raster.x > 0.5) {
                    float2 point = pixel + offset;
                    if (all(point >= 0.0) && all(point < tiledSize)) {
                        light += tiled.read(uint2(point)).rgb;
                        on = true;
                    }
                }
                if (u.raster.y > 0.5) {
                    // A corner of four pixels, which the linear sample averages.
                    float2 point = at + (offset + 0.5) * u.tone.z;
                    if (all(point >= 0.0) && all(point <= sceneSize)) {
                        light += scene.sample(boxSampler, point).rgb;
                        on = true;
                    }
                }
                if (!on) continue;
                light = clamp(light, 0.0, 60000.0);
                sum += max(light.r, max(light.g, light.b));
                count += 1.0;
            }
            return count > 0.0 ? sum / count : 0.0;
        }

        // `light` brought toward the knee where the light `around` it passes the knee by more
        // than the flock's room: an area as bright as its surroundings lands one room over the
        // knee plus `denseRise` rooms for each factor of e its surroundings pass the knee by
        // more than a room, so a denser area stays brighter than a thinner one beside it and
        // a gradient wider than the reach survives. A pixel under its area's level comes up in
        // proportion, a streak over it by the same rise, so streaks keep their spacing and the
        // level stays on the roll-off's slope. All to the power `strength`. Its least channel,
        // the white in it, comes down less than its color (`denseWhite`), so the core keeps
        // its hue: a blue core goes to a bright blue-white, not to white. Light under the
        // knee, and a pixel whose surroundings are darker than that (a spark, a line, a small
        // hit), are unchanged.
        static float3 denser(float3 light, float around, float knee, float headroom,
                             float strength) {
            float brightest = max(light.r, max(light.g, light.b));
            float room = max(flockCap(knee, headroom) - knee, 1e-4);
            float over = around - knee;
            if (strength <= 0.0 || brightest <= knee || over <= room) return light;
            float share = (brightest - knee) / over;
            float rooms = share + denseRise * log(over / room) * min(share, 1.0);
            float gain = pow(room * rooms / (brightest - knee), strength);
            float low = max(min(light.r, min(light.g, light.b)), 0.0);
            float white = low * pow(gain, denseWhite);
            float top = knee + (brightest - knee) * gain;
            return (light - low + white) * (top / (brightest - low + white));
        }
        """
}
