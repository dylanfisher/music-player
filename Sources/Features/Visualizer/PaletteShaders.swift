/// The particles' palettes in the shaders (ADR 0248), and the track's scheme over them (ADR 0567).
enum PaletteShaders {
    /// The light of a packed particle in tracer fire, as a share of its hue, so a dense body is
    /// seen while none of it is fast enough to be hot.
    static let packedFire: Float = 0.8
    /// The same in embers, of a packed particle at rest and of one at the flock's pace: the light
    /// keeps going by speed, or a body packed all through is one flat color.
    static let packedEmber = SIMD2<Float>(0.25, 0.6)

    /// After `hueColor`.
    static let source = """
        // Tracer fire's light on a particle this crowded, 0 on a loose one.
        static float packedFire(float crowd) {
            return \(packedFire) * smoothstep(0.0, 0.6, crowd);
        }

        // The embers', by its speed as well.
        static float packedEmber(float crowd, float rate) {
            return mix(\(packedEmber.x), \(packedEmber.y), smoothstep(0.1, 1.0, rate))
                * smoothstep(0.0, 0.6, crowd);
        }

        // Mono's, the few in the melody's hue.
        static float3 melodyMono(float accent, constant FlockUniforms &u) {
            return accent < u.stir.y ? hueColor(u.tracer.w, 1.0) * 12.0 : float3(0.4);
        }

        // A particle's color in palette `index` (`Palette`'s order past the director): the
        // orbs' hues; black and white with a few in one saturated hue; tracer fire, dark with
        // the packed glowing and the fast hot; two hues by crowding; embers by speed, the
        // packed glowing red to orange; a hue by the way it heads; mono with the melody's hue.
        // `rate` is its speed over the top speed, unclamped, since the soft limits and the
        // hits let most of the flock past the top.
        static float3 ownColor(uint index, float3 orbHue, float rate, float crowd,
                               float3 velocity, float accent, constant FlockUniforms &u) {
            float hue = u.stir.z;
            float saturation = u.stir.w;
            switch (index) {
            case 1:
                // The few in the hue bright enough to show as streaks against the gray.
                return accent < u.stir.y ? hueColor(hue, 1.0) * 12.0 : float3(0.4);
            case 2: {
                // Dark where loose, its own hue where packed, and only the fastest hot.
                float hot = smoothstep(1.5, 2.1, rate + u.reach.w * accent);
                float3 body = float3(0.03) + packedFire(crowd) * hueColor(hue, 1.0);
                return mix(body, hueColor(hue, 1.0) * 2.0, hot * hot);
            }
            case 3:
                return mix(hueColor(hue, saturation), hueColor(hue + 0.5, saturation),
                           smoothstep(0.0, 1.0, crowd));
            case 4: {
                float t = saturate((rate - 0.9) / 1.1);
                t = t * t * 3.0;
                float3 ramp = saturate(float3(0.35 + t, t - 1.0, t - 2.0));
                // The slowest packed dark red, the brisk orange.
                float3 glow = float3(1.0, mix(0.08, 0.3, smoothstep(0.1, 1.0, rate)), 0.03);
                return max(ramp * ramp, packedEmber(crowd, rate) * glow);
            }
            case 6:
                return melodyMono(accent, u);
            case 7:
                // Two hues opposite on the wheel, by the particle's own number.
                return hueColor(accent < 0.5 ? hue : hue + 0.5, saturation);
            case 8:
                // Three hues a third apart.
                return hueColor(hue + floor(accent * 3.0) * (1.0 / 3.0), saturation);
            case 9: {
                // A cool, dark blue for the slow and uncrowded, a warm orange for the fast
                // and crowded.
                float warm = smoothstep(0.3, 1.1, 0.7 * rate + 0.5 * crowd);
                return mix(hueColor(0.62, saturation) * 0.6, hueColor(0.07, saturation) * 1.3,
                           warm);
            }
            case 5: {
                float heading = atan2(velocity.z, velocity.x) * (0.5 / M_PI_F)
                    + 0.15 * velocity.y / (length(velocity) + 1e-4);
                return hueColor(hue + heading, saturation);
            }
            default:
                return orbHue;
            }
        }

        // The scheme's run of colors, its dominant at 0 and its support at 1, by the color on
        // the way, so no particle takes the gray between two hues far apart.
        static float3 schemeRun(float t, constant FlockUniforms &u) {
            return t < 0.5 ? mix(u.scheme[0].rgb, u.scheme[4].rgb, 2.0 * t)
                           : mix(u.scheme[4].rgb, u.scheme[1].rgb, 2.0 * t - 1.0);
        }

        // A particle's color in palette `index` with the track's scheme: the palette still says by
        // what a color is given, the scheme which colors there are, in its own shares. The orbs
        // carry the scheme's colors already, and the melody keeps its note's hue (rule 14).
        // Those given by a particle's number give the support to few where it is crowded, since
        // hues far apart side by side add up to gray there (ADR 0298).
        static float3 schemeColor(uint index, float3 own, float rate, float crowd,
                                  float3 velocity, float accent, constant FlockUniforms &u) {
            float3 dominant = u.scheme[0].rgb;
            float3 rare = u.scheme[2].rgb;
            float support = u.scheme[1].w;
            // The accent comes in over the last of its share, by a number of its own.
            float pick = fract(accent * 613.0);
            float isRare = smoothstep(u.scheme[2].w, 0.9 * u.scheme[2].w, pick);
            switch (index) {
            case 1:
                return accent < u.stir.y ? rare * 12.0 : float3(0.4);
            case 2: {
                float hot = smoothstep(1.5, 2.1, rate + u.reach.w * accent);
                float3 body = 0.08 * u.scheme[3].rgb + packedFire(crowd) * dominant;
                return mix(body, mix(dominant, rare, isRare) * 2.0, hot * hot);
            }
            case 3:
                return mix(schemeRun(smoothstep(0.2, 1.0, crowd), u), rare, isRare);
            case 4: {
                float t = saturate((rate - 0.7) / 1.1);
                // Half the glow: the deep tone has light of its own, and all of it hid the shading.
                float lit = max(smoothstep(0.0, 0.45, t), 0.5 * packedEmber(crowd, rate));
                float3 ember = mix(0.6 * u.scheme[3].rgb, dominant, lit);
                return mix(ember, 1.3 * mix(u.scheme[1].rgb, rare, isRare),
                           smoothstep(0.5, 1.0, t));
            }
            case 5: {
                float heading = atan2(velocity.z, velocity.x)
                    + 0.94 * velocity.y / (length(velocity) + 1e-4);
                float t = 0.5 - 0.5 * cos(heading);
                return mix(schemeRun(smoothstep(0.35, 0.95, t), u), rare, isRare);
            }
            case 7: {
                float share = support * (1.0 - 0.8 * crowd);
                float3 pair = mix(dominant, u.scheme[1].rgb,
                                  smoothstep(share, 0.9 * share, accent));
                return mix(pair, rare, isRare);
            }
            case 8: {
                float share = support * (1.0 - 0.8 * crowd);
                float3 three = mix(dominant, u.scheme[4].rgb,
                                   smoothstep(2.0 * share, 1.9 * share, accent));
                three = mix(three, u.scheme[1].rgb, smoothstep(share, 0.9 * share, accent));
                return mix(three, rare, isRare);
            }
            case 9: {
                float warm = smoothstep(0.3, 1.1, 0.7 * rate + 0.5 * crowd);
                return mix(schemeRun(warm, u) * mix(0.6, 1.3, warm), rare, isRare * warm);
            }
            default:
                return own;
            }
        }

        static float3 paletteColor(uint index, float3 orbHue, float rate, float crowd,
                                   float3 velocity, float accent, constant FlockUniforms &u) {
            // All of a scheme leaves of the palettes' own the two `schemeColor` hands back.
            float3 own = steerOwnColors ? ownColor(index, orbHue, rate, crowd, velocity, accent, u)
                : index == 6u ? melodyMono(accent, u) : orbHue;
            if (steerOwnColors && u.scheme[0].w <= 0.0) return own;
            float3 schemed = schemeColor(index, own, rate, crowd, velocity, accent, u);
            // Every hue by the way it heads, but in the palettes dark or gray for all but a few.
            bool isDark = index == 1 || index == 2 || index == 4 || index == 6;
            if (steerBuilds && u.scheme[9].x > 0.0 && !isDark) {
                schemed = mix(schemed, ownColor(5, orbHue, rate, crowd, velocity, accent, u),
                              u.scheme[9].x);
            }
            return steerOwnColors ? mix(own, schemed, u.scheme[0].w) : schemed;
        }

        // Warm near and cool far, `far` along the depth fade, or the scheme's two ends, each at the
        // color's own brightest channel.
        static float3 depthToned(float3 color, float far, constant FlockUniforms &u) {
            float cool = u.tint.y * (2.0 * far - 1.0);
            float3 toned = color * max(float3(1.0 - 0.45 * cool, 1.0, 1.0 + 0.45 * cool), 0.0);
            if (u.scheme[0].w <= 0.0) return toned;
            float bright = max(color.r, max(color.g, color.b));
            float3 end = (cool > 0.0 ? u.scheme[5].rgb : u.scheme[6].rgb) * bright;
            return mix(toned, mix(color, end, min(0.6 * abs(cool), 1.0)), u.scheme[0].w);
        }

        // How much more light a scheme's color gives, the darker the eye finds its hue: a red or a
        // blue has under a third of a yellow's light, and in one the hits barely showed.
        static float schemeLift(float3 color, constant FlockUniforms &u) {
            float bright = max(color.r, max(color.g, color.b));
            float seen = dot(color, float3(0.2289746, 0.6917385, 0.0792869)) / max(bright, 1e-4);
            return mix(1.0, clamp(sqrt(0.6 / max(seen, 1e-3)), 1.0, 1.6), u.scheme[0].w);
        }

        // The white a particle is washed to: a scheme's lit tone, paler, for the heat's and the loud
        // parts' share, and white for the calm haze's.
        static float3 washWhite(float calm, float heat, constant FlockUniforms &u) {
            float share = 0.7 * u.scheme[0].w * heat / max(heat + calm, 1e-4);
            return mix(float3(1.0), u.scheme[6].rgb, share);
        }

        // The tint of one of the swarm's species: a step of the wheel each, or one of the
        // scheme's colors.
        static float3 speciesColor(uint species, constant FlockUniforms &u) {
            float hue = fract(u.stir.z + float(species) / max(u.species.y, 1.0));
            float3 own = hueColor(hue, max(u.stir.w, 0.7));
            if (u.scheme[0].w <= 0.0) return own;
            uint index = species % 4u;
            float3 color = index == 0u ? u.scheme[0].rgb : index == 1u ? u.scheme[1].rgb
                : index == 2u ? u.scheme[4].rgb : u.scheme[2].rgb;
            return mix(own, color, u.scheme[0].w);
        }

        """

    /// Two palettes at once. After `source` and `colored`.
    static let mixing = """
        // A gray `color` takes `other`'s hue as far as `share` of the mix is the other's: all of it
        // from a third on, none where the palette of grays is alone.
        static float3 huedGray(float3 color, float3 other, float share) {
            if (colored(color) || !colored(other)) return color;
            float bright = max(color.r, max(color.g, color.b));
            float3 hued = other * (bright / max(other.r, max(other.g, other.b)));
            return mix(color, hued, smoothstep(0.0, 0.35, share));
        }

        // Two palettes' colors, `share` of the way from `a` to `b`, by no gray on the way: a mingle
        // holds both for up to a minute, and a gray's part in it, or two hues far apart, left the
        // whole of it pale. As saturated as the two are, by their shares. Under the track's scheme.
        static float3 paletteMix(float3 a, float3 b, float share, constant FlockUniforms &u) {
            float3 plain = mix(a, b, share);
            if (u.scheme[0].w <= 0.0) return plain;
            float3 from = huedGray(a, b, share);
            float3 to = huedGray(b, a, 1.0 - share);
            float3 color = mix(from, to, share);
            float3 high = float3(max(from.r, max(from.g, from.b)), max(to.r, max(to.g, to.b)),
                                 max(color.r, max(color.g, color.b)));
            float3 low = float3(min(from.r, min(from.g, from.b)), min(to.r, min(to.g, to.b)),
                                min(color.r, min(color.g, color.b)));
            float3 own = 1.0 - low / max(high, 1e-5);
            float lift = mix(own.x, own.y, share) / max(own.z, 1e-3);
            return mix(plain, high.z - (high.z - color) * clamp(lift, 1.0, 2.5), u.scheme[0].w);
        }

        """
}
