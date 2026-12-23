/// The lines drawn in compute, tile by tile (ADR 0251), the last part of `FlockShaders.source`:
/// each particle's line is worked out once and listed in the square tiles of the scene it
/// crosses, and one threadgroup a tile adds its lines up in threadgroup memory and writes the
/// tile once. The hardware's tiler costs each line a primitive, whatever its length, and that
/// cost grows with the target's size; adding by atomics straight into the scene misses the
/// cache once the scene outgrows it. Here a line costs its pixels, in memory on the chip.
extension FlockShaders {
    static let tiles = """
        constant uint tileSide = \(LineTiles.tileSide);
        constant uint tileThreads = \(LineTiles.tileThreads);
        constant uint trailPlanes = \(FlockRenderer.trailPlanes);
        constant int spriteChunk = \(LineTiles.spriteChunk);
        // A list's entry: its line's index in the low bits; above, for a sprite's chunk, the
        // chunk's number, flagged `boundedChunk` when a later chunk of the line follows in the
        // tile. An entry with no number and no flag is the whole line.
        constant uint chunkShift = \(LineTiles.lineIndexBits)u;
        constant uint lineIndexMask = (1u << chunkShift) - 1u;
        constant uint boundedChunk = 0x80u;
        // Past any capsule's last step.
        constant int allSteps = 1 << 30;

        // A particle's line, in pixels from the scene's top left: a still particle's tail is
        // its head, the one pixel it lights. No light for one not drawn. A particle's line
        // has the alpha 1, a sprite's capsule (`spriteLine`) `spriteAlpha`, each plus the
        // share of its light a hit adds (`accentShare`), under 1.
        struct TileLine {
            float2 tail;
            float2 head;
            half4 color;
        };

        constant half spriteAlpha = 2.0h;

        static bool isSprite(TileLine line) { return line.color.w >= spriteAlpha; }

        // How far past its ends a line's pixels reach: a sprite's radius, from `range`'s
        // second, as the bits of a float.
        static float linePad(TileLine line, uint2 range) {
            return isSprite(line) ? as_type<float>(range.y) : 0.0;
        }

        // The tiles a line's pixels can fall in, `pad` past its ends: the first and last on
        // each axis, first past last for a line off the scene.
        static int4 tileSpan(TileLine line, uint2 tiles, float pad = 0.0) {
            float2 reach = float2(tiles * tileSide);
            float2 lowest = clamp(min(line.head, line.tail) - pad, -1.0, reach);
            float2 highest = clamp(max(line.head, line.tail) + pad, -1.0, reach);
            int2 from = max(int2(floor(lowest / float(tileSide))), int2(0));
            int2 to = min(int2(floor(highest / float(tileSide))), int2(tiles) - 1);
            return int4(from, to);
        }

        static uint2 tilesOf(constant FlockUniforms &u) {
            return (uint2(u.view.xy) + tileSide - 1u) / tileSide;
        }

        // The entries a line takes in the tile at `origin`: one, or for a sprite one a chunk
        // of `spriteChunk` steps along its streak's longer axis, as `addTileSprite` steps it,
        // so the lanes that take a tile's entries draw about as many pixels each. However
        // many it gives, the chunks listed cover the capsule: the last runs to its end. The
        // bin and the list must give the same, so it divides nothing.
        static uint lineEntries(TileLine line, float radius, float2 origin) {
            if (!isSprite(line)) return 1u;
            float2 span = line.head - line.tail;
            bool across = abs(span.x) >= abs(span.y);
            float start = across ? origin.x : origin.y;
            float lowest = max(min(line.tail, line.head)[across ? 0 : 1] - radius, start);
            float highest = min(max(line.tail, line.head)[across ? 0 : 1] + radius,
                                start + float(tileSide));
            int steps = int(floor(highest - 0.5)) - int(ceil(lowest - 0.5));
            return uint(max(steps, 0) / spriteChunk + 1);
        }

        // The entry of `line`'s `chunk`th of `chunks` in a tile's list.
        static uint lineEntry(uint index, uint chunk, uint chunks) {
            return index | ((chunk | (chunk + 1u < chunks ? boundedChunk : 0u)) << chunkShift);
        }

        // Counts `line` into every tile it can fall in, an entry for each of its chunks.
        static void countLine(TileLine line, device atomic_uint *counts,
                              constant FlockUniforms &u, float pad = 0.0) {
            uint2 tiles = tilesOf(u);
            int4 span = tileSpan(line, tiles, pad);
            for (int y = span.y; y <= span.w; y++) {
                for (int x = span.x; x <= span.z; x++) {
                    uint entries = lineEntries(line, pad, float2(int2(x, y) * int(tileSide)));
                    atomic_fetch_add_explicit(&counts[uint(y) * tiles.x + uint(x)], entries,
                                              memory_order_relaxed);
                }
            }
        }

        // A SIMD group's runs of lanes in the same one tile, as particles sorted by cell lie,
        // so a run takes one atomic: `first` and `last` are the run's lanes. The tiles run on
        // Apple GPUs only, 32 lanes a SIMD group.
        struct TileRun {
            uint tile;
            uint first;
            uint last;
        };

        constant uint noTile = 0xFFFFFFFFu;

        // The run `lane` is in, of the lines whose span is the one tile `tile`, or `noTile`.
        static TileRun tileRun(uint tile, ushort lane) {
            uint before = simd_shuffle_up(tile, 1);
            bool head = lane == 0 || before != tile;
            uint heads = uint(static_cast<simd_vote::vote_t>(simd_ballot(head)));
            TileRun run;
            run.tile = tile;
            run.first = 31u - clz(heads & ((2u << lane) - 1u));
            uint later = lane == 31 ? 0u : heads >> (lane + 1u);
            run.last = later == 0u ? 31u : uint(lane) + ctz(later);
            return run;
        }

        // The one tile `line`'s span covers, or `noTile` when it covers none or more.
        static uint oneTile(TileLine line, bool drawn, float pad, constant FlockUniforms &u) {
            if (!drawn) return noTile;
            uint2 tiles = tilesOf(u);
            int4 span = tileSpan(line, tiles, pad);
            if (span.x != span.z || span.y != span.w) return noTile;
            return uint(span.y) * tiles.x + uint(span.x);
        }

        // The top left pixel of a run's tile.
        static float2 runOrigin(TileRun run, constant FlockUniforms &u) {
            uint across = tilesOf(u).x;
            return float2(uint2(run.tile % across, run.tile / across) * tileSide);
        }

        // A point in clip space as pixels from the scene's top left.
        static float2 scenePixel(float4 clip, constant FlockUniforms &u) {
            return float2(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5) * u.view.xy;
        }

        // The first and last pixel, along its longer axis, whose center `line` passes.
        static int2 centersPassed(TileLine line) {
            return centersBetween(line.tail, line.head);
        }

        // A sprite's capsule as `spriteVertex` draws it, `radius` pixels round its streak: its
        // ends in pixels from the scene's top left, its light at the center already divided
        // by the falloff's integral. No light for one behind the eye, dark or off the scene.
        static TileLine spriteLine(uint id, const device float4 *positions,
                                   const device float4 *velocities,
                                   const device float4 *previous, const device half4 *lights,
                                   float radius, constant FlockUniforms &u) {
            TileLine line;
            line.color = half4(0.0h);
            line.head = float2(-1.0);
            line.tail = float2(-1.0);
            float4 stored = positions[id];
            float3 back = streakTail(stored.xyz, velocities[id], previous[id].xyz, u);
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(back, 1.0);
            if (head.w < nearW || tail.w < nearW || all(lights[id].rgb == 0.0h)) return line;
            float2 headPixel = (head.xy / head.w * 0.5 + 0.5) * u.view.xy;
            float2 tailPixel = (tail.xy / tail.w * 0.5 + 0.5) * u.view.xy;
            float2 span = headPixel - tailPixel;
            float streak = length(span);
            float2 along = streak > 1e-3 ? span / streak : float2(1.0, 0.0);
            streak = min(streak, max(largestSprite - 2.0 * radius - 1.0, 0.0));
            tailPixel = headPixel - along * streak;
            float2 lo = min(headPixel, tailPixel) - radius;
            float2 hi = max(headPixel, tailPixel) + radius;
            if (hi.x < 0.0 || hi.y < 0.0 || lo.x > u.view.x || lo.y > u.view.y) return line;
            float area = streak * 16.0 * radius / 15.0 + 1.0471976 * radius * radius;
            line.color = half4(half3(float3(lights[id].rgb) * (u.look.x / area)),
                               spriteAlpha + half(accentShare(lights[id].a, u)));
            // The quad's clip space has y up; the scene's rows run down.
            line.head = float2(headPixel.x, u.view.y - headPixel.y);
            line.tail = float2(tailPixel.x, u.view.y - tailPixel.y);
            return line;
        }

        // Works out each particle's line, as `drawVertex` draws it, and counts it into every
        // tile it can fall in. The particles are taken in the order they lie in, which the
        // sums don't depend on; those whose identity is under `range`'s first, the sprites',
        // are their capsules, `spriteLine`'s, whose radius is `range`'s second.
        kernel void tileLines(const device float4 *positions [[buffer(0)]],
                              const device float4 *velocities [[buffer(1)]],
                              constant FlockUniforms &u [[buffer(2)]],
                              constant uint2 &range [[buffer(3)]],
                              const device float4 *previous [[buffer(4)]],
                              const device half4 *lights [[buffer(5)]],
                              device TileLine *lines [[buffer(6)]],
                              device atomic_uint *counts [[buffer(7)]],
                              constant uint &lineCount [[buffer(13)]],
                              const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                              uint index [[thread_position_in_grid]],
                              ushort lane [[thread_index_in_simdgroup]]) {
            uint id = index;
            TileLine line;
            line.color = half4(0.0h);
            line.head = float2(-1.0);
            line.tail = float2(-1.0);
            bool drawn = false;
            bool sprite = index < lineCount && range.x != 0u && identities[id] < range.x;
            if (sprite) {
                line = spriteLine(id, positions, velocities, previous, lights,
                                  as_type<float>(range.y), u);
                drawn = isSprite(line);
            } else if (index < lineCount) {
                Streak streak = streakOf(id, positions, velocities, previous, lights, u);
                if (streak.drawn && any(streak.color != 0.0h)) {
                    line.head = scenePixel(streak.head, u);
                    line.tail = streak.still ? line.head : scenePixel(streak.tail, u);
                    // A short line that passes no pixel's center lights its head's pixel, as
                    // the hardware's does.
                    int2 passed = centersPassed(line);
                    if (passed.y < passed.x) line.tail = line.head;
                    line.color = half4(streak.color, half(1.0 + accentShare(lights[id].a, u)));
                    drawn = true;
                }
            }
            if (index < lineCount) lines[index] = line;
            // A run of lines in one tile counts at once, by its last lane.
            float pad = linePad(line, range);
            TileRun run = tileRun(oneTile(line, drawn, pad, u), lane);
            uint entries = run.tile != noTile ? lineEntries(line, pad, runOrigin(run, u)) : 0u;
            uint before = simd_prefix_exclusive_sum(entries);
            uint runBefore = simd_shuffle(before, ushort(run.first));
            if (run.tile != noTile) {
                if (lane == run.last) {
                    atomic_fetch_add_explicit(&counts[run.tile], before + entries - runBefore,
                                              memory_order_relaxed);
                }
            } else if (drawn) {
                countLine(line, counts, u, pad);
            }
        }

        // A slow trail's segment, as `trailVertex` draws it, from where the particle was last
        // frame, no longer than a streak: `trailLight`'s light spread over the pixels it passes,
        // or on its head's pixel, as a still line, when it passes none. `range` is the trailing
        // share: its first identity and count, taken in the order the particles lie in, which
        // the sums don't depend on. A dark one (ADR 0252) carries its darkness as a negative
        // alpha, which the tiles add into the fourth plane.
        kernel void trailLines(const device float4 *positions [[buffer(0)]],
                               const device float4 *velocities [[buffer(1)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant uint2 &range [[buffer(3)]],
                               const device float4 *previous [[buffer(4)]],
                               const device half4 *lights [[buffer(5)]],
                               device TileLine *lines [[buffer(6)]],
                               device atomic_uint *counts [[buffer(7)]],
                               constant uint &tileCount [[buffer(11)]],
                               constant uint &lineCount [[buffer(13)]],
                               const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                               uint index [[thread_position_in_grid]]) {
            uint id = index;
            uint drawn = uint(u.grid.w);
            TileLine line;
            line.color = half4(0.0h);
            line.head = float2(-1.0);
            line.tail = float2(-1.0);
            if (index < lineCount && (identities[id] + drawn - range.x) % drawn < range.y) {
                float4 stored = positions[id];
                float speed = length(velocities[id].xyz);
                float weight = u.trail.x * (1.0 - smoothstep(0.6 * u.trail.y, u.trail.y, speed))
                    * exp2(-u.trail.z * fract(stored.w * 6151.0))
                    // Out as a field form comes in (ADR 0276): drawn for slow particles, the trails
                    // would draw each particle the field slows as a hair.
                    * (1.0 - saturate(5.0 * u.organicD.w));
                float4 head = u.viewProjection * float4(stored.xyz, 1.0);
                float4 tail = u.viewProjection * float4(previous[id].xyz, 1.0);
                if (weight > 1e-3 && head.w > 0.0 && tail.w > 0.0) {
                    float pixels = length(scenePixel(head, u) - scenePixel(tail, u));
                    // A segment longer than a streak is a jump, a respawn or a takeover, not a
                    // trail: it draws nothing, as in `trailVertex`.
                    if (pixels <= largestSprite) {
                        float along = easeLine(head, tail, u.motion.x * stillSpeed, u);
                        line.head = scenePixel(head, u);
                        line.tail = scenePixel(tail, u);
                        int2 passed = centersPassed(line);
                        int steps = passed.y - passed.x + 1;
                        if (steps <= 0 || along == 0.0) {
                            line.tail = line.head;
                            steps = 1;
                        }
                        float laid = weight * trailLight(pixels, u) / float(steps);
                        line.color = drawsDark(stored.w, u)
                            ? half4(0.0h, 0.0h, 0.0h, half(-darkLight * laid))
                            : half4(half3(float3(lights[id].rgb) * (u.look.x * laid)), 1.0h);
                        if (line.color.w != 0.0h) countLine(line, counts, u);
                    }
                }
            }
            // Only the lines that light anything are kept, packed, one atomic a SIMD group, at
            // the count past the tiles', which the list's dispatch reads.
            uint kept = line.color.w != 0.0h ? 1u : 0u;
            uint before = simd_prefix_exclusive_sum(kept);
            uint group = simd_sum(kept);
            uint base = 0u;
            if (group > 0u && simd_is_first()) {
                base = atomic_fetch_add_explicit(&counts[tileCount], group, memory_order_relaxed);
            }
            base = simd_broadcast_first(base);
            if (kept != 0u) lines[base + before] = line;
        }

        // The tiles' counts made into where each tile's list starts, by one threadgroup: each
        // thread sums a run of tiles, the runs' sums are scanned, and each run written. When
        // the frame's lines are more than `capacity`, every tile is given the same share of
        // its count, so the frame thins evenly and no tile loses its lines; the lists then
        // fit, each ending where the next starts. The counts become each list's cursor, which
        // `tileScatter` moves to its end; `starts` gets one more entry, the end of the last
        // list; `total` the lines wanted, which the CPU reads to size the list.
        kernel void tileScan(device uint *counts [[buffer(7)]],
                             constant uint &capacity [[buffer(9)]],
                             device uint *starts [[buffer(10)]],
                             constant uint &tileCount [[buffer(11)]],
                             device uint *total [[buffer(12)]],
                             device uint *packed [[buffer(16)]],
                             uint lane [[thread_position_in_threadgroup]]) {
            if (lane == 0u) {
                // The trails' list's threadgroups, for the lines their bin packed.
                packed[0] = (counts[tileCount] + tileThreads - 1u) / tileThreads;
                packed[1] = 1u;
                packed[2] = 1u;
            }
            threadgroup uint sums[\(LineTiles.scanThreads)];
            uint run = (tileCount + \(LineTiles.scanThreads)u - 1u) / \(LineTiles.scanThreads)u;
            uint first = lane * run;
            uint last = min(first + run, tileCount);
            uint sum = 0u;
            for (uint tile = first; tile < last; tile++) sum += counts[tile];
            sums[lane] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            scanSums(sums, lane);
            uint whole = sums[\(LineTiles.scanThreads)u - 1u];
            threadgroup_barrier(mem_flags::mem_threadgroup);
            // Rounded down, and a hair under, so the shares never add to more than capacity.
            float share = whole > capacity ? float(capacity) / float(whole) * 0.999999 : 1.0;
            sum = 0u;
            for (uint tile = first; tile < last; tile++) {
                sum += whole > capacity ? uint(float(counts[tile]) * share) : counts[tile];
            }
            sums[lane] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            scanSums(sums, lane);
            uint at = sums[lane] - sum;
            for (uint tile = first; tile < last; tile++) {
                uint count = counts[tile];
                uint given = whole > capacity ? uint(float(count) * share) : count;
                starts[tile] = at;
                counts[tile] = at;
                at += given;
            }
            if (lane == \(LineTiles.scanThreads)u - 1u) {
                starts[tileCount] = sums[lane];
                total[0] = whole;
            }
        }

        // Lists each line in every tile it can fall in, at its tile's cursor; a tile whose
        // list is full, which the scan thins to fit, keeps the first.
        kernel void tileScatter(constant FlockUniforms &u [[buffer(2)]],
                                constant uint2 &range [[buffer(3)]],
                                const device TileLine *lines [[buffer(6)]],
                                device atomic_uint *cursors [[buffer(7)]],
                                device uint *list [[buffer(8)]],
                                const device uint *starts [[buffer(10)]],
                                constant uint &lineCount [[buffer(13)]],
                                uint id [[thread_position_in_grid]],
                                ushort lane [[thread_index_in_simdgroup]]) {
            TileLine line;
            line.color = half4(0.0h);
            if (id < lineCount) line = lines[id];
            bool drawn = line.color.w != 0.0h;
            float pad = linePad(line, range);
            // A run of lines in one tile takes its places at once, by its last lane.
            TileRun run = tileRun(oneTile(line, drawn, pad, u), lane);
            uint entries = run.tile != noTile ? lineEntries(line, pad, runOrigin(run, u)) : 0u;
            uint before = simd_prefix_exclusive_sum(entries);
            uint runBefore = simd_shuffle(before, ushort(run.first));
            uint base = 0u;
            if (run.tile != noTile && lane == run.last) {
                base = atomic_fetch_add_explicit(&cursors[run.tile], before + entries - runBefore,
                                                 memory_order_relaxed);
            }
            base = simd_shuffle(base, ushort(run.last));
            if (run.tile != noTile) {
                uint slot = base + before - runBefore;
                uint end = starts[run.tile + 1u];
                for (uint chunk = 0u; chunk < entries && slot + chunk < end; chunk++) {
                    list[slot + chunk] = lineEntry(id, chunk, entries);
                }
                return;
            }
            if (!drawn) return;
            uint2 tiles = tilesOf(u);
            int4 span = tileSpan(line, tiles, pad);
            for (int y = span.y; y <= span.w; y++) {
                for (int x = span.x; x <= span.z; x++) {
                    uint tile = uint(y) * tiles.x + uint(x);
                    uint chunks = lineEntries(line, pad, float2(int2(x, y) * int(tileSide)));
                    uint slot = atomic_fetch_add_explicit(&cursors[tile], chunks,
                                                          memory_order_relaxed);
                    uint end = starts[tile + 1u];
                    for (uint chunk = 0u; chunk < chunks && slot + chunk < end; chunk++) {
                        list[slot + chunk] = lineEntry(id, chunk, chunks);
                    }
                }
            }
        }

        // A sprite's capsule added into a tile's `light`: each pixel whose center lies within
        // `radius` of its streak, by the falloff `spriteFragment` gives it. Column by column
        // along the streak's longer axis, only the rows the strip `radius` round the streak's
        // line crosses. Every pixel taken lies in the tile, its steps and rows cut to it, so a
        // column's rows are a step apart in `light` and along and across the streak; a pixel
        // past the radius adds 0, with no branch. In the takeover, the per-pixel branches and
        // sums cost more than the atomics (ADR 0251).
        // `chunk` is the entry's chunk (`lineEntry`): the `spriteChunk` steps it draws from the
        // capsule's first in the tile, or all from there to its end when not bounded.
        static void addTileSprite(threadgroup atomic_uint *light, TileLine line, float radius,
                                  float2 origin, uint chunk) {
            float2 span = line.head - line.tail;
            float streak = length(span);
            float2 along = streak > 1e-6 ? span / streak : float2(1.0, 0.0);
            bool across = abs(along.x) >= abs(along.y);
            float2 axis = across ? along : along.yx;
            float2 tail = across ? line.tail : line.tail.yx;
            float2 start = across ? origin : origin.yx;
            float lowest = max(min(line.tail, line.head)[across ? 0 : 1] - radius, start.x);
            float highest = min(max(line.tail, line.head)[across ? 0 : 1] + radius,
                                start.x + float(tileSide));
            float slope = axis.y / axis.x;
            float reach = radius / abs(axis.x);
            float invRadius2 = 1.0 / max(radius * radius, 1e-4);
            float3 color = float3(line.color.rgb) * rasterScale;
            // The accent light into the fourth plane (`accentOf`).
            float accent = drawAccents ? (color.r + color.g + color.b) * (1.0 / 3.0)
                * float(line.color.w - spriteAlpha) : 0.0;
            int from = int(ceil(lowest - 0.5)) + int(chunk & ~boundedChunk) * spriteChunk;
            int stop = (chunk & boundedChunk) != 0u ? from + spriteChunk : allSteps;
            for (int step = from; step < stop && float(step) + 0.5 <= highest; step++) {
                float center = tail.y + (float(step) + 0.5 - tail.x) * slope;
                int first = int(ceil(max(center - reach, start.y) - 0.5));
                float last = min(center + reach, start.y + float(tileSide));
                float2 pixel = float2(float(step), float(first)) + 0.5;
                if (!across) pixel = pixel.yx;
                float2 offset = pixel - line.tail;
                float x = dot(offset, along);
                float y = offset.x * along.y - offset.y * along.x;
                float2 down = across ? float2(along.y, -along.x) : float2(along.x, along.y);
                uint2 local = uint2(pixel - origin);
                uint at = local.y * tileSide + local.x;
                uint next = across ? tileSide : 1u;
                int rows = int(floor(last - 0.5)) - first + 1;
                for (int row = 0; row < rows; row++, x += down.x, y += down.y, at += next) {
                    float dx = x - clamp(x, 0.0, streak);
                    float d2 = (dx * dx + y * y) * invRadius2;
                    float inside = max(1.0 - d2, 0.0);
                    float falloff = inside * inside;
                    uint3 add = uint3(color * falloff + 0.5);
                    atomic_fetch_add_explicit(&light[at], add.r, memory_order_relaxed);
                    atomic_fetch_add_explicit(&light[tileSide * tileSide + at], add.g,
                                              memory_order_relaxed);
                    atomic_fetch_add_explicit(&light[2u * tileSide * tileSide + at], add.b,
                                              memory_order_relaxed);
                    if (drawAccents && accent > 0.0) {
                        atomic_fetch_add_explicit(&light[3u * tileSide * tileSide + at],
                                                  uint(accent * falloff + 0.5),
                                                  memory_order_relaxed);
                    }
                }
            }
        }

        // A tile's lines from its list, their light added up in `light`: three planes of a
        // tile's fixed-point counts, and a fourth, with `dark` the dark trails' darkness,
        // without it the particles' accent light (`accentOf`). A sprite's capsule is `radius`
        // round its streak.
        static void addTileLines(threadgroup atomic_uint *light, const device TileLine *lines,
                                 const device uint *list, uint from, uint end, float2 origin,
                                 uint lane, bool dark, float radius = 0.0) {
            for (uint at = from + lane; at < end; at += tileThreads) {
                uint entry = list[at];
                TileLine line = lines[entry & lineIndexMask];
                if (isSprite(line)) {
                    addTileSprite(light, line, radius, origin, entry >> chunkShift);
                    continue;
                }
                bool darkLine = dark && line.color.w < 0.0h;
                uint3 add = uint3(float3(line.color.rgb) * rasterScale + 0.5);
                uint darkness = uint(-float(line.color.w) * rasterScale + 0.5);
                uint accent = dark || !drawAccents ? 0u
                    : uint((float(add.r) + float(add.g) + float(add.b)) * (1.0 / 3.0)
                           * float(line.color.w - 1.0h) + 0.5);
                float2 span = line.head - line.tail;
                // The pixels whose centers the line passes along its longer axis, as the
                // hardware lights them, those in this tile; a still line's one pixel.
                bool across = abs(span.x) >= abs(span.y);
                float from = across ? line.tail.x : line.tail.y;
                float to = across ? line.head.x : line.head.y;
                float start = across ? origin.x : origin.y;
                int2 passed = centersPassed(line);
                int first = max(passed.x, int(start));
                int last = min(passed.y, int(start) + int(tileSide) - 1);
                if (all(span == 0.0)) {
                    first = int(floor(from));
                    last = first;
                }
                for (int step = first; step <= last; step++) {
                    float2 at = all(span == 0.0) ? line.head
                        : line.tail + span * ((float(step) + 0.5 - from) / (to - from));
                    float2 local = floor(at) - origin;
                    if (across) local.x = float(step) - origin.x;
                    else local.y = float(step) - origin.y;
                    if (any(local < 0.0) || any(local >= float(tileSide))) continue;
                    uint pixel = uint(local.y) * tileSide + uint(local.x);
                    if (darkLine) {
                        atomic_fetch_add_explicit(&light[3u * tileSide * tileSide + pixel],
                                                  darkness, memory_order_relaxed);
                        continue;
                    }
                    atomic_fetch_add_explicit(&light[pixel], add.r, memory_order_relaxed);
                    atomic_fetch_add_explicit(&light[tileSide * tileSide + pixel], add.g,
                                              memory_order_relaxed);
                    atomic_fetch_add_explicit(&light[2u * tileSide * tileSide + pixel], add.b,
                                              memory_order_relaxed);
                    if (drawAccents && accent != 0u) {
                        atomic_fetch_add_explicit(&light[3u * tileSide * tileSide + pixel],
                                                  accent, memory_order_relaxed);
                    }
                }
            }
        }

        \(LookAround.blocks)// A tile's lines added up in `light`, `planes` of fixed-point counts: the light's
        // three, and with the accents the accent light's, then the tile written to `scene`
        // once, every pixel of it, the accent light in its alpha, or 1 without the accents; and
        // its blocks' figures to `blocks`.
        template <uint planes>
        static void rasterTile(threadgroup atomic_uint *light, uint2 range,
                               const device TileLine *lines, const device uint *cursors,
                               const device uint *list, const device uint *starts,
                               texture2d<half, access::write> scene,
                               texture2d<half, access::write> blocks, uint2 tile, uint2 tiles,
                               uint lane) {
            for (uint index = lane; index < planes * tileSide * tileSide; index += tileThreads) {
                atomic_store_explicit(&light[index], 0u, memory_order_relaxed);
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            uint number = tile.y * tiles.x + tile.x;
            addTileLines(light, lines, list, starts[number], min(cursors[number], starts[number + 1u]),
                         float2(tile * tileSide), lane, false, as_type<float>(range.y));
            threadgroup_barrier(mem_flags::mem_threadgroup);
            uint2 size = uint2(scene.get_width(), scene.get_height());
            for (uint pixel = lane; pixel < tileSide * tileSide; pixel += tileThreads) {
                uint2 at = tile * tileSide + uint2(pixel % tileSide, pixel / tileSide);
                if (any(at >= size)) continue;
                float3 held = float3(
                    atomic_load_explicit(&light[pixel], memory_order_relaxed),
                    atomic_load_explicit(&light[tileSide * tileSide + pixel],
                                         memory_order_relaxed),
                    atomic_load_explicit(&light[2u * tileSide * tileSide + pixel],
                                         memory_order_relaxed));
                half accent = 1.0h;
                if (planes > 3u) {
                    accent = half(float(atomic_load_explicit(
                                      &light[3u * tileSide * tileSide + pixel],
                                      memory_order_relaxed)) * (1.0 / rasterScale));
                }
                scene.write(half4(half3(held * (1.0 / rasterScale)), accent), at);
            }
            uint across = tileSide / blockSide;
            uint2 grid = uint2(blocks.get_width(), blocks.get_height());
            for (uint index = lane; index < across * across; index += tileThreads) {
                uint2 block = uint2(index % across, index / across);
                if (any(tile * across + block >= grid)) continue;
                float4 lights;
                float4 accents = 0.0;
                for (uint near = 0; near < 4u; near++) {
                    uint2 at = blockPoint(block, near, size - 1u - tile * tileSide);
                    uint pixel = at.y * tileSide + at.x;
                    uint brightest = 0u;
                    for (uint plane = 0; plane < 3u; plane++) {
                        brightest = max(brightest, atomic_load_explicit(
                            &light[plane * tileSide * tileSide + pixel], memory_order_relaxed));
                    }
                    lights[near] = float(brightest) * (1.0 / rasterScale);
                    if (planes > 3u) {
                        accents[near] = float(atomic_load_explicit(
                            &light[3u * tileSide * tileSide + pixel], memory_order_relaxed))
                            * (1.0 / rasterScale);
                    }
                }
                blocks.write(half4(blockFigures(lights, accents), 0.0h, 0.0h),
                             tile * across + block);
            }
        }

        // One threadgroup a tile, its light in threadgroup memory: three planes, or with the
        // accents four, the fourth's 4 KB only in the accents' library.
        constant uint tilePlanes = drawAccents ? 4u : 3u;
        kernel void tileRaster(constant uint2 &range [[buffer(3)]],
                               const device TileLine *lines [[buffer(6)]],
                               const device uint *cursors [[buffer(7)]],
                               const device uint *list [[buffer(8)]],
                               const device uint *starts [[buffer(10)]],
                               texture2d<half, access::write> scene [[texture(0)]],
                               texture2d<half, access::write> blocks [[texture(1)]],
                               uint2 tile [[threadgroup_position_in_grid]],
                               uint2 tiles [[threadgroups_per_grid]],
                               uint lane [[thread_index_in_threadgroup]]) {
            threadgroup atomic_uint light[tilePlanes * tileSide * tileSide];
            rasterTile<tilePlanes>(light, range, lines, cursors, list, starts, scene, blocks, tile,
                                   tiles, lane);
        }

        \(LookAround.source)        // A number in [0, 1) from a pixel and the time, to round a faded count up or down by
        // chance: the count keeps its fraction on average, so a faint trail decays as the
        // exponential it is, where truncating takes a count off a frame however small.
        static float dither(uint pixel, float seconds) {
            uint h = pixel * 747796405u + as_type<uint>(seconds) * 2891336453u + 1u;
            h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u;
            h = (h >> 22u) ^ h;
            return float(h >> 8u) * (1.0 / 16777216.0);
        }

        // One threadgroup a tile of the slow trails' counts, four planes the size of the
        // scene that hold the trails from frame to frame, the light's three and the dark
        // trails' darkness: the tile's counts faded by u.fadeKeep, a channel's own, its new
        // segments added, and written back for the last pass to read. `bare` has a bit a plane
        // for each tile, set while the plane holds nothing there: such a plane isn't read, nor
        // written where it stays at 0, and a tile bare in all of them with no new segment is
        // left as it is, which is what fading it would give (ADR 0530).
        kernel void trailRaster(const device TileLine *lines [[buffer(6)]],
                                const device uint *cursors [[buffer(7)]],
                                const device uint *list [[buffer(8)]],
                                 const device uint *starts [[buffer(10)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                device uint *trails [[buffer(14)]],
                                device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                                uint2 tile [[threadgroup_position_in_grid]],
                                uint2 tiles [[threadgroups_per_grid]],
                                uint lane [[thread_index_in_threadgroup]]) {
            threadgroup atomic_uint light[trailPlanes * tileSide * tileSide];
            threadgroup atomic_uint filled;
            uint number = tile.y * tiles.x + tile.x;
            uint from = starts[number];
            uint end = min(cursors[number], starts[number + 1u]);
            uint empty = bare[number];
            if (empty == barePlanes && from >= end) return;
            if (lane == 0u) atomic_store_explicit(&filled, 0u, memory_order_relaxed);
            uint2 size = uint2(u.view.xy);
            uint plane = size.x * size.y;
            for (uint index = lane; index < trailPlanes * tileSide * tileSide;
                 index += tileThreads) {
                uint pixel = index % (tileSide * tileSide);
                uint2 at = tile * tileSide + uint2(pixel % tileSide, pixel / tileSide);
                uint held = 0u;
                uint layer = index / (tileSide * tileSide);
                if (all(at < size) && ((empty >> layer) & 1u) == 0u) {
                    uint place = layer * plane + at.y * size.x + at.x;
                    held = uint(float(trails[place]) * u.fadeKeep[layer]
                                + dither(place, u.motion.w));
                }
                atomic_store_explicit(&light[index], held, memory_order_relaxed);
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            addTileLines(light, lines, list, from, end, float2(tile * tileSide), lane, true);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            uint lit = 0u;
            for (uint index = lane; index < trailPlanes * tileSide * tileSide;
                 index += tileThreads) {
                uint pixel = index % (tileSide * tileSide);
                uint2 at = tile * tileSide + uint2(pixel % tileSide, pixel / tileSide);
                if (any(at >= size)) continue;
                uint layer = index / (tileSide * tileSide);
                uint held = atomic_load_explicit(&light[index], memory_order_relaxed);
                if (held != 0u) lit |= 1u << layer;
                else if (((empty >> layer) & 1u) != 0u) continue;
                trails[layer * plane + at.y * size.x + at.x] = held;
            }
            if (lit != 0u) atomic_fetch_or_explicit(&filled, lit, memory_order_relaxed);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (lane == 0u) {
                bare[number] = barePlanes & ~atomic_load_explicit(&filled, memory_order_relaxed);
            }
        }
        """
}
