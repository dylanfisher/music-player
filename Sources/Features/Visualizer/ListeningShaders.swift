import Choreography
import simd

/// What each particle hears and what that makes of it, in Metal (`ListeningField`, ADR 0640).
enum ListeningShaders {
    /// The buffer slots of its marks and lanes, which the flash's and the pigments' steps take too: each
    /// binds its own before it runs.
    static let heldIndex = 10
    static let index = 11
    /// The first of the lanes a push has, after those of the stuffs, and how many each has.
    static let firstPush = 6
    static let pushLanes = 5
    /// How far each push's bend lies from the last one's, along all three axes.
    static let bendShift: Float = 0.61

    /// Whether a push is alive in `frame`, for the pass after the steer.
    static func runs(_ frame: Listening.Frame?) -> Bool {
        frame.map { $0.weight > 0 && !$0.pushes.isEmpty } ?? false
    }

    static let source = """
        // How far a particle hears each part, 1 in all: the bass, the drums, a line and the voice, 8
        // bits each. Nothing held is one that hasn't heard anything yet.
        static float4 heardOf(uint held) {
            float4 heard = float4(uint4(held, held >> 8, held >> 16, held >> 24) & 255u);
            return heard / max(heard.x + heard.y + heard.z + heard.w, 1.0);
        }

        // Packed with `roll`, 0 to 1, for the rest, so a small change isn't lost to the rounding.
        static uint heardPacked(float4 heard, float roll) {
            heard = max(heard, 0.0);
            heard /= max(heard.x + heard.y + heard.z + heard.w, 1e-5);
            uint4 held = min(uint4(254.0 * heard + roll), 255u);
            return held.x | held.y << 8 | held.z << 16 | held.w << 24;
        }

        // A step of the pushes on particle `identity`, at the place the steer moved it to. Each is a
        // force where it lands, for as long as it sounds, and the particle a weight on a spring, by what
        // it hears; the step drives it at the pace such a weight has there and then, for the seconds in
        // the first lane: those since the particle last felt a hit.
        //
        // `t` seconds after a steady force came on, such a weight has still to go exp(-fall t) (cos(turn t)
        // + over sin(turn t)) of the way to where it comes to rest. What it went in the step before is
        // those two terms again, each by a number of its own, which is the same for every push.
        static void listened(thread float3 &place, thread float3 &v, uint identity, uint held,
                             constant FlockUniforms &u, constant float4 *lanes) {
            float dt = lanes[0].z;
            if (dt <= 0.0 || held == 0u) return;
            // One in ten holds still, and none is driven out where the flock's bound would line them up.
            float own = random01(identity * 59u + 640u);
            if (own < 0.1) return;
            float4 h = heardOf(held);
            float swing = exp(dot(h, lanes[1]));
            float damping = dot(h, lanes[2]);
            float mass = exp(dot(h, lanes[3]));
            float speed = exp(dot(h, lanes[4]));
            float far = dot(h, lanes[5]);
            float fall = damping * swing;
            float turn = swing * sqrt(max(1.0 - damping * damping, 0.05));
            float over = fall / turn;
            float stepCosine;
            float stepSine = sincos(turn * dt, stepCosine);
            float2 went = exp(fall * dt)
                * float2(stepCosine - over * stepSine, stepSine + over * stepCosine) - float2(1.0, over);
            float reach = max(u.reach.x, 1e-3);
            float3 q = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float limit = 0.9 + 0.6 * random01(identity * 17u + 11u);
            float room = 1.0 - smoothstep(limit - 0.2, limit + 0.25, length(q));
            // How far and how late each goes is by place more than its own, so an area doesn't move as one
            // piece and neighbors stay together, which keeps its edge sharp.
            float uneven = organicWave(2.6 * q, 0.0, 5.3);
            float late = (0.05 * own + 0.2 * saturate(0.5 + 0.5 * uneven)) / swing;
            OrganicWaves bends = organicWavesAt(2.3 * q);
            float3 want = 0.0;
            float hold = 0.0;
            uint count = uint(lanes[0].x);
            for (uint index = 0u; index < count; index++) {
                constant float4 *push = lanes + \(firstPush)u + \(pushLanes)u * index;
                float taken = dot(push[1], h);
                float3 off = q - push[0].xyz;
                float away = length(off);
                taken *= exp(-away * away / (far * far));
                float t = push[2].x - away / speed - late;
                if (t <= 0.0 || taken < 0.01) continue;
                // Since it came on, and since it let go, below 0 while it still pushes.
                float2 since = float2(t, t - push[2].y);
                float2 left = exp(-fall * max(since, 0.0));
                if (left.y < 1e-3) continue;
                float2 cosines;
                float2 sines = sincos(turn * since, cosines);
                float2 moves = left * (went.x * cosines + went.y * sines);
                moves = select(moves, 1.0 - left * (cosines + over * sines), since < dt);
                moves = select(moves, 0.0, since <= 0.0);
                float moved = moves.x - moves.y;
                // Outward and a little away from where it landed, bent, and no two pushes alike.
                float3 bend = organicShifted(bends, push[3].xyz, push[4].xyz);
                float3 out = normalize(0.7 * off + 0.6 * q + 0.8 * bend + 1e-4);
                want += push[0].w * taken * moved / dt * out;
                hold = max(hold, min(5.0 * taken * push[2].w, 1.0) * left.y);
            }
            float pace = length(want);
            if (hold < 1e-3 || pace < 1e-5) return;
            float3 way = want / pace;
            pace *= reach / (mass * swing * swing) * clamp(0.95 + 0.5 * uneven, 0.3, 1.7)
                * (0.8 + 0.4 * own) * room;
            float take = lanes[0].y * hold * (1.0 - exp(-(12.0 + 2.0 * swing) * dt));
            float3 change = canvasOut(take * (pace - dot(canvasIn(v, u), way)) * way, u);
            v += change;
            place += change * (u.motion.x - u.dense.z);
        }

        constant uint hearingTotals =
            4u * \(TemperField.cells * TemperField.cells * TemperField.cells)u;

        static void hearingAdded(device atomic_uint *votes, uint heard) {
            if (heard != 0u) atomic_fetch_add_explicit(votes, heard, memory_order_relaxed);
        }

        static void hearingAdded(device atomic_uint *votes, uint4 heard) {
            hearingAdded(votes, heard.x);
            hearingAdded(votes + 1, heard.y);
            hearingAdded(votes + 2, heard.z);
            hearingAdded(votes + 3, heard.w);
        }

        // A sixteenth of the flock, or less of a big one, adds how far it hears each part to its cell and to
        // the whole flock's.
        kernel void hearingVote(const device float4 *positions [[buffer(0)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                device atomic_uint *votes [[buffer(\(ListeningField.votesIndex))]],
                                const device uint *hearing [[buffer(\(heldIndex))]],
                                constant float4 *lanes [[buffer(\(index))]],
                                const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                uint index [[thread_position_in_grid]]) {
            uint id = index;
            uint4 heard = 0u;
            if (voteTurns(id, identities, u, lanes)) {
                uint held = hearing[id];
                heard = uint4(held, held >> 8, held >> 16, held >> 24) & 255u;
                heard *= max(uint(lanes[3].y), 1u);
                uint draw = hash(identities[id] * 7919u ^ hash(uint(lanes[1].y) + 0x640u));
                float3 lot = float3(uint3(draw, draw >> 10u, draw >> 20u) & 1023u) * (1.0 / 1024.0);
                int place = temperAt(temperCellOf(canvasIn(positions[id].xyz, u)) + lot - 0.5);
                if (place >= 0) hearingAdded(votes + 4u * uint(place), heard);
                heard /= 16u;
            }
            #ifdef \(FlockShaders.simdMacro)
            heard = simd_sum(heard);
            if (!simd_is_first()) return;
            #endif
            hearingAdded(votes + hearingTotals, heard);
        }

        // The cells as the particles read them, and what is kept of each for the next step.
        kernel void hearingCells(device uint *votes [[buffer(\(ListeningField.votesIndex))]],
                                 constant float4 *lanes [[buffer(\(index))]],
                                 texture3d<float, access::write> grid
                                     [[texture(\(ListeningField.gridIndex))]],
                                 uint3 cell [[thread_position_in_grid]]) {
            uint side = uint(temperSide);
            uint at = 4u * (cell.x + side * (cell.y + side * cell.z));
            float keep = lanes[3].z;
            uint4 held = uint4(votes[at], votes[at + 1u], votes[at + 2u], votes[at + 3u]);
            grid.write(keep <= 0.0 ? float4(0.0) : float4(held) * (1.0 / 255.0), cell);
            held = uint4(float4(held) * keep);
            votes[at] = held.x;
            votes[at + 1u] = held.y;
            votes[at + 2u] = held.z;
            votes[at + 3u] = held.w;
            if (any(cell != 0u)) return;
            // One thread keeps the whole flock's, as shares of it for the turns.
            device uint *all = votes + hearingTotals;
            float4 heard = keep <= 0.0 ? float4(0.0)
                : float4(uint4(all[0], all[1], all[2], all[3]));
            float whole = heard.x + heard.y + heard.z + heard.w;
            float4 shares = whole > 0.0 ? heard / whole : lanes[2];
            device float *known = reinterpret_cast<device float *>(all) + 4;
            known[0] = shares.x;
            known[1] = shares.y;
            known[2] = shares.z;
            known[3] = shares.w;
            held = uint4(heard * keep);
            all[0] = held.x;
            all[1] = held.y;
            all[2] = held.z;
            all[3] = held.w;
        }

        // The same sixteenth take on some of what those beside them hear, the parts that most hear there
        // the more, and a part that has less of the body than it asks for wins over more. A push teaches
        // those where it lands its part.
        kernel void hearingTurn(const device float4 *positions [[buffer(0)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                const device uint *votes [[buffer(\(ListeningField.votesIndex))]],
                                device uint *hearing [[buffer(\(heldIndex))]],
                                constant float4 *lanes [[buffer(\(index))]],
                                texture3d<float, access::sample> grid
                                    [[texture(\(ListeningField.gridIndex))]],
                                const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                uint index [[thread_position_in_grid]]) {
            uint id = index;
            if (!pigmentTurns(id, identities, u, lanes)) return;
            uint roll = hash(identities[id] * 7919u ^ hash(uint(lanes[1].y) + 0x4E4Cu));
            float3 place = canvasIn(positions[id].xyz, u);
            float3 q = (place - canvasIn(u.thrown.xyz, u)) / max(u.reach.x, 1e-3);
            float4 asked = lanes[2];
            uint had = hearing[id];
            // Uneven patches, others for each part.
            float3 at = 1.5 * q;
            float4 lies = float4(organicWave(at, 0.0, lanes[3].x), organicWave(at, 3.0, lanes[3].x + 5.0),
                                 organicWave(at, 7.0, lanes[3].x + 11.0),
                                 organicWave(at, 11.0, lanes[3].x + 17.0));
            if (had == 0u) {
                // The first, the larger the more a part asks for.
                float4 first = exp(5.0 * lies) * asked * asked;
                hearing[id] = heardPacked(first, random01(roll));
                return;
            }
            const device float *shares = reinterpret_cast<const device float *>(votes) + hearingTotals + 4u;
            float4 have = float4(shares[0], shares[1], shares[2], shares[3]);
            float4 favor = asked / max(have, 0.01);
            favor = clamp(favor * favor, 0.05, 25.0);
            float4 h = heardOf(had);
            float3 look = float3(random01(roll + 1u), random01(roll + 2u), random01(roll + 3u));
            float3 cell = temperCellOf(place) + \(ListeningField.look) * (2.0 * look - 1.0);
            float4 seen = grid.sample(worldSampler, (cell + 0.5) / float(temperSide));
            float crowd = seen.x + seen.y + seen.z + seen.w;
            if (crowd > 0.2) {
                float4 wins = pow(max(seen / crowd, 0.0), \(ListeningField.sharp)) * favor;
                h += lanes[1].z * (wins / max(wins.x + wins.y + wins.z + wins.w, 1e-5) - h);
            }
            // One squeezed far under what it asks for comes up again in its own patches, for its neighbors
            // can't take on what none of them hears.
            float4 rises = saturate(1.0 - 1.5 * have / max(asked, 0.02)) * smoothstep(0.02, 0.1, asked)
                * smoothstep(0.1, 0.5, lies);
            float risen = rises.x + rises.y + rises.z + rises.w;
            h += min(2.0 * lanes[1].z * risen, 0.8) * (rises / max(risen, 1e-5) - h);
            uint count = uint(lanes[0].x);
            for (uint index = 0u; index < count; index++) {
                constant float4 *push = lanes + \(firstPush)u + \(pushLanes)u * index;
                // Each particle's turn comes once while a push is this new.
                if (push[2].x > lanes[1].w) continue;
                float4 part = float4(push[1] >= 0.99);
                float3 off = q - push[0].xyz;
                off += 0.2 * organicWave3(2.3 * off + push[2].z, 0.0);
                float near = exp(-dot(off, off) * \(1 / (ListeningField.near * ListeningField.near)));
                float lack = saturate(dot(part, asked - have) / max(dot(part, asked), 0.02) + 0.15);
                h += 0.7 * near * lack * push[2].w * (part - h);
            }
            hearing[id] = heardPacked(h, random01(roll + 4u));
        }

        """
}
