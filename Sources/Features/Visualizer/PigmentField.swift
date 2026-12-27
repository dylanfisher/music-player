import Choreography
import Metal
import simd

/// The turns of what the particles hand on: the pigments, the tempers (ADR 0629), what they hear
/// (ADR 0640) and a new form (ADR 0639). On a fast display a flock that steps in parts hands them on in every other step, for the
/// seconds of both, as on a display half as fast, and fills its density grid in the steps between
/// (`GridTurns`). Any other does all in every step.
struct HandingTurns {
    enum Kind: Int, CaseIterable { case pigments, tempers, hearing, spread }
    /// Shorter steps than this take turns, in seconds.
    static let longest: Float = 1.0 / 90
    private var step = 0
    /// The seconds each has waited, by `Kind`.
    private var waited = SIMD4<Float>.zero

    /// Starts the next step.
    mutating func next() { step &+= 1 }

    /// Whether the step, of every two, is the one that hands on.
    var isHanding: Bool { step % 2 == 1 }

    /// How many steps apart a kind's turns are, in steps of `dt`.
    static func apart(_ dt: Float, inParts: Bool) -> Int { inParts && dt < longest ? 2 : 1 }

    /// The seconds `kind` hands on for in this step of `dt`; nil if it is the other's.
    mutating func seconds(_ kind: Kind, _ dt: Float, inParts: Bool) -> Float? {
        waited[kind.rawValue] += dt
        guard Self.apart(dt, inParts: inParts) == 1 || isHanding else { return nil }
        defer { waited[kind.rawValue] = 0 }
        return waited[kind.rawValue]
    }
}

/// Color the particles hand on (`Pigments`, ADR 0588) on the GPU. Each keeps one of the scheme's
/// four colors, 4 bytes a particle (`ParticleMarks`). On a step a sixteenth of the flock votes for its
/// color in its cell, then looks at the votes in a few places round it and may take the color most
/// there have, so regions form with a border between them, which the flock's flow bends. A color
/// under the scheme's share of it gains at its borders, so none takes the whole flock. A pass after
/// the steer lights each particle in its color, at the light it has. At Inherited Color 0 nothing
/// runs and nothing is made.
final class PigmentField {
    /// The buffer and texture slots the kernels take beside the steer's.
    static let heldIndex = 15
    static let lanesIndex = 16
    static let votesIndex = 9
    static let flashesIndex = 10
    static let foundIndex = 11
    static let cellsIndex = 17
    /// One particle in this many votes and looks on a step.
    static let turns = 16
    /// The clock's ticks a second, and how many it counts before it comes round, 12 bits.
    static let ticks: Float = 60
    static let clockTurn: Float = 4096
    /// The seconds a pigment is given for, and its patch's radius, in the flock's reach.
    static let givingSeconds: Float = 0.3
    static let patch: Float = 0.32
    private static let group = 64

    private let device: MTLDevice
    private var pipelines: FlockOptionalPipelines
    /// Each particle's pigment, of the flock's `ParticleMarks`, made when the first step runs.
    private var held: MTLBuffer?
    /// Each cell's votes, four counts, then the whole flock's and the pigment being given; and the
    /// cells' again, for the looks round.
    private var votes: MTLBuffer?
    private var cells: MTLTexture?
    /// The ticks since the start, round `clockTurn`, and the steps.
    private var clock: Float = 0
    private var step = 0
    /// The pigment being given: what gives it and where, the number that draws it, and the seconds
    /// it is given for, a little over the steps every particle's turn takes.
    private var giving = Pigments.Frame.none
    private var patch = SIMD4<Float>.zero
    private var left: Float = 0
    private var seedSlot = 0
    private var isNew = false
    private var given: UInt32 = 0
    private(set) var lanes = [SIMD4<Float>](repeating: .zero, count: 4)

    init(device: MTLDevice, pipelines: FlockOptionalPipelines) {
        (self.device, self.pipelines) = (device, pipelines)
    }

    func use(_ pipelines: FlockOptionalPipelines) { self.pipelines = pipelines }

    /// Whether the pigments show or are on their way in or out.
    static func runs(_ direction: Direction?) -> Bool { (direction?.pigments.amount ?? 0) > 0.001 }

    /// One step of the pigments on the steer's encoder, its buffers and the whole step's uniforms
    /// `u` bound, for the flock with these `marks`: `flash` is what a hit or a note lights,
    /// nil while none runs. With `asTheyLie` the turns go by where the particles lie. On a step that
    /// is the tempers' (`turns`) nothing is handed on. False, and nothing encoded, if the GPU
    /// couldn't.
    func encode(
        _ encoder: MTLComputeCommandEncoder, _ u: FlockUniforms, _ frame: Pigments.Frame,
        orbs: [Orb], marks: ParticleMarks, flash: FlashField?, asTheyLie: Bool,
        turns: inout HandingTurns
    ) -> Bool {
        held = marks.make(.pigment)
        guard makeVotes(), let held, let votes, let cells,
            let vote = pipelines[.pigmentVote], let fill = pipelines[.pigmentCells],
            let turn = pipelines[.pigmentTurn], pipelines[.pigmentParticles] != nil
        else { return false }
        let dt = u.motion.x
        if frame.give != nil {
            let steps = Self.turns * HandingTurns.apart(dt, inParts: asTheyLie)
            (giving, left, isNew) = (frame, max(Self.givingSeconds, Float(steps) * dt), true)
            given &+= 1
            // Round the place the flash finds, read on the GPU, or round an orb.
            let place =
                frame.give == .orb && !orbs.isEmpty
                ? orbs[frame.orb % orbs.count].position : .zero
            patch = SIMD4(place, Self.patch * u.reach.x)
            seedSlot = flash?.seedSlot ?? 0
        }
        clock = (clock + dt * Self.ticks).truncatingRemainder(dividingBy: Self.clockTurn)
        let handed = dt > 0 ? turns.seconds(.pigments, dt, inParts: asTheyLie) : nil
        let source: Float =
            left <= 0 ? 0 : giving.give == .orb ? 1 : flash?.held == nil ? 0 : 2
        lanes = [
            SIMD4(clock, frame.amount, frame.ease * Self.ticks, source),
            SIMD4(
                Float(step % Self.turns), Float(step % 65536),
                1 - exp(-frame.rate * (handed ?? 0) * Float(Self.turns)),
                isNew ? 1 + giving.pick : 0),
            patch, SIMD4(Float(given % 1024), asTheyLie ? 1 : 0, 0, 0),
        ]
        bind(encoder)
        guard let handed else { return true }
        step += 1
        left -= handed
        isNew = false
        encoder.setBuffer(votes, offset: 0, index: Self.votesIndex)
        encoder.setBuffer(flash?.held ?? held, offset: 0, index: Self.flashesIndex)
        encoder.setBuffer(
            flash?.densest ?? held, offset: flash == nil ? 0 : seedSlot * FlashField.seedStride,
            index: Self.foundIndex)
        encoder.setTexture(cells, index: Self.cellsIndex)
        let group = MTLSize(width: Self.group, height: 1, depth: 1)
        let groups = Int(u.grid.w) / (asTheyLie ? Self.turns * Self.group : Self.group) + 1
        let threads = MTLSize(width: groups, height: 1, depth: 1)
        encoder.setComputePipelineState(vote)
        encoder.dispatchThreadgroups(threads, threadsPerThreadgroup: group)
        encoder.setComputePipelineState(fill)
        let blocks = FlockRenderer.gridCells / 4
        encoder.dispatchThreadgroups(
            MTLSize(width: blocks, height: blocks, depth: blocks),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        encoder.setComputePipelineState(turn)
        encoder.dispatchThreadgroups(threads, threadsPerThreadgroup: group)
        return true
    }

    /// Binds what the particles' pass reads.
    func bind(_ encoder: MTLComputeCommandEncoder) {
        encoder.setBuffer(held, offset: 0, index: Self.heldIndex)
        lanes.withUnsafeBytes {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: Self.lanesIndex)
        }
    }

    /// Makes the votes the first time, none; false if the GPU couldn't.
    private func makeVotes() -> Bool {
        if votes == nil {
            let side = FlockRenderer.gridCells
            votes = device.makeBuffer(
                length: side * side * side * 16 + 32, options: .storageModePrivate)
            cells = FlockRenderer.gridTexture(device)
        }
        return votes != nil && cells != nil
    }

    static let source = """
        // How far a particle looks round it, in cells, how sharply the most common wins, and how
        // much more a pigment's follower counts.
        constant float pigmentReach = 2.5;
        constant float pigmentSharp = 3.0;
        constant float pigmentChase = 1.2;
        // The light a pigment gives of what the particle had: colors side by side clip less in the
        // picture than one does, and looked brighter.
        constant float pigmentLight = 1.02;
        // The least caught flash, of 65535, that gives a pigment.
        constant uint pigmentCaught = 9000u;

        // A particle's pigment (`PigmentField`), by place: the one it has in 2 bits, the one it
        // had in 2, when it took it in 12, in ticks, and whether it has any in 1.
        static uint pigmentOf(uint held) { return held & 3u; }
        static float pigmentAge(uint held, float clock) {
            float age = clock - float(held >> 4 & 4095u);
            return age < 0.0 ? age + 4096.0 : age;
        }

        // Past the cells: the whole flock's votes for each pigment, and the one a patch gives.
        static uint pigmentTotals(constant FlockUniforms &u) {
            uint cells = uint(u.grid.x);
            return 4u * cells * cells * cells;
        }

        // The share of the flock each pigment is held near: the scheme's own, the rest between
        // its dominant and the color on the way.
        static float4 pigmentShares(constant FlockUniforms &u) {
            float left = 1.0 - u.scheme[1].w - 1.6 * u.scheme[2].w;
            return float4(0.65 * left, u.scheme[1].w, 0.35 * left, 1.6 * u.scheme[2].w);
        }

        // Whether thread `id`'s particle takes its turn on this step, by identity: where it lies goes
        // by the sort, which orders a cell's particles as the GPU comes to them. A big flock's
        // forces go by that already (`HalfSteer`), so there each thread takes one whose turn it is,
        // four in a row as they lie: 15 in 16 of the threads had nothing to do, for 0.4 ms at 4M.
        static bool pigmentTurns(thread uint &id, const device uint *identities,
                                 constant FlockUniforms &u, constant float4 *lanes) {
            uint turn = uint(lanes[1].x);
            if (lanes[3].y > 0.0) {
                id = (id / 4u * \(turns)u + turn) * 4u + id % 4u;
                return id < uint(u.grid.w);
            }
            return id < uint(u.grid.w) && identities[id] % \(turns)u == turn;
        }

        // The same for a vote in the tempers' coarse grid, which in a big flock one in lanes[3].y of
        // those whose turn it is give, others each time the turns come round (`TemperField.voters`).
        static bool voteTurns(thread uint &id, const device uint *identities,
                              constant FlockUniforms &u, constant float4 *lanes) {
            uint apart = max(uint(lanes[3].y), 1u);
            uint round = uint(lanes[1].y) / \(turns)u;
            id = (id / 4u * apart + round % apart) * 4u + id % 4u;
            return pigmentTurns(id, identities, u, lanes);
        }

        // A sixteenth of the flock's votes, each in its cell and in the flock's total. Counts are
        // whole numbers, so the order they come in changes nothing.
        kernel void pigmentVote(const device float4 *positions [[buffer(0)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                device atomic_uint *votes [[buffer(\(votesIndex))]],
                                const device uint *held [[buffer(\(heldIndex))]],
                                constant float4 *lanes [[buffer(\(lanesIndex))]],
                                const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                uint index [[thread_position_in_grid]]) {
            uint id = index;
            uint had = 0u;
            if (pigmentTurns(id, identities, u, lanes)) had = held[id];
            uint4 vote = uint4(0u);
            if ((had >> 16 & 1u) != 0u) {
                int cells = int(u.grid.x);
                int3 cell = int3(round(cellOf(positions[id].xyz, u)));
                if (all(cell >= 0) && all(cell < cells)) {
                    uint place = uint(cell.x + cells * (cell.y + cells * cell.z));
                    atomic_fetch_add_explicit(&votes[4u * place + pigmentOf(had)], 64u,
                                              memory_order_relaxed);
                    vote[pigmentOf(had)] = 16u;
                }
            }
            // The flock's four totals once a SIMD group: every thread adding to them waited its turn.
            #ifdef \(FlockShaders.simdMacro)
            vote = simd_sum(vote);
            if (!simd_is_first()) return;
            #endif
            for (uint pigment = 0u; pigment < 4u; pigment++) {
                if (vote[pigment] == 0u) continue;
                atomic_fetch_add_explicit(&votes[pigmentTotals(u) + pigment], vote[pigment],
                                          memory_order_relaxed);
            }
        }

        // A cell's votes for the looks round, and what is kept of them: an eighth goes each step.
        kernel void pigmentCells(device uint *votes [[buffer(\(votesIndex))]],
                                 constant FlockUniforms &u [[buffer(2)]],
                                 constant float4 *lanes [[buffer(\(lanesIndex))]],
                                 texture3d<float, access::write> grid [[texture(\(cellsIndex))]],
                                 uint3 cell [[thread_position_in_grid]]) {
            uint cells = uint(u.grid.x);
            uint place = 4u * (cell.x + cells * (cell.y + cells * cell.z));
            uint4 held = uint4(votes[place], votes[place + 1u], votes[place + 2u],
                               votes[place + 3u]);
            grid.write(float4(held) * (1.0 / 64.0), cell);
            held -= (held + 7u) / 8u;
            votes[place] = held.x;
            votes[place + 1u] = held.y;
            votes[place + 2u] = held.z;
            votes[place + 3u] = held.w;
            if (any(cell != 0u)) return;
            // One thread keeps the flock's, and draws a patch's pigment, the likelier the more the
            // flock lacks it; one with under a third of its share comes before any draw, or bad
            // luck lets it die out.
            uint totals = pigmentTotals(u);
            float4 had = float4(votes[totals], votes[totals + 1u], votes[totals + 2u],
                                votes[totals + 3u]);
            if (lanes[1].w >= 1.0) {
                float4 near = pigmentShares(u);
                float4 share = had / max(had.x + had.y + had.z + had.w, 1.0);
                float4 lack = max(near - share, 0.0) + 0.03;
                float4 starved = max(near * 0.33 - share, 0.0);
                if (dot(starved, float4(1.0)) > 0.0) lack = starved;
                float pick = (lanes[1].w - 1.0) * (lack.x + lack.y + lack.z + lack.w);
                votes[totals + 4u] = pick < lack.x ? 0u : pick < lack.x + lack.y ? 1u
                    : pick < lack.x + lack.y + lack.z ? 2u : 3u;
            }
            for (uint index = 0; index < 4u; index++) {
                uint count = votes[totals + index];
                votes[totals + index] = count - (count + 15u) / 16u;
            }
        }

        // The same sixteenth look round, once the last change is over.
        kernel void pigmentTurn(const device float4 *positions [[buffer(0)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                texture3d<float, access::sample> grid [[texture(\(cellsIndex))]],
                                device uint *held [[buffer(\(heldIndex))]],
                                const device uint *votes [[buffer(\(votesIndex))]],
                                const device uint *flashes [[buffer(\(flashesIndex))]],
                                const device uint *found [[buffer(\(foundIndex))]],
                                constant float4 *lanes [[buffer(\(lanesIndex))]],
                                const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                uint index [[thread_position_in_grid]]) {
            uint id = index;
            if (!pigmentTurns(id, identities, u, lanes)) return;
            uint identity = identities[id];
            uint had = held[id];
            float clock = lanes[0].x;
            float3 p = positions[id].xyz;
            uint now = uint(clock) & 4095u;
            if ((had >> 16 & 1u) == 0u) {
                // The first: uneven patches some third of the body across.
                float3 q = 2.6 * p;
                float a = sin(q.x + 1.7 * sin(q.y * 0.9 + 0.4)) + sin(q.z * 1.1 + 1.3 * sin(q.x));
                float b = sin(q.y * 1.2 + 1.5 * sin(q.z + 2.1)) + sin(q.x * 0.8 - q.z + 1.0);
                uint first = (a > 0.0 ? 1u : 0u) + (b > 0.0 ? 2u : 0u);
                held[id] = first | first << 2 | now << 4 | 1u << 16;
                return;
            }
            uint own = pigmentOf(had);
            float age = pigmentAge(had, clock);
            if (age < lanes[0].z) return;
            // Settled: the one it had is the one it has, so its clock may come round.
            uint settled = own | own << 2 | (had & 0xFFFFFFF0u);
            uint roll = hash(identity * 7919u ^ hash(uint(lanes[1].y)));
            uint next = own;
            uint totals = pigmentTotals(u);
            if (lanes[0].w > 0.0) {
                // Round an orb, or round the cell a flash started in and wherever it is caught.
                float3 center = lanes[2].xyz;
                bool isLit = false;
                if (lanes[0].w > 1.0) {
                    uint place = found[0] & 0x3FFFFu;
                    uint cells = uint(u.grid.x);
                    float3 cell = float3(place % cells, place / cells % cells,
                                         place / (cells * cells));
                    center = canvasOut(((cell + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z, u);
                    isLit = (flashes[id] & 65535u) > pigmentCaught;
                }
                float3 off = p - center;
                float3 q = off * (4.0 / lanes[2].w) + lanes[3].x * 1.7;
                float away = length(off) / lanes[2].w
                    * (1.0 + 0.3 * (sin(q.x) * sin(q.y + 0.3 * q.z) + sin(q.z * 0.8 + q.x)));
                if (isLit || away < 1.0) next = votes[totals + 4u];
            }
            if (next == own && random01(roll) < lanes[1].z) {
                float3 cell = cellOf(p, u);
                float4 seen = float4(0.0);
                for (uint look = 0; look < 4u; look++) {
                    uint r = hash(roll + 77u + look);
                    float3 off = 2.0 * float3(uint3(r, r >> 10, r >> 20) & 1023u) * (1.0 / 1023.0)
                        - 1.0;
                    seen += grid.sample(gridSampler, (cell + pigmentReach * off + 0.5) / u.grid.x);
                }
                float total = seen.x + seen.y + seen.z + seen.w;
                if (total > 0.5) {
                    float4 share = pow(seen / total, pigmentSharp);
                    // Each gives way a little more readily to the next in their order, so a border
                    // goes on moving.
                    uint after = (own + 1u) & 3u;
                    share *= float4(after == 0u ? pigmentChase : 1.0,
                                    after == 1u ? pigmentChase : 1.0,
                                    after == 2u ? pigmentChase : 1.0,
                                    after == 3u ? pigmentChase : 1.0);
                    // Borders move toward the shares the scheme has.
                    float4 all = float4(votes[totals], votes[totals + 1u], votes[totals + 2u],
                                        votes[totals + 3u]);
                    share *= clamp(pigmentShares(u) * (all.x + all.y + all.z + all.w)
                                   / max(all, 1.0), 0.4, 10.0);
                    float pick = random01(roll ^ 0x5bd1u)
                        * (share.x + share.y + share.z + share.w);
                    next = pick < share.x ? 0u : pick < share.x + share.y ? 1u
                        : pick < share.x + share.y + share.z ? 2u : 3u;
                }
            }
            if (next != own) settled = next | own << 2 | now << 4 | 1u << 16;
            if (settled != had) held[id] = settled;
        }

        static float3 pigmentColor(uint pigment, constant FlockUniforms &u) {
            float3 color = pigment == 0u ? u.scheme[0].rgb : pigment == 1u ? u.scheme[1].rgb
                : pigment == 2u ? u.scheme[4].rgb : u.scheme[2].rgb;
            return color * schemeLift(color, u);
        }

        // `drawn` in the particle's pigment, at the light it has: a gray or a white one keeps its
        // own, and the palettes of gray and every hue keep theirs.
        static half4 pigmented(half4 drawn, uint held, constant FlockUniforms &u,
                               constant float4 *lanes) {
            float share = lanes[0].y * u.scheme[0].w * (1.0 - u.scheme[9].x);
            uint from = uint(u.palette.x);
            uint to = uint(u.palette.y);
            share *= mix(from == 1u || from == 6u ? 0.0 : 1.0, to == 1u || to == 6u ? 0.0 : 1.0,
                         u.palette.z);
            if (share <= 0.0 || (held >> 16 & 1u) == 0u) return drawn;
            float3 light = float3(drawn.rgb);
            float high = max(light.r, max(light.g, light.b));
            float low = min(light.r, min(light.g, light.b));
            float vivid = smoothstep(0.05, 0.4, (high - low) / max(high, 1e-5));
            float eased = smoothstep(0.0, lanes[0].z, pigmentAge(held, lanes[0].x));
            float3 color = mix(pigmentColor(held >> 2 & 3u, u), pigmentColor(held & 3u, u), eased);
            // What the heat and the loud parts wash toward white is washed some of the way in
            // this color: all of it left the regions pale and hard to tell apart.
            float3 lead = pigmentColor(0u, u);
            float plain = min(lead.r, min(lead.g, lead.b)) / max(lead.r, max(lead.g, lead.b));
            float washedBy = saturate((low / max(high, 1e-5) - plain) / max(1.0 - plain, 1e-2));
            color = mix(color, float3(max(color.r, max(color.g, color.b))), 0.45 * washedBy);
            // Two colors part by some of their own light, and the picture's mean stays near what it
            // was.
            float3 eye = float3(0.2289746, 0.6917385, 0.0792869);
            float mean = dot(pigmentShares(u), float4(dot(pigmentColor(0u, u), eye),
                                                      dot(pigmentColor(1u, u), eye),
                                                      dot(pigmentColor(2u, u), eye),
                                                      dot(pigmentColor(3u, u), eye)));
            color *= dot(light, eye) / max(pow(mean, 0.3) * pow(dot(color, eye), 0.7), 1e-4)
                * pigmentLight;
            return half4(half3(mix(light, color, share * vivid)), drawn.a);
        }

        """
}
