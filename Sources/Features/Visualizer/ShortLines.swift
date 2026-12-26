/// The particles' lines listed in half the memory (ADR 0595), a part of the tiles' source
/// (`FlockShaders.tiles`): in a frame with no sprites the raster needs only which pixels of its
/// tile a line lights and with what, so the list holds that in 8 bytes in place of 16. The memory
/// the flock's frame reads and writes is what listing and adding up its lines waits for.
extension FlockShaders {
    static let shortLines = """
        // The first and last pixel `line` lights in the tile at `origin`, each y * tileSide + x, as
        // the hardware lights those whose centers it passes along its longer axis; false for none.
        static bool pixelsIn(TileLine line, int2 origin, thread int2 &lit) {
            float2 tail = line.tail - float2(origin);
            float2 span = line.head - line.tail;
            bool across = abs(span.x) >= abs(span.y);
            if (!across) { tail = tail.yx; span = span.yx; }
            float2 ends;
            float2 rows;
            if (span.x == 0.0) {
                ends = floor(tail.x);
                rows = floor(tail.y);
                if (any(tail < 0.0) || any(tail >= float(tileSide))) return false;
            } else {
                float slope = span.y / span.x;
                float low = max(min(tail.x, tail.x + span.x), 0.0);
                float high = min(max(tail.x, tail.x + span.x), float(tileSide));
                if (slope != 0.0) {
                    // Where it enters and leaves the tile's rows.
                    float2 edges = tail.x + (float2(0.0, float(tileSide)) - tail.y) / slope;
                    low = max(low, min(edges.x, edges.y));
                    high = min(high, max(edges.x, edges.y));
                } else if (tail.y < 0.0 || tail.y >= float(tileSide)) return false;
                ends = float2(ceil(low - 0.5), ceil(high - 0.5) - 1.0);
                if (ends.y < ends.x) return false;
                rows = clamp(floor(tail.y + (ends + 0.5 - tail.x) * slope), 0.0,
                             float(tileSide) - 1.0);
            }
            lit = across ? int2(rows * float(tileSide) + ends) : int2(ends * float(tileSide) + rows);
            return true;
        }

        // A line's entry for the tile at `origin`: its light, nine bits a channel under the exponent
        // of the brightest, and its two pixels in ten bits each below its accent light's share in
        // twelve. No light where it lights no pixel there.
        static uint2 shortEntry(TileLine line, int2 origin) {
            int2 lit;
            if (!pixelsIn(line, origin, lit)) return uint2(0u);
            float3 color = float3(line.color.rgb);
            float most = max(color.r, max(color.g, color.b));
            // The power of two over the brightest, the exponent a float has it under.
            int power = clamp(int(as_type<uint>(most) >> 23u) - 126, -15, 16);
            float3 steps = color * as_type<float>(uint(9 - power + 127) << 23u);
            uint3 parts = min(uint3(steps + 0.5), 511u);
            uint share = uint(saturate(float(line.color.w) - 1.0) * 4095.0 + 0.5);
            return uint2(parts.r | (parts.g << 9u) | (parts.b << 18u) | (uint(power + 15) << 27u),
                         uint(lit.x) | (uint(lit.y) << 10u) | (share << 20u));
        }

        static float3 shortLight(uint2 entry) {
            float unit = as_type<float>(((entry.x >> 27u) + uint(127 - 15 - 9)) << 23u);
            return float3(uint3(entry.x, entry.x >> 9u, entry.x >> 18u) & 511u) * unit;
        }

        static float shortAccent(uint2 entry) { return float(entry.y >> 20u) * (1.0 / 4095.0); }

        // How many pixels an entry lights, the middle of the first and the way to the next.
        static uint shortPixels(uint2 entry, thread float2 &place, thread float2 &way) {
            int2 first = int2(entry.y & 31u, (entry.y >> 5u) & 31u);
            int2 last = int2((entry.y >> 10u) & 31u, (entry.y >> 15u) & 31u);
            int2 span = last - first;
            int steps = max(abs(span.x), abs(span.y));
            place = float2(first) + 0.5;
            way = float2(span) / float(max(steps, 1));
            return uint(steps) + 1u;
        }

        """
}
