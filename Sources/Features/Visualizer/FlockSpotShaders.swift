/// A big flock's sprites drawn as spots (ADR 0565), parts of the tiles' source
/// (`FlockShaders.tiles`).
extension FlockShaders {
    /// Where a sprite's streak runs in a tile, which the pass that lists it and the one that adds it
    /// up both work out.
    static let spotRuns = """
        // The side of a tile's sums of spots, a pixel past the tile, which their kernel reads.
        constant uint spotSide = tileSide + 2u;
        // The slope past which a long streak lights the nearest row of every column: every other
        // column's gaps would show there.
        constant float steepSpot = 0.5;

        // Whether a tile of nothing but sprites, or but lines, adds them up packed
        // (`tilePackedSpots`, `tilePackedLines`): not with more than `most`, so many that a count of
        // 16 bits is too coarse for each, or with any in the spill.
        static bool packsTile(uint count, uint room, uint most) {
            return count <= min(room, most);
        }

        // A sprite's capsule as `addTileSpot` takes it, `radius` round its streak: its ends run
        // on by what the capsule does past them, and its light is what each pixel along its
        // longer axis gets. A still one is short, but never a point, which has no such light.
        static TileLine spotLine(TileLine line, float radius) {
            float2 span = line.head - line.tail;
            float streak = length(span);
            float more = 0.465 * radius * (1.0 - exp(-1.1 * streak));
            float2 past = streak > 0.04 ? span * (more / streak) : float2(0.02, 0.0);
            line.tail -= past;
            line.head += past;
            span = abs(line.head - line.tail);
            // The capsule's area, which its light was divided by.
            float area = streak * 16.0 * radius / 15.0 + 1.0471976 * radius * radius;
            line.color.rgb = half3(float3(line.color.rgb) * (area / max(span.x, span.y)));
            return line;
        }

        // A spot's streak as `addTileSpot` steps it, from a tile's corner: its ends along its
        // longer axis, the first the lower, how it slopes, and the columns a step takes.
        struct SpotRun {
            float2 a;
            float2 b;
            float slope;
            int stride;
            bool across;
        };

        static SpotRun spotRun(TileLine line, float longStreak) {
            SpotRun run;
            float2 span = line.head - line.tail;
            run.across = abs(span.x) >= abs(span.y);
            float2 a = line.tail + 0.5;
            float2 b = line.head + 0.5;
            if (!run.across) { a = a.yx; b = b.yx; }
            run.a = b.x < a.x ? b : a;
            run.b = b.x < a.x ? a : b;
            span = run.b - run.a;
            run.stride = span.x >= longStreak ? 2 : 1;
            run.slope = span.y / max(span.x, 0.03);
            return run;
        }

        // The columns of a tile's sums that `run` lights, the first and the one past the last:
        // those where a row it lies between is in them.
        static int2 spotColumns(SpotRun run) {
            float rows = float(spotSide);
            if (max(run.a.y, run.b.y) < -1.0 || min(run.a.y, run.b.y) >= rows) return int2(0);
            float from = run.a.x;
            float to = run.b.x;
            if (abs(run.slope) > 1e-3) {
                float2 ends = run.a.x + (float2(-1.0, rows) - run.a.y) / run.slope;
                from = max(from, min(ends.x, ends.y));
                to = min(to, max(ends.x, ends.y));
            }
            // A step's two columns are the same two in every tile.
            int first = max(int(floor(from)) + 1 - run.stride, 0) & ~(run.stride - 1);
            return int2(first, min(int(floor(to)) + 1 + run.stride, int(spotSide)));
        }

        // The entries a spot takes in the tile at `origin`, one a chunk of `spriteChunk` steps;
        // none where its span covers the tile but it passes by.
        static uint spotEntries(TileLine line, float2 origin, float longStreak) {
            line.tail -= origin;
            line.head -= origin;
            SpotRun run = spotRun(line, longStreak);
            int2 columns = spotColumns(run);
            int chunk = spriteChunk * run.stride;
            return uint(max(columns.y - columns.x + chunk - 1, 0) / chunk);
        }

        """

    static let spots = """
        // A big flock's sprites, by the light of each spread over the pixels its streak passes and
        // the tile's sum then spread by one small kernel, in place of every pixel of every capsule
        // (ADR 0565). Kept a pixel past the tile, which that kernel reads.
        // What each pixel gives itself, those beside it and those at its corners: with the spread
        // of `addTileSpot`, the falloff of a capsule `LineTiles.spotRadius` round, within a tenth.
        constant float3 spotKernel = float3(0.2214, 0.1370, 0.0576);

        // The integral up to `x` of a pixel's share of light a distance `x` off its center.
        static float2 spotShare(float2 x) {
            float2 t = clamp(x, -1.0, 1.0);
            return 0.5 + t - 0.5 * t * abs(t);
        }

        // `color` added to the pixel `at` of a tile's sums, a count a channel and a plane a
        // channel, or `packed` two channels to a plane, the later in the upper half.
        template <bool packed>
        static void addSpotPixel(threadgroup atomic_uint *light, bool across, int2 at,
                                 float4 color, float rounding) {
            if (any(at < 0) || any(at >= int(spotSide))) return;
            uint pixel = across ? uint(at.y) * spotSide + uint(at.x)
                                : uint(at.x) * spotSide + uint(at.y);
            uint4 add = uint4(color + rounding);
            if (packed) {
                atomic_fetch_add_explicit(&light[pixel], add.r | (add.g << 16u),
                                          memory_order_relaxed);
                atomic_fetch_add_explicit(&light[spotSide * spotSide + pixel],
                                          add.b | (add.a << 16u), memory_order_relaxed);
                return;
            }
            atomic_fetch_add_explicit(&light[pixel], add.r, memory_order_relaxed);
            atomic_fetch_add_explicit(&light[spotSide * spotSide + pixel], add.g,
                                      memory_order_relaxed);
            atomic_fetch_add_explicit(&light[2u * spotSide * spotSide + pixel], add.b,
                                      memory_order_relaxed);
            if (drawAccents && add.a > 0u) {
                atomic_fetch_add_explicit(&light[3u * spotSide * spotSide + pixel], add.a,
                                          memory_order_relaxed);
            }
        }

        // A sprite's light into `light`, a pixel past the tile on each side: along its streak's
        // longer axis each column takes its share, split between the two rows its streak runs
        // between. A streak of `longStreak` pixels takes two columns a step (`SpotRun`): a shallow
        // one lights every other column twice as much, which the kernel evens out, a steep one
        // every column, on the row nearest. `chunk` is the entry's chunk, as `addTileSprite`
        // takes it, counted from the first column that reaches the tile's rows. A count of
        // light is `scale`; no pixel gets more than twice the line's own light.
        template <bool packed>
        static void addTileSpot(threadgroup atomic_uint *light, TileLine line, uint chunk,
                                float longStreak, float scale, float rounding = 0.5) {
            SpotRun run = spotRun(line, longStreak);
            int2 columns = spotColumns(run);
            bool split = run.stride == 1 || abs(run.slope) <= steepSpot;
            // The tent a column's share is taken over is as wide as the columns lie apart.
            float narrow = split && run.stride == 2 ? 0.5 : 1.0;
            float4 color = float4(float3(line.color.rgb), 0.0) * (scale / narrow);
            color.w = drawAccents ? (color.r + color.g + color.b) * (1.0 / 3.0)
                * float(line.color.w - spriteAlpha) : 0.0;
            int from = columns.x + int(chunk & ~boundedChunk) * spriteChunk * run.stride;
            int stop = (chunk & boundedChunk) != 0u
                ? min(from + spriteChunk * run.stride, columns.y) : columns.y;
            for (int step = from; step < stop; step += run.stride) {
                float2 x = float2(float(step), float(split ? step : step + 1));
                float2 y = run.a.y + run.slope * (clamp(x, run.a.x, run.b.x) - run.a.x);
                float2 row = floor(split ? y : y + 0.5);
                float2 share = spotShare((run.b.x - x) * narrow)
                    - spotShare((run.a.x - x) * narrow);
                if (split) {
                    row.y += 1.0;
                    float below = y.x - row.x;
                    share *= float2(1.0 - below, below);
                }
                addSpotPixel<packed>(light, run.across, int2(step, int(row.x)), color * share.x,
                                     rounding);
                addSpotPixel<packed>(light, run.across,
                                     int2(split ? step : step + 1, int(row.y)), color * share.y,
                                     rounding);
            }
        }

        // The entries of tile `number` that are sprites, spread as spots, or those that are lines.
        static void addTileKind(threadgroup atomic_uint *light, const device TileEntry *list,
                                const device uint *starts, const device SpilledEntry *spilled,
                                uint spills, uint number, uint count, uint lane, float radius,
                                float longStreak, bool sprites) {
            uint from = starts[number];
            uint room = starts[number + 1u] - from;
            uint listed = min(count, room);
            uint most = count > room ? spills : 0u;
            for (uint at = lane; at < listed + most; at += tileThreads) {
                TileEntry entry;
                if (at < listed) entry = list[from + at];
                else {
                    if (spilled[at - listed].tile != number) continue;
                    entry = spilled[at - listed].entry;
                }
                TileLine line = lineOf(entry);
                if (isSprite(line) != sprites) continue;
                if (sprites) {
                    addTileSpot<false>(light, line, chunkOf(entry), longStreak, rasterScale);
                } else addEntry(light, entry, false, radius);
            }
        }

        // A tile with sprites among its lines, `tileRaster` for a big flock; or with nothing else,
        // where `tilePackedSpots` leaves it.
        kernel void tileSpots(constant uint2 &range [[buffer(3)]],
                              const device SpilledEntry *spilled [[buffer(6)]],
                              const device uint *counts [[buffer(7)]],
                              const device TileEntry *list [[buffer(8)]],
                              constant uint &spillRoom [[buffer(9)]],
                              const device uint *starts [[buffer(10)]],
                              constant uint &tileCount [[buffer(11)]],
                              constant uint &lineCount [[buffer(13)]],
                              constant float &longStreak [[buffer(\(LineTiles.longStreakIndex))]],
                              device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                              texture2d<half, access::write> scene [[texture(0)]],
                              texture2d<half, access::write> blocks [[texture(1)]],
                              uint2 tile [[threadgroup_position_in_grid]],
                              uint2 tiles [[threadgroups_per_grid]],
                              uint lane [[thread_index_in_threadgroup]]) {
            threadgroup atomic_uint light[tilePlanes * spotSide * spotSide];
            uint number = tile.y * tiles.x + tile.x;
            uint count = counts[number];
            if (count == 0u && (bare[number] & darkTile) != 0u) return;
            if (range.x >= lineCount && packsTile(count, starts[number + 1u] - starts[number],
                                                  \(LineTiles.mostPacked)u)) {
                return;
            }
            for (uint index = lane; index < tilePlanes * spotSide * spotSide;
                 index += tileThreads) {
                atomic_store_explicit(&light[index], 0u, memory_order_relaxed);
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (lane == 0u) bare[number] = count == 0u ? darkTile : 0u;
            uint spills = min(counts[tileCount + 1u], spillRoom);
            float radius = as_type<float>(range.y);
            addTileKind(light, list, starts, spilled, spills, number, count, lane, radius,
                        longStreak, true);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            // Each thread spreads four pixels' light, then puts them where `writeTile` reads them.
            uint spread[tilePlanes][4];
            uint2 corner = 2u * uint2(lane % (tileSide / 2u), lane / (tileSide / 2u));
            for (uint plane = 0; plane < tilePlanes; plane++) {
                float near[4][4];
                for (uint y = 0; y < 4u; y++) {
                    for (uint x = 0; x < 4u; x++) {
                        near[y][x] = float(atomic_load_explicit(
                            &light[(plane * spotSide + corner.y + y) * spotSide + corner.x + x],
                            memory_order_relaxed));
                    }
                }
                for (uint each = 0; each < 4u; each++) {
                    uint x = 1u + (each & 1u);
                    uint y = 1u + (each >> 1u);
                    float beside = near[y - 1u][x] + near[y + 1u][x] + near[y][x - 1u]
                        + near[y][x + 1u];
                    float corners = near[y - 1u][x - 1u] + near[y - 1u][x + 1u]
                        + near[y + 1u][x - 1u] + near[y + 1u][x + 1u];
                    spread[plane][each] = uint(
                        dot(spotKernel, float3(near[y][x], beside, corners)) + 0.5);
                }
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            for (uint plane = 0; plane < tilePlanes; plane++) {
                for (uint each = 0; each < 4u; each++) {
                    uint2 at = corner + uint2(each & 1u, each >> 1u);
                    atomic_store_explicit(
                        &light[(plane * tileSide + at.y) * tileSide + at.x], spread[plane][each],
                        memory_order_relaxed);
                }
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (range.x < lineCount) {
                addTileKind(light, list, starts, spilled, spills, number, count, lane, radius,
                            longStreak, false);
                threadgroup_barrier(mem_flags::mem_threadgroup);
            }
            writeTile<tilePlanes>(light, scene, blocks, tile, lane);
        }

        // A tile of sprites alone, as `tileSpots` draws it in half the threadgroup memory or less,
        // so a core works on twice the tiles at once: each pixel's four channels are 16 bits each,
        // in units its sprites' lights together can't overflow.
        kernel void tilePackedSpots(const device uint *counts [[buffer(7)]],
                                    const device TileEntry *list [[buffer(8)]],
                                    const device uint *starts [[buffer(10)]],
                                    constant float &longStreak [[buffer(\(LineTiles.longStreakIndex))]],
                                    device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                                    texture2d<half, access::write> scene [[texture(0)]],
                                    texture2d<half, access::write> blocks [[texture(1)]],
                                    uint2 tile [[threadgroup_position_in_grid]],
                                    uint2 tiles [[threadgroups_per_grid]],
                                    uint group [[simdgroup_index_in_threadgroup]],
                                    uint simdLane [[thread_index_in_simdgroup]]) {
            constexpr uint groups = tileThreads / 32u;
            threadgroup atomic_uint light[2u * spotSide * spotSide];
            threadgroup float sums[groups];
            uint lane = group * 32u + simdLane;
            uint number = tile.y * tiles.x + tile.x;
            uint count = counts[number];
            uint from = starts[number];
            if (!packsTile(count, starts[number + 1u] - from, \(LineTiles.mostPacked)u)) return;
            if (count == 0u && (bare[number] & darkTile) != 0u) return;
            for (uint index = lane; index < 2u * spotSide * spotSide; index += tileThreads) {
                atomic_store_explicit(&light[index], 0u, memory_order_relaxed);
            }
            float sum = 0.0;
            for (uint at = lane; at < count; at += tileThreads) {
                half3 color = list[from + at].color.rgb;
                sum += float(max(color.r, max(color.g, color.b)));
            }
            sum = simd_sum(sum);
            if (simdLane == 0u) sums[group] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (lane == 0u) bare[number] = count == 0u ? darkTile : 0u;
            float whole = 0.0;
            for (uint each = 0; each < groups; each++) whole += sums[each];
            // An entry lights a pixel once, with at most twice its light, rounded up by under 1.
            float scale = (65000.0 - float(count)) / max(2.0 * whole, 1e-6);
            for (uint at = lane; at < count; at += tileThreads) {
                TileEntry entry = list[from + at];
                // Each rounds up from a place of its own, spread evenly: sprites alike, rounded
                // alike, would all lose the same light.
                addTileSpot<true>(light, lineOf(entry), chunkOf(entry), longStreak, scale,
                                  fract(float(at) * 0.618034));
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            // Each thread spreads and writes four pixels.
            half4 spread[4];
            uint2 corner = 2u * uint2(lane % (tileSide / 2u), lane / (tileSide / 2u));
            float3 kernelOf = spotKernel / scale;
            // A plane at a time: all four channels' neighbors at once don't fit the registers.
            for (uint plane = 0; plane < 2u; plane++) {
                float2 near[4][4];
                for (uint y = 0; y < 4u; y++) {
                    for (uint x = 0; x < 4u; x++) {
                        uint held = atomic_load_explicit(
                            &light[(plane * spotSide + corner.y + y) * spotSide + corner.x + x],
                            memory_order_relaxed);
                        near[y][x] = float2(uint2(held & 65535u, held >> 16u));
                    }
                }
                for (uint each = 0; each < 4u; each++) {
                    uint x = 1u + (each & 1u);
                    uint y = 1u + (each >> 1u);
                    float2 beside = near[y - 1u][x] + near[y + 1u][x] + near[y][x - 1u]
                        + near[y][x + 1u];
                    float2 corners = near[y - 1u][x - 1u] + near[y - 1u][x + 1u]
                        + near[y + 1u][x - 1u] + near[y + 1u][x + 1u];
                    half2 sum = half2(kernelOf.x * near[y][x] + kernelOf.y * beside
                                      + kernelOf.z * corners);
                    if (plane == 0u) spread[each].rg = sum;
                    else spread[each].ba = sum;
                }
            }
            uint2 size = uint2(scene.get_width(), scene.get_height());
            uint2 block = corner / blockSide;
            float4 lights = 0.0;
            float4 accents = 0.0;
            for (uint each = 0; each < 4u; each++) {
                if (!drawAccents) spread[each].a = 1.0h;
                uint2 at = corner + uint2(each & 1u, each >> 1u);
                uint2 whole = tile * tileSide + at;
                if (all(whole < size)) scene.write(spread[each], whole);
                for (uint near = 0; near < 4u; near++) {
                    if (any(at != blockPoint(block, near, size - 1u - tile * tileSide))) continue;
                    half3 color = spread[each].rgb;
                    lights[near] = float(max(color.r, max(color.g, color.b)));
                    if (drawAccents) accents[near] = float(spread[each].a);
                }
            }
            // A block's four threads, two by two of the SIMD group's sixteen by two, each have
            // some of its points.
            static_assert(blockSide == 4u && tileSide == 32u, "a block isn't four threads");
            lights += simd_shuffle(lights, ushort(simdLane ^ 1u));
            lights += simd_shuffle(lights, ushort(simdLane ^ 16u));
            accents += simd_shuffle(accents, ushort(simdLane ^ 1u));
            accents += simd_shuffle(accents, ushort(simdLane ^ 16u));
            uint2 place = tile * (tileSide / blockSide) + block;
            if (all(corner % blockSide == 0u)
                && all(place < uint2(blocks.get_width(), blocks.get_height()))) {
                blocks.write(half4(blockFigures(lights, accents), 0.0h, 0.0h), place);
            }
        }

        """
}
