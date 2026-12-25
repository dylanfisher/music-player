/// The light around each pixel of the particles' tiles, for the last pass: Dense Light's
/// (ADR 0285) and how far a hit's area holds its accents (ADR 0257), each a ring of points that
/// far exceeds a pixel. Worked out once a block of `side` by `side` pixels and read smoothly
/// between blocks (ADR 0510): the last pass took them for every pixel, eight texels each, and
/// they were half its time. The tiles' raster leaves each block's figures in `LineTiles.blocks`
/// as it writes the tile; `lookAround` then writes the rings' to `LineTiles.around`. Where the
/// lines are drawn by the hardware, the last pass takes the rings itself, as before.
///
/// At a fast display's rate every other block, as a checkerboard, takes its rings in one frame and
/// the rest in the next (ADR 0590): it's a slow, smooth figure read between blocks.
enum LookAround {
    /// A block's side in pixels; the tiles' side is a multiple of it.
    static let side = 4
    /// The buffer index of whose turn it is: 1 or 2, or 0 for every block.
    static let turnIndex = 26

    /// What the tiles' raster calls for each block, spliced ahead of it.
    static let blocks = """
        constant uint blockSide = \(side);
        // The pixels of a block its figures are read from, one in each row and column: all
        // sixteen cost the raster twice as much, and the rings average many blocks.
        constant uint2 blockPoints[4] = {uint2(2, 0), uint2(0, 1), uint2(3, 2), uint2(1, 3)};

        // The pixel of point `near` of `block`, no further than `last`, the frame's last pixel:
        // a block over the frame's edge would count pixels nothing is drawn in.
        static uint2 blockPoint(uint2 block, uint near, uint2 last) {
            return min(block * blockSide + blockPoints[near], last);
        }

        // A block's figures from the brightest channels `lights` of its points and their
        // accent light: the mean accent light, and the mean light less a share of the mean
        // distance from it, so a few bright pixels of noise count for less than an area's
        // light. With this share a flock's cores come down as far as with the dimmer four of
        // eight single pixels (`denseAround`), which noise lowers too.
        static half2 blockFigures(float4 lights, float4 accents) {
            float mean = dot(lights, 0.25);
            float dimmer = max(mean - 0.5 * dot(abs(lights - mean), 0.25), 0.0);
            return half2(half(min(dimmer, 60000.0)), half(min(dot(accents, 0.25), 60000.0)));
        }

        """

    static let source = """
        // The mean of channel `channel` of `blocks` at the eight points of `accentRing`,
        // turned by `turn`, `reach` pixels from `pixel`, those on the frame; with `dimmer`, of
        // the dimmer half of them, as `denseAround` takes it.
        static float2 ringOf(texture2d<float, access::sample> blocks, float2 pixel, float2 turn,
                             float reach, uint channel, bool dimmer) {
            constexpr sampler smoothly(coord::normalized, filter::linear, address::clamp_to_edge);
            float2 size = float2(blocks.get_width(), blocks.get_height()) * float(blockSide);
            float sum = 0.0;
            uint count = 0u;
            float4 high = float4(0.0); // the four brightest so far, the brightest first
            for (uint index = 0; index < 8u; index++) {
                float2 ring = accentRing[index];
                float2 point = pixel + reach * float2(ring.x * turn.x - ring.y * turn.y,
                                                      ring.x * turn.y + ring.y * turn.x);
                if (any(point < 0.0) || any(point >= size)) continue;
                float light = blocks.sample(smoothly, point / size)[channel];
                sum += light;
                count++;
                high = max(high, min(float4(60000.0, high.xyz), light));
            }
            uint left = dimmer ? count / 2u : 0u;
            for (uint index = 0; index < left; index++) sum -= high[index];
            return float2(max(sum, 0.0), float(count - left));
        }

        // Dense Light's light around the middle of each block, over four rings from 0.8 to 1.2
        // of the reach, each turned a quarter of a step from the last, so the points draw no
        // star in a knot; and the accent light around it.
        kernel void lookAround(texture2d<float, access::sample> blocks [[texture(1)]],
                               texture2d<float, access::write> around [[texture(2)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               device uint *bare [[buffer(\(LineTiles.bareIndex))]],
                               constant uint &turn [[buffer(\(turnIndex))]],
                               uint2 index [[thread_position_in_grid]]) {
            uint2 at = index;
            // By turns a thread takes two blocks in a row, one a frame.
            uint2 beside = at;
            if (turn != 0u) {
                at.x = 2u * index.x + ((index.y + turn) & 1u);
                beside.x = at.x ^ 1u;
            }
            uint2 size = uint2(around.get_width(), around.get_height());
            if (any(min(at, beside) >= size)) return;
            // Read only in a lit tile, or a pixel into one beside it: a tile with none but dark ones
            // round it is 0 once and then left.
            uint2 tiles = tilesOf(u);
            uint2 tile = at / (tileSide / blockSide);
            uint number = tile.y * tiles.x + tile.x;
            uint2 low = max(tile, 1u) - 1u;
            uint2 high = min(tile + 1u, tiles - 1u);
            uint dark = darkTile;
            for (uint y = low.y; y <= high.y; y++) {
                for (uint x = low.x; x <= high.x; x++) dark &= bare[y * tiles.x + x];
            }
            bool known = (bare[number] & darkAround) != 0u;
            threadgroup_barrier(mem_flags::mem_device);
            if (dark != 0u && known) return;
            if (all(min(at, beside) % (tileSide / blockSide) == 0u)) {
                bare[number] = (bare[number] & darkTile) | (dark != 0u ? darkAround : 0u);
            }
            if (dark != 0u) {
                around.write(float4(0.0), at);
                around.write(float4(0.0), beside);
                return;
            }
            if (any(at >= size)) return;
            float2 pixel = (float2(at) + 0.5) * float(blockSide);
            float reach = max(denseReach * u.view.y, 1.0);
            float2 rings = float2(0.0);
            for (uint ring = 0; u.dense.x > 0.0 && ring < 4u; ring++) {
                float turn = float(ring) * (M_PI_F / 16.0);
                rings += ringOf(blocks, pixel, float2(cos(turn), sin(turn)),
                                (0.8 + 0.4 / 3.0 * float(ring)) * reach, 0u, true);
            }
            float2 accents = drawAccents
                ? ringOf(blocks, pixel, float2(1.0, 0.0), max(accentReach * u.view.y, 1.0), 1u,
                         false)
                : float2(0.0);
            around.write(float4(rings.x / max(rings.y, 1.0), accents.x / max(accents.y, 1.0),
                                0.0, 0.0), at);
        }

        """
}

extension FlockRenderer {
    /// Whether a frame of `dt` seconds works out half of what lies around its pixels: not where the
    /// last frame's view is another's.
    func looksByTurns(_ dt: Float) -> Bool {
        trailTurns.turn != 0 && dt > 0 && pose?.cut != true
    }
}
