import Choreography

/// The flock's drawing passes, the second half of `FlockShaders.source`: the particles as
/// lines or sprites, the slow trails, the trail's fade and the last pass to the screen
/// (ADR 0244).
extension FlockShaders {
    static let drawing = """
        // `accent`: the light a hit adds, `accentOf`'s, into the scene's alpha.
        struct DrawPoint {
            float4 position [[position]];
            half3 color;
        #if \(accentMacro)
            half accent;
        #endif
        };

        \(SpeedTrailShaders.drawing)\(BackgroundAnswerShaders.drawing)// Where a particle's streak starts: back along its velocity over the frames its streak
        // spans (mode 0), or back toward where it was last frame (modes 1 and 2), which at one
        // frame meets the streak drawn the frame before.
        static float3 streakTail(float3 p, float4 velocity, float4 before, float trailed,
                                 constant FlockUniforms &u, float longer = 1.0) {
            float frames = u.look.y * longer;
            float3 behind = velocity.xyz * trailed;
            velocity.xyz *= movedShare(velocity.xyz, p, before.xyz, u);
            if (u.draw.x < 0.5) return p - velocity.xyz * (u.limits.z * frames) - behind;
            return p - (p - before.xyz) * frames - behind;
        }

        // How many times longer a particle's streak is drawn as a tracer (ADR 0248): a
        // saturated particle of the mono or tracer palette, by its own share of the length.
        static float tracerLonger(half3 light, float number, constant FlockUniforms &u) {
            if (u.reach.z <= 0.0 || u.tracer.x <= 0.0) return 1.0;
            float3 rgb = float3(light);
            float brightest = max(rgb.r, max(rgb.g, rgb.b));
            float saturation = 1.0 - min(rgb.r, min(rgb.g, rgb.b)) / max(brightest, 1e-4);
            return 1.0 + u.reach.z * u.tracer.x * smoothstep(0.6, 0.9, saturation)
                * fract(number * 3571.0);
        }

        \(FlockTracerShaders.source)// The longest streak drawn, in pixels, the largest point a sprite draws: a longer one
        // is shortened to it, so a particle an event throws costs no more to draw than one
        // that fast across the screen at the top speed.
        constant float largestSprite = 48.0;

        // The nearest depth, clip w, a streak is drawn to.
        constant float nearW = 0.05;

        // The speed, in pixels a second, under which a streak is one pixel (ADR 0251).
        constant float stillSpeed = \(FlockRenderer.stillSpeed);

        // The pixels, from the target's top left, a clip position falls in.
        static float2 targetPixel(float4 clip, constant FlockUniforms &u) {
            return (clip.xy / clip.w * 0.5 + 0.5) * u.view.xy;
        }

        // The first and last pixel, along its longer axis, whose center the line from `from` to
        // `to` passes, in pixels; last before first for a line that passes none.
        static int2 centersBetween(float2 from, float2 to) {
            float2 span = to - from;
            bool across = abs(span.x) >= abs(span.y);
            float low = across ? min(from.x, to.x) : min(from.y, to.y);
            float high = across ? max(from.x, to.x) : max(from.y, to.y);
            return int2(int(ceil(low - 0.5)), int(ceil(high - 0.5)) - 1);
        }

        // The pixels a line from `head` to `tail` lights, at least one: the divisor of its
        // light, so a line adds its whole light however many pixel centers it happens to pass.
        // A line at rest lights one.
        static float pixelsLit(float4 head, float4 tail, bool rest, constant FlockUniforms &u) {
            if (rest) return 1.0;
            int2 passed = centersBetween(targetPixel(tail, u), targetPixel(head, u));
            return float(max(passed.y - passed.x + 1, 1));
        }

        // Eases a line from a particle at rest's one pixel to its own length as it speeds up,
        // by how far it is past `still`, the length at the speed under which it is at rest,
        // until twice that. At rest its head is the center of the pixel it is in and its tail
        // 0.75 of a pixel back along its way, inside that diamond's exit and no other's, so it
        // lights that pixel only; between, the head and the length ease toward the line's. Gives
        // how far along, 0 at rest and 1 for the line as it is.
        static float easeLine(thread float4 &head, thread float4 &tail, float still,
                              constant FlockUniforms &u) {
            float2 half_view = u.view.xy * 0.5;
            float2 span = (head.xy / head.w - tail.xy / tail.w) * half_view;
            float pixels = length(span);
            still = max(still, 1e-3);
            float along = smoothstep(still, 2.0 * still, pixels);
            if (along >= 1.0) return 1.0;
            float2 way = pixels > 1e-4 ? span / pixels : float2(1.0, 0.0);
            float2 at = head.xy / head.w;
            float2 center = (floor((at + 1.0) * half_view) + 0.5) / half_view - 1.0;
            float2 eased = mix(center, at, along);
            float reach = mix(0.75, pixels, along);
            head = float4(eased * head.w, head.z, head.w);
            tail = float4((eased - reach * way / half_view) * head.w, head.z, head.w);
            return along;
        }

        // A particle's line over its streak, its ends in clip space and its light per pixel
        // it covers, as `drawVertex` and `tileLines` draw it; `drawn` false for one wholly
        // behind the eye.
        struct Streak {
            float4 head;
            float4 tail;
            half3 color;
        #if \(accentMacro)
            half accent;
        #endif
            bool still;
            bool drawn;
        };

        static Streak streakOf(float4 stored, float4 velocity, float4 before, half4 light,
                               constant FlockUniforms &u) {
            Streak out;
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            StreakScale scale = streakScale(light.rgb, stored.w, head.w, u);
            // Near the eye, where few particles fill the view, each would show as a line.
            float3 roamed = roamDrawn(stored.xyz, velocity.w, u);
            float trailed = (speedTrail(before, u) + roamed.y) * smoothstep(0.4, 1.3, head.w);
            float3 back = streakTail(stored.xyz, velocity, before, trailed, u, scale.frames);
            float4 tail = u.viewProjection * float4(back, 1.0);
            // A streak with one end behind the eye is clipped to `nearW`, so the tiles and the
            // lines agree. Clip coordinates are linear in the world's, so the same fraction
            // clips either.
            out.drawn = head.w > nearW || tail.w > nearW;
            if (out.drawn && head.w <= nearW) {
                stored.xyz = mix(stored.xyz, back, (nearW - head.w) / (tail.w - head.w));
                head = u.viewProjection * float4(stored.xyz, 1.0);
            }
            if (out.drawn && tail.w <= nearW) {
                back = mix(back, stored.xyz, (nearW - tail.w) / (head.w - tail.w));
                tail = u.viewProjection * float4(back, 1.0);
            }
            float2 span = out.drawn
                ? (head.xy / head.w - tail.xy / tail.w) * u.view.xy * 0.5 : float2(0.0);
            float pixels = length(span);
            // Eased to one pixel under a pixel and a half a frame at 60 fps, a speed, so the
            // frame rate moves nothing: a line under a pixel long can cover no pixel's center
            // and draw nothing, and a slow particle, most of a calm flock, would vanish.
            float along = out.drawn ? easeLine(head, tail, u.motion.x * u.look.y * stillSpeed, u)
                                    : 1.0;
            out.still = out.drawn && along == 0.0;
            float longest = trailed > 0.0 ? max(largestSprite, min(0.1 * u.view.y, longestTrail))
                                          : largestSprite;
            if (out.drawn && pixels > longest) {
                // Shortened in clip space so streaks passing near the near plane never stay
                // hundreds of pixels long on screen and flood the tile lists.
                float2 headNdc = head.xy / head.w;
                float2 tailNdc = tail.xy / tail.w;
                float2 shortened = mix(headNdc, tailNdc, longest / pixels);
                tail = float4(shortened * head.w, head.z, head.w);
            }
            out.head = head;
            out.tail = tail;
            float lit = pixelsLit(head, tail, out.still, u);
            float own = u.look.x * scale.light * stillLight(before, u) * roamed.x / lit;
            // A streak a change of speed leaves would spread the particle's light too thin to see.
            if (trailed > 0.0) own *= 1.0 + max(speedTrailLight, roamed.z) * smoothstep(0.0, 0.05, trailed) * (lit - 1.0);
            out.color = half3(float3(tracerTint(light.rgb, stored.w, u)) * own);
        #if \(accentMacro)
            out.accent = accentOf(out.color, light.a, u);
        #endif
            return out;
        }

        // A one-pixel line over the particle's streak, two vertices a particle, with its light
        // spread along it; with the scene's trail it draws a continuous streak.
        vertex DrawPoint drawVertex(const device float4 *positions [[buffer(0)]],
                                    const device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    const device float4 *previous [[buffer(4)]],
                                    const device half4 *lights [[buffer(5)]],
                                    const device uint *slots [[buffer(\(ParticleSort.slotsIndex))]],
                                    uint corner [[vertex_id]]) {
            DrawPoint out;
            uint id = slots[corner >> 1];
            Streak streak = streakOf(positions[id], velocities[id], previous[id], lights[id],
                                     u);
            out.position = (corner & 1u) ? streak.tail : streak.head;
            out.color = streak.color;
        #if \(accentMacro)
            out.accent = streak.accent;
        #endif
            return out;
        }

        constant float rasterScale = \(FlockRenderer.rasterScale);
        // Whether the slow trails' tile at `tile` rests in the frame of `turn`, 1 or 2 where every
        // other tile is faded and added to at a time (`TrailTurns`), 0 for all at once.
        static bool trailRests(uint2 tile, uint turn) {
            return turn != 0u && ((tile.x + tile.y + turn) & 1u) != 0u;
        }

        // What the slow trails hold of a pixel as fixed-point counts, and back: as halves scaled so
        // that a single count isn't below the least one of full precision. A count past the 11 bits
        // a half has is rounded up or down by `chance`, in [0, 1), so it is kept on average.
        constant float trailCount = \(FlockRenderer.trailHalf / FlockRenderer.rasterScale);
        static float4 trailCounts(half4 held) { return float4(held) * (1.0 / trailCount); }
        static half4 heldCounts(uint4 counts, float chance) {
            uint4 cut = select(uint4(uint(chance * 8192.0)), uint4(0u), counts < 2048u);
            uint4 bits = (as_type<uint4>(float4(counts)) + cut) & ~8191u;
            return half4(min(as_type<float4>(bits) * trailCount, 65504.0));
        }

        // Where the slow trails' picture holds a pixel, for a scene `width` wide: tile by tile.
        static uint trailPlace(uint2 pixel, uint width) {
            constexpr uint side = \(LineTiles.tileSide);
            uint2 tile = pixel / side;
            uint2 inside = pixel % side;
            return (tile.y * ((width + side - 1u) / side) + tile.x) * side * side
                + inside.y * side + inside.x;
        }

        // The speed past which a slow trail thins, in frame heights a second (ADR 0251).
        constant float trailReach = \(FlockRenderer.trailReach);

        // The light a slow trail lays down this frame against the particle's own, for a
        // segment `pixels` long: light for the frame's time, the trail's share of the
        // particle's, spread along it, so a second of trail holds the same light at any frame
        // rate and a fast particle's lies thinner, not brighter in all; but no more on a
        // pixel than a crossing at the speed it thins from, so a slow or still particle
        // doesn't pile light up on its own pixel.
        static float trailLight(float pixels, constant FlockUniforms &u) {
            return min(pixels, u.motion.x * u.view.y * trailReach);
        }

        // The darkness a dark trail lays on a pixel it crosses, against the light trail's
        // share: one crossing takes all the light out of the pixel, which then comes back as
        // the trail fades (ADR 0252).
        constant float darkLight = \(FlockRenderer.darkLight);

        // Whether the trailing particle numbered `number` draws dark: the share u.ceiling.w of
        // them, by a hash of the number apart from the ones that pick the trail's length.
        static bool drawsDark(float number, constant FlockUniforms &u) {
            return fract(number * 7919.0) < u.ceiling.w;
        }

        struct TrailPoint {
            float4 position [[position]];
            half4 color;
        };

        // A slow trail (ADR 0248): a one-pixel line from where the particle was last frame,
        // into the trail's own picture, which fades on its own clock. Its light falls to
        // nothing as the particle speeds up, so fast music leaves none and nothing reads as a
        // glow, and each particle's is fainter, so shorter, by its own number. Its light
        // is `trailLight`'s, spread over the line; a line under a pixel lights the pixel
        // its head is in, as a particle at rest does. The particles drawn are the trailing
        // share, picked by the draw's range. A dark one adds its darkness to the alpha.
        vertex TrailPoint trailVertex(const device float4 *positions [[buffer(0)]],
                                     const device float4 *velocities [[buffer(1)]],
                                     constant FlockUniforms &u [[buffer(2)]],
                                     const device float4 *previous [[buffer(4)]],
                                     const device half4 *lights [[buffer(5)]],
                                     const device uint *slots [[buffer(\(ParticleSort.slotsIndex))]],
                                     uint corner [[vertex_id]]) {
            TrailPoint out;
            uint id = slots[corner >> 1];
            float4 stored = positions[id];
            float speed = length(velocities[id].xyz);
            float weight = u.trail.x * (1.0 - smoothstep(0.6 * u.trail.y, u.trail.y, speed))
                * exp2(-u.trail.z * fract(stored.w * 6151.0))
                // Out as a field form comes in (ADR 0276): drawn for slow particles, the trails
                // would draw each particle the field slows as a hair.
                * (1.0 - saturate(5.0 * u.organicD.w));
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(previous[id].xyz, 1.0);
            out.color = half4(0.0h);
            if (weight <= 1e-3 || head.w <= 0.0 || tail.w <= 0.0) {
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            float2 half_view = u.view.xy * 0.5;
            float2 span = (head.xy / head.w - tail.xy / tail.w) * half_view;
            float pixels = length(span);
            if (pixels > largestSprite) {
                // A jump, a respawn or a takeover, not a trail.
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            // As `streakOf` draws a particle at rest: its head's pixel and no other.
            float along = easeLine(head, tail, u.motion.x * stillSpeed, u);
            out.position = (corner & 1u) ? tail : head;
            float laid = weight * trailLight(pixels, u) / pixelsLit(head, tail, along == 0.0, u);
            out.color = drawsDark(stored.w, u)
                ? half4(0.0h, 0.0h, 0.0h, half(darkLight * laid))
                : half4(half3(float3(lights[id].rgb) * (u.look.x * laid)), 0.0h);
            return out;
        }

        fragment half4 trailFragment(TrailPoint in [[stage_in]]) { return in.color; }

        struct SpritePoint {
            float4 position [[position]];
            // Local coordinates along and across the capsule in pixels, tail at (0, 0).
            float2 local;
            float length [[flat]];
            float invRadius2 [[flat]];
            half3 color [[flat]];
        #if \(accentMacro)
            half accent [[flat]];
        #endif
        };

        // A soft capsule over the particle's streak, drawn as an oriented 4-vertex quad
        // tightly bounding the capsule instead of a square point sprite: a fast streak covers
        // only its narrow ribbon rather than a 48x48 square, cutting fragment work up to 8x.
        // The light is divided by the capsule's integral, so a sprite adds what a line does.
        vertex SpritePoint spriteVertex(const device float4 *positions [[buffer(0)]],
                                        const device float4 *velocities [[buffer(1)]],
                                        constant FlockUniforms &u [[buffer(2)]],
                                        const device float4 *previous [[buffer(4)]],
                                        const device half4 *lights [[buffer(5)]],
                                        const device uint *slots [[buffer(\(ParticleSort.slotsIndex))]],
                                        uint corner [[vertex_id]],
                                        uint instance [[instance_id]]) {
            SpritePoint out;
            uint id = slots[instance];
            float4 stored = positions[id];
            float3 roamed = roamDrawn(stored.xyz, velocities[id].w, u);
            float3 back = streakTail(stored.xyz, velocities[id], previous[id],
                                     speedTrail(previous[id], u) + roamed.y, u);
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(back, 1.0);
            out.local = float2(0.0);
            out.length = 0.0;
            out.invRadius2 = 1.0;
            out.color = half3(0.0h);
        #if \(accentMacro)
            out.accent = 0.0h;
        #endif
            if (head.w < nearW || tail.w < nearW || all(lights[id].rgb == 0.0h)) {
                // Behind the camera or dark: degenerate quad off the target, culled before rasterization.
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            float radius = u.draw.y;
            float2 headPixel = (head.xy / head.w * 0.5 + 0.5) * u.view.xy;
            float2 tailPixel = (tail.xy / tail.w * 0.5 + 0.5) * u.view.xy;
            float2 span = headPixel - tailPixel;
            float streak = length(span);
            float2 along = streak > 1e-3 ? span / streak : float2(1.0, 0.0);
            streak = min(streak, max(largestSprite - 2.0 * radius - 1.0, 0.0));
            tailPixel = headPixel - along * streak;
            // Cull quads completely outside the viewport before rasterization.
            float pad = radius;
            float2 lo = min(headPixel, tailPixel) - pad;
            float2 hi = max(headPixel, tailPixel) + pad;
            if (hi.x < 0.0 || hi.y < 0.0 || lo.x > u.view.x || lo.y > u.view.y) {
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            float2 perp = float2(-along.y, along.x);
            float lx = (corner & 1u) ? (streak + pad) : -pad;
            float ly = (corner & 2u) ? pad : -pad;
            float2 p = tailPixel + along * lx + perp * ly;
            out.position = float4(p / u.view.xy * 2.0 - 1.0, 0.0, 1.0);
            out.local = float2(lx, ly);
            out.length = streak;
            out.invRadius2 = 1.0 / max(radius * radius, 1e-4);
            // The falloff (1 − (d/r)²)² integrates to 16r/15 across the streak and πr²/3 over
            // the two round ends together.
            float area = streak * 16.0 * radius / 15.0 + 1.0471976 * radius * radius;
            out.color = half3(float3(lights[id].rgb)
                              * (u.look.x * stillLight(previous[id], u) * roamed.x / area));
        #if \(accentMacro)
            out.accent = accentOf(out.color, lights[id].a, u);
        #endif
            return out;
        }

        fragment half4 spriteFragment(SpritePoint in [[stage_in]]) {
            float dx = in.local.x - clamp(in.local.x, 0.0, in.length);
            float d2 = (dx * dx + in.local.y * in.local.y) * in.invRadius2;
            if (d2 >= 1.0) discard_fragment();
            float falloff = 1.0 - d2;
        #if \(accentMacro)
            return half4(in.color, in.accent) * half(falloff * falloff);
        #else
            return half4(in.color * half(falloff * falloff), 1.0h);
        #endif
        }

        #if \(accentMacro)
        fragment half4 drawFragment(DrawPoint in [[stage_in]]) {
            return half4(in.color, in.accent);
        }
        #else
        fragment half4 drawFragment(DrawPoint in [[stage_in]]) { return half4(in.color, 1.0h); }
        #endif

        // Scales what the scene holds by the blend color, which keeps a fading trail of the
        // frames before.
        fragment float4 fadeFragment() { return float4(0.0); }

        struct ScreenPoint {
            float4 position [[position]];
            // The orbs that may reach the pixel, a bit each, those past the 32nd by the last.
            uint orbs [[flat]];
            // Whether the flock's light around the pixel may pass the knee, where Dense Light acts.
            uint dense [[flat]];
        };

        // One triangle that covers the target.
        vertex ScreenPoint screenVertex(uint id [[vertex_id]]) {
            float2 corner = float2(float((id << 1) & 2u), float(id & 2u));
            ScreenPoint out;
            out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
            out.orbs = ~0u;
            out.dense = 1u;
            return out;
        }

        \(FlockShaders.denseNear)
        // A tile of the frame for the last pass, two triangles, with the orbs that reach it; none
        // where nothing lights it, neither orbs nor the particles' scene nor the slow trails, whose
        // bare tiles `bares` and `darks` tell: such a tile stays the black the pass clears to. With
        // `plain` 1 it places only the tiles that neither an orb nor Dense Light touches, for
        // `tonePlainFragment`, and with 0 only the others.
        vertex ScreenPoint litTileVertex(constant FlockUniforms &u [[buffer(0)]],
                                         constant Orb *orbs [[buffer(1)]],
                                         constant float *reaches [[buffer(5)]],
                                         const device uint *darks [[buffer(6)]],
                                         const device uint *bares [[buffer(7)]],
                                         const device uint *heldDarks [[buffer(8)]],
                                         constant uint &plain [[buffer(9)]],
                                         uint corner [[vertex_id]],
                                         uint number [[instance_id]]) {
            uint across = (uint(u.view.x) + \(LineTiles.tileSide - 1)u) / \(LineTiles.tileSide)u;
            float2 low = float2(uint2(number % across, number / across) * \(LineTiles.tileSide)u);
            float2 high = min(low + \(LineTiles.tileSide).0, u.view.xy);
            ScreenPoint out;
            out.orbs = 0u;
            for (uint index = 0; index < uint(u.orbShape.z); index++) {
                Orb orb = orbs[index];
                if (orb.screen.z <= 0.0) continue;
                float2 offset = clamp(orb.screen.xy, low, high) - orb.screen.xy;
                float drawn = max(orb.screen.z, 1.0) * reaches[index];
                if (dot(offset, offset) <= drawn * drawn) out.orbs |= 1u << min(index, 31u);
            }
            bool trailed = u.trail.w > 0.5
                && (u.raster.w < 1.5 || bares[number] == 0u);
            bool lit = out.orbs != 0u || trailed || u.raster.y > 0.5 || (darks[number] & 1u) == 0u
                || (heldDarks[number] & 1u) == 0u;
            out.dense = denseNear(darks, heldDarks, number, across, u) ? 1u : 0u;
            lit = lit && (out.orbs == 0u && out.dense == 0u) == (plain != 0u);
            float2 at = lit ? mix(low, high, float2(corner & 1u, corner >> 1u)) : low;
            out.position = float4(at / u.view.xy * 2.0 - 1.0, 0.0, 1.0);
            out.position.y = -out.position.y;
            return out;
        }

        constant uint whiteStride = \(WhiteCount.stride);
        constant uint whiteSlots = \(WhiteCount.slots);
        constant uint2 focusCells = uint2(\(FocusFigure.columns), \(FocusFigure.rows));
        constant float focusScale = \(WhiteCount.lightScale);
        constant uint focusCopies = \(WhiteCount.cellCopies);
        constant uint focusStride = \(WhiteCount.focusStride);
        // Display P3's relative luminance of linear red, green and blue, as `FrameGrid` reads it.
        constant float3 focusLuminance = float3(0.2289746, 0.6917385, 0.0792869);
        constant float nearWhite = \(LightCeiling.nearWhite);
        constant float brightLight = \(HighlightRoom.bright);
        constant uint whiteValues = \(WhiteCount.values);
        constant float trailLit = \(LightCeiling.trailLit);
        constant float sdrHeadroomEnd = \(FlockRenderer.sdrHeadroomEnd);
        constant float sdrExposureFloor = \(FlockRenderer.sdrExposureFloor);
        constant float sdrPeakLight = \(FlockRenderer.sdrPeakLight);

        constexpr sampler sceneSampler(coord::pixel, filter::linear, address::clamp_to_edge);
        constexpr sampler sharpSampler(coord::pixel, filter::nearest, address::clamp_to_edge);

        // The highlights' roll-off past `knee`: a curve with slope 1 at the knee, so a gradient
        // doesn't flatten or band there, that nears a cap two units over the knee and never
        // passes the headroom, so an HDR screen shows no slabs of white at its full headroom;
        // `extra` raises the cap while little of the frame is bright.
        static float rolledOff(float brightest, float knee, float headroom, float extra = 0.0) {
            if (brightest <= knee) return brightest;
            float room = max(flockCap(knee, headroom, extra) - knee, 1e-4);
            return knee + room * (1.0 - exp(-(brightest - knee) / room));
        }

        // A pixel's light in the accents' library before the accents' own curve: the flock's,
        // rolled off, and the accents' part, which `accented` adds.
        struct TonedParts {
            float3 light;
            float3 accent;
            bool accents;
        };

        // In the accents' library, `sampled`, the scene's light, and the orbs' light mapped to
        // the display, at the headroom and knee in u.tone, up to the accents' curve.
        // `accentLight` is the part of `sampled`'s mean channel that hits added, `around` the
        // light around the pixel for Dense Light (`denseAround`), 0 for none.
        static TonedParts tonedParts(float3 sampled, float accentLight, float3 orbLight,
                                     float around, constant FlockUniforms &u) {
            float headroom = u.tone.x;
            float knee = u.tone.y;
            float sdr = 1.0 - smoothstep(1.0, sdrHeadroomEnd, headroom);
            // Clamped below half float's largest, so an overflowed pixel maps to the headroom
            // instead of NaN.
            float3 light = clamp(sampled, 0.0, 60000.0);
            // The accents' share of the light, `split` of it on their own curve.
            float split = accentSplit(u);
            float3 accent = float3(0.0);
            if (split > 0.0) {
                if (accentLight > 0.0) {
                    float mean = (light.r + light.g + light.b) * (1.0 / 3.0);
                    accent = light * (split * min(accentLight / max(mean, 1e-6), 1.0));
                    light -= accent;
                }
                accent += orbLight * split;
                orbLight *= 1.0 - split;
            }
            light += orbLight;
            float brightest = max(light.r, max(light.g, light.b));
            // On SDR screens (headroom near 1.0), smoothly lower base/mid exposure while letting
            // bright highlights, hits and orbs keep full peak gain so they pop instead of
            // clipping flat against the rest of the flock. The accents have no room here, so
            // none was split off.
            if (sdr > 0.0 && brightest > 0.0) {
                float peak = smoothstep(0.0, sdrPeakLight, brightest);
                float gain = mix(1.0, mix(sdrExposureFloor, 1.0, peak), sdr);
                light *= gain;
                brightest *= gain;
            }
            // Where bright pixels stack up, the white is taken out and the pixel run along a
            // curve from violet to orange, or between a scheme's ends (ADR 0567), so an overlap
            // reads as color (ADR 0258). The
            // accents stack with the flock's light here, and each keeps its share of the
            // result.
            bool accents = any(accent > 0.0);
            float3 all = light;
            float stacked = brightest;
            if (accents) {
                all += accent;
                stacked = max(all.r, max(all.g, all.b));
            }
            if (u.tint.z > 0.0 && stacked > knee) {
                float t = smoothstep(knee, knee + 1.0, stacked);
                all -= min(all.r, min(all.g, all.b)) * (0.85 * u.tint.z * t);
                float3 ramp = mix(u.scheme[7].rgb, u.scheme[8].rgb, t);
                float kept = max(all.r, max(all.g, all.b));
                all = mix(all, ramp * kept, 0.4 * u.tint.z * t);
                if (accents) {
                    float share = (accent.r + accent.g + accent.b)
                        / (light.r + light.g + light.b + accent.r + accent.g + accent.b);
                    accent = all * share;
                    light = all * (1.0 - share);
                } else {
                    light = all;
                }
                brightest = max(light.r, max(light.g, light.b));
            }
            // A dense body's pixel shaded (ADR 0579), the accents with the flock's
            // light, each keeping its share.
            if (around > 0.0) {
                float3 sum = accents ? light + accent : light;
                float3 dense = denser(sum, around, knee, headroom, u.dense.x);
                if (any(dense != sum)) {
                    if (accents) {
                        float share = (accent.r + accent.g + accent.b) / (sum.r + sum.g + sum.b);
                        accent = dense * share;
                        light = dense * (1.0 - share);
                    } else {
                        light = dense;
                    }
                    brightest = max(light.r, max(light.g, light.b));
                }
            }
            if (brightest > knee) {
                light *= rolledOff(brightest, knee, headroom, u.ceiling.z) / brightest;
            }
            TonedParts parts = {light, accent, accents};
            return parts;
        }

        // `tonedParts` run through the accents' curve, `held` how far it is held to the flock's
        // curve (`accentHeld`).
        static float3 toneLight(float3 sampled, float accentLight, float held, float3 orbLight,
                                float around, constant FlockUniforms &u) {
            TonedParts parts = tonedParts(sampled, accentLight, orbLight, around, u);
            if (!parts.accents) return parts.light;
            return accented(parts.light, parts.accent, u.tone.y, u.tone.x, u.raster.z, held,
                            u.ceiling.z);
        }

        // Whether `held` changes what the accents' curve makes of `parts`: `accented` returns
        // the sum unchanged wherever its brightest channel is at most the flock's own brightest
        // and the knee, whatever the hold, so the eight samples `accentHeld` takes are needed
        // only past that.
        static bool heldMatters(TonedParts parts, constant FlockUniforms &u) {
            if (!parts.accents) return false;
            float3 sum = parts.light + parts.accent;
            float brightest = max(sum.r, max(sum.g, sum.b));
            float lowest = max(max(parts.light.r, max(parts.light.g, parts.light.b)), u.tone.y);
            return brightest > lowest;
        }

        // What `lookAround` wrote around `pixel` of the frame, of the lines drawn in it and of the
        // half held from the last (`LineTurns`); 0 where none are drawn in tiles.
        static float2 lookedAt(texture2d<float, access::sample> looked,
                               texture2d<float, access::sample> heldLooked, float2 pixel,
                               constant FlockUniforms &u) {
            constexpr sampler smoothly(coord::normalized, filter::linear, address::clamp_to_edge);
            if (u.raster.x < 0.5) return 0.0;
            float2 blocks = float2(looked.get_width(), looked.get_height());
            float side = u.view.y < \(LookAround.tall).0 ? 1.0 : 2.0;
            float2 at = pixel / (blocks * (side * \(LookAround.side).0));
            float2 around = looked.sample(smoothly, at, level(0.0)).rg;
            if (u.raster.x > 1.5) around += heldLooked.sample(smoothly, at, level(0.0)).rg;
            return around;
        }

        // `parts` run through the accents' curve where it has accents, with the hold of the
        // area around the pixel on `accentLight`, the hits' light, looked up only where the hold
        // can change the pixel; the flock's light alone where it has none.
        static float3 accentedLight(TonedParts parts, float accentLight, float2 pixel, float2 at,
                                    texture2d<float, access::sample> scene,
                                    texture2d<float, access::sample> looked,
                                    texture2d<float, access::sample> heldLooked,
                                    constant FlockUniforms &u) {
            if (!parts.accents) return parts.light;
            float held = 0.0;
            if (accentLight > 0.0 && accentSplit(u) > 0.0 && heldMatters(parts, u)) {
                held = accentHeld(accentLight, lookedAt(looked, heldLooked, pixel, u).y, at,
                                  scene, u);
            }
            return accented(parts.light, parts.accent, u.tone.y, u.tone.x, u.raster.z, held,
                            u.ceiling.z);
        }

        // The scene, the orbs' cores, halos and onset bursts added, and
        // the light mapped to the display: unchanged up to the knee, then a curve with slope 1
        // at the knee that nears the headroom and never passes it. It scales by the brightest
        // channel so a highlight keeps its hue. In the accents' pipeline, on a screen with room
        // for them, the accents, the light hits add (the scene's alpha) and the orbs', go on a
        // curve of their own (`accented`); elsewhere they go with the flock's.
        // `pixel` is the target's, from its top left; `dense` whether Dense Light acts; `trailed`
        // takes the slow trails' light there; `near` has the orbs that may reach it.
        static float3 tonedPixel(float2 pixel, bool dense, uint near,
                                 texture2d<float, access::sample> scene,
                                 texture2d<float, access::sample> trail,
                                 texture2d<float, access::read> tiled,
                                 texture2d<float, access::sample> looked,
                                 texture2d<float, access::read> held,
                                 texture2d<float, access::sample> heldLooked,
                                 constant FlockUniforms &u, constant Orb *orbs,
                                 const device half4 *trails, const device uint *bares,
                                 constant float *reaches,
                                 thread float4 &trailed) {
            float3 orbLight = float3(0.0);
            for (uint index = 0; near != 0u && index < uint(u.orbShape.z); index++) {
                if (((near >> min(index, 31u)) & 1u) == 0u) continue;
                Orb orb = orbs[index];
                // An orb closer than the near plane has no place on the target.
                if (orb.screen.z <= 0.0) continue;
                float2 offset = pixel - orb.screen.xy;
                float r2 = dot(offset, offset);
                float radius = max(orb.screen.z, 1.0);
                float drawn = radius * reaches[index];
                if (r2 > drawn * drawn) continue;
                float strength = orb.axis.w;
                float3 core = mix(orb.color.rgb, float3(1.0), u.look.w);
                float coreRadius = radius * u.orbLook.y;
                orbLight += core * (u.orbLook.x * strength * exp(-r2 / (coreRadius * coreRadius)));
                float r = sqrt(r2);
                orbLight += orb.color.rgb
                    * (u.orbLook.z * strength * exp(-r / (radius * u.orbLook.w)));
                // The burst: a ring that leaves the orb as its onset pulse decays, brightest
                // along a few rays.
                float pulse = orb.color.w;
                if (pulse <= 0.0 || u.burst.x == 0.0) continue;
                float age = 1.0 - pulse;
                float ring = (r - radius * (u.orbLook.y + u.burst.y * age))
                    / (radius * u.burst.z * (1.0 + 2.0 * age));
                float rays = 0.5 + 0.5 * cos(u.burst.w * atan2(offset.y, offset.x) + float(index));
                orbLight += core * (u.burst.x * strength * pulse * pulse * pulse * exp(-ring * ring)
                                    * (0.5 + 0.5 * rays));
            }
            float2 at = pixel * u.tone.z;
            // A sample off the scene is black: clamped to the edge, it would repeat the edge's
            // pixels across the picture.
            float2 size = float2(scene.get_width(), scene.get_height());
            float3 sampled = float3(0.0);
        #if \(accentMacro)
            float accentLight = 0.0;
        #endif
            if (u.raster.x > 0.5) {
                // The lines drawn in tiles, 1:1 with the target, and the half held from the last
                // frame (`LineTurns`).
        #if \(accentMacro)
                float4 lines = tiled.read(uint2(pixel));
                if (u.raster.x > 1.5) lines += held.read(uint2(pixel));
                sampled = lines.rgb;
                accentLight = lines.a;
        #else
                sampled = tiled.read(uint2(pixel)).rgb;
                if (u.raster.x > 1.5) sampled += held.read(uint2(pixel)).rgb;
        #endif
            }
            // The slow trails' light, and the darkness the dark ones cut out of the picture.
            trailed = float4(0.0);
            if (all(at >= 0.0) && all(at <= size)) {
                if (u.raster.y > 0.5) {
        #if \(accentMacro)
                    float4 drawn = u.draw.z > 0.5 ? scene.sample(sharpSampler, at)
                                                  : scene.sample(sceneSampler, at);
                    sampled += drawn.rgb;
                    accentLight += drawn.a;
        #else
                    sampled += u.draw.z > 0.5 ? scene.sample(sharpSampler, at).rgb
                                              : scene.sample(sceneSampler, at).rgb;
        #endif
                }
                if (u.trail.w > 0.5 && u.raster.w > 0.5) {
                    // The trails drawn in tiles, faded there.
                    uint place = trailPlace(uint2(pixel), uint(size.x));
                    uint tile = place / \(LineTiles.tileSide * LineTiles.tileSide)u;
                    if (u.raster.w < 1.5 || bares[tile] == 0u) {
                        trailed = float4(trails[place]) * \(1 / FlockRenderer.trailHalf);
                    }
                    // A tile that rests this frame fades by its step all the same.
                    if (u.raster.w > 2.5
                        && trailRests(uint2(pixel) / \(LineTiles.tileSide)u, uint(u.raster.w) - 2u)) {
                        trailed *= u.fadeKeep;
                    }
                } else if (u.trail.w > 0.5) {
                    trailed = u.draw.z > 0.5 ? trail.sample(sharpSampler, at)
                                             : trail.sample(sceneSampler, at);
                }
            }
            // Compress stacked slow trails per pixel before adding so disabling dark trails
            // never turns overlapping trails into clipped solid white blobs in HDR.
            float3 trailAdded = trailed.rgb * u.ceiling.x;
            float trailPeak = max(trailAdded.r, max(trailAdded.g, trailAdded.b));
            if (trailPeak > 0.5) {
                float trailCap = 1.25;
                float compressed = 0.5
                    + (trailCap - 0.5) * (1.0 - exp(-(trailPeak - 0.5) / (trailCap - 0.5)));
                trailAdded *= compressed / trailPeak;
            }
            // The ceiling on white brings the trails down first, then the whole picture.
            sampled = (sampled + trailAdded) * u.ceiling.y * (1.0 - min(trailed.w, 1.0));
            // The light around a pixel, for Dense Light (ADR 0285); darker than this it shades none.
            float around = 0.0;
            if (dense && u.dense.x > 0.0) {
                float3 lit = sampled + orbLight;
                if (max(lit.r, max(lit.g, lit.b)) > 0.25 * u.tone.y) {
                    around = lookedAt(looked, heldLooked, pixel, u).x;
                    if (u.raster.y > 0.5) around += denseAround(pixel, at, scene, u);
                    around *= u.ceiling.y;
                }
            }
        #if \(accentMacro)
            accentLight = min(accentLight, 60000.0);
            // As the scene's light, brought down by the ceiling and the dark trails.
            float scaled = accentLight * (u.ceiling.y * (1.0 - min(trailed.w, 1.0)));
            TonedParts parts = tonedParts(sampled, scaled, orbLight, around, u);
            return accentedLight(parts, accentLight, pixel, at, scene, looked, heldLooked, u);
        #else
            // Clamped below half float's largest, so an overflowed pixel maps to the headroom
            // instead of NaN.
            float3 light = clamp(sampled, 0.0, 60000.0) + orbLight;
            float headroom = u.tone.x;
            float knee = u.tone.y;
            float brightest = max(light.r, max(light.g, light.b));
            // On SDR screens (headroom near 1.0), smoothly lower base/mid exposure while letting
            // bright highlights, hits and orbs keep full peak gain so they pop instead of
            // clipping flat against the rest of the flock.
            float sdr = 1.0 - smoothstep(1.0, sdrHeadroomEnd, headroom);
            if (sdr > 0.0 && brightest > 0.0) {
                float peak = smoothstep(0.0, sdrPeakLight, brightest);
                float gain = mix(1.0, mix(sdrExposureFloor, 1.0, peak), sdr);
                light *= gain;
                brightest *= gain;
            }
            // Where bright pixels stack up, the white is taken out and the pixel run along a
            // curve from violet to orange, or between a scheme's ends (ADR 0567), so an overlap
            // reads as color (ADR 0258).
            if (u.tint.z > 0.0 && brightest > knee) {
                float t = smoothstep(knee, knee + 1.0, brightest);
                light -= min(light.r, min(light.g, light.b)) * (0.85 * u.tint.z * t);
                float3 ramp = mix(u.scheme[7].rgb, u.scheme[8].rgb, t);
                float kept = max(light.r, max(light.g, light.b));
                light = mix(light, ramp * kept, 0.4 * u.tint.z * t);
                brightest = max(light.r, max(light.g, light.b));
            }
            // A dense body's pixel shaded (ADR 0579).
            if (around > 0.0) {
                light = denser(light, around, knee, headroom, u.dense.x);
                brightest = max(light.r, max(light.g, light.b));
            }
            if (brightest > knee) {
                light *= rolledOff(brightest, knee, headroom, u.ceiling.z) / brightest;
            }
            return light;
        #endif
        }

        fragment float4 toneFragment(ScreenPoint in [[stage_in]],
                                     texture2d<float, access::sample> scene [[texture(0)]],
                                     texture2d<float, access::sample> trail [[texture(1)]],
                                     texture2d<float, access::read> tiled [[texture(2)]],
                                     texture2d<float, access::sample> looked [[texture(3)]],
                                     texture2d<float, access::read> held [[texture(4)]],
                                     texture2d<float, access::sample> heldLooked [[texture(5)]],
                                     constant FlockUniforms &u [[buffer(0)]],
                                     constant Orb *orbs [[buffer(1)]],
                                     const device half4 *trails [[buffer(3)]],
                                     const device uint *bares [[buffer(7)]],
                                     constant float *reaches [[buffer(5)]]) {
            float4 trailed;
            return float4(tonedPixel(in.position.xy, in.dense != 0u, in.orbs, scene, trail, tiled,
                                     looked, held, heldLooked, u, orbs, trails, bares, reaches,
                                     trailed), 1.0);
        }

        // `toneFragment` without the code of the orbs and of Dense Light, for the tiles neither
        // touches, which are most.
        fragment float4 tonePlainFragment(
            ScreenPoint in [[stage_in]],
            texture2d<float, access::sample> scene [[texture(0)]],
            texture2d<float, access::sample> trail [[texture(1)]],
            texture2d<float, access::read> tiled [[texture(2)]],
            texture2d<float, access::sample> looked [[texture(3)]],
            texture2d<float, access::read> held [[texture(4)]],
            texture2d<float, access::sample> heldLooked [[texture(5)]],
            constant FlockUniforms &u [[buffer(0)]],
            constant Orb *orbs [[buffer(1)]],
            const device half4 *trails [[buffer(3)]],
            const device uint *bares [[buffer(7)]],
            constant float *reaches [[buffer(5)]]) {
            float4 trailed;
            return float4(tonedPixel(in.position.xy, false, 0u, scene, trail, tiled, looked, held,
                                     heldLooked, u, orbs, trails, bares, reaches, trailed), 1.0);
        }

        // One pixel in whiteStride a side of the frame counted, into whiteSlots counters each,
        // and of those one in focusStride a side its luminance into the frame cell it lies in,
        // over focusCopies counters, for the focus figure. Both count the light as Dense Light
        // at 0 draws it, so that it never moves the ceiling's exposure or the director's focus
        // (ADR 0285). A pass of its own: counted by the last pass, one pixel in sixteen, it
        // cost every pixel (ADR 0510).
        kernel void countWhites(texture2d<float, access::sample> scene [[texture(0)]],
                                texture2d<float, access::sample> trail [[texture(1)]],
                                texture2d<float, access::read> tiled [[texture(2)]],
                                texture2d<float, access::sample> looked [[texture(3)]],
                                texture2d<float, access::read> held [[texture(4)]],
                                texture2d<float, access::sample> heldLooked [[texture(5)]],
                                constant FlockUniforms &u [[buffer(0)]],
                                constant Orb *orbs [[buffer(1)]],
                                const device half4 *trails [[buffer(3)]],
                                const device uint *bares [[buffer(7)]],
                                device atomic_uint *whites [[buffer(4)]],
                                constant float *reaches [[buffer(5)]],
                                constant uint2 &target [[buffer(6)]],
                                uint2 index [[thread_position_in_grid]]) {
            uint2 place = index * whiteStride;
            bool inside = all(place < target);
            float4 trailed = 0.0;
            float3 light = inside
                ? tonedPixel(float2(place) + 0.5, false, ~0u, scene, trail, tiled, looked, held,
                             heldLooked, u, orbs, trails, bares, reaches, trailed) : 0.0;
            uint slot = (index.x + index.y) % whiteSlots;
            // A color at its whole counts by how light the eye finds it, by chance of its place: a red
            // body counted as white took the whole picture down, its hits with it.
            float bright = max(light.r, max(light.g, light.b));
            float seen = dot(light, focusLuminance) / max(bright, 1e-4);
            float counted = mix(0.35, 1.0, smoothstep(0.1, 0.75, seen));
            float chance = fract(float(index.x) * 0.7548777 + float(index.y) * 0.5698403);
            bool4 is = bool4(true, bright >= nearWhite && chance < counted,
                             max(trailed.r, max(trailed.g, trailed.b)) >= trailLit,
                             bright >= brightLight);
            uint4 more = uint4(is && inside);
            bool adds = true;
            #ifdef \(simdMacro)
            more = simd_sum(more);
            adds = simd_is_first();
            #endif
            for (uint value = 0u; adds && value < 4u; value++) {
                if (more[value] == 0u) continue;
                atomic_fetch_add_explicit(&whites[value * whiteSlots + slot], more[value],
                                          memory_order_relaxed);
            }
            if (!inside || any(place % focusStride != 0u)) return;
            uint2 cell = min(uint2(float2(place) * float2(focusCells) / float2(target)),
                             focusCells - 1u);
            float luma = dot(clamp(light, 0.0, 1.0), focusLuminance);
            uint copy = (cell.y * focusCells.x + cell.x) * focusCopies
                + (place.x / focusStride + place.y / focusStride) % focusCopies;
            atomic_fetch_add_explicit(&whites[whiteValues * whiteSlots + copy],
                                      uint(luma * focusScale + 0.5), memory_order_relaxed);
        }

        // The light the last pass draws at ScreenSample's points of the frame, for the room's
        // lights.
        kernel void sampleColors(texture2d<float, access::sample> scene [[texture(0)]],
                                 texture2d<float, access::sample> trail [[texture(1)]],
                                 texture2d<float, access::read> tiled [[texture(2)]],
                                 texture2d<float, access::sample> looked [[texture(3)]],
                                 texture2d<float, access::read> held [[texture(4)]],
                                 texture2d<float, access::sample> heldLooked [[texture(5)]],
                                 constant FlockUniforms &u [[buffer(0)]],
                                 constant Orb *orbs [[buffer(1)]],
                                 const device half4 *trails [[buffer(3)]],
                                 const device uint *bares [[buffer(7)]],
                                 device float4 *colors [[buffer(4)]],
                                 constant float *reaches [[buffer(5)]],
                                 constant uint2 &target [[buffer(6)]],
                                 uint2 index [[thread_position_in_grid]],
                                 uint2 grid [[threads_per_grid]]) {
            float2 pixel = floor((float2(index) + 0.5) * float2(target) / float2(grid)) + 0.5;
            float4 trailed;
            colors[index.y * grid.x + index.x] =
                float4(tonedPixel(pixel, true, ~0u, scene, trail, tiled, looked, held, heldLooked,
                                  u, orbs, trails, bares, reaches, trailed), 1.0);
        }
        """
}
