import Choreography

/// The flock's Metal Shading Language source, compiled when a `FlockRenderer` is made: `swift
/// build` compiles no `.metal` file (ADR 0244). It uses nothing past MSL 2.4 and the Mac1 GPU
/// family, so it runs on the 2015 MacBook Pro's Iris Pro and Radeon as well as Apple silicon.
enum FlockShaders {
    /// The simulation here, then the drawing.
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
            float4 tone;
            float4 flock;
            float4 draw;
            float4 limits;
            float4 hits;
            float4 form;
            float4 fold;
            float4 axis;
            float4 stir;
            float4 palette;
            float4 wind;
            float4 layers;
            float4 haze;
            float4 reach;
            float4 trail;
            float4 tracer;
            float4 bank;
            float4 bankWays[4];
            float4 raster;
            float4 ceiling;
            float4 dense;
            float4 notes[4];
            float4 noteShape;
            float4 tint;
            float4 fadeKeep;
            float4 layerShare;
            float4 layerHue;
            float4 lightning;
            float4 lightningOrigin;
            float4 order;
            float4 wave;
            float4 waveGrid;
            float4 cells;
            float4 gridShift;
            float4 orbit;
            float4 species;
            float4 speciesBand;
            float4 macro;
            float4 macroAt;
            float4 shapeKinds;
            float4 shapeWeights;
            float4 shapeParams;
            float4 shapeLook;
            float4 shapeLight;
            float4 shapeExtra;
            float4 shapeBands[4];
            float4 shapeCenters[6];
            float4 organicA;
            float4 organicB;
            float4 organicC;
            float4 organicD;
            float4 organicE;
            float4 organicF;
            float4 organicG;
            float4 body;
            float4 parts[3];
            float4 mingle;
            float4 mingleFrom;
            float4 mingleTo;
            float4 formFrom;
            float4 formTo;
            float4 mingleShapes;
            float4 oneBody;
            float3 fountain;
            float4 fountainShape;
            float4 formMeasures;
            float4 kickWaves[\(FlockWaveShaders.drawn * 2)];
            float4 kick;
            float4 fountainBody;
            float4 fountainBend;
            float4 terrainBend;
            float4 terrainWave;
            float4 formFirm, formBend;
            float4 softSpeed;
            float4 melodyPath;
            float4 shapeForm;
            float4 snare, snareWay, snareAxis;
            float4 pulse;
            float4 hat;
            float4 release;
            float4 lift;
            float4 breath;
            float4 thrown;
            float4 thrownPull;
            float4 voice;
            float4 voiceShape;
            float4 stereoSides, stereoPan, stereoSide, stereoLight;
            float4 nova;
            float4 fine;
            float4 focal;
            float4 swim;
            float4 swimFlock;
            float4 tracers;
            float4 kickThrow;
            float4 swimFeel;
            float4 noteAnswers;
            float4 snarePart;
            float4 kickTravel, kickRuns, kickFront;
            float4 lines;
            float4 selfHold;
            float4 localOrder;
            float4 population, populationHit, populationLight, populationRows[3], populationAt[3];
            float4 flash, flashOrigin;
            float4 outline, outlineShape, outlineLobes, swimJoin, densityDrag, strands[8];
            float4 edgePatch, edgePatchWays[4], minglePatch[2], strandLine, swimMusic, riftPunch, rifts[16], wide[5];
        };

        struct Orb {
            float4 center;
            float4 axis;
            float4 color;
            float4 screen;
            float4 ripple;
        };

        struct Shock {
            float4 center;
            float4 shape;
        };

        struct Comet {
            float4 head;
            float4 direction;
            float4 shape;
            float4 swirl;
        };

        constant uint shockCount = \(FlockEvents.shockCount);
        constant uint cometCount = \(FlockEvents.cometCount);
        constant uint screenColumns = \(OccupancyCount.screenColumns);
        constant uint screenRows = \(OccupancyCount.screenRows);
        constant uint reachBins = \(OccupancyCount.reachBins);
        \(WideCanvasShaders.space)\(FlockFocalShaders.source)
        // At the softest bound (`u.body.x` 1), how far inside the reach its spring starts, as
        // a share of the reach, and how much of its pull it gives up.
        constant float boundSoftStart = 0.35;
        constant float boundSoftPull = 0.7;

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
                                  device uint *slots [[buffer(\(ParticleSort.slotsIndex))]],
                                  device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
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
            // Its identity, which the sort keeps with it.
            identities[id] = id;
            slots[id] = id;
            velocities[id] = float4(cross(axis, offset) * 0.6, 0.0);
        }

        // The grid cell a point is in, in cell units, cell centers at whole numbers.
        static float3 cellOf(float3 p, constant FlockUniforms &u) {
            return (canvasIn(p, u) / u.grid.z * 0.5 + 0.5) * u.grid.x - 0.5;
        }

        // The atlas pixel of a slice's cell, slices laid out in rows of u.grid.y.
        static float2 atlasPixel(float2 cell, float slice, constant FlockUniforms &u) {
            float column = fmod(slice, u.grid.y);
            float row = floor(slice / u.grid.y);
            return float2(column, row) * u.grid.x + cell + 0.5;
        }

        constexpr sampler gridSampler(filter::linear, address::clamp_to_edge);

        // The grid at a point, trilinear: bilinear in two slices of the 3D grid, read at their
        // centers, then mixed, since the hardware's filter weights are 8-bit and a third
        // linear axis would move the steering by up to 1/256 of a slice's difference.
        static float4 gridSlices(float3 cell, float band, texture3d<float, access::sample> grid,
                                 constant FlockUniforms &u) {
            float lower = floor(cell.z);
            float upper = min(lower + 1.0, u.grid.x - 1.0);
            float2 across = (cell.xy + 0.5) / u.grid.x;
            float depth = float(grid.get_depth());
            float4 a = grid.sample(gridSampler, float3(across, (band + lower + 0.5) / depth));
            float4 b = grid.sample(gridSampler, float3(across, (band + upper + 0.5) / depth));
            return mix(a, b, cell.z - lower);
        }

        static float4 gridAt(float3 p, texture3d<float, access::sample> grid,
                             constant FlockUniforms &u) {
            return gridSlices(clamp(cellOf(p, u), 0.0, u.grid.x - 1.0), 0.0, grid, u);
        }

        // A point's cell in the density grid, which moves by u.gridShift a step, and that grid,
        // or one taken from it, at a point.
        static float3 densityCellOf(float3 p, constant FlockUniforms &u) {
            return cellOf(p, u) + u.gridShift.xyz;
        }

        static float4 densityAt(float3 p, texture3d<float, access::sample> grid,
                                constant FlockUniforms &u) {
            return gridSlices(clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0), 0.0, grid, u);
        }

        // A field that varies slowly over the density grid's cells, at the cell coordinate
        // `cell`: one sample, whose 8-bit weights move it by under 1/256 of a cell's change.
        static float3 slowAt(float3 cell, texture3d<float, access::sample> grid,
                             constant FlockUniforms &u) {
            return grid.sample(gridSampler, (cell + 0.5) / u.grid.x).rgb;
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
        // The mean velocity in a cell, clamped to the grid; none where it is all but empty.
        static float3 velocityIn(int3 cell, texture2d<float, access::read> atlas, int cells,
                                 int columns) {
            cell = clamp(cell, int3(0), int3(cells - 1));
            float4 sum = atlas.read(uint2(cell.z % columns * cells + cell.x,
                                          cell.z / columns * cells + cell.y));
            return sum.rgb / max(sum.a, 0.25);
        }

        \(FlockOrderShaders.source)
        // The density gradient at each cell, how well the flow agrees there under Flock Order
        // (ADR 0480), and while the flock stirs itself the curl of its
        // mean velocity, from the cells beside it, into 3D grids, and the atlas's cell into a
        // 3D copy, which the steer pass reads with its slices close in memory.
        kernel void gradientField(texture2d<float, access::read> atlas [[texture(0)]],
                                  texture3d<float, access::write> field [[texture(1)]],
                                  texture3d<float, access::write> curl [[texture(2)]],
                                  texture3d<float, access::write> grid [[texture(3)]],
                                  constant FlockUniforms &u [[buffer(0)]],
                                  uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            grid.write(atlas.read(pixel), uint3(cell));
            int3 dx = int3(2, 0, 0);
            int3 dy = int3(0, 2, 0);
            int3 dz = int3(0, 0, 2);
            float h = 4.0 * u.grid.z / u.grid.x;
            float3 gradient = float3(
                densityIn(cell + dx, atlas, cells, columns) - densityIn(cell - dx, atlas, cells, columns),
                densityIn(cell + dy, atlas, cells, columns) - densityIn(cell - dy, atlas, cells, columns),
                densityIn(cell + dz, atlas, cells, columns) - densityIn(cell - dz, atlas, cells, columns))
                / (2.0 * h);
            field.write(float4(canvasIn(gradient, u), cellAgreement(float3(cell), u)), uint3(cell));
            if (u.stir.x <= 0.0) return;
            int3 ex = int3(1, 0, 0);
            int3 ey = int3(0, 1, 0);
            int3 ez = int3(0, 0, 1);
            float3 vx = velocityIn(cell + ex, atlas, cells, columns)
                - velocityIn(cell - ex, atlas, cells, columns);
            float3 vy = velocityIn(cell + ey, atlas, cells, columns)
                - velocityIn(cell - ey, atlas, cells, columns);
            float3 vz = velocityIn(cell + ez, atlas, cells, columns)
                - velocityIn(cell - ez, atlas, cells, columns);
            float across = 4.0 * u.grid.z / u.grid.x;
            curl.write(float4(float3(vy.z - vz.y, vz.x - vx.z, vx.y - vy.x) / across, 0.0),
                       uint3(cell));
        }

        // Counts the cells inside the sphere whose density is at least u.hits.w, for the
        // occupancy, one thread an atlas pixel; and adds every cell's particles, in 1/16ths
        // of the mean of a full sphere, into the frame's cell it falls in, for the lit share.
        kernel void countOccupied(texture2d<float, access::read> atlas [[texture(0)]],
                                  constant FlockUniforms &u [[buffer(0)]],
                                  device atomic_uint *occupied [[buffer(1)]],
                                  device atomic_uint *screen [[buffer(2)]],
                                  device atomic_uint *radii [[buffer(3)]],
                                  device atomic_uint *depths [[buffer(4)]],
                                  uint2 pixel [[thread_position_in_grid]]) {
            uint cells = uint(u.grid.x);
            uint columns = uint(u.grid.y);
            float3 cell = float3(pixel.x % cells, pixel.y % cells,
                                 pixel.y / cells * columns + pixel.x / cells);
            // The density grid is moved by u.gridShift, so its cell's center lies that far back.
            float3 center = ((cell - u.gridShift.xyz + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
            float density = atlas.read(pixel).a;
            float4 clip = u.viewProjection * float4(canvasOut(center, u), 1.0);
            if (density > 0.0) {
                // The flock's light by its distance from the center, out to the grid's half
                // width, for the camera's floor; the grid's corners count in the last bin.
                uint bin = min(uint(length(center) / u.grid.z * float(reachBins)), reachBins - 1);
                atomic_fetch_add_explicit(&radii[bin], uint(density * 16.0 + 0.5),
                                          memory_order_relaxed);
            }
            if (density > 0.0 && clip.w > 0.1) {
                float2 at = clip.xy / clip.w * 0.5 + 0.5;
                if (all(at >= 0.0) && all(at < 1.0)) {
                    uint2 frame = uint2(at * float2(screenColumns, screenRows));
                    atomic_fetch_add_explicit(&screen[frame.y * screenColumns + frame.x],
                                              uint(density * 16.0 + 0.5),
                                              memory_order_relaxed);
                    atomic_fetch_add_explicit(&depths[focalSlab(clip.w, u)],
                                              uint(density * 16.0 + 0.5), memory_order_relaxed);
                }
            }
            if (length(center) > u.bounds.x || density < u.hits.w) return;
            atomic_fetch_add_explicit(occupied, 1u, memory_order_relaxed);
        }

        \(SwarmShaders.direction)// What an orb does to a particle at p: pushed out inside its shell and pulled in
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
            float kickSpread = x / (2.0 * shell * (1.0 + 0.5 * u.order.z));
            float radial = strength * (u.orbForce.y * max(shell - x, 0.0)
                                       - u.orbForce.x * max(x - shell, 0.0)) * falloff
                + u.orbForce.w * kickAt(distance, orb, u) * exp(-kickSpread * kickSpread);
            float around = strength * u.orbForce.z * min(x / shell, 1.0) * falloff;
            return radial * outward + around * cross(orb.axis.xyz, outward);
        }

        // What a mingle (ADR 0281) adds to `orbAcceleration` with its attraction scaled by
        // `own.x` and its spin by `own.y`, for the particle's side: 0 where both are 1, so the
        // pull read from the cells doesn't jump as a mingle starts or ends (ADR 0510).
        static float3 orbMingled(float3 p, Orb orb, constant FlockUniforms &u, float2 own) {
            float3 offset = p - orb.center.xyz;
            float distance = length(offset);
            if (distance < 1e-6) return float3(0.0);
            float3 outward = offset / distance;
            float x = distance / orb.center.w;
            float shell = u.orbShape.x;
            float spread = x / u.orbShape.y;
            float strength = orb.axis.w * exp(-spread * spread);
            float radial = strength * (1.0 - own.x) * u.orbForce.x * max(x - shell, 0.0);
            float around = strength * (own.y - 1.0) * u.orbForce.z * min(x / shell, 1.0);
            return radial * outward + around * cross(orb.axis.xyz, outward);
        }

        // A particle's light, times the light one particle adds (u.look.x), all of it, however
        // long or wide it's drawn, so the brightness
        // of a pixel counts the particles that crossed it: dense parts of the flock build past
        // 1, for the headroom, and sparse parts stay dim. It takes the hue of the orbs that
        // pull on it most, brighter as it speeds up, and only where it's both fast and crowded
        // does it go toward white.
        // A hue at a saturation, in linear light, as `Orbs.linearColor` makes it.
        static float3 hueColor(float hue, float saturation) {
            float h = fract(hue) * 6.0;
            float3 rgb = saturate(float3(abs(h - 3.0) - 1.0, 2.0 - abs(h - 2.0),
                                         2.0 - abs(h - 4.0)));
            float3 gamma = rgb * saturation + (1.0 - saturation);
            return gamma * gamma * (0.5 + 0.5 * gamma);
        }

        // A particle's color in palette `index` (`Palette`'s order past the director): the
        // orbs' hues; black and white with a few in one saturated hue; tracer fire, dark with
        // the fast hot; two hues by crowding; embers by speed; a hue by the way it heads; mono
        // with the melody's hue.
        // `rate` is its speed over the top speed, unclamped, since the soft limits and the
        // hits let most of the flock past the top.
        static float3 paletteColor(uint index, float3 orbHue, float rate, float crowd,
                                   float3 velocity, float accent, constant FlockUniforms &u) {
            float hue = u.stir.z;
            float saturation = u.stir.w;
            switch (index) {
            case 1:
                // The few in the hue bright enough to show as streaks against the gray.
                return accent < u.stir.y ? hueColor(hue, 1.0) * 12.0 : float3(0.4);
            case 2: {
                // Dark, and only the fastest hot.
                float hot = smoothstep(1.5, 2.1, rate + u.reach.w * accent);
                return mix(float3(0.03), hueColor(hue, 1.0) * 2.0, hot * hot);
            }
            case 3:
                return mix(hueColor(hue, saturation), hueColor(hue + 0.5, saturation),
                           smoothstep(0.0, 1.0, crowd));
            case 4: {
                float t = saturate((rate - 0.9) / 1.1);
                t = t * t * 3.0;
                float3 ramp = saturate(float3(0.35 + t, t - 1.0, t - 2.0));
                return ramp * ramp;
            }
            case 6:
                // Mono's, the few in the melody's hue.
                return accent < u.stir.y ? hueColor(u.tracer.w, 1.0) * 12.0 : float3(0.4);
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

        // The color with its lowest channel taken out and the rest scaled to keep its highest:
        // the hue as saturated as it goes. A gray stays gray.
        static bool colored(float3 color) {
            float high = max(color.r, max(color.g, color.b));
            return high - min(color.r, min(color.g, color.b)) > 0.05 * high;
        }

        static float3 saturated(float3 color) {
            float high = max(color.r, max(color.g, color.b));
            float low = min(color.r, min(color.g, color.b));
            return colored(color) ? (color - low) / (high - low) * high : color;
        }

        // `color` washed `amount` toward `white`, `colorShare` of the wash instead turned to
        // the brighter, more saturated hue (ADR 0258). With `held`, its brightest channel stays
        // at what the plain wash gives, so the lift adds no near-white; a hit's isn't, for the
        // hit's own light is what it adds.
        static float3 washed(float3 color, float amount, float colorShare, float3 white,
                             bool held) {
            float vivid = amount * colorShare;
            float3 out = mix(color, white, amount - vivid);
            // A gray has no hue to turn to, so it gets no brighter.
            out = mix(out, saturated(color), vivid) * (1.0 + (colored(color) ? vivid : 0.0));
            float3 plain = mix(color, white, amount);
            float cap = max(plain.r, max(plain.g, plain.b));
            float high = max(out.r, max(out.g, out.b));
            return held && high > cap ? out * (cap / max(high, 1e-6)) : out;
        }

        // The layers' color (ADR 0258): a kick on its own holds one hue, nearly gray, and the
        // elements that have come in each recolor a share of the particles, by their number.
        // An accent is its hue at the particle's brightest channel, so a dark palette's
        // accents stay dark and add no white, and it comes in over the last hundredth of its
        // share, so a particle the share's edge passes doesn't switch in a frame.
        static float3 layered(float3 color, float number, constant FlockUniforms &u) {
            float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
            float3 one = hueColor(u.stir.z, 0.3);
            float3 mono = one * (luma / max(dot(one, float3(0.2126, 0.7152, 0.0722)), 1e-3));
            color = mix(mono, color, u.tint.w);
            float bright = max(color.r, max(color.g, color.b));
            float pick = fract(number * 4783.0);
            float edge = 0.0;
            for (uint layer = 0; layer < 3; layer++) {
                edge += u.layerShare[layer];
                if (pick < edge) {
                    return mix(color, hueColor(u.layerHue[layer], 1.0) * bright,
                               smoothstep(edge, edge - 0.01, pick));
                }
            }
            return color;
        }

        // The hue at `p` of the orbs that pull there, by their strength and nearness.
        static float3 orbHue(float3 p, constant FlockUniforms &u, constant Orb *orbs) {
            float3 hue = float3(0.0);
            float total = 1e-4;
            for (uint orb = 0; orb < orbsHued(u); orb++) {
                float3 offset = p - orbs[orb].center.xyz;
                float near = dot(offset, offset);
                float weight = orbs[orb].axis.w / (near * near + 1e-4);
                hue += weight * orbs[orb].color.rgb;
                total += weight;
            }
            return hue / total;
        }

        // `hue` is `orbHue`'s at the particle.
        static float3 particleLight(float4 stored, float4 velocity, float depth,
                                    constant FlockUniforms &u, float3 hue) {
            float far = smoothstep(u.view.z, u.view.w, depth);
            float fade = mix(1.0, 0.2, far);
            // Speed over the flock's pace, which under the soft limits is the bulk's ceiling.
            float pace = u.motion.y * (u.limits.y > 0.5 ? u.softSpeed.y : 1.0);
            float speed = saturate(length(velocity.xyz) / pace);
            float crowd = saturate(velocity.w / u.steer.z - 1.0);
            float heat = smoothstep(u.flock.z, 1.0, speed) * crowd;
            float accent = fract(stored.w * 7919.0);
            uint from = uint(u.palette.x);
            uint to = uint(u.palette.y);
            float rate = length(velocity.xyz) / pace;
            float3 color = paletteColor(to, hue, rate, crowd, velocity.xyz, accent, u);
            if (u.palette.z < 1.0 && from != to) {
                color = mix(paletteColor(from, hue, rate, crowd, velocity.xyz, accent, u), color,
                            u.palette.z);
            }
            // Warm near, cool far, along the depth fade (ADR 0258).
            if (u.tint.y > 0.0) {
                float cool = u.tint.y * (2.0 * far - 1.0);
                color *= max(float3(1.0 - 0.45 * cool, 1.0, 1.0 + 0.45 * cool), 0.0);
            }
            if (u.tint.w < 1.0 || u.layerShare.w > 0.0) color = layered(color, stored.w, u);
            // Each species takes a distinct tint while active; skipped when species are off.
            if (u.species.x > 0.0) {
                uint species = speciesOf(stored.w, u);
                float speciesHue = fract(u.stir.z + float(species) / max(u.species.y, 1.0));
                float luma = max(max(color.r, max(color.g, color.b)), 0.05);
                float share = saturate(u.species.x / 0.15) * 0.45;
                color = mix(color, hueColor(speciesHue, max(u.stir.w, 0.7)) * luma, share);
            }
            // The brightness law: (k + 1) xᵏ of the particle's own number, whose mean is 1.
            float k = u.palette.w;
            float law = (k + 1.0) * pow(max(stored.w, 1e-3), k) * focalLight(depth, u);
            // Past `grainCount` particles, a share of them that many, by their own number, take
            // the light the rest give up by the grain's strength, so strands stay distinct
            // where a denser flock would merge them into felt (ADR 0407). At the count or
            // under, all of them are the share and nothing changes.
            float grainShare = \(FlockRenderer.grainCount) / u.grid.w;
            if (grainShare < 1.0 && u.draw.w > 0.0) {
                float dim = 1.0 - u.draw.w;
                law *= fract(stored.w * 4099.0) < grainShare
                    ? (1.0 - (1.0 - grainShare) * dim) / grainShare : dim;
            }
            // A calm haze goes toward white but for a few particles, by their own number, that
            // keep their color, fully saturated and brighter: the specks of tracer fire in the
            // white banks. A gray stays gray.
            float calmWhite = accent >= u.tracer.z ? u.tracer.y : 0.0;
            if (accent < u.tracer.z && u.tracer.y > 0.0 && colored(color)) {
                color = saturated(color) * (1.0 + 3.0 * u.tracer.y);
            }
            // The heat's wash and the intensity's whiteness can turn to color (ADR 0258); the
            // calm's white stays white.
            float heatWash = u.look.z * heat + u.limits.w;
            float wash = saturate(heatWash + calmWhite);
            float colorShare = u.tint.x * heatWash / max(heatWash + calmWhite, 1e-4);
            return washed(color, wash, colorShare, float3(1.0), true)
                * (fade * law * (0.4 + 1.2 * speed));
        }

        // Two unit vectors square to the formations' axis `a` and to each other.
        static float3 sideOf(float3 a) {
            return normalize(cross(a, abs(a.x) < 0.9 ? float3(1, 0, 0) : float3(0, 1, 0)));
        }

        // How far `x` is past the nearest multiple of `spacing`, from −spacing/2 to spacing/2.
        static float3 offGrid(float3 x, float spacing) {
            return x - spacing * rint(x / spacing);
        }

        \(FlockFoldShaders.source)// The haze's banks (ADR 0248, 99j): a density field of a few cells, four plane waves
        // along tetrahedral ways in the frame of the haze's wind and layers, which turn over
        // minutes, their phases sliding. A particle steers up the field's slope toward where
        // it is high, `u.bank.z` and over, where it stops, so the banks fill evenly instead
        // of gathering to points; the gradient of that ramp, scaled to about 1 at its
        // steepest.
        static float3 bankPull(float3 p, constant FlockUniforms &u) {
            float k = u.bank.y;
            float field = 0.0;
            float3 slope = float3(0.0);
            for (uint index = 0; index < 4u; index++) {
                float3 way = u.bankWays[index].xyz;
                float x = k * dot(way, p) + u.bankWays[index].w;
                field += sin(x);
                slope += cos(x) * k * way;
            }
            field *= 0.25;
            slope *= 0.25;
            float low = u.bank.z - 0.5;
            float t = saturate((field - low) / 0.5);
            return slope * (6.0 * t * (1.0 - t) / (0.5 * k));
        }

        \(FlockFormationShaders.source)\(SwarmShaders.source)\(FlockWaveShaders.source)\(EscapeStrandShaders.membership)\(FlockSpeedShaders.source)\(FlockPathShaders.source)\(FlockVoiceShaders.source)\(FlockStereoShaders.source)\(EscapeStrandShaders.source)\(SnareThrow.source)\(KickThrow.source)\(KickTravel.source)\(HitFronts.source)\(SelfHeld.source)\(ShockPush.source)\(BuildRise.source)\(HatSparkle.source)\(PulseBreath.source)\(ThrownBody.source)\(PianoFormShaders.source)\(DensityDrag.source)\(FreeFilaments.withSwimmers)\(FormVariety.source)\(RingSpread.source)\(BoundOutlineShaders.withGrowth)\(EdgePatchShaders.source)\(RiftPunchShaders.source)\(CellSplitShaders.withHardForms)\(CellForces.source)// Steers each particle by what the grid holds around it and by the orbs, then moves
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
                                   texture3d<float, access::sample> atlas [[texture(0)]],
                                   texture3d<float, access::sample> field [[texture(1)]],
                                   texture3d<float, access::sample> curl [[texture(2)]],
                                   texture3d<float, access::sample> slimeSlope [[texture(4)]],
                                   texture3d<float, access::sample> waveSlope [[texture(5)]],
                                   texture3d<float, access::sample> speciesForces [[texture(6)]],
                                   texture3d<float, access::sample> hitFront [[texture(7)]],
                                   texture3d<float, access::sample> holdField [[texture(8)]],
                                   \(CellForces.arguments)
                                   const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                   const device uint *packed [[buffer(\(PackedFlock.index)), function_constant(steerPacked)]],
                                   uint at [[thread_position_in_grid]]) {
            if (steerPacked && at >= packed[1]) return;
            uint id = steerPacked ? packed[\(PackedFlock.header) + uint(u.grid.w) - 1u - at] : at;
            if (id >= uint(u.grid.w)) return;
            float4 stored = positions[id];
            uint identity = identities[id];
            float3 p = stored.xyz;
            float3 v = velocities[id].xyz;
            float dt = u.motion.x;
            // A step of zero redraws a still flock, which must keep its last streaks.
            if (dt > 0.0) previous[id] = stored;
            // A swimmer steps under the paused flock's balance alone, in `swimParticles` after
            // this (ADR 0433); the packed list holds none.
            if (!steerPacked && u.swim.x > 0.0 && swims(identity, u)) return;

            // Under the mirror, a share of the particles that grows with its weight steer as
            // their image in the folded part would, so the halves become each other's image.
            float pick = fract(stored.w * 104.729);
            bool folded = steerRare && pick < u.fold.x;
            float3x3 back = float3x3(1.0);
            float3 q = p;
            if (folded) {
                Fold fold = foldOf(p, identity, u);
                q = fold.p;
                back = fold.back;
            }
            float3 w = transpose(back) * v;
            // The orbs' hue and the flow, each read once from its cells (ADR 0510).
            float3 hue = orbsHued(u) > 0u
                ? slowAt(clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0), cellHue, u) : 0.0;
            float3 cellAt = clamp(densityCellOf(q, u), 0.0, u.grid.x - 1.0);
            float3 flowing = slowAt(cellAt, cellFlow, u);
            bool balances = balancesEachStep(identity, u); // if not, the density halfway in its turn
            float3 seen = u.dense.w > 0.0 && !balances ? q + 0.5 * dt * w : q; float4 here = densityAt(seen, atlas, u);
            float density = here.a;
            float3 mean = here.rgb / max(density, 1e-4);
            float4 slope = densityAt(seen, field, u);
            float3 gradient = slope.xyz; float settle = u.steer.z;
            float crowding = (settle - density) / max(settle, density);

            // Cohesion where the flock is sparser than it settles at, separation where denser;
            // a particle held to a shape gives up its separation as the shape comes in, since
            // a thin shape can't hold the density the flock settles at. A firm lattice or firm
            // columns (ADR 0291) give up both by their firmness: held to a line, the flock's
            // pull toward its density gathered it into beads.
            ShapeHold hold = canvasHeld(p, v, identity, density / settle, u);
            float pull = (crowding > 0.0 ? u.steer.y
                                         : u.flock.x * (1.0 - hold.bound * u.shapeLook.x))
                * (1.0 - u.formFirm.w);

            float3 steered = u.steer.x * max(1.0 + u.order.y, 0.0) * (mean - w);
            if (u.order.x > 0.0) {
                float3 jitter = jitterOf(identity, u);
                if (u.localOrder.x != 0.0 || u.localOrder.y > 0.0)
                    jitter *= localOrderGain(flowing, w, mean, density, settle, slope.w, u);
                steered += jitter;
            }
            // What the swarm's own physics lights, which joins the hit below.
            float glowed = 0.0;
            // The slime's slope with the bolt in w, the front's way with its excitation in w.
            float4 slimeCell = u.wave.z > 0.0 || (steerRare && u.lightning.x > 0.0)
                ? gridAt(q, slimeSlope, u) : 0.0;
            if (u.wave.x > 0.0) {
                float4 waveCell = gridAt(q, waveSlope, u);
                float4 front = waveFront(waveCell.w, waveCell.xyz, u);
                steered += front.xyz;
                glowed = max(glowed, front.w);
            }
            float boltFlash = 0.0;
            if (steerRare && u.lightning.x > 0.0) {
                float bolt = slimeCell.w;
                if (bolt > 0.02) {
                    float step = 2.0 * u.grid.z / u.grid.x;
                    float3 boltSlope = float3(
                        gridAt(q + float3(step, 0.0, 0.0), slimeSlope, u).w
                            - gridAt(q - float3(step, 0.0, 0.0), slimeSlope, u).w,
                        gridAt(q + float3(0.0, step, 0.0), slimeSlope, u).w
                            - gridAt(q - float3(0.0, step, 0.0), slimeSlope, u).w,
                        gridAt(q + float3(0.0, 0.0, step), slimeSlope, u).w
                            - gridAt(q - float3(0.0, 0.0, step), slimeSlope, u).w);
                    float3 filament = boltSlope / (length(boltSlope) + 1e-3);
                    steered += u.lightning.x * bolt * u.motion.y * 6.0 * filament;
                    boltFlash = saturate(bolt * u.lightning.x);
                    glowed = max(glowed, boltFlash);
                }
            }
            if (u.wave.z > 0.0) {
                // Particles follow the slime up its slope toward veins, easing off once a cell
                // nears settling density so slow music never collapses into dense pinprick knots.
                float3 slope = slimeCell.rgb;
                float slimeRoom = 1.0 - smoothstep(0.5 * settle, 1.2 * settle, density);
                steered += u.wave.z * slimeRoom * u.motion.y * 4.0 * slope / (length(slope) + 0.2);
            }
            if (u.fine.z > 0.0) steered += filamentsAt(q, w, u); // ADR 0425
            if (u.fine.z < 0.0) // ADR 0520
                steered += tornFilamentsAt(q, w, flowing, max(glowed, float(lights[id].a)), u);
            // A free particle under a shape is among fewer than the flock's whole, so its cells
            // escape at the density its share would settle at, or none ever would.
            float cellSettle = hold.bound > 0.0 || u.organicA.x == 0.0
                ? settle : settle * (1.0 - u.shapeWeights.w * saturate(u.shapeLook.w));
            if ((u.cells.x > 0.0 || u.cells.z > 0.0) && density > cellSettle * u.cells.w) {
                // A cell far past the settling density swims off along its mean velocity, bent
                // outward, half of it by the particle's own number turned aside to branch; one
                // past twice that bursts, scattering what made it dense.
                float excess = saturate(1.0 - cellSettle * u.cells.w / density);
                float3 heading = mean / max(length(mean), 1e-3);
                float3 swim = normalize(heading + 0.6 * q / max(length(q), 1e-3) + 1e-3);
                float side = fract(stored.w * 6007.0) < 0.5 ? -1.0 : 1.0;
                float3 aside = normalize(cross(swim, float3(0.31, 0.9, 0.3)));
                swim = normalize(swim + u.cells.y * side * aside);
                steered += u.cells.x * excess * u.motion.y * 3.0 * swim;
                if (u.cells.z > 0.0 && density > 2.0 * cellSettle * u.cells.w) {
                    float blast = saturate(density / (2.0 * cellSettle * u.cells.w) - 1.0);
                    steered += u.cells.z * blast * u.motion.y * 12.0 * blastWay(gradient, identity);
                    glowed = max(glowed, u.cells.z * blast);
                }
            }
            if (u.species.x > 0.0) {
                uint kind = speciesOf(stored.w, u);
                steered += u.species.x * u.speciesBand[kind]
                    * speciesPull(q, kind, speciesForces, u) / (density + 1.0);
            }
            if (balances) pull *= 1.0 - u.dense.z / dt; // the last step's share; `packFlock` gave the rest
            steered += pull * crowding * gradient / (density + 1.0);
            if (steerRare && u.selfHold.x > 0.0) steered += selfHeldPull(q, density, settle, holdField, u);
            // In a mingle (ADR 0281) the particle steers by its side's look: its own pace, spin,
            // flow, attraction and formations' and shape's pulls. Each term is scaled where the
            // sum takes it, only in the kernels with the mingle's code: the others keep the
            // expressions they had before it.
            MingleOwn own = mingleOwn(identity, p, density / settle, u);
            float3 flow = flowPull(flowing, w, u);
            steered += mingling(u) ? own.forces.z * flow : flow;
            // The planets' pull gives way where a cell is already past its settling density, so
            // it gathers a sparse haze into rings without crushing it onto the orbs.
            float orbitRoom = u.orbit.x > 0.0 ? 1.0 - smoothstep(settle, 2.0 * settle, density) : 0.0;
            steered += slowAt(cellAt, cellPull, u);
            for (uint orb = 0; (mingling(u) || u.orbit.x > 0.0) && orb < uint(u.orbShape.z);
                 orb++) {
                if (mingling(u)) steered += orbMingled(q, orbs[orb], u, own.forces.wy);
                if (u.orbit.x > 0.0) steered += orbitRoom * gravityAt(q, w, orbs[orb], u);
            }
            // The flock's own swirl, fed back, so it stirs itself.
            if (u.stir.x > 0.0) steered += u.stir.x * cross(densityAt(q, curl, u).rgb, w);
            float3 acceleration = back * steered * shapeGiving(hold, u);
            // What the formations' light is multiplied by, and their cover from the haze.
            float2 formBody = float2(1.0, 0.0);
            // The formations' and shapes' pulls, which the force scale leaves whole: weakened,
            // a calm haze's banks no longer stood out from an even one (ADR 0294).
            float3 formed = (steerForms ? formationPull(p, v, pick, density / settle, u,
                                          mingling(u) ? u.form * own.form : u.form, formBody) : 0.0)
                + (mingling(u) ? own.shape * hold.pull : hold.pull);
            acceleration += formed;
            // A macro-event takes over: the other steering gives way to a spring to the
            // particle's place in the shape, damped, so the flock settles into it. A drop's
            // snap, `u.macroAt.w`, stiffens it fourfold and damps it less, so the flock is in
            // place inside a beat, past it and back.
            // The spring and the bound's wall below act whole under the soft limits.
            float3 held = 0.0;
            if (u.macro.x > 0.0) {
                float stiffer = 1.0 + 3.0 * u.macroAt.w;
                acceleration *= 1.0 - 0.85 * saturate(u.macro.x);
                formed *= 1.0 - 0.85 * saturate(u.macro.x);
                held = u.macro.x * (macroStiffness * stiffer * (macroTarget(stored.w, u) - p)
                                    - macroDamping * sqrt(stiffer)
                                        * (1.0 - 0.55 * u.macroAt.w) * v);
                acceleration += held;
            }
            acceleration -= u.orbShape.w * canvasIn(p, u);
            // The bound: a spring past the reach. A soft one starts further in and pulls less,
            // so the flock thins out over a wider shell instead of stopping at a wall.
            // Split into parts, a particle keeps to its own part's bound, by its own number.
            float3 from = canvasIn(p, u) - u.thrown.xyz; // a kick throws the bound's centre (ADR 0334)
            float boundScale = 1.0;
            if (u.parts[0].w > 0.0) {
                uint part = min(uint(fract(stored.w * 3571.0) * u.parts[1].w), 2u);
                from = canvasIn(p, u) - u.parts[part].xyz;
                boundScale = u.parts[2].w;
            }
            float r = length(from);
            if (u.thrown.w < 1.0) thrownBound(u.thrown, from, r);
            float boundSoft = u.body.x;
            float wall = u.reach.x * boundScale * (1.0 - boundSoftStart * boundSoft);
            float3 walled = boundSpring(from, r, wall, boundSoft, u);
            if (steerRare && u.selfHold.x > 0.0) walled *= 1.0 - u.selfHold.x; // the flock holds itself
            acceleration -= walled; held -= walled;
            float3 braked = gridEdgeBrake(p, v, dt, u);
            acceleration -= braked; held -= braked;
            // What steers it, which the force scale weakens under the soft limits; the haze's
            // wind, whose speed is the flock's pace already, and the events keep their strength.
            float3 steering = acceleration;
            // The calm haze (ADR 0248): layers drifting past each other square to the way
            // they stack, which moves nothing toward anything, so it spreads the flock
            // without bunching it, and a cloud's large curl, both slow.
            if (u.wind.w > 0.0) {
                float x = dot(p, u.layers.xyz) * u.layers.w;
                float shear = (sin(x + u.haze.x) + 0.6 * sin(1.9 * x + u.haze.y)) * (1.0 / 1.6);
                float3 drift = u.wind.xyz * shear;
                drift += length(u.wind.xyz) * u.haze.z * flowAt(p, u.reach.y, u.haze.w);
                // A share of the particles, by their own number, keeps out of the banks, the
                // veils between them.
                if (u.bank.x > 0.0 && fract(stored.w * 2131.0) >= u.bank.w) {
                    drift += length(u.wind.xyz) * u.bank.x * bankPull(p, u);
                }
                // A particle the organic treatment holds keeps out of the haze's drift, which
                // would draw its banks' lattice in the form's brighter light.
                acceleration += u.wind.w * (1.0 - max(hold.organic, formBody.y)) * (drift - v);
            }

            // A shock kicks outward what its shell passes; a comet pushes out from its path
            // and drags along it what its head and wake pass, the wake fading toward its end.
            // Either is a hit, which the particle keeps in its light's alpha, fading.
            float hit = glowed;
            // A kick's wave, which moves where the particle is drawn, lights the band it
            // compresses (ADR 0286).
            // The snare's throw casts particles across the frame, each its own way (ADR 0370): read
            // here, beside its light, so what the two share isn't held to the end (ADR 0505).
            float2 place = (steerDrums || steerSides) && hitPlaced(u) // a hit's (ADR 0516)
                ? slowAt(clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0), cellHit, u).xy : 0.0;
            float4 swept = steerDrums ? snareThrow(p, identity, place, u) : 0.0;
            float glow = max(max(waveGlow(p, u),
                                 steerDrums ? snareGlow(p, identity, place, u) : 0.0),
                             steerSides ? stereoGlow(place.y, identity, u) : 0.0); // a pan
            // A travelling kick's waves push and light their band as its front passes
            // (`KickTravel`), in place of the spheres'.
            float4 travelledWave = 0.0;
            if (steerRare && u.kickTravel.x > 0.0) {
                glow = max(snareGlow(p, identity, place, u), stereoGlow(place.y, identity, u));
                travelledWave = travelledWaves(p, hitFront, u, glow);
            }
            // A hat jolts a scattered share and lights it (ADR 0326).
            float sparkled = hatShare(identity, place.y, u);
            acceleration += shockPush(p, identity, shocks, hit);
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < cometCount; index++) {
                Comet comet = comets[index];
                if (comet.shape.y <= 0.0 && comet.swirl.x <= 0.0) continue;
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
                // Its swirl stays along all the path it flew, turning what is near it around
                // the path, after the comet has gone.
                if (comet.swirl.x > 0.0) {
                    float3 behind = offset + clamp(-along, 0.0, comet.swirl.y)
                        * comet.direction.xyz;
                    float reach = 2.0 * comet.head.w;
                    float swirl = comet.swirl.x * exp(-dot(behind, behind) / (reach * reach));
                    acceleration += swirl * cross(comet.direction.xyz,
                                                  aside / max(length(aside), 1e-4));
                }
            }
            // A piano's struck notes: glints (ADR 0253) or answers on the form (ADR 0441).
            if (steerNotes)
                pianoNotes(p, identity, hold, back * gradient, u, acceleration, glow, hit);
            // The kick's waves carry what they pass outward, and its thump pushes the flock out
            // from the center as it rises and back as it falls (ADR 0292): forces the flock's
            // own answer. Each adds speed, of which the allowance's share passes the top speed.
            float4 kicked = steerRare && u.kickTravel.x > 0.0 ? travelledWave : wavePush(p, u);
            kicked.xyz += u.kick.y * p;
            kicked.w += abs(u.kick.z) * length(p);
            // The thrown body's centre's acceleration, so the flock goes with its bound (ADR 0334).
            kicked += u.thrownPull;
            // And the kick's, each its own way (`KickThrow`), or as its front comes (`KickTravel`).
            float4 thrownKick = steerRare && u.kickTravel.x > 0.0
                ? kickTravelled(p, identity, gridAt(p, hitFront, u).xy, u, glow)
                : kickThrow(p, identity, u);
            acceleration += kicked.xyz + swept.xyz + thrownKick.xyz;
            // The build's rise, the drop's throw, the breath and the hat's jolt (ADR 0325-0357).
            float4 built = buildAndBreath(p, identity, sparkled, u, glow);
            acceleration += built.xyz;
            if (steerNotes && u.melodyPath.w > 0.0) acceleration += melodyPathPull(p, identity, u);
            if (steerSides)
                acceleration += voicePull(p, identity, u) + stereoPull(p, identity, u);
            float2 strand = strandAt(from, r, stored.w, u);
            if (strand.y > 0.0) acceleration += strandPull(p, v, from, r, wall, dt, strand.x, u);
            float struck = max(float(lights[id].a) * u.hits.x, saturate(hit));
            // A hit raises this particle's top speed, so what an event throws flies far
            // under the hard clamp too, and eases back as the hit fades.
            float speedFactor = densityDragOf(density, u);
            if (u.macroAt.y > 0.0) {
                float phase = fract(stored.w * 1973.0) * 6.2831853 + u.motion.w * 0.18;
                float trait = sin(phase) * 0.65 + sin(phase * 1.73 + stored.w * 37.0) * 0.35;
                speedFactor *= exp2(u.macroAt.y * trait);
            }
            float top = u.motion.y * speedFactor * (1.0 + u.hits.y * struck);
            if (mingling(u)) top *= own.forces.x;
            float floorSpeed = u.motion.z * speedFactor;
            if (u.macro.x > 0.0) top *= 1.0 + 6.0 * u.macro.x * (1.0 + 2.0 * u.macroAt.w);
            top = max(top, hold.top) + u.kick.w * kicked.w + u.snare.w * swept.w;
            top += (sparkled > 0.0 ? u.hat.w : 0.0) + built.w + length(p * u.breath.y);
            top += thrownKick.w;

            float3 banded = boundBand(from, r, v + acceleration * dt, wall, boundSoft, top,
                                      boundScale, stored.w, strand.y > 0.0, dt, u); // the last
            if (steerRare && u.selfHold.x > 0.0) banded *= 1.0 - u.selfHold.x;
            acceleration -= banded; held -= banded;
            if (u.limits.y > 0.5) {
                float3 scaled = steering - held - banded - formed;
                float3 forces = scaled * u.softSpeed.y + acceleration - scaled - held;
                float lifted = (1.0 + u.hits.y * struck) * u.softSpeed.w;
                v = accentSpeed(v, forces, held, top, floorSpeed, stored.w, lifted, speedFactor,
                                struck, dt, u);
            } else {
                v += acceleration * dt;
                float speed = length(v);
                if (speed > top) v *= top / speed;
                else if (speed < floorSpeed) v = speed > 1e-6 ? v * (floorSpeed / speed)
                                                              : float3(0, 0, floorSpeed);
            }
            p += v * (dt - u.dense.z);
            // A stream that re-entered moves its last position too, so nothing draws the jump.
            if (hold.bound > 0.0 && shapeWrap(p, v, identity, u)) previous[id] = float4(p, stored.w);
            if (strand.y <= 0.0) stopAtTheGuard(p, v, u);
            positions[id] = float4(p, stored.w);
            velocities[id] = float4(v, density);
            // Its light, worked out once here rather than at each vertex that draws it.
            float depth = (u.viewProjection * float4(p, 1.0)).w;
            float3 light = particleLight(positions[id], velocities[id], depth, u, hue) * hold.light
                * formBody.x;
            if (hold.bound > 0.0) light *= shapeShade(hold.normal, depth, u);
            if (steerShapes) light = organicLight(light, hold, identity, depth, density / settle, u);
            if (steerMusic) light *= fountainCrowded(density / settle, u);
            float brightest = max(light.r, max(light.g, light.b));
            light = washed(light, saturate(u.flock.w * struck + 0.25 * glow), u.tint.x,
                           float3(brightest), false)
                * (1.0 + u.hits.z * struck + glow);
            if (boltFlash > 0.0) light = boltLight(light, brightest, boltFlash, u);
            if (steerRare && u.population.x > 0.0) light *= ownLight(stored.w, glow, u);
            lights[id] = half4(half3(steerSides ? stereoTone(light, place.y, u) : light),
                               half(struck));
        }
        """ + accents + denseLight + drawing + ParticleSort.source + ReleaseShell.withAfterSteer
        + GridSplat.source

    /// `source` and the lines' tiles, compiled where the GPU draws them; if they fail to
    /// compile, `source` alone is, and the lines are drawn as lines (ADR 0251).
    static let tileSource = source + tiles
}
