import Choreography
import Foundation

/// More kinds of rings and lattices (round 5, ADR 0467). Bring The Voodoo Down 1:01 asked for
/// rings whose "number of rings, size, strength" are "not uniform", News Selection 0:35 for
/// "each separate ring could be affected in different ways", and Gravitational Arch 6:12 for a
/// lattice whose rows and columns are "quite big or quite small" and vary in length. Under the
/// Form and Field lever each showing draws, from its own number (`FormationMeasures.seed`):
/// how far apart its rings sit out from the axis, and for each of eight rings its offset off
/// its even radius, its strength (a ring past the showing's count is nearly gone) and its
/// thickness; and its lattice's cell size and the ranges each bar's width and length are drawn
/// from. A kick or a snare pushes one or a few rings, chosen per hit, out from the axis or
/// along it. The lever, Form Variety, takes the rings and the lattice from even to the draw.
/// A showing's rings are loops of their own, and its lattice's cells of another shape than a box
/// (`Loops`, `Cells`, ADR 0535).
/// It is a force in a pass of its own after the steer, as Ring Spread's is: the formations'
/// spring toward the drawn places less its pull toward the even ones, plus the hits' pushes.
/// At 0 the pass doesn't run.
struct FormVariety {
    /// A showing's draw.
    struct Draw: Equatable {
        /// The rings' spacing out from the axis, times the even one: under 1 more rings, over
        /// 1 fewer and wider.
        var ringScale: Float = 1
        /// Per ring, from the axis out (a ring past the eighth takes the one eight in): x how
        /// far it sits off its place, in spacings; y what its pull is multiplied by; z half
        /// its thickness, in spacings, inside which it doesn't pull.
        var rings = [SIMD4<Float>](repeating: SIMD4(0, 1, 0, 0), count: FormVariety.ringCount)
        /// The lattice's cell, times the even one.
        var cell: Float = 1
        /// The lattice's bars: x the least and y the most half width, in cells; z the least and
        /// w the most length, in cells.
        var bars = SIMD4<Float>(0, 0, 1000, 1000)
        /// The rings' shape (ADR 0478): x the kind, `Shape`'s raw value; y a rectangle's short
        /// side over its long; z the turn about the axis, in radians; w the short lines a ring
        /// of lines breaks into.
        var shape = SIMD4<Float>(0, 1, 0, 0)
        /// What a composition does to the rings and the lattice (`FormVariety.lopsided`).
        var lopsided = Lopsided()
        /// How long after a ring's push its answer comes, in seconds; 0 for rings that don't
        /// answer each other.
        var answer: Float = 0
        /// The rings as loops of their own and the lattice's cells' shape (ADR 0535); none for a
        /// formation no showing drew, whose rings stay stacked and whose cells stay boxes.
        var loops = Loops()
        var cells = Cells()
    }

    /// What the rings are drawn as: their even circles, or squares, rectangles, or squares
    /// broken into short lines, each soft at its corners.
    enum Shape: Int, CaseIterable {
        case circles, squares, rectangles, lines
    }

    static let ringCount = 8
    /// The least and most rings a showing keeps.
    static let ringCounts: ClosedRange<Int> = 3...8
    static let ringScales: ClosedRange<Float> = 0.7...1.6
    /// How far a ring sits off its even place, either way, in spacings.
    static let ringOffset: Float = 0.35
    static let ringStrengths: ClosedRange<Float> = 0.5...1.6
    /// What a ring past the showing's count keeps of its pull.
    static let ringGone: Float = 0.1
    static let ringThickness: ClosedRange<Float> = 0...0.3
    /// A lattice's cell is quite small or quite big, never about even.
    static let smallCells: ClosedRange<Float> = 0.55...0.8
    static let bigCells: ClosedRange<Float> = 1.4...2
    /// The ranges the least and the most bar width are drawn from, in cells.
    static let leastWidths: ClosedRange<Float> = 0...0.08
    static let mostWidths: ClosedRange<Float> = 0.12...0.35
    /// The ranges the least and the most bar length are drawn from, in cells.
    static let leastLengths: ClosedRange<Float> = 1.5...3
    static let mostLengths: ClosedRange<Float> = 4...10
    /// The draw's own stream, apart from the measures' others, so drawing it moves none of
    /// theirs.
    static let drawSeed: UInt32 = 0x0467_F0E5
    /// The hits' stream, apart from the draw's.
    static let hitSeed: UInt32 = 0x0467_B17E
    /// How long a ring's push takes to fall to a third, in seconds.
    static let hitSeconds: Float = 0.3
    /// The rings' shapes' own stream, so drawing them moves none of the draw's others.
    static let shapeSeed: UInt32 = 0x0478_5A0E
    /// The share of showings whose rings stay circles, and whose rings answer each other.
    static let circleChance: Float = 0.4
    static let answerChance: Float = 0.6
    static let aspects: ClosedRange<Float> = 0.4...0.7
    static let lineCounts: ClosedRange<Float> = 8...16
    /// When a ring's answer comes, in seconds after its push.
    static let answerDelays: ClosedRange<Float> = 0.15...0.5

    /// The showing of number `seed`'s draw.
    static func drawn(seed: Float) -> Draw {
        var random = SeededRandom(seed: UInt32(seed * 16_777_216) ^ drawSeed)
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        var draw = Draw()
        draw.ringScale = within(ringScales)
        let count =
            ringCounts.lowerBound
            + min(
                Int(random.next() * Float(ringCounts.count)), ringCounts.count - 1)
        for ring in 0..<ringCount {
            let offset = (2 * random.next() - 1) * ringOffset
            let strength = ring < count ? within(ringStrengths) : ringGone
            let thickness = within(ringThickness)
            draw.rings[ring] = SIMD4(offset, strength, thickness, 0)
        }
        draw.cell = random.next() < 0.5 ? within(smallCells) : within(bigCells)
        draw.bars = SIMD4(
            within(leastWidths), within(mostWidths), within(leastLengths), within(mostLengths))
        random = SeededRandom(seed: UInt32(seed * 16_777_216) ^ shapeSeed)
        let roll = random.next()
        let kinds = Float(Shape.allCases.count - 1)
        let among = ((roll - circleChance) / (1 - circleChance) * kinds).rounded(.down)
        let kind = roll < circleChance ? 0 : 1 + min(among, kinds - 1)
        draw.shape = SIMD4(
            kind, within(aspects), random.next() * Float.pi / 2, within(lineCounts).rounded())
        let delay = within(answerDelays)
        draw.answer = random.next() < answerChance ? delay : 0
        draw.lopsided = Lopsided.drawn(seed: seed)
        draw.loops = Loops.drawn(seed: seed, count: count)
        draw.cells = Cells.drawn(seed: seed)
        return draw
    }

    /// Form Variety as the panel and the director set it, 0 to 1.
    private(set) var lever: Float = 0
    /// How far a composition takes the rings and the lattice to its lopsided draw, 0 to 1.
    private(set) var composed: Float = 0
    /// The showing the draw is of, nil before the first step.
    private var seed: Float?
    private(set) var draw = Draw()
    /// Per ring: x the kick's push out from the axis, y the snare's along it, signed.
    private(set) var hits = [SIMD4<Float>](repeating: .zero, count: FormVariety.ringCount)
    private var random = SeededRandom(seed: FormVariety.hitSeed)
    /// The answers to come: the ring, the lane, the size and the seconds left.
    private var answers: [(ring: Int, lane: Int, size: Float, left: Float)] = []
    /// Set by a measure to hold one shape whatever the showing draws.
    var pinnedShape: Shape?
    /// The showing's clock, in seconds, which sways its loops and its cells, and how far the
    /// hits have turned each loop, in radians.
    private var clock: Float = 0
    private(set) var turned = [Float](repeating: 0, count: FormVariety.ringCount)
    /// How fast a snare turns a loop, in radians a second at its push, and how long the turn
    /// takes to fall back to a third.
    static let turnPace: Float = 2.2
    static let turnSeconds: Float = 2.5
    /// What the steer keeps of its own rings and lattice at the lever's whole where a showing has
    /// its own: enough that the look still counts as theirs.
    static let steerKeeps: Float = 0.04

    /// Steps the pushes by `dt` and starts one for a `kick` wave's size or a `snare` sweep's,
    /// signed, times the lever, on the rings it chooses; draws a new showing's rings and lattice
    /// when `seed` changes, and takes them to its lopsided draw as far as a composition shows,
    /// `composed`. The hits' choices are drawn from the showing's own stream, so the same track
    /// gives the same picture.
    mutating func step(
        lever: Float, seed: Float, kick: Float, snare: Float, composed: Float = 0, dt: Float
    ) {
        self.lever = min(max(lever, 0), 1)
        self.composed = min(max(composed, 0), 1)
        if seed != self.seed {
            self.seed = seed
            draw = Self.drawn(seed: seed)
            random = SeededRandom(seed: UInt32(seed * 16_777_216) ^ Self.hitSeed)
            answers = []
            (clock, turned) = (0, Array(repeating: 0, count: Self.ringCount))
        }
        clock += dt
        if let pinnedShape { draw.shape.x = Float(pinnedShape.rawValue) }
        let fall = dt > 0 ? Float(exp(Double(-dt / Self.hitSeconds))) : 1
        let back = dt > 0 ? Float(exp(Double(-dt / Self.turnSeconds))) : 1
        for ring in 0..<Self.ringCount {
            hits[ring] *= fall
            turned[ring] = turned[ring] * back + hits[ring].y * Self.turnPace * dt
        }
        answer(dt: dt)
        guard self.lever > 0 else { return }
        let kept =
            draw.loops.loops.isEmpty
            ? draw.rings.prefix { $0.y > Self.ringGone }.count : draw.loops.loops.count
        if kick > 0 {
            let rings = 1 + (random.next() < 0.4 ? 1 : 0)
            push(min(kick, 1) * self.lever, lane: 0, rings: rings, of: kept)
        }
        if snare != 0 {
            let size = min(abs(snare), 1) * (snare < 0 ? -1 : 1) * self.lever
            push(size, lane: 1, rings: 1 + Int(random.next() * 3), of: kept)
        }
    }

    /// Pushes `count` of the first `kept` rings, each chosen at random, by `size` on `lane`;
    /// where the showing's rings answer each other, the ring mirrored across the kept ones
    /// answers each, the other way, the showing's delay later.
    private mutating func push(_ size: Float, lane: Int, rings count: Int, of kept: Int) {
        for _ in 0..<count {
            let ring = min(Int(random.next() * Float(kept)), kept - 1)
            hits[ring][lane] = size
            guard draw.answer > 0 else { continue }
            let mirrored = kept - 1 - ring
            let other = mirrored == ring ? (ring + 1) % kept : mirrored
            answers.append((other, lane, -size, draw.answer))
        }
    }

    /// Steps the answers to come by `dt` and pushes those due.
    private mutating func answer(dt: Float) {
        for index in answers.indices { answers[index].left -= dt }
        for due in answers where due.left <= 0 { hits[due.ring][due.lane] = due.size }
        answers.removeAll { $0.left <= 0 }
    }

    /// What the steer's rings and its lattice are multiplied by, x and y: 1 for a showing with
    /// none of its own, whose springs the pass changes from the steer's.
    var steerKeeps: SIMD2<Float> {
        let left = 1 - lever * (1 - Self.steerKeeps)
        return SIMD2(draw.loops.loops.isEmpty ? 1 : left, draw.cells.kind == nil ? 1 : left)
    }

    /// Takes the steer's rings and lattice down to `steerKeeps` in `uniforms`, and gives up the
    /// flock's pull toward its density, which thickens a loop to a tube, by the loops' share of
    /// the look, `rings`, as a firm lattice does. `firmer` is how many times the rings' pull the
    /// loops take.
    mutating func hold(_ uniforms: inout FlockUniforms, rings: Float, firmer: Float) {
        self.firmer = firmer
        let keeps = steerKeeps
        uniforms.form.z *= keeps.x
        uniforms.form.y *= keeps.y
        guard keeps.x < 1 else { return }
        uniforms.formFirm.w = max(uniforms.formFirm.w, 0.9 * lever * min(max(rings, 0), 1))
    }
    private var firmer: Float = 1

    /// Whether the pass runs on the steer uniforms `u`: the lever over 0, rings or a lattice
    /// in the look, and the formations as one body with the flock.
    func runs(_ u: FlockUniforms) -> Bool {
        lever > 0 && u.oneBody.x > 0 && (u.form.z > 0 || u.form.y > 0)
    }

    /// The pass's uniforms, as `FormVarietyUniforms` in Metal: the lever, the rings' scale, the
    /// cell and the showing's number; the bars; the rings; the hits; the rings' shape; what the
    /// steer's rings and lattice are to be multiplied by to be whole again, 0 where the showing
    /// has none of its own; the loops; the cells; the lopsided lanes.
    func packed() -> [SIMD4<Float>] {
        let keeps = steerKeeps
        let own = SIMD4(
            draw.loops.loops.isEmpty ? 0 : firmer / keeps.x,
            draw.cells.kind == nil ? 0 : 1 / keeps.y, 0, 0)
        return [SIMD4(lever, draw.ringScale, draw.cell, seed ?? 0), draw.bars]
            + draw.lopsided.rings(draw.rings, by: composed) + hits
            + [draw.shape, own]
            + draw.loops.lanes(
                clock: clock, turned: turned, even: draw.rings, lopsided: draw.lopsided,
                share: composed)
            + draw.cells.lanes(clock: clock, phase: 6 * (seed ?? 0))
            + draw.lopsided.lanes(composed)
    }

    /// The buffer the pass reads its uniforms at.
    static let uniformsIndex = 24

    static let source = """
        // Form Variety (`FormVariety`).
        constant float formVarietyHitPace = 6.0;
        // How long a lattice bar's gap runs, in cells.
        constant float formVarietyBarGap = 1.5;

        struct FormVarietyUniforms {
            float4 lever;
            float4 bars;
            float4 rings[\(ringCount)];
            float4 hits[\(ringCount)];
            float4 shape;
            float4 own;
            float4 loops[\(5 * ringCount)];
            float4 cells[4];
            float4 lopsided[2];
        };

        // The older formations' frame under the Form and Field lever (`oneBodyFormation`), for
        // the passes after the steer: its axes, and `p` in it, off the grid's center.
        struct OneBodyFrame {
            float3 a;
            float3 b;
            float3 c;
            float3 local;
        };

        // The formations' pulls on particle `identity`, by its side's in a mingle, for them too.
        static float4 sidedForm(uint identity, constant FlockUniforms &u) {
            float4 form = u.form;
            if (u.mingle.y > 0.0) {
                form *= mix(u.formFrom, u.formTo, mingleSide(identity, u))
                    * (1.0 - u.mingleShapes.z);
            }
            return form;
        }

        static OneBodyFrame oneBodyFrameOf(float3 p, constant FlockUniforms &u) {
            float lever = u.oneBody.x;
            float drawn = u.oneBody.w;
            float shown = drawn > 0.0 ? lever : 0.0;
            float spacing = u.fold.w;
            float3 a0 = u.axis.xyz;
            float3 b0 = sideOf(a0);
            float3 c0 = cross(a0, b0);
            float side = shapeTau * drawn;
            float tilt = shown * oneBodyTilt * (0.4 + 0.6 * fract(7.31 * drawn));
            float3 lean = cos(side) * b0 + sin(side) * c0;
            OneBodyFrame frame;
            frame.a = cos(tilt) * a0 + sin(tilt) * lean;
            float3 leaned = cos(tilt) * lean - sin(tilt) * a0;
            float turn = u.oneBody.z - side;
            frame.b = cos(turn) * leaned + sin(turn) * cross(frame.a, leaned);
            frame.c = cross(frame.a, frame.b);
            float3 shift = shown * spacing
                * float3(fract(13.7 * drawn), fract(29.3 * drawn), fract(41.9 * drawn));
            frame.local = float3(dot(p, frame.a), dot(p, frame.b), dot(p, frame.c)) + shift;
            return frame;
        }

        // A ring's shape (`FormVariety.Shape`) at `yz` off the axis, `r` and `out` its circle's
        // distance and way out: x the shape's distance out, yz its way out. A square's or a
        // rectangle's is a norm of the eighth power, so its corners stay soft.
        static float3 formVarietyShape(float2 yz, float r, float2 out, float4 shape) {
            if (shape.x < 0.5) return float3(r, out);
            float2 turn = float2(cos(shape.z), sin(shape.z));
            float2 t = float2(dot(yz, turn), dot(yz, float2(-turn.y, turn.x)));
            float2 scale = float2(1.0, shape.x > 1.5 && shape.x < 2.5 ? 1.0 / shape.y : 1.0);
            float2 q = abs(t * scale) / max(r, 1e-4);
            // Without `pow`, a logarithm and a power each.
            float2 q3 = q * q * q;
            float2 q7 = q3 * q3 * q;
            float n = sqrt(sqrt(sqrt(dot(q7, q))));
            float n3 = n * n * n;
            float rho = r * n;
            float2 g = sign(t) * scale * q7 / max(n3 * n3 * n, 1e-6);
            float2 back = g.x * turn + g.y * float2(-turn.y, turn.x);
            return float3(rho, back / max(length(back), 1e-6));
        }

        // A ring of lines' strength along it at `yz`: whole on each short line, a ring past the
        // count's in the gaps between them; 1 for any other shape.
        static float formVarietyLines(float2 yz, float4 shape) {
            if (shape.x < 2.5) return 1.0;
            float s = fract(atan2(yz.y, yz.x) * shape.w / 6.2831853 + shape.z);
            float onLine = smoothstep(0.1, 0.25, min(s, 1.0 - s));
            return mix(\(ringGone), 1.0, onLine);
        }

        \(FormVariety.Lopsided.source)
        \(FormVariety.Loops.source)
        \(FormVariety.Cells.source)
        // What the rings' spring changes by toward the showing's drawn rings, and the rings'
        // own hits, in the formations' frame, at `local`.
        static float3 formVarietyRings(float3 local, float f, float4 M, float uneven, float t,
                                       float phase, float spacing,
                                       constant FormVarietyUniforms &v) {
            float L = v.lever.x;
            float cellX = rint(local.x / spacing);
            float r = length(local.yz);
            float2 out = local.yz / max(r, 1e-4);
            // The drawn shape's distance out and its way out, eased from the circle's.
            float3 shaped;
            float kept = 1.0;
            if (v.lopsided[0].x > 0.0) {
                float2 off = local.yz;
                kept = formVarietyLopsided(off, cellX, spacing, v);
                float away = length(off);
                shaped = formVarietyShape(off, away, off / max(away, 1e-4), v.shape);
            } else {
                shaped = formVarietyShape(local.yz, r, out, v.shape);
            }
            float rho = mix(r, shaped.x, L);
            float2 way = normalize(mix(out, shaped.yz, L) + 1e-6);
            float index = max(rint(r / spacing), 1.0);
            float3 element = oneBodyElement(float3(0.9 * index + 0.37 * cellX, 4.0 * local.yz), t,
                                            uneven, phase);
            float even = r - spacing * (index + element.z);
            float wide = spacing * mix(1.0, v.lever.y, L);
            float drawnIndex = max(rint(rho / wide), 1.0);
            float4 ring = v.rings[uint(drawnIndex - 1.0) % \(ringCount)u];
            float4 hit = v.hits[uint(drawnIndex - 1.0) % \(ringCount)u];
            float off = rho - wide * (drawnIndex + L * ring.x) - spacing * element.z;
            float band = L * ring.z * spacing;
            float held = off - clamp(off, -band, band);
            float strength = mix(1.0, ring.y * formVarietyLines(local.yz, v.shape), L);
            float k = f * M.z * element.x;
            if (ring.w > 0.0) kept *= formVarietyOpen(shaped.yz, ring.w, drawnIndex, v);
            strength *= mix(1.0, kept, L);
            float along = local.x - spacing * cellX;
            float3 change = -k * float3((strength - 1.0) * along,
                                        strength * held * way - even * out);
            change += formVarietyHitPace * spacing * float3(hit.y, hit.x * way);
            return change;
        }

        // What the lattice's spring changes by toward the showing's cell and each bar's drawn
        // width and length, in the formations' frame, at `local`, for a particle of `pick`.
        static float3 formVarietyLattice(float3 local, float pick, float f, float4 M,
                                         float level, float spacing,
                                         constant FormVarietyUniforms &v) {
            float L = v.lever.x;
            float second = M.x + 0.5 * (1.0 - M.x);
            uint axis = pick < M.x ? 0u : (pick < second ? 1u : 2u);
            float3 along = axis == 0u ? float3(1, 0, 0)
                : (axis == 1u ? float3(0, 1, 0) : float3(0, 0, 1));
            float3 keep = 1.0 - along;
            float3 even = (local - spacing * rint(local / spacing)) * keep;
            float size = spacing * mix(1.0, v.lever.z, L);
            float3 cell = rint(local / size) * keep;
            int3 at = int3(cell);
            uint key = uint(at.x * 73856093 ^ at.y * 19349663 ^ at.z * 83492791)
                ^ (axis * 2654435761u) ^ uint(v.lever.w * 16777216.0);
            float width = mix(v.bars.x, v.bars.y, random01(key)) * size * L
                * (0.7 + 0.6 * level);
            float run = mix(v.bars.z, v.bars.w, random01(key + 1u));
            float period = run + formVarietyBarGap;
            float s = fract(dot(local, along) / (size * period) + random01(key + 2u)) * period;
            float inBar = smoothstep(0.0, 0.5, min(s, run - s));
            float strength = mix(1.0, mix(\(ringGone), 1.0, inBar), L);
            float slide = 0.0;
            if (v.lopsided[1].w > 0.0) {
                float2 missing = formVarietyMissing(local, along, size, key,
                                                    v.lopsided[1]);
                strength *= missing.x;
                slide = L * missing.y;
            }
            float3 off = (local - size * rint(local / size)) * keep;
            float3 held = off - clamp(off, -width, width);
            float3 change = -f * M.z * (strength * held - even);
            if (v.lopsided[1].w > 0.0) change += slide * along;
            return change;
        }

        // The pass's force at `stored` moving at `moving`, with the formations' pulls `form`.
        static float3 formVarietyPull(float4 stored, float3 moving, float4 form,
                                      constant FlockUniforms &u,
                                      constant FormVarietyUniforms &v) {
            OneBodyFrame frame = oneBodyFrameOf(stored.xyz, u);
            float spacing = u.fold.w;
            float4 M = u.formMeasures;
            float phase = 17.0 * u.oneBody.w;
            float3 change = float3(0.0);
            float3 loops = float3(0.0);
            if (form.z > 0.0 && v.own.x > 0.0) {
                loops = v.lever.x * formVarietyLoops(stored.xyz - u.thrown.xyz, moving, stored.w,
                                                     form.z * v.own.x, u, v);
            } else if (form.z > 0.0) {
                change += formVarietyRings(frame.local, form.z, M, u.oneBody.x * M.y, u.motion.w,
                                           phase, spacing, v);
            }
            if (form.y > 0.0) {
                float pick = fract(stored.w * 104.729);
                if (v.own.y > 0.0) {
                    float3 w = float3(dot(moving, frame.a), dot(moving, frame.b),
                                      dot(moving, frame.c));
                    change += v.lever.x
                        * formVarietyCells(frame.local, w, pick, form.y * v.own.y, M, u.oneBody.y,
                                           spacing, u.bounds.x, 1.0 + u.formFirm.y, u, v);
                } else {
                    change += formVarietyLattice(frame.local, pick, form.y, M, u.oneBody.y,
                                                 spacing, v);
                }
            }
            return loops + change.x * frame.a + change.y * frame.b + change.z * frame.c;
        }

        // A step of the change in the rings' and the lattice's springs on particle `identity`,
        // whose number is `number`, by its side's formations in a mingle.
        static void formVaried(thread float3 &place, thread float3 &v,
                                                         float number, uint identity,
                                                         constant FlockUniforms &u,
                                                         constant FormVarietyUniforms &variety) {
            float dt = u.motion.x;
            float3 change = formVarietyPull(float4(place, number), v, sidedForm(identity, u), u,
                                            variety) * dt;
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}
