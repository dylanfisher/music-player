/// The flock's Metal Shading Language source, compiled when a `FlockRenderer` is made: `swift
/// build` compiles no `.metal` file (ADR 0244). It uses nothing past MSL 2.4 and the Mac1 GPU
/// family, so it runs on the 2015 MacBook Pro's Iris Pro and Radeon as well as Apple silicon.
enum FlockShaders {
    static let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct FlockUniforms {
            float4 grid;
            float4 steer;
            float4 motion;
            float4 bounds;
            float4x4 viewProjection;
            float4 look;
            float4 view;
            float4 orbForce;
            float4 orbShape;
            float4 orbLook;
            float4 burst;
            float4 lens;
            float4 tone;
            float4 flock;
            float4 draw;
            float4 limits;
            float4 hits;
        };

        struct Orb {
            float4 center;
            float4 axis;
            float4 color;
            float4 screen;
        };

        struct Shock {
            float4 center;
            float4 shape;
        };

        struct Comet {
            float4 head;
            float4 direction;
            float4 shape;
        };

        constant uint shockCount = \(FlockEvents.shockCount);
        constant uint cometCount = \(FlockEvents.cometCount);

        static uint hash(uint x) {
            x ^= x >> 16; x *= 0x7feb352du;
            x ^= x >> 15; x *= 0x846ca68bu;
            x ^= x >> 16;
            return x;
        }

        static float random01(uint seed) { return float(hash(seed)) * (1.0 / 4294967296.0); }

        // A point in the unit ball, from three numbers in [0, 1).
        static float3 inBall(float a, float b, float c) {
            float z = a * 2.0 - 1.0;
            float angle = b * 6.2831853;
            float r = sqrt(max(0.0, 1.0 - z * z));
            return float3(r * cos(angle), r * sin(angle), z) * pow(c, 1.0 / 3.0);
        }

        // Starts the flock as a few swirling clumps, from a hash of each index so a run repeats.
        kernel void seedParticles(device float4 *positions [[buffer(0)]],
                                  device float4 *velocities [[buffer(1)]],
                                  constant uint &count [[buffer(2)]],
                                  device float4 *previous [[buffer(3)]],
                                  device half4 *lights [[buffer(4)]],
                                  uint id [[thread_position_in_grid]]) {
            if (id >= count) return;
            // Its alpha holds what's left of the last hit, which the first step reads.
            lights[id] = half4(0.0h);
            uint clump = hash(id * 3u + 1u) % 6u;
            float3 center = inBall(random01(clump * 7u + 11u), random01(clump * 7u + 12u),
                                   random01(clump * 7u + 13u)) * 0.6;
            float3 axis = normalize(inBall(random01(clump * 7u + 14u),
                                           random01(clump * 7u + 15u), 1.0) + 0.001);
            float3 offset = inBall(random01(id * 5u + 101u), random01(id * 5u + 102u),
                                   random01(id * 5u + 103u)) * 0.35;
            positions[id] = float4(center + offset, random01(id * 5u + 104u));
            previous[id] = positions[id];
            velocities[id] = float4(cross(axis, offset) * 0.6, 0.0);
        }

        // The grid cell a point is in, in cell units, cell centers at whole numbers.
        static float3 cellOf(float3 p, constant FlockUniforms &u) {
            return (p / u.grid.z * 0.5 + 0.5) * u.grid.x - 0.5;
        }

        // The atlas pixel of a slice's cell, slices laid out in rows of u.grid.y.
        static float2 atlasPixel(float2 cell, float slice, constant FlockUniforms &u) {
            float column = fmod(slice, u.grid.y);
            float row = floor(slice / u.grid.y);
            return float2(column, row) * u.grid.x + cell + 0.5;
        }

        struct SplatPoint {
            float4 position [[position]];
            float pointSize [[point_size]];
            float4 sum;
        };

        // Each particle lands on one atlas pixel: its velocity times its weight in rgb and its
        // weight in a, summed by additive blending into the cell's density and momentum. Past
        // a million, every u.tone.w-th particle stands for that many: blended in half floats,
        // a smaller weight would be lost against what a dense cell already holds.
        vertex SplatPoint splatVertex(const device float4 *positions [[buffer(0)]],
                                      const device float4 *velocities [[buffer(1)]],
                                      constant FlockUniforms &u [[buffer(2)]],
                                      uint sample [[vertex_id]]) {
            SplatPoint out;
            uint id = sample * uint(u.tone.w);
            float3 cell = round(cellOf(positions[id].xyz, u));
            float atlasSize = u.grid.x * u.grid.y;
            out.pointSize = 1.0;
            out.sum = float4(velocities[id].xyz, 1.0) * u.bounds.z;
            if (any(cell < 0.0) || any(cell > u.grid.x - 1.0)) {
                // Outside the grid: off the target, so it adds nothing.
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            float2 pixel = atlasPixel(cell.xy, cell.z, u) / atlasSize;
            out.position = float4(pixel.x * 2.0 - 1.0, 1.0 - pixel.y * 2.0, 0.0, 1.0);
            return out;
        }

        fragment float4 splatFragment(SplatPoint in [[stage_in]]) { return in.sum; }

        constexpr sampler gridSampler(coord::pixel, filter::linear, address::clamp_to_edge);

        // The grid at a point, trilinear: bilinear in two slices, each kept inside its own
        // tile so a slice never blends with its neighbor in the atlas, then mixed.
        static float4 gridAt(float3 p, texture2d<float, access::sample> atlas,
                             constant FlockUniforms &u) {
            float3 cell = clamp(cellOf(p, u), 0.0, u.grid.x - 1.0);
            float lower = floor(cell.z);
            float upper = min(lower + 1.0, u.grid.x - 1.0);
            float4 a = atlas.sample(gridSampler, atlasPixel(cell.xy, lower, u));
            float4 b = atlas.sample(gridSampler, atlasPixel(cell.xy, upper, u));
            return mix(a, b, cell.z - lower);
        }

        // The density in a cell, clamped to the grid.
        static float densityIn(int3 cell, texture2d<float, access::read> atlas, int cells,
                               int columns) {
            cell = clamp(cell, int3(0), int3(cells - 1));
            return atlas.read(uint2(cell.z % columns * cells + cell.x,
                                    cell.z / columns * cells + cell.y)).a;
        }

        // The density gradient at each cell, from the cells two away on each side, into a
        // second atlas laid out like the first, so steering samples it once where it would
        // sample the density six times.
        kernel void gradientField(texture2d<float, access::read> atlas [[texture(0)]],
                                  texture2d<float, access::write> field [[texture(1)]],
                                  constant FlockUniforms &u [[buffer(0)]],
                                  uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            int3 dx = int3(2, 0, 0);
            int3 dy = int3(0, 2, 0);
            int3 dz = int3(0, 0, 2);
            float h = 4.0 * u.grid.z / u.grid.x;
            float3 gradient = float3(
                densityIn(cell + dx, atlas, cells, columns) - densityIn(cell - dx, atlas, cells, columns),
                densityIn(cell + dy, atlas, cells, columns) - densityIn(cell - dy, atlas, cells, columns),
                densityIn(cell + dz, atlas, cells, columns) - densityIn(cell - dz, atlas, cells, columns))
                / (2.0 * h);
            field.write(float4(gradient, 0.0), pixel);
        }

        // Counts the cells inside the sphere whose density is at least u.hits.w, for the
        // occupancy, one thread an atlas pixel.
        kernel void countOccupied(texture2d<float, access::read> atlas [[texture(0)]],
                                  constant FlockUniforms &u [[buffer(0)]],
                                  device atomic_uint *occupied [[buffer(1)]],
                                  uint2 pixel [[thread_position_in_grid]]) {
            uint cells = uint(u.grid.x);
            uint columns = uint(u.grid.y);
            float3 cell = float3(pixel.x % cells, pixel.y % cells,
                                 pixel.y / cells * columns + pixel.x / cells);
            float3 center = ((cell + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
            if (length(center) > u.bounds.x || atlas.read(pixel).a < u.hits.w) return;
            atomic_fetch_add_explicit(occupied, 1u, memory_order_relaxed);
        }

        // ABC flow, divergence free, so it stirs the flock without bunching it; its phases
        // drift so the stirring never settles. Its large-scale part, less its mean over the
        // unit ball, so it doesn't carry the whole flock off center: the mean of sin(kx + φ)
        // there is sin φ · 3(sin k − k cos k)/k³, and of cos(kx + φ), cos φ times the same.
        static float3 flowAt(float3 p, float t, float k) {
            float3 q = p * k;
            float3 phase = float3(0.11, 0.07, 0.05) * t;
            float3 v = float3(sin(q.z + phase.x) + cos(q.y + phase.y),
                              sin(q.x + phase.z) + cos(q.z + phase.x),
                              sin(q.y + phase.y) + cos(q.x + phase.z));
            float ballMean = 3.0 * (sin(k) - k * cos(k)) / (k * k * k);
            v -= ballMean * float3(sin(phase.x) + cos(phase.y), sin(phase.z) + cos(phase.x),
                                   sin(phase.y) + cos(phase.z));
            float3 r = p.yzx * 4.3 + float3(1.7, 0.3, 2.9);
            float3 w = float3(sin(r.z - phase.y) + cos(r.y + phase.z),
                              sin(r.x - phase.x) + cos(r.z + phase.y),
                              sin(r.y - phase.z) + cos(r.x + phase.x));
            return (v + 0.15 * w.zxy) * (1.0 / 2.3);
        }

        // What an orb does to a particle at p: pushed out inside its shell and pulled in
        // beyond it, both fading with distance, so particles gather around it rather than on
        // it; pushed around its axis; and kicked outward on its onset. `Orbs.acceleration`
        // states the same in Swift for the tests.
        static float3 orbAcceleration(float3 p, Orb orb, constant FlockUniforms &u) {
            float3 offset = p - orb.center.xyz;
            float distance = length(offset);
            if (distance < 1e-6) return float3(0.0);
            float3 outward = offset / distance;
            float x = distance / orb.center.w;
            float shell = u.orbShape.x;
            float spread = x / u.orbShape.y;
            float falloff = exp(-spread * spread);
            float strength = orb.axis.w;
            float kickSpread = x / (2.0 * shell);
            float radial = strength * (u.orbForce.y * max(shell - x, 0.0)
                                       - u.orbForce.x * max(x - shell, 0.0)) * falloff
                + u.orbForce.w * orb.screen.w * exp(-kickSpread * kickSpread);
            float around = strength * u.orbForce.z * min(x / shell, 1.0) * falloff;
            return radial * outward + around * cross(orb.axis.xyz, outward);
        }

        // A particle's light, times the light one particle adds (u.look.x), all of it, however
        // long or wide it's drawn, so the brightness
        // of a pixel counts the particles that crossed it: dense parts of the flock build past
        // 1, for the headroom, and sparse parts stay dim. It takes the hue of the orbs that
        // pull on it most, brighter as it speeds up, and only where it's both fast and crowded
        // does it go toward white.
        static float3 particleLight(float4 stored, float4 velocity, float depth,
                                    constant FlockUniforms &u, constant Orb *orbs) {
            float3 hue = float3(0.0);
            float total = 1e-4;
            for (uint orb = 0; orb < uint(u.orbShape.z); orb++) {
                float3 offset = stored.xyz - orbs[orb].center.xyz;
                float near = dot(offset, offset);
                float weight = orbs[orb].axis.w / (near * near + 1e-4);
                hue += weight * orbs[orb].color.rgb;
                total += weight;
            }
            hue /= total;
            float fade = mix(1.0, 0.2, smoothstep(u.view.z, u.view.w, depth));
            float speed = saturate(length(velocity.xyz) / u.motion.y);
            float crowd = saturate(velocity.w / u.steer.z - 1.0);
            float heat = smoothstep(u.flock.z, 1.0, speed) * crowd;
            float spread = 0.6 + 0.8 * stored.w;
            return mix(hue, float3(1.0), saturate(u.look.z * heat + u.limits.w))
                * (fade * spread * (0.4 + 1.2 * speed));
        }

        // Steers each particle by what the grid holds around it and by the orbs, then moves
        // it. Alignment turns it toward its cell's mean velocity; along the density gradient it
        // moves toward the crowd where the flock is sparse and away where it's dense; the flow
        // stirs it; a weak spring keeps the flock centered and the sphere pulls it back once
        // it's outside. The density it saw goes in the velocity's w, for its color.
        kernel void steerParticles(device float4 *positions [[buffer(0)]],
                                   device float4 *velocities [[buffer(1)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   constant Orb *orbs [[buffer(3)]],
                                   device float4 *previous [[buffer(4)]],
                                   device half4 *lights [[buffer(5)]],
                                   constant Shock *shocks [[buffer(6)]],
                                   constant Comet *comets [[buffer(7)]],
                                   texture2d<float, access::sample> atlas [[texture(0)]],
                                   texture2d<float, access::sample> field [[texture(1)]],
                                   uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            float4 stored = positions[id];
            float3 p = stored.xyz;
            float3 v = velocities[id].xyz;
            float dt = u.motion.x;
            // A step of zero redraws a still flock, which must keep its last streaks.
            if (dt > 0.0) previous[id] = stored;

            float4 here = gridAt(p, atlas, u);
            float density = here.a;
            float3 mean = here.rgb / max(density, 1e-4);
            float3 gradient = gridAt(p, field, u).rgb;
            float settle = u.steer.z;
            float crowding = (settle - density) / max(settle, density);

            // Cohesion where the flock is sparser than it settles at, separation where denser.
            float pull = crowding > 0.0 ? u.steer.y : u.flock.x;

            float3 acceleration = u.steer.x * (mean - v);
            acceleration += pull * crowding * gradient / (density + 1.0);
            acceleration += u.steer.w * (flowAt(p, u.motion.w, u.flock.y) * u.bounds.w - v);
            for (uint orb = 0; orb < uint(u.orbShape.z); orb++) {
                acceleration += orbAcceleration(p, orbs[orb], u);
            }
            acceleration -= u.orbShape.w * p;
            float r = length(p);
            if (r > u.bounds.x) acceleration -= u.bounds.y * (r - u.bounds.x) * p / r;

            // A shock kicks outward what its shell passes; a comet pushes out from its path
            // and drags along it what its head and wake pass, the wake fading toward its end.
            // Either is a hit, which the particle keeps in its light's alpha, fading.
            float hit = 0.0;
            float glow = 0.0;
            for (uint index = 0; index < shockCount; index++) {
                Shock shock = shocks[index];
                if (shock.shape.z <= 0.0) continue;
                float3 offset = p - shock.center.xyz;
                float distance = length(offset);
                float across = (distance - shock.center.w) / shock.shape.y;
                float shell = exp(-across * across);
                acceleration += shock.shape.x * shell * offset / max(distance, 1e-4);
                hit = max(hit, shock.shape.z * shell);
            }
            for (uint index = 0; index < cometCount; index++) {
                Comet comet = comets[index];
                if (comet.shape.y <= 0.0) continue;
                float3 offset = p - comet.head.xyz;
                float along = dot(offset, comet.direction.xyz);
                float3 aside = offset - along * comet.direction.xyz;
                float wake = comet.shape.z;
                float back = clamp(-along, 0.0, wake);
                float3 fromPath = offset + back * comet.direction.xyz;
                float near = exp(-dot(fromPath, fromPath) / (comet.head.w * comet.head.w))
                    * (wake > 0.0 ? 1.0 - back / wake : 1.0);
                acceleration += near * (comet.direction.w * aside / max(length(aside), 1e-4)
                                        + comet.shape.x * comet.direction.xyz);
                hit = max(hit, comet.shape.y * near);
                // Around the head, out past its radius, lit and whitened past any hit so the
                // comet shows.
                float head = length(offset) / (1.5 * comet.head.w);
                glow = max(glow, comet.shape.w * exp(-head * head));
            }
            float struck = max(float(lights[id].a) * u.hits.x, saturate(hit));
            // A hit raises this particle's top speed, so what an event throws flies far
            // under the hard clamp too, and eases back as the hit fades.
            float top = u.motion.y * (1.0 + u.hits.y * struck);

            float speed = length(v);
            bool soft = u.limits.y > 0.5;
            if (soft && speed > 1e-6) {
                // Soft limits: a drag that grows with the speed past the top, and a push that
                // grows with the shortfall below the lowest, so a change of either limit eases
                // the flock to it instead of rescaling every velocity in one frame.
                if (speed > top) acceleration -= u.limits.x * (speed - top) * v / speed;
                else if (speed < u.motion.z) acceleration += u.limits.x * (u.motion.z - speed) * v / speed;
            }
            v += acceleration * dt;
            speed = length(v);
            if (soft) {
                // Only a guard against a runaway step; the drag keeps speeds far below it.
                float guard = 4.0 * top;
                if (speed > guard) v *= guard / speed;
            } else if (speed > top) v *= top / speed;
            else if (speed < u.motion.z) v = speed > 1e-6 ? v * (u.motion.z / speed)
                                                          : float3(0, 0, u.motion.z);
            p += v * dt;
            // A hit at the top speeds can carry a particle several units in a step, past the
            // grid, where nothing steers it back: it stops at the grid's edge instead, keeping
            // the speed along it.
            float reach = 0.98 * u.grid.z;
            float far = length(p);
            if (far > reach) {
                float3 outward = p / far;
                p = outward * reach;
                v -= max(dot(v, outward), 0.0) * outward;
            }
            positions[id] = float4(p, stored.w);
            velocities[id] = float4(v, density);
            // Its light, worked out once here rather than at each vertex that draws it.
            float depth = (u.viewProjection * float4(p, 1.0)).w;
            float3 light = particleLight(positions[id], velocities[id], depth, u, orbs);
            float brightest = max(light.r, max(light.g, light.b));
            light = mix(light, float3(brightest), saturate(u.flock.w * struck + 0.25 * glow))
                * (1.0 + u.hits.z * struck + glow);
            lights[id] = half4(half3(light), half(struck));
        }

        struct DrawPoint {
            float4 position [[position]];
            half3 color;
        };

        // Where a particle's streak starts: back along its velocity over the frames its streak
        // spans (mode 0), or back toward where it was last frame (modes 1 and 2), which at one
        // frame meets the streak drawn the frame before.
        static float3 streakTail(float3 p, float4 velocity, float3 before,
                                 constant FlockUniforms &u) {
            if (u.draw.x < 0.5) return p - velocity.xyz * (u.limits.z * u.look.y);
            return p - (p - before) * u.look.y;
        }

        // The longest streak drawn, in pixels, the largest point a sprite draws: a longer one
        // is shortened to it, so a particle an event throws costs no more to draw than one
        // that fast across the screen at the top speed.
        constant float largestSprite = 48.0;

        // A one-pixel line over the particle's streak, two vertices a particle, with its light
        // spread along it; with the scene's trail it draws a continuous streak.
        vertex DrawPoint drawVertex(const device float4 *positions [[buffer(0)]],
                                    const device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    const device float4 *previous [[buffer(4)]],
                                    const device half4 *lights [[buffer(5)]],
                                    uint corner [[vertex_id]]) {
            DrawPoint out;
            uint id = corner >> 1;
            float4 stored = positions[id];
            float4 velocity = velocities[id];
            // The kick's thump pushes the whole drawn flock out from the center and back.
            float thump = 1.0 + u.draw.w;
            float3 back = streakTail(stored.xyz, velocity, previous[id].xyz, u) * thump;
            stored.xyz *= thump;
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(back, 1.0);
            float2 span = (head.xy / head.w - tail.xy / tail.w) * u.view.xy * 0.5;
            float pixels = max(length(span), 1.0);
            if (head.w > 0.0 && tail.w > 0.0 && pixels > largestSprite) {
                // Shortened in the world, near enough the same on the screen at this length.
                back = mix(stored.xyz, back, largestSprite / pixels);
                tail = u.viewProjection * float4(back, 1.0);
                pixels = largestSprite;
            }
            out.position = (corner & 1u) ? tail : head;
            out.color = half3(float3(lights[id].rgb) * (u.look.x / pixels));
            return out;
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
                                     constant FlockUniforms &u [[buffer(0)]],
                                     constant Orb *orbs [[buffer(1)]]) {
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
            if (all(at >= 0.0) && all(at <= size)) {
                sampled = u.draw.z > 0.5 ? scene.sample(sharpSampler, at).rgb
                                         : scene.sample(sceneSampler, at).rgb;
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
