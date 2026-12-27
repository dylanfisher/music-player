import Choreography

/// The tempers handed on and the flocks that live by them, in Metal (`TemperField`, ADR 0629).
enum TemperShaders {
    /// How a particle holds its temper, before the list of the flock (`PackedFlock`) in the source.
    static let membership = """
        // A temper: 0 the body's, or a unit way in 22 bits, folded onto a square, and one bit that
        // says there is one. The 9 bits over them are free, and kept as they are.
        constant uint temperOwn = 1u << 22;
        constant uint temperBits = (1u << 23) - 1u;

        // Whether the form lets go of the particle that holds `mark`: the one place that says so. Such
        // a one is left out of the steer, and with it of the form, the bound and the orbs.
        static bool formLetsGo(uint mark) { return (mark & temperOwn) != 0u; }

        static uint temperPacked(float3 way) {
            way /= abs(way.x) + abs(way.y) + abs(way.z);
            float2 at = way.xy;
            if (way.z < 0.0) at = (1.0 - abs(way.yx)) * float2(way.x < 0.0 ? -1.0 : 1.0,
                                                              way.y < 0.0 ? -1.0 : 1.0);
            uint2 held = uint2(rint((at * 0.5 + 0.5) * 2047.0));
            return held.x | held.y << 11 | temperOwn;
        }

        static float3 temperOf(uint held) {
            float2 at = float2(held & 2047u, held >> 11 & 2047u) * (2.0 / 2047.0) - 1.0;
            float z = 1.0 - abs(at.x) - abs(at.y);
            if (z < 0.0) at = (1.0 - abs(at.yx)) * float2(at.x < 0.0 ? -1.0 : 1.0,
                                                         at.y < 0.0 ? -1.0 : 1.0);
            return normalize(float3(at, z));
        }

        """

    static let packArguments = """
        const device uint *tempers [[buffer(\(TemperField.heldIndex))]],
        device atomic_uint *parted [[buffer(\(TemperField.listIndex))]],
        """

    /// One with a temper of its own goes in a list apart, before it is anything else.
    static let packs = """
        bool parts = held && formLetsGo(tempers[id]);
        uint alike = simd_sum(parts ? 1u : 0u);
        uint place = simd_prefix_exclusive_sum(parts ? 1u : 0u);
        uint start = 0u;
        if (alike > 0u && simd_is_first()) {
            start = atomic_fetch_add_explicit(&parted[0], alike, memory_order_relaxed);
        }
        start = simd_broadcast_first(start) + place;
        if (parts) {
            reinterpret_cast<device uint *>(parted)[\(PackedFlock.header)u + start] = id;
        }
        held = held && !parts;
        """

    static let source = """
        constant int temperSide = \(TemperField.cells);
        constant float temperReach = \(TemperField.halfWidth);
        constant float temperWhole = 64.0;
        constant uint temperPicks = 8u * \(TemperField.cells * TemperField.cells * TemperField.cells)u;
        constant uint temperTotals = 9u * \(TemperField.cells * TemperField.cells * TemperField.cells)u;
        // How far a particle looks for a temper, in cells, and how sharply the more of them win.
        constant float temperLook = 1.4;
        // How near the body one must be to be the body's again, in its radii.
        constant float temperHome = 1.1;

        static float3 temperCellOf(float3 q) {
            return (q / temperReach * 0.5 + 0.5) * float(temperSide) - 0.5;
        }

        // The cell nearest `cell`, or -1 past the grid.
        static int temperAt(float3 cell) {
            int3 at = int3(rint(cell));
            if (any(at < 0) || any(at >= temperSide)) return -1;
            return at.x + temperSide * (at.y + temperSide * at.z);
        }

        // A sixteenth of the flock, or less of a big one, each in one of the cells round it, by its
        // nearness to each: what it adds, and its temper to be found, one of them by lot.
        kernel void temperVote(const device float4 *positions [[buffer(0)]],
                               const device float4 *velocities [[buffer(1)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               device atomic_int *votes [[buffer(\(TemperField.votesIndex))]],
                               const device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                               constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                               const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                               uint index [[thread_position_in_grid]]) {
            uint id = index;
            uint2 one = 0u;
            uint spot = 0u;
            if (voteTurns(id, identities, u, lanes)) {
                uint held = tempers[id] & temperBits;
                bool own = held != 0u;
                one = uint2(own ? 1u : 0u, 1u);
                uint draw = hash(identities[id] * 7919u ^ hash(uint(lanes[1].y) + 0x629u));
                float3 lot = float3(uint3(draw, draw >> 10u, draw >> 20u) & 1023u) * (1.0 / 1024.0);
                int place = temperAt(temperCellOf(canvasIn(positions[id].xyz, u)) + lot - 0.5);
                if (place >= 0) {
                    // One of the body's by lot, so a new temper starts where there is a body.
                    if (!own) spot = hash(draw ^ 0x5B07u) << 17 | uint(place);
                    float4 alike = own ? float4(temperOf(held), 0.0) : float4(0.0, 0.0, 0.0, 1.0);
                    float4 moving = own ? float4(velocities[id].xyz, 1.0) : float4(0.0);
                    float whole = temperWhole * max(lanes[3].y, 1.0);
                    int4 like = int4(rint(alike * whole));
                    int4 going = int4(rint(moving * whole));
                    for (uint value = 0u; value < 4u; value++) {
                        if (like[value] != 0) {
                            atomic_fetch_add_explicit(&votes[8u * uint(place) + value], like[value],
                                                      memory_order_relaxed);
                        }
                        if (going[value] != 0) {
                            atomic_fetch_add_explicit(&votes[8u * uint(place) + 4u + value],
                                                      going[value], memory_order_relaxed);
                        }
                    }
                    device atomic_uint *found =
                        reinterpret_cast<device atomic_uint *>(votes) + temperPicks + uint(place);
                    uint shown = (1u + hash(draw) % 511u) << 23 | held;
                    atomic_fetch_max_explicit(found, shown, memory_order_relaxed);
                }
            }
            #ifdef \(FlockShaders.simdMacro)
            one = simd_sum(one);
            spot = simd_max(spot);
            if (!simd_is_first()) return;
            #endif
            device atomic_uint *spots =
                reinterpret_cast<device atomic_uint *>(votes) + temperTotals + 3u;
            if (spot != 0u) atomic_fetch_max_explicit(spots, spot, memory_order_relaxed);
            for (uint value = 0u; value < 2u; value++) {
                if (one[value] == 0u) continue;
                atomic_fetch_add_explicit(&votes[temperTotals + value], int(one[value]),
                                          memory_order_relaxed);
            }
        }

        // The cells as the particles read them, and what is kept of each for the next step.
        kernel void temperCells(device int *votes [[buffer(\(TemperField.votesIndex))]],
                                constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                texture3d<float, access::write> like
                                    [[texture(\(TemperField.likeIndex))]],
                                texture3d<float, access::write> going
                                    [[texture(\(TemperField.goingIndex))]],
                                uint3 cell [[thread_position_in_grid]]) {
            uint side = uint(temperSide);
            uint at = cell.x + side * (cell.y + side * cell.z);
            float keep = lanes[3].x;
            device int *held = votes + 8u * at;
            int4 a = int4(held[0], held[1], held[2], held[3]);
            int4 b = int4(held[4], held[5], held[6], held[7]);
            float unit = lanes[0].w / temperWhole;
            // From nothing, what the buffer held before counts for nothing.
            bool starts = keep <= 0.0;
            like.write(starts ? float4(0.0) : float4(a) * unit, cell);
            going.write(starts ? float4(0.0) : float4(b) * unit, cell);
            a = int4(float4(a) * keep);
            b = int4(float4(b) * keep);
            for (uint value = 0u; value < 4u; value++) {
                held[value] = a[value];
                held[4u + value] = b[value];
            }
            device uint *found = reinterpret_cast<device uint *>(votes) + temperPicks + at;
            uint shown = *found;
            *found = uint(float(shown >> 23) * keep) << 23 | (shown & temperBits);
            if (any(cell != 0u)) return;
            // One thread keeps the whole flock's: how much more may leave, from 1 for all that may
            // to -1 for twice too much out.
            float out = float(votes[temperTotals]);
            float all = float(votes[temperTotals + 1u]);
            float share = starts ? 0.0 : out / max(all, 1.0);
            float most = lanes[0].z * lanes[0].y;
            float room = clamp((most - share) / max(most, 0.04), -1.0, 1.0);
            reinterpret_cast<device float *>(votes)[temperTotals + 2u] = room;
            // A temper is given for some steps, all of them round the spot found on the first.
            device uint *spots = reinterpret_cast<device uint *>(votes) + temperTotals + 3u;
            uint given = uint(lanes[3].z);
            if (starts || spots[1] != given) {
                // One that is sung has its place (`VoiceManner`).
                int sung = lanes[4].w > 0.0 ? temperAt(temperCellOf(lanes[2].xyz)) : -1;
                spots[2] = starts ? 0u : sung >= 0 ? uint(sung) : spots[0] & 0x1FFFFu;
            }
            spots[1] = given;
            spots[0] = 0u;
            votes[temperTotals] = int(out * keep);
            votes[temperTotals + 1u] = int(all * keep);
        }

        // How much like temper `held` the cell at `place` is, in the body's own density.
        static float temperLike(uint held, float4 like) {
            return held == 0u ? max(like.w, 0.0) : max(dot(temperOf(held), like.xyz), 0.0);
        }

        // The same sixteenth take on a temper found beside them, or the one given round a place.
        kernel void temperTurn(const device float4 *positions [[buffer(0)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               const device uint *votes [[buffer(\(TemperField.votesIndex))]],
                               device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                               constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                               texture3d<float, access::sample> like
                                   [[texture(\(TemperField.likeIndex))]],
                               const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                               uint index [[thread_position_in_grid]]) {
            uint id = index;
            if (!pigmentTurns(id, identities, u, lanes)) return;
            uint identity = identities[id];
            uint held = tempers[id] & temperBits;
            float3 p = positions[id].xyz;
            // The swimmers and what is called out into the larger world have a life of their own.
            if (held == 0u && ((u.swim.x > 0.0 && swims(identity, u))
                               || (u.world.x > 0.0 && worldFar(identity, p, u)))) return;
            float3 q = canvasIn(p, u);
            float r = length(q) / u.reach.x;
            float room = as_type<float>(votes[temperTotals + 2u]);
            float spare = max(room, 0.0);
            uint roll = hash(identity * 7919u ^ hash(uint(lanes[1].y)));
            uint next = held;
            if (lanes[1].w > 0.0 && (held != 0u || spare > 0.01)) {
                // The body gives no more than may still leave: about the ball of that share.
                float most = lanes[0].z * lanes[0].y;
                float wide = held != 0u ? lanes[2].w
                    : min(lanes[2].w, pow(most * spare, 1.0 / 3.0));
                // Uneven, so a new flock starts with no outline of a ball's.
                uint side = uint(temperSide);
                uint spot = votes[temperTotals + 5u];
                float3 cell = float3(uint3(spot % side, spot / side % side, spot / (side * side)));
                float3 middle = ((cell + 0.5) / float(side) * 2.0 - 1.0) * temperReach;
                float3 off = (q - middle) / u.reach.x;
                float3 wave = organicWave3(off * (2.4 / wide), 1.7 * lanes[3].z);
                float away = length(off + 0.45 * wide * wave) / wide;
                if (away < 0.75 + 0.35 * random01(roll + 5u)) next = temperPacked(lanes[4].xyz);
            }
            if (next == held && random01(roll) < lanes[1].z) {
                float3 cell = temperCellOf(q);
                float3 look = float3(random01(roll + 1u), random01(roll + 2u), random01(roll + 3u));
                int place = temperAt(cell + temperLook * (2.0 * look - 1.0));
                uint found = place < 0 ? 0u : votes[temperPicks + uint(place)];
                uint other = found & temperBits;
                if (found >> 23 != 0u && other != held) {
                    float4 near = like.sample(worldSampler, q / temperReach * 0.5 + 0.5);
                    float its = temperLike(other, near);
                    float share = its / max(its + temperLike(held, near), 1e-3);
                    float gives = share * share;
                    if (held == 0u) gives = 2.5 * share * spare;
                    else if (other == 0u) {
                        gives *= r > temperHome
                            ? 0.0 : max(1.0 - 1.6 * spare, 0.0) - 1.5 * min(room, 0.0);
                    }
                    if (random01(roll + 4u) < gives) next = other;
                }
            }
            if (next != held) tempers[id] = (tempers[id] & ~temperBits) | next;
        }

        // One step of a particle that lives by itself.
        kernel void temperParticles(device float4 *positions [[buffer(0)]],
                                    device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    constant Orb *orbs [[buffer(3)]],
                                    device float4 *previous [[buffer(4)]],
                                    device half4 *lights [[buffer(5)]],
                                    constant Shock *shocks [[buffer(6)]],
                                    constant Comet *comets [[buffer(7)]],
                                    const device uint *votes [[buffer(\(TemperField.votesIndex))]],
                                    const device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                                    constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                    texture3d<float, access::sample> atlas [[texture(0)]],
                                    texture3d<float, access::sample> like
                                        [[texture(\(TemperField.likeIndex))]],
                                    texture3d<float, access::sample> going
                                        [[texture(\(TemperField.goingIndex))]],
                                    const device uint *identities
                                        [[buffer(\(ParticleSort.identitiesIndex))]],
                                    const device uint *parted
                                        [[buffer(\(TemperField.listIndex))]],
                                    uint at [[thread_position_in_grid]]) {
            if (at >= parted[0]) return;
            uint id = parted[\(PackedFlock.header)u + at];
            uint identity = identities[id];
            float4 stored = positions[id];
            float3 v = velocities[id].xyz;
            stored.xyz += v * u.gridShift.w;
            float3 p = stored.xyz;
            float dt = u.motion.x;
            if (dt > 0.0) previous[id] = stored;
            float3 q = canvasIn(p, u);
            float r = length(q) / u.reach.x;
            float3 way = q / max(length(q), 1e-4);
            float one = fract(stored.w * 7411.0);
            float two = fract(stored.w * 1931.0);
            float room = as_type<float>(votes[temperTotals + 2u]);
            float3 temper = temperOf(tempers[id]);
            float tight = 0.5 + 0.5 * temper.x;
            float fast = 0.5 + 0.5 * temper.y;
            float top = max(u.motion.y * (u.limits.y > 0.5 ? u.softSpeed.y : 1.0), 1e-3);

            // In quiet, soft music they hold as a few wide soft bodies: thinner, with hardly a strand, and
            // drawn to what lies farther off, since over a cell or two a thin one falls into threads.
            float soft = saturate(1.25 * lanes[3].w - 0.25); // none of it in music hardly soft

            // What is round it: those like it, the body and the way the others go.
            float3 place = q / temperReach * 0.5 + 0.5;
            float reach = (1.9 + 3.0 * soft) / float(temperSide);
            float4 near = like.sample(worldSampler, place);
            float4 moved = going.sample(worldSampler, place);
            float4 dx = like.sample(worldSampler, place + float3(reach, 0, 0))
                - like.sample(worldSampler, place - float3(reach, 0, 0));
            float4 dy = like.sample(worldSampler, place + float3(0, reach, 0))
                - like.sample(worldSampler, place - float3(0, reach, 0));
            float4 dz = like.sample(worldSampler, place + float3(0, 0, reach))
                - like.sample(worldSampler, place - float3(0, 0, reach));
            float across = 1.0 / (4.0 * reach * temperReach);
            float3 toLike = across * float3(dot(dx.xyz, temper), dot(dy.xyz, temper),
                                            dot(dz.xyz, temper));
            float3 toBody = across * float3(dx.w, dy.w, dz.w);
            float alike = max(dot(near.xyz, temper), 0.0);
            float body = max(near.w, 0.0);

            // Like keeps with like, up to how tight it is, and parts from the body and the unlike.
            float settle = mix(0.7 + 2.3 * tight * tight, 0.3, 0.9 * soft);
            float crowd = (settle - alike) / max(settle, alike);
            // Drawn together only as hard as the music's flock goes, or a quiet part's would knot.
            float drawn = (1.0 + 1.4 * tight) * max(saturate(1.4 * top), 0.7 * soft);
            float3 a = (crowd > 0.0 ? drawn : 3.0) * crowd * toLike / (alike + 0.3);
            a -= 1.1 * toBody / (body + 0.4);
            // It lines up with them, the more of what is round it is like it.
            float pure = alike / (max(moved.w, 0.0) + 0.5 * body + 0.15);
            float3 mean = moved.xyz / max(moved.w, 0.05);
            a += (2.0 + 3.0 * two) * saturate(pure) * (mean - v);
            // Its own pace, and the turn it leans to, which comes and goes.
            float pace = top * (0.35 + 0.65 * fast) * (0.6 + 0.8 * one);
            float speed = length(v);
            a += 1.4 * (pace / max(speed, 0.05) - 1.0) * v;
            float3 pole = normalize(temper.yzx + float3(0.2, 0.31, 0.1));
            float swing = 0.4 + 0.6 * sin(0.21 * u.motion.w + 9.0 * temper.x);
            a += (0.4 + 1.1 * abs(temper.z)) * (temper.z < 0.0 ? -1.0 : 1.0) * swing
                * cross(pole, v);
            // A slow flow, each flock in its own part of it, and the sheets that make its strands.
            a += (0.5 - 0.3 * soft) * pace * flowAt(p + 2.0 * temper, u.motion.w, 1.3);
            // Where they are soft each also drifts a way of its own, so a thin stretch stays a wisp with
            // some width and doesn't draw into a bright line.
            a += 3.0 * soft * pace * throwTurn(identity * 71u + 9u);
            float3 folds = 3.6 * q + 6.0 * temper + 0.05 * u.motion.w;
            float4 field = filamentNoise<true>(folds, 0.04 * u.motion.w);
            float slope = max(length(field.xyz), 1e-2);
            float off = field.w / slope / 0.07;
            // What crosses a sheet tears it, so strands lie along the way the flock goes and no walls
            // of cells stand (ADR 0520).
            float crosses = abs(dot(v, field.xyz)) / (slope * max(length(v), 1e-3));
            float grip = 0.5 * (1.0 - 0.9 * soft) * exp(-0.5 * off * off) * (1.0 - float(lights[id].a))
                * (1.0 - smoothstep(0.35, 0.8, crosses));
            a -= filamentPull(grip, top * off, top, dot(v, field.xyz / slope), dt)
                * field.xyz / slope;
            // One with none like it round it goes home, as all do when too many are out or the
            // flocks are let go; and none goes past the grid.
            float lonely = 1.0 - smoothstep(0.02, 0.25, alike);
            float home = max(max(0.35 * lonely, -room), 1.0 - lanes[0].y);
            // How far that is comes and goes with the flock, so they come by each other and the body.
            float far = (1.35 + 0.65 * fast) * (0.8 + 0.2 * sin(0.17 * u.motion.w + 7.0 * temper.z));
            float outward = dot(v, way);
            a -= smoothstep(0.7, 1.2, r) * home * (0.5 + 0.5 * two + 0.8 * max(outward, 0.0)) * way;
            a -= (1.6 * max(r - far, 0.0) + smoothstep(0.7 * far, far, r) * 0.5 * max(outward, 0.0))
                * way;

            // The music that reaches it, by what reaches the body: the kick's and the snare's pushes, a
            // hit's and a comet's, a build's rise, a drop's release, the breath and the hats.
            float hit = 0.0;
            float glow;
            float4 kicked = waveAt(p, u, glow) + float4(u.kick.y * p, abs(u.kick.z) * length(p));
            float4 thrown = kickThrow(p, identity, u);
            float4 swept = snareThrow(p, identity, 0.0, u);
            a += kicked.xyz + thrown.xyz + swept.xyz;
            a += (1.0 - u.swimMusic.z) * shockPush(p, identity, shocks, hit);
            cometPush(p, comets, 1.0 - u.swimMusic.z, a, hit, glow);
            float sparkled = hatShare(identity, 0.0, u);
            float4 built = buildAndBreath(p, identity, sparkled, u, glow);
            a += built.xyz;
            float struck = max(float(lights[id].a) * u.hits.x, saturate(hit));

            float3 gone = v + a * dt;
            float most = top * (1.0 + u.hits.y * struck) + u.kick.w * kicked.w + thrown.w
                + u.snare.w * swept.w + built.w + pulseOut(p, u).y + (sparkled > 0.0 ? u.hat.w : 0.0);
            speed = length(gone);
            if (speed > most) gone *= (most + (speed - most) * exp(-4.0 * dt)) / speed;
            v = gone;
            p += v * (dt - u.dense.z);
            float3 inside = canvasIn(p, u);
            float length2 = length(inside);
            if (length2 > 0.97 * temperReach) {
                p = canvasOut(inside / length2 * 0.97 * temperReach, u);
                v -= max(dot(v, inside / length2), 0.0) * inside / length2;
            }
            positions[id] = float4(p, stored.w);
            float density = length2 < 0.95 * u.grid.z ? densityAt(p, atlas, u).a
                                                      : 1.5 * alike * u.steer.z;
            velocities[id] = float4(v, density);
            float depth = (u.viewProjection * float4(p, 1.0)).w;
            float3 light = particleLight(positions[id], velocities[id], depth, u,
                                         orbHue(p, u, orbs));
            float brightest = max(light.r, max(light.g, light.b));
            light = washed(light, saturate(u.flock.w * struck + 0.25 * glow), u.tint.x,
                           float3(brightest), false)
                * (1.0 + u.hits.z * struck + glow);
            lights[id] = half4(half3(light), half(struck));
        }

        """
}
