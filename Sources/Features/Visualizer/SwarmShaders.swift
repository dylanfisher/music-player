/// The swarm's physics in Metal (ADR 0259), which `FlockShaders` puts ahead of the steer pass:
/// the noise, gravity, macro-event and species functions it calls, and the kernels that keep the
/// grid's excitation, rest and slime and the species' forces. Each is called only behind a
/// uniform that is 0 when its effect is off, so an effect at weight 0 costs a branch.
enum SwarmShaders {
    /// A unit vector at random, from a seed.
    static let direction = """
        static float3 randomDirection(uint seed) {
            float z = random01(seed * 3u + 1u) * 2.0 - 1.0;
            float angle = random01(seed * 3u + 2u) * 6.2831853;
            float r = sqrt(max(0.0, 1.0 - z * z));
            return float3(r * cos(angle), r * sin(angle), z);
        }

        // An orb's kick at `distance` from it: its onset's pulse, or with ripples that pulse
        // as it left the orb `distance / speed` seconds ago, none before it has come.
        static float kickAt(float distance, Orb orb, constant FlockUniforms &u) {
            float now = orb.screen.w;
            if (u.order.z <= 0.0) return now;
            float late = orb.ripple.x - distance / u.order.w;
            float arrived = late > 0.0
                ? orb.ripple.y * exp(-late / 0.15) * smoothstep(0.0, 0.03, late) : 0.0;
            return mix(now, arrived, u.order.z);
        }

        // Which species a particle is, by its own number.
        static uint speciesOf(float number, constant FlockUniforms &u) {
            return min(uint(fract(number * 3571.0) * u.species.y), uint(u.species.y) - 1u);
        }

        """

    /// The functions the steer pass calls and the kernels, after the haze's banks.
    static let source = """
        // The noise a particle's steering gets this step: a random direction that changes
        // every sixtieth of a second, at a share of the top speed.
        static float3 jitterOf(uint id, constant FlockUniforms &u) {
            uint tick = uint(u.motion.w * 60.0);
            return u.order.x * 0.8 * u.motion.y * randomDirection(hash(id) + tick * 2654435761u);
        }

        // The planets' gravity (ADR 0259): pulled toward the orb, held to the speed of a circle
        // about its axis, flattened toward its equator, and drawn to the nearest of a few
        // rings, so the flock orbits it in concentric disks. It fades with distance.
        static float3 gravityAt(float3 p, float3 v, Orb orb, constant FlockUniforms &u) {
            float3 offset = p - orb.center.xyz;
            float r = length(offset);
            if (r < 1e-4 || orb.axis.w <= 0.0) return float3(0.0);
            float radius = orb.center.w;
            float x = r / radius;
            float reach = exp(-(x / 12.0) * (x / 12.0));
            float3 away = offset / r;
            float3 axis = orb.axis.xyz;
            float strength = min(orb.axis.w, 1.0);
            float pull = 0.35 * orb.axis.w * radius / (r * r + radius * radius);
            float3 around = normalize(cross(axis, away) + 1e-5);
            float3 acceleration = -pull * away;
            float3 sideways = v - dot(v, away) * away;
            acceleration += strength * (1.5 * (around * sqrt(pull * r) - sideways)
                                        - dot(v, away) * away
                                        - u.orbit.z * dot(offset, axis) * axis);
            float ring = 3.0 + u.orbit.y * max(rint((x - 3.0) / u.orbit.y), 0.0);
            acceleration += strength * u.orbit.w * (ring - x) * radius * away;
            return u.orbit.x * reach * acceleration;
        }

        constant float3 splitWays[4] = {
            float3(0.57735, 0.57735, 0.57735), float3(0.57735, -0.57735, -0.57735),
            float3(-0.57735, 0.57735, -0.57735), float3(-0.57735, -0.57735, 0.57735)
        };
        constant float macroStiffness = 14.0;
        constant float macroDamping = 5.3;

        // Where a particle of number `number` goes in a macro-event's shape: in a sphere, a
        // block, one of the daughter spheres a sphere has parted into, or one of a 3 by 3 by 3
        // lattice of small spheres.
        static float3 macroTarget(float number, constant FlockUniforms &u) {
            float a = fract(number * 37.13);
            float b = fract(number * 193.7);
            float c = fract(number * 1091.3);
            float radius = u.macro.w;
            uint kind = uint(u.macro.y + 0.5);
            if (kind == 1u) return radius * (float3(a, b, c) * 2.0 - 1.0) * 0.85;
            if (kind == 2u) {
                float count = max(u.macroAt.x, 2.0);
                uint index = min(uint(fract(number * 53.7) * count), uint(count) - 1u);
                float3 center = splitWays[index] * (0.55 * u.macro.z);
                return center + radius * mix(1.6, 1.0, u.macro.z) * inBall(a, b, c);
            }
            if (kind == 3u) {
                uint index = min(uint(fract(number * 53.7) * 27.0), 26u);
                float3 at = float3(float(index % 3u), float((index / 3u) % 3u), float(index / 9u))
                    - 1.0;
                float spacing = 0.5 * radius;
                return at * spacing + 0.3 * spacing * inBall(a, b, c);
            }
            return radius * inBall(a, b, c);
        }

        // The species' force at a point: the grid's, in the species' own band of rows.
        static float3 speciesPull(float3 p, uint species,
                                  texture2d<float, access::sample> forces,
                                  constant FlockUniforms &u) {
            float3 cell = clamp(cellOf(p, u), 0.0, u.grid.x - 1.0);
            float lower = floor(cell.z);
            float upper = min(lower + 1.0, u.grid.x - 1.0);
            float2 rows = float2(0.0, float(species) * u.grid.x * u.grid.y);
            float4 a = forces.sample(gridSampler, atlasPixel(cell.xy, lower, u) + rows);
            float4 b = forces.sample(gridSampler, atlasPixel(cell.xy, upper, u) + rows);
            return mix(a, b, cell.z - lower).rgb;
        }

        // Each particle lands on the atlas pixel of its cell as its species' one-hot weight.
        vertex SplatPoint speciesSplatVertex(const device float4 *positions [[buffer(0)]],
                                             constant FlockUniforms &u [[buffer(2)]],
                                             uint sample [[vertex_id]]) {
            SplatPoint out;
            uint id = sample * uint(u.tone.w);
            uint species = speciesOf(positions[id].w, u);
            float3 cell = round(cellOf(positions[id].xyz, u));
            float atlasSize = u.grid.x * u.grid.y;
            out.pointSize = 1.0;
            out.sum = float4(species == 0u ? 1.0 : 0.0, species == 1u ? 1.0 : 0.0,
                             species == 2u ? 1.0 : 0.0, 1.0) * u.bounds.z;
            if (any(cell < 0.0) || any(cell > u.grid.x - 1.0)) {
                out.position = float4(2.0, 2.0, 0.0, 1.0);
                return out;
            }
            float2 pixel = atlasPixel(cell.xy, cell.z, u) / atlasSize;
            out.position = float4(pixel.x * 2.0 - 1.0, 1.0 - pixel.y * 2.0, 0.0, 1.0);
            return out;
        }

        // How hard species `s` is drawn to species `t`'s density: to its own by `u.species.w`,
        // to the one it chases by `chase`, from the one that chases it by the same.
        static float taste(uint s, uint t, uint n, float chase) {
            if (n == 2u) return s == 0u ? chase : -chase;
            return (t + n - s) % n == 1u ? chase : -chase;
        }

        static float speciesIn(int3 cell, uint species, texture2d<float, access::read> atlas,
                               int cells, int columns) {
            cell = clamp(cell, int3(0), int3(cells - 1));
            return atlas.read(uint2(cell.z % columns * cells + cell.x,
                                    cell.z / columns * cells + cell.y))[species];
        }

        // Each species' force in a cell, the gradients of the three densities weighted by
        // the taste, into a second atlas below the first for each species past the first.
        kernel void speciesField(texture2d<float, access::read> atlas [[texture(0)]],
                                 texture2d<float, access::write> forces [[texture(1)]],
                                 constant FlockUniforms &u [[buffer(0)]],
                                 uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            float h = 4.0 * u.grid.z / u.grid.x;
            float3 slope[3];
            for (uint s = 0; s < 3u; s++) {
                slope[s] = float3(
                    speciesIn(cell + int3(2, 0, 0), s, atlas, cells, columns)
                        - speciesIn(cell - int3(2, 0, 0), s, atlas, cells, columns),
                    speciesIn(cell + int3(0, 2, 0), s, atlas, cells, columns)
                        - speciesIn(cell - int3(0, 2, 0), s, atlas, cells, columns),
                    speciesIn(cell + int3(0, 0, 2), s, atlas, cells, columns)
                        - speciesIn(cell - int3(0, 0, 2), s, atlas, cells, columns)) / (2.0 * h);
            }
            uint n = uint(u.species.y);
            uint rows = uint(u.grid.x * u.grid.y);
            for (uint s = 0; s < n; s++) {
                float3 force = u.species.w * slope[s];
                for (uint t = 0; t < n; t++) {
                    if (t != s) force += taste(s, t, n, u.species.z) * slope[t];
                }
                forces.write(float4(force, 0.0), pixel + uint2(0, s * rows));
            }
        }

        static float4 stateIn(int3 cell, texture2d<float, access::read> atlas, int cells,
                              int columns, bool clear) {
            if (clear) return float4(0.0);
            cell = clamp(cell, int3(0), int3(cells - 1));
            return atlas.read(uint2(cell.z % columns * cells + cell.x,
                                    cell.z / columns * cells + cell.y));
        }

        // The excitation waves and the slime, one thread a cell (ADR 0259). In a cell, x is its
        // excitation, y how long it rests after one and z its slime. A front crosses to a dense
        // neighbor at `u.wave.y` cells a second unless the cell rests, so it travels through
        // the dense parts and stops where the density gives out; an orb whose onset just rose
        // excites the cells around it. The slime is the density's average over its memory,
        // `u.wave.w` kept a step. The slopes of both go into their own atlases, from the last
        // step's values.
        kernel void swarmField(texture2d<float, access::read> atlas [[texture(0)]],
                               texture2d<float, access::read> before [[texture(1)]],
                               texture2d<float, access::write> after [[texture(2)]],
                               texture2d<float, access::write> slimeSlope [[texture(3)]],
                               texture2d<float, access::write> waveSlope [[texture(4)]],
                               constant FlockUniforms &u [[buffer(0)]],
                               constant Orb *orbs [[buffer(1)]],
                               uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            bool clear = u.waveGrid.y > 0.0;
            float dt = u.motion.x;
            float4 here = stateIn(cell, before, cells, columns, clear);
            float4 east = stateIn(cell + int3(1, 0, 0), before, cells, columns, clear);
            float4 west = stateIn(cell - int3(1, 0, 0), before, cells, columns, clear);
            float4 up = stateIn(cell + int3(0, 1, 0), before, cells, columns, clear);
            float4 down = stateIn(cell - int3(0, 1, 0), before, cells, columns, clear);
            float4 near = stateIn(cell + int3(0, 0, 1), before, cells, columns, clear);
            float4 far = stateIn(cell - int3(0, 0, 1), before, cells, columns, clear);
            float density = atlas.read(pixel).a;
            float wave = here.x;
            float rest = here.y;
            float slime = here.z;
            float bolt = here.w;
            if (u.wave.x > 0.0) {
                float occupied = max(u.hits.w, 1e-3);
                float gate = smoothstep(0.5 * occupied, 1.5 * occupied, density);
                float high = max(max(max(east.x, west.x), max(up.x, down.x)), max(near.x, far.x));
                // All or none, so a front keeps its height across dense cells and loses it in thin ones.
                float carried = smoothstep(0.08, 0.25, high) * gate
                    * smoothstep(0.5, 0.8, 1.0 - rest);
                wave = max(wave * exp(-dt / 0.25),
                           mix(wave, carried, saturate(u.wave.y * dt)));
                float3 center = ((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
                for (uint orb = 0; orb < uint(u.orbShape.z); orb++) {
                    if (orbs[orb].ripple.x > dt + 1e-4 || orbs[orb].ripple.y <= 0.0) continue;
                    float reach = 2.5 * max(orbs[orb].center.w, 0.04);
                    float3 offset = center - orbs[orb].center.xyz;
                    wave = max(wave, saturate(orbs[orb].ripple.y)
                               * exp(-dot(offset, offset) / (reach * reach)));
                }
                rest = max(rest * exp(-dt / max(u.waveGrid.x, 0.05)), wave);
            }
            if (u.lightning.x > 0.0) {
                // Particle chain lightning front: jumps only between adjacent dense cells with
                // deterministic branching so it never crosses empty gaps wider than one cell.
                float occupied = max(u.hits.w, 1e-3);
                float boltGate = density >= 0.20 * occupied ? 1.0 : 0.0;
                uint branchHash = hash(uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u
                                       ^ uint(cell.z) * 83492791u
                                       ^ uint(u.lightning.z * 65535.0));
                float branchMask = (float(branchHash & 0xFFFFu) / 65535.0) < 0.72 ? 1.0 : 0.0;
                float neighborBolt = max(max(max(east.w, west.w), max(up.w, down.w)),
                                         max(near.w, far.w));
                float carried = step(0.35, neighborBolt) * boltGate * branchMask;
                float advance = mix(bolt, carried, saturate(u.lightning.y * dt));
                bolt = max(bolt * exp(-dt / 0.14), bolt < 0.15 ? advance : 0.0);
                if (u.lightning.w > 0.5 && boltGate > 0.5) {
                    float3 center = ((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
                    float cellWidth = 2.0 * u.grid.z / u.grid.x;
                    if (length(center - u.lightningOrigin.xyz) <= 4.0 * cellWidth) {
                        bolt = 1.0;
                    }
                }
            } else {
                bolt = 0.0;
            }
            if (u.wave.z > 0.0) {
                float around = (east.z + west.z + up.z + down.z + near.z + far.z) * (1.0 / 6.0);
                slime = mix(slime, around, 0.25) * u.wave.w
                    + min(density / max(u.steer.z, 1e-3), 2.0) * u.waveGrid.z * dt;
                slime = min(slime, 4.0);
            }
            after.write(float4(wave, rest, slime, bolt), pixel);
            float across = 2.0 * 2.0 * u.grid.z / u.grid.x;
            slimeSlope.write(float4(east.z - west.z, up.z - down.z, near.z - far.z, 0.0) / across,
                             pixel);
            waveSlope.write(float4(east.x - west.x, up.x - down.x, near.x - far.x, 0.0) / across,
                            pixel);
        }

        """
}
