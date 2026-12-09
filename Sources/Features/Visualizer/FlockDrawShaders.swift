/// The flock's drawing passes, the second half of `FlockShaders.source`: the particles as
/// lines or sprites, the slow trails, the trail's fade and the last pass to the screen
/// (ADR 0244).
extension FlockShaders {
    static let drawing = """
        struct DrawPoint {
            float4 position [[position]];
            half3 color;
        };

        // Where a particle's streak starts: back along its velocity over the frames its streak
        // spans (mode 0), or back toward where it was last frame (modes 1 and 2), which at one
        // frame meets the streak drawn the frame before.
        static float3 streakTail(float3 p, float4 velocity, float3 before,
                                 constant FlockUniforms &u, float longer = 1.0) {
            float frames = u.look.y * longer;
            if (u.draw.x < 0.5) return p - velocity.xyz * (u.limits.z * frames);
            return p - (p - before) * frames;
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

        // The longest streak drawn, in pixels, the largest point a sprite draws: a longer one
        // is shortened to it, so a particle an event throws costs no more to draw than one
        // that fast across the screen at the top speed.
        constant float largestSprite = 48.0;

        // A particle's line over its streak, its ends in clip space and its light per pixel
        // it covers, as `drawVertex` and `rasterParticles` draw it; `drawn` false for one
        // with an end behind the eye, which the rasterizer skips.
        struct Streak {
            float4 head;
            float4 tail;
            half3 color;
            bool still;
            bool drawn;
        };

        static Streak streakOf(uint id, const device float4 *positions,
                               const device float4 *velocities, const device float4 *previous,
                               const device half4 *lights, constant FlockUniforms &u) {
            Streak out;
            float4 stored = positions[id];
            float4 velocity = velocities[id];
            // The kick's thump pushes the whole drawn flock out from the center and back.
            float thump = 1.0 + u.draw.w;
            float longer = tracerLonger(lights[id].rgb, stored.w, u);
            float3 back = streakTail(stored.xyz, velocity, previous[id].xyz, u, longer) * thump;
            stored.xyz *= thump;
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(back, 1.0);
            float2 span = (head.xy / head.w - tail.xy / tail.w) * u.view.xy * 0.5;
            float pixels = max(length(span), 1.0);
            out.drawn = head.w > 0.0 && tail.w > 0.0;
            out.still = out.drawn && length(span) < 1.0;
            if (out.still) {
                // A line under a pixel long can cover no pixel's center and draw nothing: a
                // slow particle, most of a calm flock, would vanish. Its head goes to the
                // center of the pixel it is in and it is drawn three quarters of a pixel back
                // along its way, so it leaves that pixel's diamond and ends inside no other's:
                // it lights that one pixel and no second.
                float2 way = length(span) > 1e-4 ? normalize(span) : float2(1.0, 0.0);
                float2 half_view = u.view.xy * 0.5;
                float2 pixel = (floor((head.xy / head.w + 1.0) * half_view) + 0.5) / half_view
                    - 1.0;
                float2 back = pixel - 0.75 * way / half_view;
                head = float4(pixel * head.w, head.z, head.w);
                tail = float4(back * head.w, head.z, head.w);
            }
            if (out.drawn && pixels > largestSprite) {
                // Shortened in the world, near enough the same on the screen at this length.
                back = mix(stored.xyz, back, largestSprite / pixels);
                tail = u.viewProjection * float4(back, 1.0);
                pixels = largestSprite;
            }
            out.head = head;
            out.tail = tail;
            out.color = half3(float3(lights[id].rgb) * (u.look.x / pixels));
            return out;
        }

        // A one-pixel line over the particle's streak, two vertices a particle, with its light
        // spread along it; with the scene's trail it draws a continuous streak.
        vertex DrawPoint drawVertex(const device float4 *positions [[buffer(0)]],
                                    const device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    const device float4 *previous [[buffer(4)]],
                                    const device half4 *lights [[buffer(5)]],
                                    uint corner [[vertex_id]]) {
            DrawPoint out;
            Streak streak = streakOf(corner >> 1, positions, velocities, previous, lights, u);
            out.position = (corner & 1u) ? streak.tail : streak.head;
            out.color = streak.color;
            return out;
        }

        constant float rasterScale = \(FlockRenderer.rasterScale);

        // The pixel at `at`, in pixels from the top left, into the scene's accumulator: its
        // light added to the three planes, each a whole scene of counts.
        static void addLight(device atomic_uint *scene, float2 at, half3 color, float2 size) {
            if (any(at < 0.0) || any(at >= size)) return;
            uint pixel = uint(at.y) * uint(size.x) + uint(at.x);
            uint plane = uint(size.x) * uint(size.y);
            uint3 add = uint3(float3(color) * rasterScale + 0.5);
            if (add.r > 0u) atomic_fetch_add_explicit(&scene[pixel], add.r, memory_order_relaxed);
            if (add.g > 0u) {
                atomic_fetch_add_explicit(&scene[plane + pixel], add.g, memory_order_relaxed);
            }
            if (add.b > 0u) {
                atomic_fetch_add_explicit(&scene[2u * plane + pixel], add.b,
                                          memory_order_relaxed);
            }
        }

        // The longest line, in pixels along its longer axis, the rasterizer walks; a longer
        // one goes to the hardware.
        constant uint rasterLongest = \(FlockRenderer.rasterLongest);

        // A long line the rasterizer worked out and left to the hardware: its ends in
        // normalized device coordinates and its light per pixel.
        struct LongLine {
            float2 head;
            float2 tail;
            half4 color;
        };

        // The long lines the rasterizer listed, drawn as `drawVertex` draws them.
        vertex DrawPoint longLineVertex(const device LongLine *longLines [[buffer(3)]],
                                        uint corner [[vertex_id]]) {
            DrawPoint out;
            LongLine line = longLines[corner >> 1];
            out.position = float4((corner & 1u) ? line.tail : line.head, 0.0, 1.0);
            out.color = line.color.rgb;
            return out;
        }

        // The lines `drawVertex` draws, drawn in a compute pass instead (ADR 0251): each
        // particle adds its light by atomics into a fixed-point accumulator the last pass
        // reads and clears. A still particle lights its own pixel; a longer line the pixels
        // along its longer axis, one a step, its light per pixel as the line's, so it adds
        // what the rasterized line does. Drawing a million lines through the tiler cost more
        // than the steering, splat and last pass together; this costs a thread a particle.
        kernel void rasterParticles(const device float4 *positions [[buffer(0)]],
                                    const device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    const device float4 *previous [[buffer(4)]],
                                    const device half4 *lights [[buffer(5)]],
                                    device atomic_uint *scene [[buffer(6)]],
                                    device atomic_uint *longDraw [[buffer(7)]],
                                    device LongLine *longLines [[buffer(8)]],
                                    uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            Streak streak = streakOf(id, positions, velocities, previous, lights, u);
            if (!streak.drawn || all(streak.color == 0.0h)) return;
            float2 size = u.view.xy;
            float2 head = float2(streak.head.x / streak.head.w * 0.5 + 0.5,
                                 0.5 - streak.head.y / streak.head.w * 0.5) * size;
            if (streak.still) {
                addLight(scene, head, streak.color, size);
                return;
            }
            float2 tail = float2(streak.tail.x / streak.tail.w * 0.5 + 0.5,
                                 0.5 - streak.tail.y / streak.tail.w * 0.5) * size;
            float2 span = head - tail;
            // A line through the near plane can project thousands of pixels long, which the
            // hardware clips; no more than the longest streak is walked.
            uint steps = uint(clamp(ceil(max(abs(span.x), abs(span.y))), 1.0, largestSprite + 2.0));
            if (steps > rasterLongest) {
                // Long lines cost a walk of atomics each, which the hardware draws far faster:
                // listed for `longLineVertex`, two vertices each in the indirect draw's count.
                uint at = atomic_fetch_add_explicit(&longDraw[0], 2u, memory_order_relaxed);
                LongLine line;
                line.head = streak.head.xy / streak.head.w;
                line.tail = streak.tail.xy / streak.tail.w;
                line.color = half4(streak.color, 1.0h);
                longLines[at >> 1] = line;
                return;
            }
            for (uint step = 0; step < steps; step++) {
                addLight(scene, tail + span * ((float(step) + 0.5) / float(steps)), streak.color,
                         size);
            }
        }

        // A slow trail (ADR 0248): a one-pixel line from where the particle was last frame,
        // into the trail's own picture, which fades on its own clock. Its light falls to
        // nothing as the particle speeds up, so fast music leaves none and nothing reads as a
        // glow, and each particle's is fainter, so shorter, by its own number. A line drawn
        // across a pixel adds about the trail's share of the particle's light, whatever its
        // speed, so a second of trail holds the same light at any frame rate: a line under a
        // pixel long lights its pixel about as often as it is long. The particles drawn are the
        // trailing share, picked by the draw's range.
        vertex DrawPoint trailVertex(const device float4 *positions [[buffer(0)]],
                                     const device float4 *velocities [[buffer(1)]],
                                     constant FlockUniforms &u [[buffer(2)]],
                                     const device float4 *previous [[buffer(4)]],
                                     const device half4 *lights [[buffer(5)]],
                                     uint corner [[vertex_id]]) {
            DrawPoint out;
            uint id = corner >> 1;
            float4 stored = positions[id];
            float speed = length(velocities[id].xyz);
            float weight = u.trail.x * (1.0 - smoothstep(0.6 * u.trail.y, u.trail.y, speed))
                * exp2(-u.trail.z * fract(stored.w * 6151.0));
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(previous[id].xyz, 1.0);
            out.color = half3(0.0h);
            if (weight <= 1e-3 || head.w <= 0.0 || tail.w <= 0.0) {
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            out.position = (corner & 1u) ? tail : head;
            out.color = half3(float3(lights[id].rgb) * (u.look.x * weight));
            return out;
        }

        // The slow trails `trailVertex` draws, drawn in a compute pass into their own
        // accumulator instead (ADR 0251), which the last pass reads, fades and writes back.
        // A segment lights a pixel each time it crosses into one along its longer axis, as a
        // line lights the pixels whose centers it passes, so one under a pixel long lights
        // its pixel about as often as it is long, and a second of trail holds the same light
        // at any frame rate. `range` is the trailing share: its first particle and count.
        kernel void rasterTrails(const device float4 *positions [[buffer(0)]],
                                 const device float4 *velocities [[buffer(1)]],
                                 constant FlockUniforms &u [[buffer(2)]],
                                 constant uint2 &range [[buffer(3)]],
                                 const device float4 *previous [[buffer(4)]],
                                 const device half4 *lights [[buffer(5)]],
                                 device atomic_uint *trails [[buffer(6)]],
                                 uint index [[thread_position_in_grid]]) {
            if (index >= range.y) return;
            uint id = (range.x + index) % uint(u.grid.w);
            float4 stored = positions[id];
            float speed = length(velocities[id].xyz);
            float weight = u.trail.x * (1.0 - smoothstep(0.6 * u.trail.y, u.trail.y, speed))
                * exp2(-u.trail.z * fract(stored.w * 6151.0));
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(previous[id].xyz, 1.0);
            if (weight <= 1e-3 || head.w <= 0.0 || tail.w <= 0.0) return;
            half3 color = half3(float3(lights[id].rgb) * (u.look.x * weight));
            float2 size = u.view.xy;
            float2 a = float2(head.x / head.w * 0.5 + 0.5, 0.5 - head.y / head.w * 0.5) * size;
            float2 b = float2(tail.x / tail.w * 0.5 + 0.5, 0.5 - tail.y / tail.w * 0.5) * size;
            float2 span = a - b;
            bool across = abs(span.x) >= abs(span.y);
            float from = across ? b.x : b.y;
            float to = across ? a.x : a.y;
            uint steps = uint(abs(floor(to - 0.5) - floor(from - 0.5)));
            steps = min(steps, uint(largestSprite));
            for (uint step = 0; step < steps; step++) {
                addLight(trails, b + span * ((float(step) + 0.5) / float(steps)), color, size);
            }
        }

        struct SpritePoint {
            float4 position [[position]];
            float pointSize [[point_size]];
            // The point's center on the target, in pixels from the top left; the streak's tail
            // from it and its direction, in pixels with y up.
            float2 center [[flat]];
            float2 tail [[flat]];
            float2 along [[flat]];
            float length [[flat]];
            half3 color [[flat]];
        };

        // A soft capsule over the particle's streak, drawn as one point that covers it: the
        // light falls off smoothly across and at the ends, so a particle moving a fraction of
        // a pixel moves its light by that fraction instead of snapping a row. The light is
        // divided by the capsule's integral, so a sprite adds what a line does.
        vertex SpritePoint spriteVertex(const device float4 *positions [[buffer(0)]],
                                        const device float4 *velocities [[buffer(1)]],
                                        constant FlockUniforms &u [[buffer(2)]],
                                        const device float4 *previous [[buffer(4)]],
                                        const device half4 *lights [[buffer(5)]],
                                        uint id [[vertex_id]]) {
            SpritePoint out;
            float4 stored = positions[id];
            float thump = 1.0 + u.draw.w;
            float3 back = streakTail(stored.xyz, velocities[id], previous[id].xyz, u) * thump;
            float4 head = u.viewProjection * float4(stored.xyz * thump, 1.0);
            float4 tail = u.viewProjection * float4(back, 1.0);
            out.pointSize = 0.0;
            out.center = float2(0.0);
            out.tail = float2(0.0);
            out.along = float2(1.0, 0.0);
            out.length = 0.0;
            out.color = half3(0.0h);
            if (head.w < 0.05 || tail.w < 0.05) {
                // Behind the camera: off the target, so it adds nothing.
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            float radius = u.draw.y;
            float2 headPixel = (head.xy / head.w * 0.5 + 0.5) * u.view.xy;
            float2 tailPixel = (tail.xy / tail.w * 0.5 + 0.5) * u.view.xy;
            float2 span = headPixel - tailPixel;
            float streak = length(span);
            float2 along = streak > 1e-3 ? span / streak : float2(1.0, 0.0);
            streak = min(streak, largestSprite - 2.0 * radius - 1.0);
            tailPixel = headPixel - along * streak;
            float2 center = (headPixel + tailPixel) * 0.5;
            out.position = float4(center / u.view.xy * 2.0 - 1.0, 0.0, 1.0);
            out.pointSize = streak + 2.0 * radius + 1.0;
            out.center = float2(center.x, u.view.y - center.y);
            out.tail = tailPixel - center;
            out.along = along;
            out.length = streak;
            // The falloff (1 − (d/r)²)² integrates to 16r/15 across the streak and πr²/3 over
            // the two round ends together.
            float area = streak * 16.0 * radius / 15.0 + 1.0471976 * radius * radius;
            out.color = half3(float3(lights[id].rgb) * (u.look.x / area));
            return out;
        }

        fragment half4 spriteFragment(SpritePoint in [[stage_in]],
                                      constant FlockUniforms &u [[buffer(0)]]) {
            float2 local = float2(in.position.x - in.center.x, in.center.y - in.position.y)
                - in.tail;
            float x = dot(local, in.along);
            float y = dot(local, float2(-in.along.y, in.along.x));
            float d = distance(float2(x, y), float2(clamp(x, 0.0, in.length), 0.0)) / u.draw.y;
            float falloff = saturate(1.0 - d * d);
            return half4(in.color * half(falloff * falloff), 1.0h);
        }

        fragment half4 drawFragment(DrawPoint in [[stage_in]]) { return half4(in.color, 1.0h); }

        // Scales what the scene holds by the blend color, which keeps a fading trail of the
        // frames before.
        fragment float4 fadeFragment() { return float4(0.0); }

        struct ScreenPoint {
            float4 position [[position]];
        };

        // One triangle that covers the target.
        vertex ScreenPoint screenVertex(uint id [[vertex_id]]) {
            float2 corner = float2(float((id << 1) & 2u), float(id & 2u));
            ScreenPoint out;
            out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
            return out;
        }

        constexpr sampler sceneSampler(coord::pixel, filter::linear, address::clamp_to_edge);
        constexpr sampler sharpSampler(coord::pixel, filter::nearest, address::clamp_to_edge);

        // The scene bent around each orb, the orbs' cores, halos and onset bursts added, and
        // the light mapped to the display: unchanged up to the knee, then a curve with slope 1
        // at the knee that nears the headroom and never passes it. It scales by the brightest
        // channel so a highlight keeps its hue.
        fragment float4 toneFragment(ScreenPoint in [[stage_in]],
                                     texture2d<float, access::sample> scene [[texture(0)]],
                                     texture2d<float, access::sample> trail [[texture(1)]],
                                     constant FlockUniforms &u [[buffer(0)]],
                                     constant Orb *orbs [[buffer(1)]],
                                     device uint *raster [[buffer(2)]],
                                     device uint *trails [[buffer(3)]]) {
            float2 pixel = in.position.xy;
            float2 bend = float2(0.0);
            float3 orbLight = float3(0.0);
            for (uint index = 0; index < uint(u.orbShape.z); index++) {
                Orb orb = orbs[index];
                // An orb closer than the near plane has no place on the target.
                if (orb.screen.z <= 0.0) continue;
                float2 offset = pixel - orb.screen.xy;
                float r2 = dot(offset, offset);
                float radius = max(orb.screen.z, 1.0);
                float drawn = radius * u.lens.w;
                if (r2 > drawn * drawn) continue;
                float strength = orb.axis.w;
                // The lens samples from farther out, so the flock near the orb looks drawn in
                // toward it, and turns the sample a little around it.
                float lensReach = radius * u.lens.y;
                float lens = strength * exp(-r2 / (lensReach * lensReach));
                bend += (offset * u.lens.x + float2(-offset.y, offset.x) * u.lens.z) * lens;
                float3 core = mix(orb.color.rgb, float3(1.0), u.look.w);
                float coreRadius = radius * u.orbLook.y;
                orbLight += core * (u.orbLook.x * strength * exp(-r2 / (coreRadius * coreRadius)));
                float r = sqrt(r2);
                orbLight += orb.color.rgb
                    * (u.orbLook.z * strength * exp(-r / (radius * u.orbLook.w)));
                // The burst: a ring that leaves the orb as its onset pulse decays, brightest
                // along a few rays.
                float pulse = orb.color.w;
                float age = 1.0 - pulse;
                float ring = (r - radius * (u.orbLook.y + u.burst.y * age))
                    / (radius * u.burst.z * (1.0 + 2.0 * age));
                float rays = 0.5 + 0.5 * cos(u.burst.w * atan2(offset.y, offset.x) + float(index));
                orbLight += core * (u.burst.x * strength * pulse * pulse * pulse * exp(-ring * ring)
                                    * (0.5 + 0.5 * rays));
            }
            float2 at = (pixel + bend) * u.tone.z;
            // A sample the lens bends off the scene is black: clamped to the edge, it would
            // repeat the edge's pixels across the picture.
            float2 size = float2(scene.get_width(), scene.get_height());
            float3 sampled = float3(0.0);
            if (u.raster.x > 0.5) {
                // The rasterizer's lines, 1:1 with the target and never bent, since the lens
                // is off whenever it draws; read and cleared for the next frame.
                uint plane = uint(size.x) * uint(size.y);
                uint index = uint(pixel.y) * uint(size.x) + uint(pixel.x);
                sampled = float3(raster[index], raster[plane + index],
                                 raster[2u * plane + index]) * (1.0 / rasterScale);
                raster[index] = 0u;
                raster[plane + index] = 0u;
                raster[2u * plane + index] = 0u;
            }
            if (all(at >= 0.0) && all(at <= size)) {
                if (u.raster.y > 0.5) {
                    sampled += u.draw.z > 0.5 ? scene.sample(sharpSampler, at).rgb
                                              : scene.sample(sceneSampler, at).rgb;
                }
                if (u.trail.w > 0.5 && u.raster.w > 0.5) {
                    // The rasterized trails, faded by u.raster.z for the next frame.
                    uint plane = uint(size.x) * uint(size.y);
                    uint index = uint(pixel.y) * uint(size.x) + uint(pixel.x);
                    uint3 held = uint3(trails[index], trails[plane + index],
                                       trails[2u * plane + index]);
                    sampled += float3(held) * (1.0 / rasterScale);
                    uint3 kept = uint3(float3(held) * u.raster.z);
                    trails[index] = kept.r;
                    trails[plane + index] = kept.g;
                    trails[2u * plane + index] = kept.b;
                } else if (u.trail.w > 0.5) {
                    sampled += u.draw.z > 0.5 ? trail.sample(sharpSampler, at).rgb
                                              : trail.sample(sceneSampler, at).rgb;
                }
            }
            // Clamped below half float's largest, so an overflowed pixel maps to the headroom
            // instead of NaN.
            float3 light = clamp(sampled, 0.0, 60000.0) + orbLight;
            float headroom = u.tone.x;
            float knee = u.tone.y;
            float brightest = max(light.r, max(light.g, light.b));
            if (brightest > knee) {
                float room = headroom - knee;
                float mapped = knee + room * (1.0 - exp(-(brightest - knee) / room));
                light *= min(mapped, headroom) / brightest;
            }
            return float4(light, 1.0);
        }
        """
}
