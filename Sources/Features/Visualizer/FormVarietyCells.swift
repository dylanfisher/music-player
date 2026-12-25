import Choreography
import Foundation
import simd

extension FormVariety {
    /// A showing's lattice with cells of another shape than a box (ADR 0535): its space leaned,
    /// stretched, curved or packed tighter to one side, or its cells six-sided, and its bars
    /// missing toward a side. Each showing has one of them in full and may have the others in
    /// part. A formation no showing drew (number 0) has none.
    struct Cells: Equatable {
        enum Kind: Int, CaseIterable { case leaning, hexagonal, stretched, curved, thinning }

        var kind: Kind?
        /// The cell's sides, times the drawn one, along the frame's three axes.
        var sides = SIMD3<Float>(1, 1, 1)
        /// How far the second axis leans with the first, and the third with the first and second.
        var lean = SIMD3<Float>.zero
        /// How far the second and the third axis curve with the first, and the third with the
        /// second, at a sphere radius out.
        var curve = SIMD3<Float>.zero
        /// How much tighter the cells pack toward one end of the first axis, signed, under 1.
        var packed: Float = 0
        /// The way the bars go missing toward, and how firmly.
        var way = SIMD3<Float>(1, 0, 0)
        var missing: Float = 0

        static let seed: UInt32 = 0x0535_CE11
        static let leans: ClosedRange<Float> = 0.35...0.8
        static let curves: ClosedRange<Float> = 0.35...0.8
        static let longSides: ClosedRange<Float> = 1.6...2.6
        static let shortSides: ClosedRange<Float> = 0.8...1
        /// How far a bar sways off straight, in cells.
        static let sway: Float = 0.22
        static let packings: ClosedRange<Float> = 0.35...0.6
        /// The chance a showing takes on part of a shape not its own, and how much of it.
        static let mixChance: Float = 0.4
        static let mixes: ClosedRange<Float> = 0.25...0.6

        static func drawn(seed: Float) -> Cells {
            guard seed > 0 else { return Cells() }
            var random = SeededRandom(seed: UInt32(seed * 16_777_216) ^ Self.seed)
            func within(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
            }
            func signed(_ range: ClosedRange<Float>) -> Float {
                (random.next() < 0.5 ? -1 : 1) * within(range)
            }
            var drawn = Cells()
            let count = Kind.allCases.count
            let kind = Kind.allCases[min(Int(random.next() * Float(count)), count - 1)]
            drawn.kind = kind
            /// How far the showing takes the shape `of`.
            func share(_ of: Kind) -> Float {
                let part = random.next() < mixChance ? within(mixes) : 0
                return kind == of ? 1 : part
            }
            drawn.lean = share(.leaning) * SIMD3(signed(leans), signed(leans), signed(leans))
            let long = min(Int(random.next() * 3), 2)
            var sides = SIMD3(within(shortSides), within(shortSides), within(shortSides))
            sides[long] = within(longSides)
            drawn.sides += share(.stretched) * (sides - 1)
            drawn.curve = share(.curved) * SIMD3(signed(curves), signed(curves), signed(curves))
            let thinning = share(.thinning)
            drawn.packed = thinning * signed(packings)
            drawn.way = FormBody.unit(random.next(), random.next())
            drawn.missing = thinning
            return drawn
        }

        /// The shader's lanes, at the `clock`, which sways the curve and the lean slowly.
        func lanes(clock: Float, phase: Float) -> [SIMD4<Float>] {
            let sway = 1 + 0.25 * sin(0.13 * clock + phase)
            return [
                SIMD4(1 / sides, kind == .hexagonal ? 1 : 0),
                SIMD4(lean * (2 - sway), packed), SIMD4(curve * sway, 0.2 * clock),
                SIMD4(way, missing),
            ]
        }

        static let source = """
            // The nearest corner or side of a six-sided cell, `s` across its flats, to `yz`: the
            // way to it from there, and in `at` whole numbers of its own for its hash.
            static float2 formVarietyHex(float2 yz, float s, bool corner, thread int2 &at) {
                float2 step = s * float2(1.0, 1.7320508);
                float2 a = step * rint(yz / step);
                float2 b = step * (rint(yz / step - 0.5) + 0.5);
                float2 middle = distance_squared(yz, a) < distance_squared(yz, b) ? a : b;
                float2 q = yz - middle;
                float2 to;
                if (corner) {
                    float round = (rint(atan2(q.y, q.x) / 1.0471976 - 0.5) + 0.5) * 1.0471976;
                    to = 0.57735027 * s * float2(cos(round), sin(round));
                    at = int2(rint((middle + to) / (0.25 * s)));
                    return to - q;
                }
                float round = rint(atan2(q.y, q.x) / 1.0471976) * 1.0471976;
                float2 n = float2(cos(round), sin(round));
                at = int2(rint((middle + 0.5 * s * n) / (0.25 * s)));
                return (0.5 * s - dot(q, n)) * n;
            }

            // A step's pull of a showing's lattice (`FormVariety.Cells`) on the particle numbered
            // `pick` at `local` and moving at `v`, both in the formations' frame, at the
            // lattice's pull `f`: to the nearest bar of a lattice laid out in a leaned, curved
            // and packed copy of the space, taken back along that copy's slopes.
            static float3 formVarietyCells(float3 local, float3 v, float pick, float f, float4 M,
                                           float level, float spacing, float R, float drag,
                                           constant FlockUniforms &u,
                                           constant FormVarietyUniforms &variety) {
                float4 side = variety.cells[0];
                float4 lean = variety.cells[1];
                float3 curve = variety.cells[2].xyz / R;
                float size = spacing * variety.lever.z;
                // The copy, each axis moved by the ones before it alone, so it inverts by steps.
                float x = local.x;
                float y = local.y;
                float tight = lean.w * tanh(x / R);
                float3 to = float3(x + 0.5 * lean.w * x * tight,
                                   y + (lean.x + curve.x * x) * x,
                                   local.z + (lean.y + curve.y * x) * x
                                       + (lean.z + curve.z * y) * y);
                float3 at = to * side.xyz;
                // The bars sway off straight, each part of the space its own way.
                float3 swayed = 2.1 * at / size;
                at += \(sway) * size
                    * sin(0.7 * swayed.yzx + float3(0.0, 2.0, 4.0) + variety.cells[2].w)
                    * cos(0.45 * swayed.zxy);
                float slope = max(1.0 + lean.w * tight, 0.3);
                float second = M.x + 0.5 * (1.0 - M.x);
                uint axis = pick < M.x ? 0u : (pick < second ? 1u : 2u);
                float3 along = axis == 0u ? float3(1, 0, 0)
                    : (axis == 1u ? float3(0, 1, 0) : float3(0, 0, 1));
                float3 off;
                int3 bar;
                float glides = 0.0;
                float3 rate = float3(0.0);
                if (side.w > 0.0) {
                    // Six-sided cells round the first axis: bars along it at their corners, and
                    // the sides between, level by level.
                    int2 key;
                    float2 across = formVarietyHex(at.yz, 1.5 * size, axis == 0u, key);
                    float storey = 1.5 * size * rint(at.x / (1.5 * size));
                    off = float3(axis == 0u ? 0.0 : storey - at.x, across);
                    bar = int3(axis == 0u ? 0 : int(rint(storey / size)), key);
                    along = axis == 0u ? along
                        : float3(0.0, normalize(float2(-across.y, across.x) + 1e-6));
                } else {
                    float3 cell = rint(at / size) * (1.0 - along);
                    off = (size * cell - at) * (1.0 - along);
                    if (u.strandWalk[2].x > 0.0) {
                        // The bar where its walk has taken it (ADR 0575).
                        float2 q = axis == 0u ? at.yz : (axis == 1u ? at.zx : at.xy);
                        float3 w = v * side.xyz / size;
                        float2 run2 = axis == 0u ? w.yz : (axis == 1u ? w.zx : w.xy);
                        float2 c;
                        float2 d;
                        float2 goes;
                        glides = strandNearest(q / size, run2, min(spacing / size, 1.0), 101u + axis,
                                               u, c, d, goes);
                        goes *= size;
                        rate = axis == 0u ? float3(0.0, goes)
                            : (axis == 1u ? float3(goes.y, 0.0, goes.x) : float3(goes, 0.0));
                        d *= -size;
                        off = axis == 0u ? float3(0.0, d)
                            : (axis == 1u ? float3(d.y, 0.0, d.x) : float3(d, 0.0));
                        cell = axis == 0u ? float3(0.0, c)
                            : (axis == 1u ? float3(c.y, 0.0, c.x) : float3(c, 0.0));
                    }
                    bar = int3(cell);
                }
                uint key = uint(bar.x * 73856093 ^ bar.y * 19349663 ^ bar.z * 83492791)
                    ^ (axis * 2654435761u) ^ uint(variety.lever.w * 16777216.0);
                float width = mix(variety.bars.x, variety.bars.y, random01(key)) * size
                    * (0.2 + 0.3 * level) * (0.3 + 0.7 * fract(pick * 97.0));
                float run = mix(variety.bars.z, variety.bars.w, random01(key + 1u));
                float period = run + formVarietyBarGap;
                float s = fract(dot(at, along) / (size * period) + random01(key + 2u)) * period;
                float kept = mix(\(FormVariety.ringGone), 1.0,
                                 smoothstep(0.0, 0.5, min(s, run - s)));
                float slide = 0.0;
                // The composition's missing bars and the showing's own.
                if (variety.lopsided[1].w > 0.0) {
                    float2 gone = formVarietyMissing(local, along, size, key, variety.lopsided[1]);
                    kept *= gone.x;
                    slide += gone.y;
                }
                if (variety.cells[3].w > 0.0) {
                    float2 gone = formVarietyMissing(local, along, size, key + 3u,
                                                     variety.cells[3]);
                    kept *= gone.x;
                    slide += gone.y;
                }
                // Back to the space: what moves the copy by `off`.
                float away = length(off);
                off *= max(away - width, 0.0) / max(away, 1e-5) / max(side.xyz, 0.2);
                float3 back;
                back.x = off.x / slope;
                float bentY = lean.x + 2.0 * curve.x * x;
                float bentZ = lean.y + 2.0 * curve.y * x;
                float bentZY = lean.z + 2.0 * curve.z * y;
                back.y = off.y - bentY * back.x;
                back.z = off.z - bentZ * back.x - bentZY * back.y;
                float3 line;
                line.x = along.x / (side.x * slope);
                line.y = along.y / side.y - bentY * line.x;
                line.z = along.z / side.z - bentZ * line.x - bentZY * line.y;
                line = normalize(line);
                float near = 1.0 / (1.0 + 12.0 * away * away / (size * size));
                float3 aside = v - dot(v, line) * line;
                float3 carried = float3(0.0);
                if (glides > 0.0) {
                    rate /= max(side.xyz, 0.2);
                    float3 goes;
                    goes.x = rate.x / slope;
                    goes.y = rate.y - bentY * goes.x;
                    goes.z = rate.z - bentZ * goes.x - bentZY * goes.y;
                    carried = min(f * 0.1, 1.0) * glides
                        * strandCarried(-back, aside - goes + dot(goes, line) * line,
                                        u.motion.y, u);
                }
                return f * M.z * kept * back + carried - drag * near * aside + slide * line;
            }

            """
    }
}
