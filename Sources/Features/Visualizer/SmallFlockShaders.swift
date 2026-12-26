import Choreography
import Metal
import simd

/// The flocks of their own in Metal (ADR 0603, `SmallFlocks`), in the world past the old edge
/// (`LargerWorldGrid`). Each has a place that moves, a size, a turn and a hold, kept in a few lanes on
/// the GPU after the coarse grid's sums, and in the same buffers, so nothing more is bound.
///
/// **How one comes and goes.** Each step one of the free places in the list looks at a few cells of the
/// coarse grid and takes the densest that is dense enough and no other's. Its hold grows, and its size
/// follows how much it holds. One that holds too little, or drifts into a larger one, lets go.
///
/// **What it holds.** A particle out there goes with the one that holds it most: a big near one over
/// a small far one, each by a share of its own that is drawn anew every so often, so they trade.
/// One a hit threw out joins only one it passes. It makes for a place of its own among the flock's
/// wisps, which turn about the flock each at its own speed.
///
/// **What moves it.** It goes slowly round the body at a distance of its own, is drawn to the others
/// or keeps off them, and follows what it holds. The music throws and swells what it holds, never the
/// flock whole (`SmallFlocks.Answer`).
enum SmallFlockShaders {
    static let most = SmallFlocks.most
    /// Where the lanes start among the larger world's, and how many each flock has.
    static let lanesStart = 13
    static let lanesEach = 3
    /// What a flock keeps in the sums' buffer: two sums, its state a step ago and its state now.
    static let sumLanes = 2
    static let stateLanes = 4
    static let addLength = most * sumLanes
    static let sumLength = most * (sumLanes + 2 * stateLanes)
    /// The adds' whole numbers to one.
    static let scale: Float = 128
    /// The density of the outer cells one gathers at, where few do and where all that can: with all
    /// that may be out spread evenly over the near space it is 1.
    static let densities: ClosedRange<Float> = 9...45
    /// The share of `LargerWorld.most` a flock needs to live.
    static let least: Float = 0.012
    /// The share of what may be out that no flock calls, so there is loose dust between them.
    static let stray: Float = 0.22
    static let wisps: Float = 34
    static let threads = 4
    /// The share of the flocks in the scheme's accent.
    static let rareShare: Float = 0.2
    /// The light a flock's particles keep on quiet music, where the body is dim.
    static let quietLight: Float = 0.3
    static let crowdDims: Float = 0.6
    /// The share of the called that is on its way back to the body where the two mingle wholly.
    static let returns: Float = 0.3
    /// How fast a full throw moves a particle, a second, and the share of a flock's it takes.
    static let thrown: Float = 21
    static let thrownShare: Float = 0.34

    /// The lanes of `frame`, whose answers are the mean `answers` over the step; empty for none.
    static func lanes(
        _ frame: SmallFlocks.Frame, answers: [SmallFlocks.Answer], keep: Float, parts: Float,
        particles: Float
    ) -> [SIMD4<Float>] {
        guard frame.weight > 0, frame.tempers.count == most, answers.count == most else {
            return []
        }
        let share = LargerWorld.most * particles
        // None gathers where the leaning is nearly none.
        let need =
            frame.open > 0.05
            ? densities.upperBound + (densities.lowerBound - densities.upperBound) * frame.open : 0
        return [SIMD4(need, max(1 - keep, 0.05) * parts / share / scale, keep, frame.weight)]
            + zip(frame.tempers, answers).flatMap { temper, answer in
                [
                    answer, SIMD4(temper.size, temper.spin, temper.pace, temper.drawn),
                    SIMD4(temper.far, temper.stretch, temper.loose, frame.quiet),
                ]
            }
    }

    static let source = """
        constant uint flocksMost = \(most);
        constant uint flocksAt = uint(worldCells * worldCells * worldCells);
        constant uint flocksWas = flocksAt + flocksMost * \(sumLanes);
        constant uint flocksNow = flocksWas + flocksMost * \(stateLanes);

        // One flock: xyz its middle, w its size; its velocity, w the share of `LargerWorld.most` it
        // holds; its long side's way, w how far it lives; the axis it turns about, w how far round.
        struct SmallFlock { float4 at; float4 going; float4 along; float4 round; };

        static SmallFlock flockOf(const device float4 *sums, uint from, uint s) {
            const device float4 *lane = sums + from + s * \(stateLanes);
            return { lane[0], lane[1], lane[2], lane[3] };
        }

        static constant float4 *flockLanes(constant float4 *world, uint s) {
            return world + \(lanesStart + 1) + \(lanesEach) * s;
        }

        // What each flock held a moment ago, faded, with the last step's particles added, and its
        // state as the next kernel reads it, so none reads one that has moved already.
        kernel void settleFlocks(device int4 *adds [[buffer(\(LargerWorldGrid.addsIndex))]],
                                 device float4 *sums [[buffer(\(LargerWorldGrid.sumsIndex))]],
                                 constant float4 *world [[buffer(\(LargerWorldGrid.lanesIndex))]],
                                 uint s [[thread_position_in_grid]]) {
            if (s >= flocksMost) return;
            float keep = world[\(lanesStart)].z;
            for (uint lane = 0; lane < \(sumLanes)u; lane++) {
                uint at = flocksAt + s * \(sumLanes) + lane;
                sums[at] = keep > 0.0
                    ? sums[at] * keep + float4(adds[at]) * world[\(lanesStart)].y : float4(0.0);
                adds[at] = int4(0);
            }
            for (uint lane = 0; lane < \(stateLanes)u; lane++) {
                uint at = s * \(stateLanes) + lane;
                sums[flocksWas + at] = keep > 0.0 ? sums[flocksNow + at] : float4(0.0);
            }
        }

        static float3 flockWay(uint key) {
            float z = 2.0 * random01(key) - 1.0;
            float angle = 6.2831853 * random01(key + 1u);
            return float3(sqrt(1.0 - z * z) * float2(cos(angle), sin(angle)), z);
        }

        kernel void leadFlocks(device float4 *sums [[buffer(\(LargerWorldGrid.sumsIndex))]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant float4 *world [[buffer(\(LargerWorldGrid.lanesIndex))]],
                               texture3d<float, access::sample> grid
                                   [[texture(\(LargerWorldGrid.gridTextureIndex))]],
                               uint s [[thread_position_in_grid]]) {
            if (s >= flocksMost) return;
            SmallFlock b = flockOf(sums, flocksWas, s);
            device float4 *now = sums + flocksNow + s * \(stateLanes);
            constant float4 *temper = flockLanes(world, s);
            float dt = u.motion.x - u.dense.z;
            float clock = u.motion.w;
            float edge = \(LargerWorldGrid.border) * u.grid.z;
            if (b.along.w <= 0.0) {
                for (uint lane = 0; lane < \(stateLanes)u; lane++) now[lane] = 0.0;
                // One free place a step looks for a crowd no other has.
                uint draw = hash(as_type<uint>(clock));
                if (world[\(lanesStart)].x <= 0.0 || draw % flocksMost != s) return;
                float best = world[\(lanesStart)].x;
                float3 at = 0.0;
                float4 crowd = 0.0;
                for (uint look = 0; look < 48u; look++) {
                    uint key = hash(draw + 7919u * look);
                    float3 q = mix(0.95 * edge, 0.8 * worldReach, pow(random01(key + 2u), 1.6))
                        * flockWay(key);
                    float4 here = worldAt(q, grid);
                    if (here.a <= best) continue;
                    bool taken = false;
                    for (uint o = 0; o < flocksMost; o++) {
                        SmallFlock other = flockOf(sums, flocksWas, o);
                        taken = taken || (other.along.w > 0.0
                            && length(other.at.xyz - q) < 1.7 * other.at.w + 0.12);
                    }
                    if (taken) continue;
                    best = here.a;
                    at = q;
                    crowd = here;
                }
                if (dot(at, at) <= 0.0) return;
                now[0] = float4(at, 0.4 * temper[1].x);
                now[1] = float4(crowd.rgb / max(crowd.a, 1e-3), 0.0);
                now[2] = float4(flockWay(draw + 11u), 0.4);
                now[3] = float4(flockWay(draw + 17u), 0.0);
                return;
            }
            float4 held = sums[flocksAt + s * \(sumLanes)];
            float4 moved = sums[flocksAt + s * \(sumLanes) + 1u];
            float mass = max(held.w, 0.0);
            float3 c = b.at.xyz;
            float r = max(length(c), 1e-3);
            float3 way = c / r;
            float3 a = 0.0;
            // Round the body, at a distance of its own that slowly swings in and out.
            float own = float(s) * 1.7;
            float want = temper[2].x * u.reach.x
                * (1.0 + 0.28 * sin((0.05 + 0.02 * fract(own * 0.37)) * clock + own));
            float3 pole = normalize(float3(0.35 * sin(own), 1.0, 0.35 * cos(1.3 * own)));
            float3 round = temper[1].z * r * cross(pole, way);
            a += clamp(0.3 * (want - r), -0.25, 0.25) * way + 0.7 * (round - b.going.xyz);
            a += 0.12 * flowAt(c + own, clock, 1.1);
            // To the others, or off them; into a larger one it goes for good.
            bool joins = false;
            for (uint o = 0; o < flocksMost; o++) {
                SmallFlock other = flockOf(sums, flocksWas, o);
                if (o == s || other.along.w <= 0.0) continue;
                float3 gap = other.at.xyz - c;
                float far = length(gap);
                float near = b.at.w + other.at.w;
                bool smaller = other.going.w > mass || (other.going.w == mass && o < s);
                joins = joins || (smaller && far < 0.75 * other.at.w);
                a += temper[1].w * 0.5 * saturate(3.0 * other.going.w) * near * gap
                    / (far * far + near * near);
            }
            float3 v = b.going.xyz + a * dt;
            float speed = length(v);
            v *= min(speed, 0.5 * u.reach.x) / max(speed, 1e-4);
            if (mass > 1e-4) {
                // After what it holds, a moment on from the faded sums.
                float3 mean = moved.xyz / mass;
                c += (held.xyz / mass + 0.15 * mean - c) * (1.0 - exp(-0.9 * dt));
            }
            c += v * dt;
            bool thin = mass < \(least);
            float life = b.along.w + dt * (joins ? -0.7 : thin ? -0.22 : 0.5);
            life = min(life, 1.0) * step(0.01, world[\(lanesStart)].w);
            float size = temper[1].x * u.reach.x * pow(max(mass, 0.02) / 0.25, 0.33333);
            size = b.at.w + (size - b.at.w) * (1.0 - exp(-0.7 * dt));
            float turned = dt * temper[1].y;
            float3 along = b.along.xyz + 0.35 * turned * cross(b.round.xyz, b.along.xyz);
            now[0] = float4(c, size);
            now[1] = float4(v, mass);
            now[2] = float4(normalize(along), max(life, 0.0));
            now[3] = float4(b.round.xyz, b.round.w + turned * temper[0].z);
        }

        // Which flock holds particle `identity`, at `q`, most: `flocksMost` for none. A full one has
        // little hold on more, or the largest took them all and no other gathered. A called one
        // feels them all from afar, another only one it passes.
        // With `mingle` some of the called go back to the body for a while: `back`, along the stream
        // of the one that would hold them.
        static uint flockFor(uint identity, float3 q, bool called, float turns, float mingle,
                             const device float4 *sums, float clock, thread bool &back) {
            // Its own likings, drawn anew every so often, each at its own time.
            uint lot = hash(identity * 31u + uint(clock / (16.0 + 22.0 * turns) + 5.0 * turns));
            if (called && random01(lot + 97u) < \(stray)) return flocksMost;
            back = called && random01(lot + 131u) < \(returns) * mingle;
            uint found = flocksMost;
            float best = 0.05;
            for (uint s = 0; s < flocksMost; s++) {
                SmallFlock b = flockOf(sums, flocksNow, s);
                if (b.along.w <= 0.0) continue;
                float gap = length(q - b.at.xyz);
                float hold = smoothstep(0.0, 0.6, b.along.w) * sqrt(b.going.w + 0.02) / (1.0 + 4.0 * b.going.w * b.going.w)
                    * (0.25 + random01(lot + s)) / (0.2 + gap * gap);
                if (!called) hold *= smoothstep(2.8, 1.4, gap / max(b.at.w, 0.05));
                if (hold > best) {
                    best = hold;
                    found = s;
                }
            }
            return found;
        }

        static uint flockKey(uint identity, uint s) { return hash(identity ^ (0x0603A5E1u + 977u * s)); }
        static uint wispOf(uint key) { return uint(\(wisps) * pow(random01(key), 1.5)); }

        // `light` in the scheme's colors, as bright to the eye, for a particle at `q` that flock `s`
        // holds, or any other out there with `held` false. The pigments leave alone what is outside,
        // and only they bring back in the body what the wash toward white and the layers' opposite
        // hues gray. A flock has a color it draws, taken on by what comes to it on the way; the rest
        // go by slow patches. The palettes of gray keep theirs.
        static float3 roamHued(float3 light, float3 q, uint s, bool held, const device float4 *sums,
                               constant float4 *world, constant FlockUniforms &u) {
            uint from = uint(u.palette.x);
            uint to = uint(u.palette.y);
            float share = u.scheme[0].w
                * mix(from == 1u || from == 6u ? 0.0 : 1.0, to == 1u || to == 6u ? 0.0 : 1.0,
                      u.palette.z);
            if (share <= 0.0) return light;
            float3 wave = organicWave3(0.7 * q, 0.01 * u.motion.w);
            float run = saturate(0.4 + 0.7 * wave.x);
            float rare = smoothstep(0.55, 0.85, wave.y);
            if (held) {
                SmallFlock b = flockOf(sums, flocksNow, s);
                uint its = hash(as_type<uint>(flockLanes(world, s)[2].x));
                float near = smoothstep(3.0, 1.2, length(q - b.at.xyz) / max(b.at.w, 0.05));
                run = mix(run, random01(its), near);
                rare = mix(rare, random01(its + 1u) < \(rareShare) ? 1.0 : 0.0, near);
            }
            float3 color = mix(schemeRun(run, u), u.scheme[2].rgb, rare);
            color /= max(max(color.r, max(color.g, color.b)), 1e-4);
            color = mix(color, float3(1.0), 0.45 * saturate(u.tracer.y));
            float3 eye = float3(0.2289746, 0.6917385, 0.0792869);
            float high = max(light.r, max(light.g, light.b));
            color *= min(dot(light, eye) / max(dot(color, eye), 1e-4), 1.6 * high);
            return mix(light, color, 0.85 * share);
        }

        // The pull of flock `s` on a particle of its own at `q` going at `v`, to its place among the
        // wisps, and the throw its answer gives some of them.
        static float3 flockPull(uint identity, float3 q, float3 v, float turns, uint s,
                                const device float4 *sums, constant float4 *world,
                                thread float &gap, thread float &struck) {
            SmallFlock b = flockOf(sums, flocksNow, s);
            constant float4 *temper = flockLanes(world, s);
            uint key = flockKey(identity, s);
            float clock = 0.05 * world[2].x;
            float3 axis = b.round.xyz;
            float3 along = b.along.xyz;
            float3 across = normalize(cross(axis, along) + float3(1e-4));
            // The wisp it is in, the first with the most, each turning at its own speed, and which of
            // the wisp's threads, which part and cross as they go.
            uint wisp = wispOf(key);
            uint strand = hash(key + 3u) % \(threads)u;
            uint its = hash(wisp + 64u * s + 0x51u);
            float loose = temper[2].z;
            bool arm = random01(its + 9u) < 0.12 + 0.3 * loose;
            float3 at = (arm ? 2.0 : 1.15) * spaceSpread(its);
            float angle = b.round.w * (arm ? 0.45 : 0.6 + 0.8 * random01(its + 8u));
            float3 out = at.x * temper[2].y * along + at.y * across + at.z * cross(along, across);
            float2 turn = float2(cos(angle), sin(angle));
            float swell = b.at.w * (1.0 + 0.55 * temper[0].y);
            out = swell * (out * turn.x + cross(axis, out) * turn.y
                           + axis * dot(axis, out) * (1.0 - turn.x));
            // Along the wisp, bent, thin at its ends.
            float3 own = spaceSpread(key + 20u);
            float3 way = organicWave3(1.9 * out / b.at.w + 9.0 * random01(its + 13u), clock) + 0.4 * along
                + 1.5 * spaceSpread(its + 30u) + 0.9 * spaceSpread(its + 60u + 7u * strand);
            way /= max(length(way), 1e-3);
            // No two of a length, a bend or a thickness: most are short and fine.
            float size = random01(its + 7u);
            float reaches = (0.18 + 0.85 * size * size) * (arm ? 1.6 : 1.0) * swell;
            float3 bent = organicWave3(1.5 * out / b.at.w + 2.6 * own.x * way, 2.0 * clock);
            float wide = random01(its + 12u);
            float thin = (0.04 + 0.2 * wide * wide + 0.12 * loose) * swell * (1.0 - 0.75 * abs(own.x));
            float bends = 0.6 + 2.2 * random01(its + 14u);
            float3 place = b.at.xyz + out + 0.22 * reaches * spaceSpread(its + 90u + 7u * strand)
                + reaches * (1.3 * own.x * way + bends * own.x * own.x * bent)
                + thin * (own.y * across + own.z * axis);
            float3 to = place - q;
            gap = length(to);
            float pace = (0.2 + 0.3 * turns) * (1.0 + 1.5 * saturate(gap - 0.4))
                * (0.7 + 0.3 * abs(temper[1].y) + 0.3 * temper[0].z);
            // What is flung coasts before the flock takes it back, if it does.
            float3 beside = v - b.going.xyz;
            float grip = 1.9 * (1.0 - 0.9 * smoothstep(0.7, 1.6, length(beside)));
            float3 a = grip * (pace * smoothstep(0.0, 0.25, gap) * to / max(gap, 1e-3) - beside);
            // Others on each kick it has heard, along its long side and outward.
            struck = 0.0;
            if (random01(key + 41u * uint(temper[0].w)) < \(thrownShare)) {
                float3 from = q - b.at.xyz;
                float side = dot(from, along) < 0.0 ? -1.0 : 1.0;
                float3 off = from / max(length(from), 1e-3) + 0.9 * side * along
                    + 0.7 * spaceSpread(key + 60u);
                float near = 1.0 - smoothstep(1.5, 3.0, length(from) / max(b.at.w, 0.05));
                a += \(thrown) * temper[0].x * near * (0.15 + turns * turns)
                    * off / max(length(off), 1e-3);
                struck = saturate(temper[0].x * near);
            }
            return smoothstep(0.0, 0.5, b.along.w) * a;
        }

        // Between the body and flock `s` what goes over, or `back`, runs as a stream: drawn in
        // toward a slow bent line from one to the other, wide at its ends, each to a place of its own
        // across it. What goes back slows as the body's own flow takes it.
        static float3 streamPull(uint identity, float3 q, float3 v, float turns, uint s, bool back,
                                 const device float4 *sums, constant FlockUniforms &u) {
            SmallFlock b = flockOf(sums, flocksNow, s);
            float whole = max(length(b.at.xyz), 1e-3);
            float3 way = b.at.xyz / whole;
            float along = dot(q, way) / whole;
            float r = length(q);
            float3 a = 0.0;
            float inner = 0.7 * u.reach.x;
            float on = smoothstep(0.1, 0.35, along) * smoothstep(1.05, 0.8, along)
                * smoothstep(0.8 * inner, 1.3 * inner, r)
                * smoothstep(0.9, 1.7, length(q - b.at.xyz) / max(b.at.w, 0.05));
            float3 bend = organicWave3(1.4 * along * way + 3.1 * float(s), 0.06 * u.motion.w);
            bend -= dot(bend, way) * way;
            float arch = 4.0 * along * (1.0 - along);
            float3 own = spaceSpread(hash(identity ^ 0x0604B1Eu));
            own -= dot(own, way) * way;
            // Folds of its own, so it frays and never thins to a line.
            float3 folds = organicWave3(2.1 * q + 2.0 * own, 0.09 * u.motion.w);
            float3 line = along * whole * way + 0.26 * whole * arch * bend
                + (0.13 + 0.3 * (1.0 - arch)) * (own + 0.45 * (folds - dot(folds, way) * way));
            float3 aside = line - q;
            aside -= dot(aside, way) * way;
            float off = length(aside);
            float3 across = v - dot(v, way) * way;
            a += on * 1.6 * ((0.25 + 0.3 * turns) * smoothstep(0.0, 0.25, off) * aside / max(off, 1e-3)
                             - across);
            if (back) {
                float pace = (0.25 + 0.35 * turns) * smoothstep(inner * 0.6, inner * 1.2, r);
                a += 1.6 * smoothstep(0.5 * inner, inner, r) * (-pace * q / max(r, 1e-3) - (v - across));
            }
            return u.pulse.z * a;
        }

        // The light of each of flock `s`'s particles: less the more of them lie on one another, whose
        // light adds up, most in the wisps with the most; and less on quiet music, where the body is dim.
        static float flockLight(uint identity, uint s, const device float4 *sums,
                                constant float4 *world) {
            SmallFlock b = flockOf(sums, flocksNow, s);
            float2 wisp = (float(wispOf(flockKey(identity, s))) + float2(0.0, 1.0)) / \(wisps);
            float2 before = pow(wisp, 0.66667);
            float crowd = (0.5 + 14.0 * (before.y - before.x)) * b.going.w / max(b.at.w * b.at.w, 0.01);
            return mix(1.0, \(quietLight), flockLanes(world, s)[2].w) / (1.0 + \(crowdDims) * crowd);
        }

        // Adds a particle at `q` going at `v` to what flock `s` holds where it `joins` one, unless it is
        // still on its way. Every lane calls it, and a SIMD group's particles in one flock add up
        // first: a few flocks hold them all, and each particle's own atomics waited in line at the
        // same few words. The lanes go through the group's flocks together: in a loop each left at its
        // own flock, the sums came out otherwise from run to run.
        static void joinFlock(bool joins, uint s, float3 q, float3 v, const device float4 *sums,
                              device atomic_int *adds) {
            if (joins) {
                SmallFlock b = flockOf(sums, flocksNow, s);
                joins = length(q - b.at.xyz) <= 2.6 * max(b.at.w, 0.1);
            }
            int4 at = int4(rint(float4(q, 1.0) * \(scale)));
            int4 going = int4(rint(float4(v, 0.0) * \(scale)));
            #ifdef \(FlockShaders.simdMacro)
            for (uint left = simd_or(joins ? 1u << s : 0u); left != 0u; left &= left - 1u) {
                uint flock = ctz(left);
                bool its = joins && s == flock;
                int4 atSum = simd_sum(its ? at : int4(0));
                int4 goingSum = simd_sum(its ? going : int4(0));
                if (!simd_is_first()) continue;
                uint to = (flocksAt + flock * \(sumLanes)) * 4u;
                for (uint value = 0; value < 4u; value++) {
                    atomic_fetch_add_explicit(&adds[to + value], atSum[value], memory_order_relaxed);
                    if (value == 3u) break;
                    atomic_fetch_add_explicit(&adds[to + 4u + value], goingSum[value],
                                              memory_order_relaxed);
                }
            }
            #else
            if (!joins) return;
            uint to = (flocksAt + s * \(sumLanes)) * 4u;
            for (uint value = 0; value < 4u; value++) {
                atomic_fetch_add_explicit(&adds[to + value], at[value], memory_order_relaxed);
                if (value == 3u) break;
                atomic_fetch_add_explicit(&adds[to + 4u + value], going[value],
                                          memory_order_relaxed);
            }
            #endif
        }

        """

    /// The step's seconds and the flocks' answers in the last frames, for the mean over the seconds a
    /// part of the flock steps at once, so no part misses any of a throw.
    struct Heard {
        private var before: [(dt: Float, answers: [SmallFlocks.Answer])] = []

        mutating func hear(_ frame: SmallFlocks.Frame, dt: Float) {
            guard dt > 0 else { return }
            before.append((dt, frame.answers))
            if before.count > 2 * HalfSteer.most { before.removeFirst(HalfSteer.most) }
        }

        /// Each answer over the last `seconds`; the kicks heard are the latest.
        func mean(over seconds: Float) -> [SmallFlocks.Answer] {
            guard let last = before.last?.answers else { return [] }
            var (sum, whole) = ([SmallFlocks.Answer](repeating: .zero, count: last.count), Float(0))
            for entry in before.reversed() {
                guard whole < seconds - 1e-5, entry.answers.count == last.count else { break }
                for index in sum.indices { sum[index] += entry.dt * entry.answers[index] }
                whole += entry.dt
            }
            return zip(sum, last).map { sum, last in
                SmallFlocks.Answer(sum.x / whole, sum.y / whole, sum.z / whole, last.w)
            }
        }
    }
}
