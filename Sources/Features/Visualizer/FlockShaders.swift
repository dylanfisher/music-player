/// The flock's Metal Shading Language source, compiled when a `FlockRenderer` is made: `swift
/// build` compiles no `.metal` file (ADR 0244). It uses nothing past MSL 2.4 and the Mac1 GPU
/// family, so it runs on the 2015 MacBook Pro's Iris Pro and Radeon as well as Apple silicon.
enum FlockShaders {
    /// The whole source: the simulation here, then the drawing.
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
        """ + drawing
}
