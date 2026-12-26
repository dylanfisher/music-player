import Choreography

/// The swarm's physics in Metal (ADR 0259), which `FlockShaders` puts ahead of the steer pass:
/// the noise, gravity, macro-event and species functions it calls, and the kernels that keep the
/// grid's excitation, rest and slime and the species' forces. Each is called only behind a
/// uniform that is 0 when its effect is off, so an effect at weight 0 costs a branch.
enum SwarmShaders {
    /// Three numbers from a seed's one hash, since a hash is most of what a throw's draw costs
    /// (ADR 0569), and a unit vector at random.
    static let direction = """
        static float3 random3(uint seed) {
            uint drawn = hash(seed);
            return float3(float(drawn & 2047u) * (1.0 / 2048.0),
                          float((drawn >> 11u) & 2047u) * (1.0 / 2048.0),
                          float(drawn >> 22u) * (1.0 / 1024.0));
        }

        static float3 randomDirection(uint seed) {
            uint drawn = hash(seed);
            float z = float(drawn >> 16u) * (1.0 / 32768.0) - 1.0;
            float angle = float(drawn & 65535u) * (6.2831853 / 65536.0);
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

        // How many orbs a particle's light takes its hue from: all of them while the palette
        // eased to or from shows the orbs' hues (`paletteColor`'s default), none otherwise,
        // so a palette of its own skips the loop.
        static uint orbsHued(constant FlockUniforms &u) {
            uint from = uint(u.palette.x);
            uint to = uint(u.palette.y);
            bool fromShows = u.palette.z < 1.0 && from != to;
            bool hued = to == 0u || to > 9u || (fromShows && (from == 0u || from > 9u));
            return hued ? uint(u.orbShape.z) : 0u;
        }

        """

    /// The functions the steer pass calls and the kernels, after the haze's banks.
    static let source = """
        // The noise a particle's steering gets this step: a random heading of its own that
        // turns to the next over `noiseSeconds`, at `FlockRenderer.noiseShare` of the top speed
        // a second. A heading drawn anew each frame only shook a particle in place: the flock
        // lost its order by stalling, and a calm frame went dark. On hard music, by
        // `u.macroAt.z`, the heading instead circles in a plane of the particle's own, four
        // turns a second: each particle loops back to where it was, so the flock loses its
        // order without spreading (ADR 0259), where a wandering heading walks it apart.
        constant float noiseShare = \(FlockRenderer.noiseShare);
        constant float noiseSeconds = \(FlockRenderer.noiseSeconds);
        constant float circleTurn = \(FlockRenderer.circleTurn);
        constant float circleGain = \(FlockRenderer.circleGain);

        static float3 jitterOf(uint id, constant FlockUniforms &u) {
            float circling = u.macroAt.z;
            float3 way = float3(0.0);
            if (circling < 1.0) {
                float ticks = u.motion.w / noiseSeconds;
                uint tick = uint(ticks);
                float3 from = randomDirection(hash(id) + tick * 2654435761u);
                float3 to = randomDirection(hash(id) + (tick + 1u) * 2654435761u);
                float3 wander = mix(from, to, smoothstep(0.0, 1.0, fract(ticks)));
                way = (1.0 - circling) * wander / (length(wander) + 1e-3);
            }
            if (circling > 0.0) {
                uint seed = hash(id ^ 0x5bd1e995u);
                float3 across = randomDirection(seed);
                float3 along = cross(across, randomDirection(seed + 1u));
                along /= length(along) + 1e-3;
                float phase = u.motion.w * circleTurn + 6.2831853 * random01(seed ^ 0x27d4eb2fu);
                way += circling * circleGain * (cos(phase) * across + sin(phase) * along);
            }
            float3 jitter = u.order.x * noiseShare * u.motion.y * way;
            // Past the grain's count it shrinks with the count (ADR 0416). Under a branch, so
            // at 1 the expression is the old one and the compiler fuses it as it did.
            return u.fine.x < 1.0 ? u.fine.x * jitter : jitter;
        }

        // A front pushes particles on along its way, a little aside, and lights them, at its
        // edge alone: the cells it has just reached, not the tail it leaves fading behind it.
        // The push in xyz, the light in w.
        static float4 waveFront(float excite, float3 onward, constant FlockUniforms &u) {
            float edge = excite * smoothstep(0.6, 1.0, excite);
            float3 ahead = onward / (length(onward) + 1e-3);
            float3 push = u.wave.x * edge * u.motion.y * 5.0
                * (ahead + 0.5 * cross(ahead, float3(0.2, 1.0, 0.1)));
            return float4(push, u.wave.x * edge);
        }

        // The way a particle of a bursting cell flies: out of the cell, down its density's
        // slope, turned by its own number, the same way each step, so the cell is thrown
        // apart rather than stirred.
        static float3 blastWay(float3 gradient, uint id) {
            float3 out = -gradient / (length(gradient) + 1e-3);
            return normalize(out + 0.5 * randomDirection(hash(id)));
        }

        // A strike's flash (ADR 0266): the particle's light toward a hot white-violet, brighter
        // with the flash, whitened at most halfway and that white turned to color by Heat to
        // Color, as a hit's is, so it stays under the white ceiling's rule.
        static float3 boltLight(float3 light, float brightest, float flash,
                                constant FlockUniforms &u) {
            float level = max(brightest, 0.05);
            float3 violet = float3(0.75, 0.55, 1.0) * level;
            float3 hot = washed(violet, 0.5 * smoothstep(0.3, 0.9, flash), u.tint.x,
                                float3(level), false);
            return mix(light, hot * (1.0 + flash), flash);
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

        // Where a place `at` in a ball lies in a lump, for the particle of `number`: the ball bent
        // by a long wave and a shorter one, each its own way, so the lump is long, uneven and
        // curved, with no side or corner, and frayed at its edge, a few particles far out.
        // `drawn`, 0 to 1, is the lump's own, and it changes slowly by the flock's clock.
        static float3 lumped(float3 at, float number, float drawn, constant FlockUniforms &u) {
            float3 phase = 6.2831853 * fract(drawn * float3(1.0, 7.0, 13.0))
                + 0.15 * u.motion.w;
            float out = fract(number * 2711.3);
            out *= out * out;
            at *= 0.85 + 0.6 * out * out;
            return at + 0.7 * sin(1.6 * at.yzx + phase)
                + 0.25 * sin(3.7 * at.zxy + 1.7 * phase.zxy);
        }

        // Where a particle of number `number` goes in a macro-event's shape: in a sphere, a
        // lump, one of the daughter spheres a sphere has parted into, or one of 27 small spheres
        // spread unevenly; for a drop, one of `u.macroAt.x` clumps thrown apart by
        // `u.macro.z` along ways spread over the sphere, each as far as its own number says,
        // or one of `u.macroAt.x` bands stacked through a ball tilted `u.macro.z` about x, or
        // its place in a ball pushed away from a point on its surface, at `u.macroAt.x` turns
        // about y, toward a front `u.macro.z` of the way over four radii once it has passed:
        // those just behind it bunch at its crest and those further back are drawn thin, back
        // in place about two radii behind; the front's distance is bent by a slow ripple.
        static float3 macroTarget(float number, constant FlockUniforms &u) {
            float a = fract(number * 37.13);
            float b = fract(number * 193.7);
            float c = fract(number * 1091.3);
            float radius = u.macro.w;
            uint kind = uint(u.macro.y + 0.5);
            if (kind == 1u) return radius * lumped(inBall(a, b, c), number, u.macroAt.x, u);
            if (kind == 2u) {
                float count = max(u.macroAt.x, 2.0);
                uint index = min(uint(fract(number * 53.7) * count), uint(count) - 1u);
                float3 center = splitWays[index] * (0.55 * u.macro.z);
                return center + radius * mix(1.6, 1.0, u.macro.z) * inBall(a, b, c);
            }
            if (kind == 4u) {
                float count = max(u.macroAt.x, 2.0);
                float index = min(floor(fract(number * 53.7) * count), count - 1.0);
                float z = 1.0 - (2.0 * index + 1.0) / count;
                float angle = index * 2.3999632;
                float3 way = float3(sqrt(max(1.0 - z * z, 0.0)) * float2(cos(angle), sin(angle)), z);
                float far = 0.55 + 0.45 * fract(index * 0.618034 + 0.3);
                return way * (far * 0.85 * u.macro.z)
                    + radius * mix(1.0, 0.32, u.macro.z) * inBall(a, b, c);
            }
            if (kind == 5u) {
                float count = max(u.macroAt.x, 1.0);
                float index = min(floor(fract(number * 53.7) * count), count - 1.0);
                float height = 0.85 * ((index + 0.5) / count * 2.0 - 1.0);
                float thick = (0.25 + 0.3 * fract(index * 0.618034 + 0.2)) / count;
                float across = sqrt(max(1.0 - height * height, 0.0)) * (0.8 + 0.2 * sqrt(c));
                float turn = b * 6.2831853;
                float3 at = float3(across * cos(turn), height + (a - 0.5) * thick,
                                   across * sin(turn));
                float co = cos(u.macro.z);
                float si = sin(u.macro.z);
                return 1.15 * radius * float3(at.x, co * at.y - si * at.z, si * at.y + co * at.z);
            }
            if (kind == 6u) {
                float3 at = radius * inBall(a, b, c);
                float turn = 6.2831853 * u.macroAt.x;
                float3 away = at - radius * float3(cos(turn), 0.35, sin(turn));
                float far = length(away);
                float ripple = 0.1 + 0.1 * sin(4.0 * at.y / radius) * cos(3.0 * at.z / radius + 1.7);
                float behind = 4.0 * u.macro.z - far / radius - ripple;
                if (behind <= 0.0) return at;
                float crest = 0.9 * behind * exp(-2.0 * behind);
                return at + (crest * radius / max(far, 1e-4)) * away;
            }
            if (kind == 3u) {
                uint index = min(uint(fract(number * 53.7) * 27.0), 26u);
                float3 at = float3(float(index % 3u), float((index / 3u) % 3u), float(index / 9u))
                    - 1.0;
                // Each off its row, and of a size of its own, so they don't stand as a lattice.
                float3 off = fract(float(index) * float3(0.8192, 0.6711, 0.5497) + 0.2) - 0.5;
                float size = 0.16 + 0.18 * fract(float(index) * 0.618034);
                return radius * (at + 0.8 * off + size * inBall(a, b, c));
            }
            return radius * inBall(a, b, c);
        }

        // The species' force at a point: the grid's, in the species' own band of slices.
        static float3 speciesPull(float3 p, uint species,
                                  texture3d<float, access::sample> forces,
                                  constant FlockUniforms &u) {
            float3 cell = clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0);
            return gridSlices(cell, float(species) * u.grid.x, forces, u).rgb;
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
        // the taste, into a 3D grid, a band of slices for each species.
        kernel void speciesField(texture2d<float, access::read> atlas [[texture(0)]],
                                 texture3d<float, access::write> forces [[texture(1)]],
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
            for (uint s = 0; s < n; s++) {
                float3 force = u.species.w * slope[s];
                for (uint t = 0; t < n; t++) {
                    if (t != s) force += taste(s, t, n, u.species.z) * slope[t];
                }
                forces.write(float4(force, 0.0), uint3(cell) + uint3(0, 0, s * uint(cells)));
            }
        }

        static float4 stateIn(int3 cell, texture2d<float, access::read> atlas, int cells,
                              int columns, bool clear) {
            if (clear) return float4(0.0);
            cell = clamp(cell, int3(0), int3(cells - 1));
            return atlas.read(uint2(cell.z % columns * cells + cell.x,
                                    cell.z / columns * cells + cell.y));
        }

        // A front's excitation falls to 1/e in this many seconds, and the slime spreads
        // to its neighbors over this many.
        constant float waveSeconds = 0.25;
        constant float slimeSpread = 0.07;

        // How much earlier a front reached a neighbor of excitation `there` than this cell of
        // `here`, as their difference: 0 for a neighbor it reached later or never, or long ago.
        static float behind(float here, float there) {
            return there > 0.01 ? max(here - there, 0.0) : 0.0;
        }

        // The excitation waves and the slime, one thread a cell (ADR 0259). In a cell, x is its
        // excitation, y how long it rests after one and z its slime. A front crosses to a dense
        // neighbor at `u.wave.y` cells a second unless the cell rests, so it travels through
        // the dense parts and stops where the density gives out; an orb whose onset just rose
        // excites the cells around it. The slime is the density's average over its memory,
        // `u.wave.w` kept a step. The slopes of both go into their own atlases, from the last
        // step's values.
        // The seconds a lightning cell's flash falls to 1/e over.
        constant float boltSeconds = 0.14;

        kernel void swarmField(texture2d<float, access::read> atlas [[texture(0)]],
                               texture2d<float, access::read> before [[texture(1)]],
                               texture2d<float, access::write> after [[texture(2)]],
                               texture3d<float, access::write> slimeSlope [[texture(3)]],
                               texture3d<float, access::write> waveSlope [[texture(4)]],
                               constant FlockUniforms &u [[buffer(0)]],
                               constant Orb *orbs [[buffer(1)]],
                               device atomic_uint *densest [[buffer(2)]],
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
            // The density grid is moved by u.gridShift and this grid isn't: the density over
            // this cell is in the moved grid's cell nearest it.
            float density = densityIn(int3(round(float3(cell) + u.gridShift.xyz)), atlas, cells,
                                      columns);
            float wave = here.x;
            float rest = here.y;
            float slime = here.z;
            float bolt = here.w;
            if (u.wave.x > 0.0) {
                // A front reaches a dense, rested cell a crossing, 1 / u.wave.y s, after it
                // reached the youngest lit neighbor, whose excitation tells its age: the cell
                // takes the excitation it would have had, had it been reached on time, so the
                // front keeps the Ripple Speed at any frame rate, up to a cell a step. All or
                // none, so a front keeps its height across dense cells and stops at thin ones.
                float occupied = max(u.hits.w, 1e-3);
                float high = max(max(max(east.x, west.x), max(up.x, down.x)), max(near.x, far.x));
                float crossing = 1.0 / max(u.wave.y, 1e-3);
                float arrived = high * exp((crossing - dt) / waveSeconds);
                wave *= exp(-dt / waveSeconds);
                if (high > 0.08 && arrived <= 1.002 && density >= occupied && rest < 0.35) {
                    wave = max(wave, min(arrived, 1.0));
                }
                float3 center = canvasOut(((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0)
                                          * u.grid.z, u);
                for (uint orb = 0; orb < uint(u.orbShape.z); orb++) {
                    if (orbs[orb].ripple.x > dt + 1e-4 || orbs[orb].ripple.y <= 0.0) continue;
                    float reach = 2.5 * max(orbs[orb].center.w, 0.04);
                    float3 offset = center - orbs[orb].center.xyz;
                    // A front starts where the kick is strong enough, at its full height.
                    float kick = saturate(orbs[orb].ripple.y)
                        * exp(-dot(offset, offset) / (reach * reach));
                    if (kick > 0.3) wave = 1.0;
                }
                rest = max(rest * exp(-dt / max(u.waveGrid.x, 0.05)), wave);
            }
            if (u.lightning.x > 0.0) {
                // Particle chain lightning front: jumps only between adjacent dense cells with
                // deterministic branching so it never crosses empty gaps wider than one cell.
                // As the waves' front, a dark cell takes the flash it would have had, had it
                // been reached a crossing after its youngest lit neighbor, so the front keeps
                // its speed at any frame rate, up to a cell a step.
                float occupied = max(u.hits.w, 1e-3);
                float boltGate = density >= 0.20 * occupied ? 1.0 : 0.0;
                uint branchHash = hash(uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u
                                       ^ uint(cell.z) * 83492791u
                                       ^ uint(u.lightning.z * 65535.0));
                float branchMask = (float(branchHash & 0xFFFFu) / 65535.0) < 0.72 ? 1.0 : 0.0;
                float neighborBolt = max(max(max(east.w, west.w), max(up.w, down.w)),
                                         max(near.w, far.w));
                float crossing = 1.0 / max(u.lightning.y, 1e-3);
                float arrived = neighborBolt * exp((crossing - dt) / boltSeconds);
                bool carried = neighborBolt >= 0.35 && arrived <= 1.002 && boltGate > 0.5
                    && branchMask > 0.5 && bolt < 0.15;
                bolt *= exp(-dt / boltSeconds);
                if (carried) bolt = max(bolt, min(arrived, 1.0));
                // A strike starts at the densest cell near its origin: its first step finds it,
                // u.lightning.w the reach (far past the grid with no orb), and the next lights
                // it and the dense cells within two of it.
                uint index = uint(cell.x) + uint(cells) * (uint(cell.y) + uint(cells) * uint(cell.z));
                if (u.lightning.w > 0.0 && boltGate > 0.5) {
                    float3 center = canvasOut(((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0)
                                              * u.grid.z, u);
                    float away = length(center - u.lightningOrigin.xyz) / u.lightning.w;
                    float score = density / occupied * exp(-away * away);
                    uint rank = uint(min(score * 64.0, 16383.0));
                    if (rank > 0u) {
                        atomic_fetch_max_explicit(densest, (rank << 18) | index,
                                                  memory_order_relaxed);
                    }
                } else if (u.lightning.w < 0.0 && boltGate > 0.5) {
                    uint found = atomic_load_explicit(densest, memory_order_relaxed);
                    int place = int(found & 0x3FFFFu);
                    int3 seed = int3(place % cells, place / cells % cells, place / (cells * cells));
                    if (found != 0u && length(float3(cell - seed)) <= 2.0) bolt = 1.0;
                }
            } else {
                bolt = 0.0;
            }
            if (u.wave.z > 0.0) {
                float around = (east.z + west.z + up.z + down.z + near.z + far.z) * (1.0 / 6.0);
                slime = mix(slime, around, 1.0 - exp(-dt / slimeSpread)) * u.wave.w
                    + min(density / max(u.steer.z, 1e-3), 2.0) * u.waveGrid.z * dt;
                slime = min(slime, 4.0);
            }
            after.write(float4(wave, rest, slime, bolt), pixel);
            float across = 2.0 * 2.0 * u.grid.z / u.grid.x;
            // Each slope carries what the steer pass reads beside it, the bolt and the
            // excitation, so it samples two textures where it would sample three.
            slimeSlope.write(float4(float3(east.z - west.z, up.z - down.z, near.z - far.z) / across,
                                    bolt), uint3(cell));
            // The way a front goes: from the neighbors it reached before this cell toward it,
            // which points on, out from the orb, behind the front and at its edge alike.
            // The neighbors' last values are faded by a step, to compare them with this one's.
            float faded = exp(-dt / waveSeconds);
            float3 onward = float3(
                behind(wave, west.x * faded) - behind(wave, east.x * faded),
                behind(wave, down.x * faded) - behind(wave, up.x * faded),
                behind(wave, far.x * faded) - behind(wave, near.x * faded));
            waveSlope.write(float4(onward, wave), uint3(cell));
        }

        """
        + PopulationLanes.source + FlashField.source + PigmentField.source
}
