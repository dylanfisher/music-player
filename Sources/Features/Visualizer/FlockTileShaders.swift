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
        constant uint tileMargin = \(LineTiles.margin);
        // An entry's chunk, for a sprite: its number in the tile, flagged `boundedChunk` when a
        // later chunk of the line follows there. With no number and no flag, the whole line.
        constant uint boundedChunk = 4u;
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

        // A line that lists nothing.
        static TileLine noLine() {
            TileLine line;
            line.color = half4(0.0h);
            line.head = float2(-1.0);
            line.tail = float2(-1.0);
            return line;
        }

        // A line in a tile's list: its ends from the tile's corner in `endSteps`ths of a pixel, 15
        // bits a coordinate, a sprite's chunk in the bits left over, and its light. The steps
        // are the same in every tile a line crosses, so its pixels meet at their borders. No
        // line in a tile's list has an end `endReach` pixels before the tile.
        struct TileEntry {
            uint2 ends;
            half4 color;
        };
        // An entry its tile's room didn't hold, and the tile.
        struct SpilledEntry {
            TileEntry entry;
            uint tile;
        };
        constant float endSteps = 128.0;
        constant int endReach = 96;

        static float2 stepped(float2 end) { return rint(end * endSteps) * (1.0 / endSteps); }

        static uint2 packedEnds(TileLine line, int2 origin, uint chunk) {
            int2 corner = (endReach - origin) * int(endSteps);
            uint2 tail = uint2(clamp(int2(rint(line.tail * endSteps)) + corner, 0, 32767));
            uint2 head = uint2(clamp(int2(rint(line.head * endSteps)) + corner, 0, 32767));
            return uint2(tail.x | (tail.y << 15u) | (chunk << 30u),
                         head.x | (head.y << 15u) | ((chunk >> 2u) << 30u));
        }

        // An entry's line, its ends from its tile's corner.
        static TileLine lineOf(TileEntry entry) {
            TileLine line;
            float2 tail = float2(entry.ends.x & 32767u, (entry.ends.x >> 15u) & 32767u);
            float2 head = float2(entry.ends.y & 32767u, (entry.ends.y >> 15u) & 32767u);
            line.tail = tail * (1.0 / endSteps) - float(endReach);
            line.head = head * (1.0 / endSteps) - float(endReach);
            line.color = entry.color;
            return line;
        }

        \(FlockShaders.shortLines)static uint chunkOf(TileEntry entry) {
            return (entry.ends.x >> 30u) | ((entry.ends.y >> 30u) << 2u);
        }

        constant half spriteAlpha = 2.0h;

        static bool isSprite(TileLine line) { return line.color.w >= spriteAlpha; }

        // How far past a spot's ends the pixels it lights and those its kernel reads lie.
        constant float spotReach = 2.5;

        // How far past its ends a line's pixels reach: a sprite's radius, from `range`'s
        // second, as the bits of a float, or a spot's spread (`addTileSpot`).
        static float linePad(TileLine line, uint2 range, float longStreak) {
            if (longStreak > 0.0) return isSprite(line) ? spotReach : 0.0;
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

        \(FlockShaders.spotRuns)// The entries a line takes in the tile at `origin`: one, or for a sprite one a chunk
        // of `spriteChunk` steps along its streak's longer axis, as `addTileSprite` steps it,
        // so the lanes that take a tile's entries draw about as many pixels each. However
        // many it gives, the chunks listed cover the capsule: the last runs to its end. With
        // `longStreak`, a spot's (`spotEntries`).
        static uint lineEntries(TileLine line, float pad, float2 origin, float longStreak) {
            if (!isSprite(line)) return 1u;
            if (longStreak > 0.0) return spotEntries(line, origin, longStreak);
            float2 span = line.head - line.tail;
            bool across = abs(span.x) >= abs(span.y);
            float start = across ? origin.x : origin.y;
            float lowest = max(min(line.tail, line.head)[across ? 0 : 1] - pad, start);
            float highest = min(max(line.tail, line.head)[across ? 0 : 1] + pad,
                                start + float(tileSide));
            int steps = int(floor(highest - 0.5)) - int(ceil(lowest - 0.5));
            return uint(max(steps, 0) / spriteChunk + 1);
        }

        // Lists `line`'s `entries` in `tile` from its `slot`th on; those past the tile's room go to
        // the frame's spill, counted past the tiles' counts.
        static void listLine(TileLine line, uint tile, uint slot, uint entries,
                             device atomic_uint *counts, const device uint *starts,
                             device TileEntry *list, device SpilledEntry *spilled,
                             uint tileCount, uint spillRoom, constant FlockUniforms &u,
                             bool isShort) {
            uint across = tilesOf(u).x;
            int2 origin = int2(uint2(tile % across, tile / across) * tileSide);
            uint from = starts[tile];
            uint room = starts[tile + 1u] - from;
            if (isShort && slot < room) {
                reinterpret_cast<device uint2 *>(list)[from + slot] = shortEntry(line, origin);
                return;
            }
            for (uint chunk = 0u; chunk < entries; chunk++) {
                TileEntry entry;
                entry.ends = packedEnds(line, origin,
                                        chunk | (chunk + 1u < entries ? boundedChunk : 0u));
                entry.color = line.color;
                if (slot + chunk < room) {
                    list[from + slot + chunk] = entry;
                    continue;
                }
                uint at = atomic_fetch_add_explicit(&counts[tileCount], 1u, memory_order_relaxed);
                if (at < spillRoom) {
                    spilled[at].entry = entry;
                    spilled[at].tile = tile;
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

        // Lists `line`, where `drawn`, in every tile it can fall in. The lanes of a run in one
        // tile take their places there at once, by its last. With `isShort` the entries are `shortEntry`'s.
        static void placeLine(TileLine line, bool drawn, float pad, ushort lane,
                              device atomic_uint *counts, const device uint *starts,
                              device TileEntry *list, device SpilledEntry *spilled,
                              uint tileCount, uint spillRoom,
                              constant FlockUniforms &u, float longStreak = 0.0,
                              bool isShort = false) {
            uint2 tiles = tilesOf(u);
            uint one = oneTile(line, drawn, pad, u);
            TileRun run = tileRun(one, lane);
            uint entries = run.tile != noTile
                ? lineEntries(line, pad, runOrigin(run, u), longStreak) : 0u;
            uint before = simd_prefix_exclusive_sum(entries);
            uint runBefore = simd_shuffle(before, ushort(run.first));
            uint base = 0u;
            if (run.tile != noTile && lane == run.last) {
                base = atomic_fetch_add_explicit(&counts[run.tile], before + entries - runBefore,
                                                 memory_order_relaxed);
            }
            base = simd_shuffle(base, ushort(run.last));
            if (run.tile != noTile) {
                listLine(line, run.tile, base + before - runBefore, entries, counts, starts, list,
                         spilled, tileCount, spillRoom, u, isShort);
                return;
            }
            if (!drawn) return;
            int4 span = tileSpan(line, tiles, pad);
            for (int y = span.y; y <= span.w; y++) {
                for (int x = span.x; x <= span.z; x++) {
                    uint tile = uint(y) * tiles.x + uint(x);
                    int2 lit;
                    if (isShort && !pixelsIn(line, int2(x, y) * int(tileSide), lit)) continue;
                    uint chunks = lineEntries(line, pad, float2(int2(x, y) * int(tileSide)),
                                              longStreak);
                    if (chunks == 0u) continue;
                    uint slot = atomic_fetch_add_explicit(&counts[tile], chunks,
                                                          memory_order_relaxed);
                    listLine(line, tile, slot, chunks, counts, starts, list, spilled, tileCount,
                             spillRoom, u, isShort);
                }
            }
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
        static TileLine spriteLine(float4 stored, float4 velocity, float4 before, half4 light,
                                   float radius, constant FlockUniforms &u) {
            TileLine line = noLine();
            float3 back = streakTail(stored.xyz, velocity, before, speedTrail(before, u), u);
            float4 head = u.viewProjection * float4(stored.xyz, 1.0);
            float4 tail = u.viewProjection * float4(back, 1.0);
            if (head.w < nearW || tail.w < nearW || all(light.rgb == 0.0h)) return line;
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
            line.color = half4(half3(float3(light.rgb) * (u.look.x * stillLight(before, u) / area)),
                               spriteAlpha + half(accentShare(light.a, u)));
            // The quad's clip space has y up; the scene's rows run down.
            line.head = float2(headPixel.x, u.view.y - headPixel.y);
            line.tail = float2(tailPixel.x, u.view.y - tailPixel.y);
            return line;
        }

        // A particle's line into `line`, a `sprite`'s capsule or its streak; false for none.
        static bool particleLine(thread TileLine &line, float4 stored, float4 velocity,
                                 float4 before, half4 light, bool sprite, uint2 range,
                                 constant FlockUniforms &u) {
            if (sprite) {
                line = spriteLine(stored, velocity, before, light, as_type<float>(range.y), u);
                return isSprite(line);
            }
            Streak streak = streakOf(stored, velocity, before, light, u);
            if (!streak.drawn || all(streak.color == 0.0h)) return false;
            line.head = stepped(scenePixel(streak.head, u));
            line.tail = streak.still ? line.head : stepped(scenePixel(streak.tail, u));
            // A short line that passes no pixel's center lights its head's pixel, as the
            // hardware's does.
            int2 passed = centersPassed(line);
            if (passed.y < passed.x) line.tail = line.head;
            line.color = half4(streak.color, half(1.0 + accentShare(light.a, u)));
            return true;
        }

        \(LineTurns.source)// Works out each particle's line, as `drawVertex` draws it, and lists it in every tile it
        // can fall in, in the room the last frame's counts gave the tile (`tileScan`). The
        // particles are taken in the order they lie in, which the sums don't depend on; those
        // whose identity is under `range`'s first, the sprites', are their capsules,
        // `spriteLine`'s, whose radius is `range`'s second.
        kernel void tileLines(const device float4 *positions [[buffer(0)]],
                              const device float4 *velocities [[buffer(1)]],
                              constant FlockUniforms &u [[buffer(2)]],
                              constant uint2 &range [[buffer(3)]],
                              const device float4 *previous [[buffer(4)]],
                              const device half4 *lights [[buffer(5)]],
                              device SpilledEntry *spilled [[buffer(6)]],
                              device atomic_uint *counts [[buffer(7)]],
                              device TileEntry *list [[buffer(8)]],
                              constant uint &spillRoom [[buffer(9)]],
                              const device uint *starts [[buffer(10)]],
                              constant uint &tileCount [[buffer(11)]],
                              constant uint &lineCount [[buffer(13)]],
                              constant float &longStreak [[buffer(\(LineTiles.longStreakIndex))]],
                              constant uint &turn [[buffer(\(LineTurns.index))]],
                              const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                              uint index [[thread_position_in_grid]],
                              ushort lane [[thread_index_in_simdgroup]]) {
            uint id = index;
            TileLine line = noLine();
            bool drawn = false;
            if (index < lineCount && drawnAnew(id, turn)) {
                bool sprite = range.x != 0u && identities[id] < range.x;
                // Read only by the streaks along it: 32 MB a frame at 2M particles.
                float4 velocity = 0.0;
                if (sprite || u.draw.x < 0.5 || u.densityDrag.w != 0.0 || u.roam[0].w != 0.0) velocity = velocities[id];
                drawn = particleLine(line, positions[id], velocity, previous[id], lights[id],
                                     sprite, range, u);
            }
            if (!simd_any(drawn)) return;
            if (longStreak > 0.0 && isSprite(line)) {
                line = spotLine(line, as_type<float>(range.y));
            }
            placeLine(line, drawn, linePad(line, range, longStreak), lane, counts, starts, list,
                      spilled, tileCount, spillRoom, u, longStreak, range.x == 0u);
        }

        \(CarriedFlock.tiles)// A slow trail's segment, as `trailVertex` draws it, from where the particle was last
        // frame, or over the seconds `u.dense.z` before it too as it was going, no longer than
        // a streak: `trailLight`'s light spread over the pixels it passes, or on its head's
        // pixel, as a still line, when it passes none. `range` is the trailing
        // share: its first identity and count, taken in the order the particles lie in, which
        // the sums don't depend on. A dark one (ADR 0252) carries its darkness as a negative
        // alpha, which the tiles add into the fourth plane.
        kernel void trailLines(const device float4 *positions [[buffer(0)]],
                               const device float4 *velocities [[buffer(1)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant uint2 &range [[buffer(3)]],
                               const device float4 *previous [[buffer(4)]],
                               const device half4 *lights [[buffer(5)]],
                               device SpilledEntry *spilled [[buffer(6)]],
                               device atomic_uint *counts [[buffer(7)]],
                               device TileEntry *list [[buffer(8)]],
                               constant uint &spillRoom [[buffer(9)]],
                               const device uint *starts [[buffer(10)]],
                               constant uint &tileCount [[buffer(11)]],
                               constant uint &lineCount [[buffer(13)]],
                               const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                               constant FlockUniforms &steered [[buffer(\(CarriedFlock.steeredIndex))]],
                               constant float2 &behind [[buffer(\(CarriedFlock.behindIndex.lines))]],
                               uint index [[thread_position_in_grid]],
                               ushort lane [[thread_index_in_simdgroup]]) {
            uint id = index;
            uint drawn = uint(u.grid.w);
            TileLine line = noLine();
            if (index < lineCount && (identities[id] + drawn - range.x) % drawn < range.y) {
                float4 stored = positions[id];
                float3 moving = velocities[id].xyz;
                float late = secondsBehind(id, behind);
                // With no part that coasts, `previous` has where each was. The half behind, held by
                // the flock's own time, goes on by the share of its way it last went.
                float3 lies = stored.xyz;
                bool held = late > 0.0 && steered.dense.w == 0.0;
                if (held) late *= movedShare(moving, lies, previous[id].xyz, u);
                stored.xyz += moving * late;
                float speed = length(moving);
                float weight = u.trail.x * (1.0 - smoothstep(0.6 * u.trail.y, u.trail.y, speed))
                    * exp2(-u.trail.z * fract(stored.w * 6151.0))
                    // Out as a field form comes in (ADR 0276): drawn for slow particles, the trails
                    // would draw each particle the field slows as a hair.
                    * (1.0 - saturate(5.0 * u.organicD.w));
                float4 head = u.viewProjection * float4(stored.xyz, 1.0);
                float earlier = u.dense.z / max(u.motion.x - u.dense.z, 1e-6);
                float3 from = partCoasts(id, steered)
                    ? stored.xyz - moving * (steered.motion.x - steered.dense.z)
                    : held ? lies : previous[id].xyz;
                from -= earlier * (stored.xyz - from);
                float4 tail = u.viewProjection * float4(from, 1.0);
                if (weight > 1e-3 && head.w > 0.0 && tail.w > 0.0) {
                    float pixels = length(scenePixel(head, u) - scenePixel(tail, u));
                    // A segment longer than a streak is a jump, a respawn or a takeover, not a
                    // trail: it draws nothing, as in `trailVertex`.
                    if (pixels <= largestSprite) {
                        float along = easeLine(head, tail, u.motion.x * stillSpeed, u);
                        line.head = stepped(scenePixel(head, u));
                        line.tail = stepped(scenePixel(tail, u));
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
                    }
                }
            }
            placeLine(line, line.color.w != 0.0h, 0.0, lane, counts, starts, list, spilled,
                      tileCount, spillRoom, u);
        }

        // How much room past its count a tile gets: a part of its own and of the fullest beside it,
        // whose lines may cross over by the next frame.
        static uint tileSpare(uint tile, const device uint *counts, uint2 tiles) {
            uint2 at = uint2(tile % tiles.x, tile / tiles.x);
            uint beside = 0u;
            if (at.x > 0u) beside = max(beside, counts[tile - 1u]);
            if (at.x + 1u < tiles.x) beside = max(beside, counts[tile + 1u]);
            if (at.y > 0u) beside = max(beside, counts[tile - tiles.x]);
            if (at.y + 1u < tiles.y) beside = max(beside, counts[tile + tiles.x]);
            return counts[tile] / 4u + beside / 4u + tileMargin;
        }

        // The frame's counts made into where each tile's list starts in the next frame, with room
        // to spare, by one threadgroup: each thread sums a run of tiles, the runs' sums are
        // scanned, and each run written, and one more entry, the end of the last list. When they
        // are more than `capacity` the spare gives way first; past that every tile is given the
        // same share of its count, so the frame thins evenly and no tile loses its lines.
        // `total` gets the entries wanted, and with their room, which the CPU reads to size the
        // list. Where the spill overflowed, as on the first frame or a cut, the room is this
        // frame's own: `again` has the lines listed once more, in it. Its second three are the
        // groups that draw the tiles too full to be packed, none where there are none, and its last
        // those that draw the packed ones once more.
        kernel void tileScan(device uint *counts [[buffer(7)]],
                             constant uint &capacity [[buffer(12)]],
                             constant FlockUniforms &u [[buffer(2)]],
                             constant uint2 &range [[buffer(3)]],
                             constant uint &spillRoom [[buffer(9)]],
                             device uint *starts [[buffer(10)]],
                             constant uint &tileCount [[buffer(11)]],
                             constant uint &lineCount [[buffer(13)]],
                             device uint *total [[buffer(\(LineTiles.totalIndex))]],
                             device uint *again [[buffer(16)]],
                             device uint *next [[buffer(\(LineTiles.nextIndex))]],
                             uint lane [[thread_position_in_threadgroup]]) {
            uint2 tiles = tilesOf(u);
            bool redo = counts[tileCount] > spillRoom;
            uint most = range.x == 0u ? \(LineTiles.mostPackedLines)u : \(LineTiles.mostPacked)u;
            threadgroup uint sums[\(LineTiles.scanThreads)];
            threadgroup uint spares[\(LineTiles.scanThreads)];
            threadgroup atomic_uint leaves;
            if (lane == 0u) atomic_store_explicit(&leaves, 0u, memory_order_relaxed);
            bool left = redo;
            uint run = (tileCount + \(LineTiles.scanThreads)u - 1u) / \(LineTiles.scanThreads)u;
            uint first = lane * run;
            uint last = min(first + run, tileCount);
            uint sum = 0u;
            uint spare = 0u;
            for (uint tile = first; tile < last; tile++) {
                uint more = tileSpare(tile, counts, tiles);
                next[tile] = more;
                sum += counts[tile];
                spare += more;
                left = left || !packsTile(counts[tile], starts[tile + 1u] - starts[tile],
                                             most);
            }
            sums[lane] = sum;
            spares[lane] = spare;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (left) atomic_store_explicit(&leaves, 1u, memory_order_relaxed);
            scanSums(sums, lane);
            scanSums(spares, lane);
            uint whole = sums[\(LineTiles.scanThreads)u - 1u];
            uint room = spares[\(LineTiles.scanThreads)u - 1u];
            threadgroup_barrier(mem_flags::mem_threadgroup);
            // Rounded down, and a hair under, so the shares never add to more than capacity.
            float share = whole > capacity ? float(capacity) / float(whole) * 0.999999 : 1.0;
            float spared = whole >= capacity ? 0.0
                : min(float(capacity - whole) / float(room) * 0.999999, 1.0);
            bool fits = whole + room <= capacity;
            uint at = sums[lane] - sum + spares[lane] - spare;
            uint end = whole + room;
            if (!fits) {
                sum = 0u;
                for (uint tile = first; tile < last; tile++) {
                    sum += (whole > capacity ? uint(float(counts[tile]) * share) : counts[tile])
                        + uint(float(next[tile]) * spared);
                }
                sums[lane] = sum;
                threadgroup_barrier(mem_flags::mem_threadgroup);
                scanSums(sums, lane);
                at = sums[lane] - sum;
                end = sums[lane];
            }
            for (uint tile = first; tile < last; tile++) {
                uint more = fits ? next[tile] : uint(float(next[tile]) * spared);
                uint own = whole > capacity ? uint(float(counts[tile]) * share) : counts[tile];
                next[tile] = at;
                if (redo) starts[tile] = at;
                at += own + more;
            }
            threadgroup_barrier(mem_flags::mem_device);
            // Read above, they start over where the lines are listed again.
            for (uint tile = first; redo && tile < last; tile++) counts[tile] = 0u;
            if (lane == \(LineTiles.scanThreads)u - 1u) {
                next[tileCount] = end;
                if (redo) starts[tileCount] = end;
                counts[tileCount + 1u] = redo ? 0u : counts[tileCount];
                counts[tileCount] = 0u;
                total[0] = whole;
                total[1] = whole + room;
                again[0] = redo ? (lineCount + tileThreads - 1u) / tileThreads : 0u;
                again[1] = 1u;
                again[2] = 1u;
                bool any = atomic_load_explicit(&leaves, memory_order_relaxed) != 0u;
                again[3] = any ? tiles.x : 0u;
                again[4] = tiles.y;
                again[5] = 1u;
                again[6] = redo ? tiles.x : 0u;
                again[7] = tiles.y;
                again[8] = 1u;
            }
        }

        // A sprite's capsule added into a tile's `light`: each pixel whose center lies within
        // `radius` of its streak, by the falloff `spriteFragment` gives it. Column by column
        // along the streak's longer axis, only the rows the strip `radius` round the streak's
        // line crosses. Every pixel taken lies in the tile, its steps and rows cut to it, so a
        // column's rows are a step apart in `light` and along and across the streak; a pixel
        // past the radius adds 0, with no branch. In the takeover, the per-pixel branches and
        // sums cost more than the atomics (ADR 0251).
        // `chunk` is the entry's chunk (`lineEntries`): the `spriteChunk` steps it draws from the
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

        // An entry's light added up in `light`: three planes of a tile's fixed-point counts, and a
        // fourth, with `dark` the dark trails' darkness, without it the particles' accent light
        // (`accentOf`). A sprite's capsule is `radius` round its streak.
        static void addEntry(threadgroup atomic_uint *light, TileEntry entry, bool dark,
                             float radius) {
            TileLine line = lineOf(entry);
            if (isSprite(line)) {
                addTileSprite(light, line, radius, float2(0.0), chunkOf(entry));
                return;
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
            bool still = all(span == 0.0);
            float2 tail = across ? line.tail : line.tail.yx;
            float2 along = across ? span : span.yx;
            int2 passed = centersPassed(line);
            int first = still ? int(floor(tail.x)) : max(passed.x, 0);
            int last = still ? first : min(passed.y, int(tileSide) - 1);
            float slope = still ? 0.0 : along.y / along.x;
            for (int step = first; step <= last; step++) {
                float beside = floor(tail.y + (float(step) + 0.5 - tail.x) * slope);
                if (beside < 0.0 || beside >= float(tileSide) || step < 0
                    || step >= int(tileSide)) continue;
                uint pixel = across ? uint(beside) * tileSide + uint(step)
                                    : uint(step) * tileSide + uint(beside);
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

        // The `count` short entries from `from` on added up in `light` with two channels
        // to a plane, as `addSpotPixel` has them. `scale` is the counts to a light; a line's own
        // place says whether its count is rounded up, so a dim one keeps its light on average and
        // the order of the list, which changes, changes nothing. A thread takes a pixel at a time
        // and its next line once one is done: nine lines in ten light one pixel, and a SIMD
        // group's threads taken a line at a time waited for the longest of them (ADR 0590).
        static void addPackedLines(threadgroup atomic_uint *light, const device uint2 *list,
                                   uint from, uint count, uint lane, float scale) {
            uint at = lane;
            uint left = 0u;
            float2 place = 0.0;
            float2 way = 0.0;
            uint4 add = 0u;
            while (true) {
                if (left == 0u) {
                    if (at >= count) break;
                    uint2 entry = list[from + at];
                    at += tileThreads;
                    float3 color = shortLight(entry) * scale;
                    float accent = drawAccents
                        ? (color.r + color.g + color.b) * (1.0 / 3.0) * shortAccent(entry) : 0.0;
                    // Not by its accent's share, or drawing accents would change the rest.
                    uint own = (entry.x ^ (entry.y & 0xfffffu) * 31u) * 2654435761u;
                    own = (own ^ (own >> 15u)) * 2246822519u;
                    add = uint4(float4(color, accent) + float(own >> 24u) * (1.0 / 256.0));
                    left = shortPixels(entry, place, way);
                }
                uint2 pixels = uint2(place);
                uint pixel = pixels.y * tileSide + pixels.x;
                place += way;
                left--;
                atomic_fetch_add_explicit(&light[pixel], add.r | (add.g << 16u),
                                          memory_order_relaxed);
                atomic_fetch_add_explicit(&light[tileSide * tileSide + pixel],
                                          add.b | (add.a << 16u), memory_order_relaxed);
            }
        }

        // A short entry's light added up in `light`, a plane a channel, as `addEntry` adds one.
        static void addShortEntry(threadgroup atomic_uint *light, uint2 entry) {
            uint3 add = uint3(shortLight(entry) * rasterScale + 0.5);
            uint accent = drawAccents
                ? uint(float(add.r + add.g + add.b) * (1.0 / 3.0) * shortAccent(entry) + 0.5) : 0u;
            float2 place;
            float2 way;
            for (uint left = shortPixels(entry, place, way); left > 0u; left--, place += way) {
                uint2 pixels = uint2(place);
                uint pixel = pixels.y * tileSide + pixels.x;
                atomic_fetch_add_explicit(&light[pixel], add.r, memory_order_relaxed);
                atomic_fetch_add_explicit(&light[tileSide * tileSide + pixel], add.g,
                                          memory_order_relaxed);
                atomic_fetch_add_explicit(&light[2u * tileSide * tileSide + pixel], add.b,
                                          memory_order_relaxed);
                if (drawAccents && accent != 0u) {
                    atomic_fetch_add_explicit(&light[3u * tileSide * tileSide + pixel], accent,
                                              memory_order_relaxed);
                }
            }
        }

        // Tile `number`'s `count` lines added up in `light`: those its room holds, short entries
        // with `isShort`, and those of the frame's `spills` that were its, whole ones.
        static void addTileLines(threadgroup atomic_uint *light, const device TileEntry *list,
                                 const device uint *starts, const device SpilledEntry *spilled,
                                 uint spills, uint number, uint count, uint lane, bool dark,
                                 float radius = 0.0, bool isShort = false) {
            uint from = starts[number];
            uint room = starts[number + 1u] - from;
            for (uint at = lane; at < min(count, room); at += tileThreads) {
                if (isShort) {
                    addShortEntry(light, reinterpret_cast<const device uint2 *>(list)[from + at]);
                } else addEntry(light, list[from + at], dark, radius);
            }
            if (count <= room) return;
            for (uint at = lane; at < spills; at += tileThreads) {
                if (spilled[at].tile == number) addEntry(light, spilled[at].entry, dark, radius);
            }
        }

        \(LookAround.blocks)// Set in `bare` for a tile of the particles' scene that holds nothing, and where nothing
        // in or beside it does and `around` is 0 there.
        constant uint darkTile = 1u;
        constant uint darkAround = 2u;

        // The light a tile's sums hold at `pixel`, `unit` a count of it, the accent light in w, 0 of
        // none; `packed` as `addEntry` takes it.
        template <uint planes, bool packed>
        static float4 lightAt(threadgroup atomic_uint *light, uint pixel, float unit) {
            uint4 held = 0u;
            for (uint plane = 0; plane < (packed ? 2u : planes); plane++) {
                held[plane] = atomic_load_explicit(&light[plane * tileSide * tileSide + pixel],
                                                   memory_order_relaxed);
            }
            if (packed) {
                held = uint4(held.x & 65535u, held.x >> 16u, held.y & 65535u, held.y >> 16u);
            }
            return float4(held) * unit;
        }

        // A tile's sums in `light` written to `scene`, every pixel of it, and its blocks' figures to
        // `blocks`.
        template <uint planes, bool packed = false>
        static void writeTile(threadgroup atomic_uint *light,
                              texture2d<half, access::write> scene,
                              texture2d<half, access::write> blocks, uint2 tile, uint lane,
                              float unit = 1.0 / rasterScale) {
            uint2 size = uint2(scene.get_width(), scene.get_height());
            for (uint pixel = lane; pixel < tileSide * tileSide; pixel += tileThreads) {
                uint2 at = tile * tileSide + uint2(pixel % tileSide, pixel / tileSide);
                if (any(at >= size)) continue;
                half4 held = half4(lightAt<planes, packed>(light, pixel, unit));
                if (planes <= 3u) held.w = 1.0h;
                scene.write(held, at);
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
                    float4 held = lightAt<planes, packed>(light, at.y * tileSide + at.x, unit);
                    lights[near] = max(held.r, max(held.g, held.b));
                    if (planes > 3u) accents[near] = held.w;
                }
                blocks.write(half4(blockFigures(lights, accents), 0.0h, 0.0h),
                             tile * across + block);
            }
        }

        // A tile's lines added up in `light`, `planes` of fixed-point counts: the light's
        // three, and with the accents the accent light's, then the tile written to `scene`
        // once, every pixel of it, the accent light in its alpha, or 1 without the accents; and
        // its blocks' figures to `blocks`. A tile with no line that holds none is left as it is.
        template <uint planes>
        static void rasterTile(threadgroup atomic_uint *light, uint2 range,
                               const device SpilledEntry *spilled, const device uint *counts,
                               const device TileEntry *list, const device uint *starts,
                               device uint *bare, uint spills,
                               texture2d<half, access::write> scene,
                               texture2d<half, access::write> blocks, uint2 tile, uint2 tiles,
                               uint lane) {
            uint number = tile.y * tiles.x + tile.x;
            uint count = counts[number];
            if (count == 0u && (bare[number] & darkTile) != 0u) return;
            if (range.x == 0u && packsTile(count, starts[number + 1u] - starts[number],
                                           \(LineTiles.mostPackedLines)u)) return;
            for (uint index = lane; index < planes * tileSide * tileSide; index += tileThreads) {
                atomic_store_explicit(&light[index], 0u, memory_order_relaxed);
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (lane == 0u) bare[number] = count == 0u ? darkTile : 0u;
            addTileLines(light, list, starts, spilled, spills, number, count, lane, false,
                         as_type<float>(range.y), range.x == 0u);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            writeTile<planes>(light, scene, blocks, tile, lane);
        }

        // One threadgroup a tile, its light in threadgroup memory: three planes, or with the
        // accents four, the fourth's 4 KB only in the accents' library.
        constant uint tilePlanes = drawAccents ? 4u : 3u;
        kernel void tileRaster(constant uint2 &range [[buffer(3)]],
                               const device SpilledEntry *spilled [[buffer(6)]],
                               const device uint *counts [[buffer(7)]],
                               const device TileEntry *list [[buffer(8)]],
                               constant uint &spillRoom [[buffer(9)]],
                               const device uint *starts [[buffer(10)]],
                               constant uint &tileCount [[buffer(11)]],
                               device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                               texture2d<half, access::write> scene [[texture(0)]],
                               texture2d<half, access::write> blocks [[texture(1)]],
                               uint2 tile [[threadgroup_position_in_grid]],
                               uint2 tiles [[threadgroups_per_grid]],
                               uint lane [[thread_index_in_threadgroup]]) {
            threadgroup atomic_uint light[tilePlanes * tileSide * tileSide];
            rasterTile<tilePlanes>(light, range, spilled, counts, list, starts, bare,
                                   min(counts[tileCount + 1u], spillRoom), scene, blocks, tile,
                                   tiles, lane);
        }

        // A tile of lines alone, as `tileRaster` draws it in half the threadgroup memory and with half
        // the additions (ADR 0590): each pixel's four channels are 16 bits each, in units its lines'
        // lights together can't overflow. Those with too many for that are left to `tileRaster`.
        kernel void tilePackedLines(const device uint *counts [[buffer(7)]],
                                    const device uint2 *list [[buffer(8)]],
                                    const device uint *starts [[buffer(10)]],
                                    device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                                    texture2d<half, access::write> scene [[texture(0)]],
                                    texture2d<half, access::write> blocks [[texture(1)]],
                                    uint2 tile [[threadgroup_position_in_grid]],
                                    uint2 tiles [[threadgroups_per_grid]],
                                    uint lane [[thread_index_in_threadgroup]],
                                    uint group [[simdgroup_index_in_threadgroup]],
                                    uint simdLane [[thread_index_in_simdgroup]]) {
            constexpr uint groups = tileThreads / 32u;
            threadgroup atomic_uint light[2u * tileSide * tileSide];
            threadgroup uint sums[groups];
            uint number = tile.y * tiles.x + tile.x;
            uint count = counts[number];
            uint from = starts[number];
            if (!packsTile(count, starts[number + 1u] - from, \(LineTiles.mostPackedLines)u)) return;
            if (count == 0u && (bare[number] & darkTile) != 0u) return;
            for (uint index = lane; index < 2u * tileSide * tileSide; index += tileThreads) {
                atomic_store_explicit(&light[index], 0u, memory_order_relaxed);
            }
            // Whole counts, which add up the same in any order of the list.
            uint sum = 0u;
            for (uint at = lane; at < count; at += tileThreads) {
                float3 color = shortLight(list[from + at]);
                sum += uint(max(color.r, max(color.g, color.b)) * 1024.0) + 1u;
            }
            sum = simd_sum(sum);
            if (simdLane == 0u) sums[group] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (lane == 0u) bare[number] = count == 0u ? darkTile : 0u;
            uint whole = 0u;
            for (uint each = 0; each < groups; each++) whole += sums[each];
            // An entry lights a pixel once, rounded up by under 1, from a place of its own.
            float scale = (65000.0 - float(count)) * 1024.0 / float(max(whole, 1u));
            addPackedLines(light, list, from, count, lane, scale);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            writeTile<tilePlanes, true>(light, scene, blocks, tile, lane, 1.0 / scale);
        }

        \(FlockShaders.spots)\(LookAround.source)        // A number in [0, 1) from a pixel and the time, to round a faded count up or down by
        // chance: the count keeps its fraction on average, so a faint trail decays as the
        // exponential it is, where truncating takes a count off a frame however small.
        static float dither(uint pixel, float seconds) {
            uint h = pixel * 747796405u + as_type<uint>(seconds) * 2891336453u + 1u;
            h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u;
            h = (h >> 22u) ^ h;
            return float(h >> 8u) * (1.0 / 16777216.0);
        }

        // One threadgroup a tile of the slow trails' picture, which holds them from frame to
        // frame, a tile's pixels side by side (`trailPlace`): the light's three channels and the
        // dark trails' darkness, faded by u.fadeKeep, a channel's own, the tile's new segments
        // added, and written back for the last pass to read. A half holds 11 bits, so a channel
        // over 2,047 counts is rounded up or down by chance too. `bare` is set for a tile that
        // holds nothing: with no new segment it is left as it is, which is what fading it would
        // give (ADR 0530). A tile's count starts over once its lines are added, for the next list.
        kernel void trailRaster(const device SpilledEntry *spilled [[buffer(6)]],
                                device uint *counts [[buffer(7)]],
                                const device TileEntry *list [[buffer(8)]],
                                constant uint &spillRoom [[buffer(9)]],
                                const device uint *starts [[buffer(10)]],
                                constant uint &tileCount [[buffer(11)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                constant uint &turn [[buffer(\(LineTiles.turnIndex))]],
                                device half4 *trails [[buffer(14)]],
                                device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                                uint2 tile [[threadgroup_position_in_grid]],
                                uint2 tiles [[threadgroups_per_grid]],
                                uint lane [[thread_index_in_threadgroup]]) {
            threadgroup atomic_uint light[trailPlanes * tileSide * tileSide];
            threadgroup atomic_uint filled;
            uint number = tile.y * tiles.x + tile.x;
            uint count = counts[number];
            bool empty = bare[number] != 0u;
            if (trailRests(tile, turn) || (empty && count == 0u)) return;
            if (lane == 0u) atomic_store_explicit(&filled, 0u, memory_order_relaxed);
            uint2 size = uint2(u.view.xy);
            constexpr uint pixels = tileSide * tileSide;
            for (uint pixel = lane; pixel < pixels; pixel += tileThreads) {
                uint2 at = tile * tileSide + uint2(pixel % tileSide, pixel / tileSide);
                uint4 held = uint4(0u);
                if (!empty && all(at < size)) {
                    uint place = 4u * (at.y * size.x + at.x);
                    float4 kept = trailCounts(trails[number * pixels + pixel]) * u.fadeKeep;
                    held = uint4(kept + float4(dither(place, u.motion.w),
                                               dither(place + 1u, u.motion.w),
                                               dither(place + 2u, u.motion.w),
                                               dither(place + 3u, u.motion.w)));
                }
                atomic_store_explicit(&light[pixel], held.x, memory_order_relaxed);
                atomic_store_explicit(&light[pixels + pixel], held.y, memory_order_relaxed);
                atomic_store_explicit(&light[2u * pixels + pixel], held.z, memory_order_relaxed);
                atomic_store_explicit(&light[3u * pixels + pixel], held.w, memory_order_relaxed);
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
            addTileLines(light, list, starts, spilled, min(counts[tileCount + 1u], spillRoom),
                         number, count, lane, true);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            uint lit = 0u;
            for (uint pixel = lane; pixel < pixels; pixel += tileThreads) {
                uint2 at = tile * tileSide + uint2(pixel % tileSide, pixel / tileSide);
                if (any(at >= size)) continue;
                uint4 held = uint4(
                    atomic_load_explicit(&light[pixel], memory_order_relaxed),
                    atomic_load_explicit(&light[pixels + pixel], memory_order_relaxed),
                    atomic_load_explicit(&light[2u * pixels + pixel], memory_order_relaxed),
                    atomic_load_explicit(&light[3u * pixels + pixel], memory_order_relaxed));
                lit |= held.x | held.y | held.z | held.w;
                trails[number * pixels + pixel] = heldCounts(
                    held, dither(at.y * size.x + at.x, u.motion.w + 1.0));
            }
            if (lit != 0u) atomic_store_explicit(&filled, 1u, memory_order_relaxed);
            threadgroup_barrier(mem_flags::mem_threadgroup);
            if (lane == 0u) {
                bare[number] = atomic_load_explicit(&filled, memory_order_relaxed) == 0u;
                counts[number] = 0u;
            }
        }
        """
}
