import Choreography
import Metal

/// The parts of a big flock that take no forces in a step (`HalfSteer`), carried on at their
/// velocity where they are drawn (ADR 0568). Reading and writing the flock's memory is most of
/// what such a particle costs, so the pass that lists its line moves it on the way: one visit
/// where there were two. The same visit writes the density splat's sample out in a row, which
/// the next step reads in place of every eighth of the flock.
///
/// A frame that draws no tiles moves them in a pass of its own instead (`settleCarried`).
///
/// Where a frame draws half of the lines (`LineTurns`), the tiles move that half alone, and the
/// other half waits for the next frame, which draws it (`Behind`, ADR 0615).
///
/// Where the flock's own time holds some back or a change of speed leaves streaks, the same visit
/// works out both (`Timed`, ADR 0590), and `previous` then holds where each was.
struct CarriedFlock {
    /// Moves them in a pass of their own in every step, for the tests and the perf lane to hold
    /// the two apart.
    var isOff = false
    /// The steer's uniforms of the last step in parts; nil where every particle has moved and
    /// `previous` holds where it was.
    fileprivate(set) var step: FlockUniforms?
    /// Whether the tiles have moved that step's other parts. `previous` isn't written there: where
    /// such a particle was is its place less its velocity over the step.
    fileprivate(set) var moved = false
    /// Whether that step's other parts are still to move.
    var waits: Bool { step != nil && !moved }
    /// Whether the last tiles that moved the flock wrote in `previous` where each they moved was, as
    /// they do for a flock held by its own time (`Timed`).
    private var wrote = false
    /// What a settling pass still has to do of the last step.
    fileprivate var left: Left { !moved ? .all : wrote ? .behind : .places }
    /// The half the last frame left where it was; nil where every particle is where it should be.
    fileprivate(set) var behind: Behind?
    /// Moves every part in each frame, for the tests and the perf lane to hold the two apart.
    var movesAll = false
    /// What the last step's other parts take from the flock's own time and its trails.
    fileprivate var timed: Timed?
    /// The splat's sample, and what it was taken by; nil for none.
    private var sample: MTLBuffer?
    private var taken: Sample?
    /// The step's before, whose particles of the half left are in the sample still.
    private var takenBefore: Sample?
    /// The particles this step's is of.
    private var particlesTaken = 0

    static let sampleBytes = 20
    /// All of it; `previous` and the half behind; or that half alone. The raw value is `carryFlock`'s.
    enum Left: UInt32 { case all, places, behind }

    /// The buffer indices of the steer's uniforms and `carry` in the lines' kernel, of the sample
    /// there, of the sample in the splat, and of `moved` in `carryFlock`, one the steer's kernels
    /// on the same encoder leave free.
    static let steeredIndex = 22
    static let carryIndex = 23
    static let sampleIndex = 24
    static let splatIndex = 23
    static let movedIndex = 24
    /// Those of `Behind`'s lanes in the lines' kernels, a strike's and `carryFlock`, and the splat's.
    static let behindIndex = (lines: 30, strike: 25, splat: 26)

    /// A half of the flock's blocks, 1 or 2 as in `LineTurns`, that is a step of `seconds` behind.
    /// No force acts on it in that step, and its balance waits for its next one (`balanceShares`),
    /// so its velocity over those seconds is all it lacks. The part of it that takes its forces next
    /// moves on in the steer (`FlockUniforms.gridShift`), the others with their lines.
    struct Behind: Equatable {
        var half: UInt32
        var seconds: Float
        static func lanes(_ behind: Behind?) -> SIMD2<Float> {
            behind.map { SIMD2($0.seconds, Float($0.half)) } ?? .zero
        }
    }

    /// What the splat's sample was taken by, and the half of it that is a step old.
    private struct Sample {
        var stride: Int
        var count: Int
        var behind: Behind?
    }

    /// The lanes and buffers of the flock's own time (`LocalTimeShaders`) and of the streaks a change
    /// of speed leaves (`SpeedTrailShaders`), nil or empty for the one that doesn't run.
    struct Timed {
        var local: [SIMD4<Float>] = []
        var freeze: MTLTexture?
        var trails: [SIMD4<Float>] = []
        var lags: MTLBuffer?
    }

    /// Holds the step's other parts back by the flock's own time.
    mutating func holds(_ lanes: [SIMD4<Float>], freeze: MTLTexture?) {
        var held = timed ?? Timed()
        (held.local, held.freeze) = (lanes, freeze)
        timed = held
    }

    /// Works out the whole flock's streaks as the other parts move.
    mutating func trails(_ lanes: [SIMD4<Float>], lags: MTLBuffer?) {
        var held = timed ?? Timed()
        (held.trails, held.lags) = (lanes, lags)
        timed = held
    }

    /// Notes a step of `u`'s forces: `waits` where its other parts are still to move.
    mutating func stepped(_ u: FlockUniforms, waits: Bool) {
        guard u.motion.x > 0 else { return }
        takenBefore = taken
        (step, moved, taken, timed) = (waits ? u : nil, false, nil, nil)
    }

    /// Whether a step of `u`, drawn by `turn`, moves the half that is behind.
    func catchesUp(_ u: FlockUniforms, turn: UInt32) -> Bool {
        guard let behind else { return true }
        let (parts, part) = Int(u.dense.w).quotientAndRemainder(dividingBy: HalfSteer.laneParts)
        return !isOff && parts > 1 && parts % 2 == 0 && part % 2 + 1 == behind.half
            && turn == behind.half
    }

    /// Whether the tiles may leave the other half than `half` where it is as they draw `half` with
    /// `carry`: always where they move nothing; else where the half drawn is the one the step's
    /// part and its balance are in, and the sample has the other from the step before. A flock held by
    /// its own time or trailing for its speed moves whole in the first such frame, so that
    /// `previous` has where each was, and the lags start together.
    func leaves(otherThan half: UInt32, _ carry: LineTiles.Carry) -> Bool {
        guard carry.moves else { return true }
        let u = carry.steered
        let (parts, part) = Int(u.dense.w).quotientAndRemainder(dividingBy: HalfSteer.laneParts)
        guard !movesAll, parts % 2 == 0, part % 2 + 1 == half,
            carry.timed.map({ wrote && !SpeedTrailShaders.starts($0.trails) }) ?? true,
            u.motion.x - u.dense.z < TrailTurns.longest, let takenBefore
        else { return false }
        return carry.stride == takenBefore.stride && particlesTaken == takenBefore.count
            && takenBefore.behind.map { $0.half == half } ?? true
    }

    /// The sample for a splat of every `stride`th of `count` particles, or nil without one.
    func sample(stride: Int, of count: Int) -> (buffer: MTLBuffer, behind: Behind?)? {
        guard let taken, taken.stride == stride, taken.count == count else { return nil }
        return sample.map { ($0, taken.behind) }
    }

    /// What the tiles take on for a frame of `count` particles whose splat takes every
    /// `stride`th, nil where `previous` holds where each was.
    fileprivate mutating func tiles(_ device: MTLDevice, stride: Int, of count: Int)
        -> LineTiles.Carry?
    {
        guard let step else { return nil }
        let length = (count + stride - 1) / stride * Self.sampleBytes
        if sample.map({ $0.length < length }) ?? true {
            sample = device.makeBuffer(length: length, options: .storageModePrivate)
            takenBefore = nil
        }
        particlesTaken = count
        return LineTiles.Carry(
            steered: step, moves: !moved, sample: sample,
            stride: !moved && sample != nil ? stride : 0, timed: timed,
            behind: moved ? nil : behind)
    }

    /// What a pass after the tiles takes to tell where each particle was; nil where `previous`
    /// holds it.
    func drawn() -> LineTiles.Carry? {
        step.map { step in
            var steered = step
            // `previous` holds it for all but the half behind.
            if left == .behind { steered.dense.w = 0 }
            return LineTiles.Carry(
                steered: steered, moves: false, sample: nil, stride: 0,
                behind: moved ? behind : nil)
        }
    }

    /// Notes that the tiles moved the flock and took the sample as `carry` says.
    fileprivate mutating func drew(_ carry: LineTiles.Carry, of count: Int) {
        guard carry.moves else { return }
        moved = true
        behind =
            carry.half == 0
            ? nil
            : Behind(
                half: 3 - carry.half, seconds: carry.steered.motion.x - carry.steered.dense.z)
        taken =
            carry.stride > 0 ? Sample(stride: carry.stride, count: count, behind: behind) : nil
        (wrote, timed) = (carry.timed != nil, nil)
        // `previous` holds where each was.
        if wrote, behind == nil { (step, moved) = (nil, false) }
    }

    /// Notes that every particle is where it should be, and where it was in `previous`.
    fileprivate mutating func settled() {
        (step, moved, timed, behind) = (nil, false, nil, nil)
    }

    static let source = """
        // A particle of the splat's sample: its place, its velocity and its number.
        struct SampledParticle {
            packed_float3 place;
            packed_half3 v;
            half number;
        };

        static bool partCoasts(uint id, constant FlockUniforms &u) {
            return \(HalfSteer.coasts);
        }

        // Moves particle `id`, which takes no forces this step, on as it was going, with the
        // crowd's own balance: `stored` is its place and `moving` its velocity and density.
        static void carriedOn(uint id, thread float4 &stored, thread float4 &moving,
                              device float4 *positions, device float4 *velocities,
                              const device uint *identities,
                              texture3d<float, access::sample> atlas,
                              texture3d<float, access::sample> field,
                              constant FlockUniforms &u) {
            float dt = u.motion.x - u.dense.z;
            float shares = balanceShares(id, u);
            if (shares > 0.0 && balancesEachStep(identities[id], u)
                && !(u.world.x > 0.0 && worldFar(identities[id], stored.xyz, u))) {
                moving.xyz = balanced(stored.xyz, moving.xyz, shares * dt, atlas, field, u);
                velocities[id] = moving;
            }
            stored.xyz += moving.xyz * dt;
            positions[id] = stored;
        }

        // The parts of the flock that take no forces this step, moved on in a pass of their own;
        // or with `moved`, where they were before the tiles moved them, for a pass that reads it.
        // Those that are `behind` move on by that first, and are all that is left with `moved` 2: by the
        // share of their way they last went.
        kernel void carryFlock(device float4 *positions [[buffer(0)]],
                               device float4 *velocities [[buffer(1)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant uint &moved [[buffer(\(movedIndex))]],
                               constant float2 &behind [[buffer(\(behindIndex.strike))]],
                               device float4 *previous [[buffer(4)]],
                               const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                               texture3d<float, access::sample> atlas [[texture(0)]],
                               texture3d<float, access::sample> field [[texture(1)]],
                               uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w) || !\(HalfSteer.coasts)) return;
            float4 stored = positions[id];
            float4 moving = velocities[id];
            float late = secondsBehind(id, behind);
            bool settles = moved == \(Left.behind.rawValue)u;
            if (late > 0.0) {
                if (settles) {
                    late *= movedShare(moving.xyz, stored.xyz, previous[id].xyz, u);
                    previous[id] = stored;
                }
                stored.xyz += moving.xyz * late;
                positions[id] = stored;
            }
            if (settles) return;
            previous[id] = stored;
            if (moved != 0u) {
                previous[id].xyz -= moving.xyz * (u.motion.x - u.dense.z);
                return;
            }
            carriedOn(id, stored, moving, positions, velocities, identities, atlas, field, u);
        }

        """

    /// The slots of the timed kernel's own buffers and texture.
    static let localIndex = 26
    static let lagsIndex = 27
    static let trailsIndex = 28
    static let freezeIndex = 5

    /// The lines' kernels that carry the flock on, a part of the tiles' source.
    static let tiles = """
        // The particle of thread `at`: of the half `carry.z` of the flock's blocks, or of them all.
        static uint carriedAt(uint at, constant uint3 &carry) {
            return carry.z == 0u ? at
                : (at / \(HalfSteer.block)u * 2u + carry.z - 1u) * \(HalfSteer.block)u
                    + at % \(HalfSteer.block)u;
        }

        // `tileLines` where the flock steps in parts: with `carry.x` it first moves the parts that
        // took no forces in the step of `steered`, and every `carry.y`th particle goes to the
        // splat's sample. Where one of those parts was is its place less its velocity over the
        // step. The lines listed again after an overflow move nothing. With `carry.z` the threads
        // run over that half of the flock's blocks alone (`LineTurns`), and what is `behind` first
        // moves on by that.
        kernel void tileLinesCarried(device float4 *positions [[buffer(0)]],
                                     device float4 *velocities [[buffer(1)]],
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
                                     constant FlockUniforms &steered [[buffer(\(steeredIndex))]],
                                     constant uint3 &carry [[buffer(\(carryIndex))]],
                                     constant float2 &behind [[buffer(\(behindIndex.lines))]],
                                     device SampledParticle *sample [[buffer(\(sampleIndex))]],
                                     texture3d<float, access::sample> atlas [[texture(3)]],
                                     texture3d<float, access::sample> field [[texture(4)]],
                                     uint at [[thread_position_in_grid]],
                                     ushort lane [[thread_index_in_simdgroup]]) {
            uint id = carriedAt(at, carry);
            TileLine line = noLine();
            bool drawn = false;
            if (id < lineCount) {
                float4 stored = positions[id];
                float4 moving = velocities[id];
                float3 before = stored.xyz;
                if (partCoasts(id, steered)) {
                    if (carry.x != 0u) {
                        stored.xyz += moving.xyz * secondsBehind(id, behind);
                        before = stored.xyz;
                        carriedOn(id, stored, moving, positions, velocities, identities, atlas,
                                  field, steered);
                    } else {
                        before -= moving.xyz * (steered.motion.x - steered.dense.z);
                    }
                } else {
                    before = previous[id].xyz;
                }
                if (carry.y > 0u && id % carry.y == 0u) {
                    device SampledParticle &taken = sample[id / carry.y];
                    taken.place = stored.xyz;
                    taken.v = half3(moving.xyz);
                    taken.number = half(stored.w);
                }
                if (drawnAnew(id, turn)) {
                    bool sprite = range.x != 0u && identities[id] < range.x;
                    drawn = particleLine(line, stored, moving, float4(before, 0.0), lights[id], sprite, range, u);
                }
            }
            if (!simd_any(drawn)) return;
            if (longStreak > 0.0 && isSprite(line)) {
                line = spotLine(line, as_type<float>(range.y));
            }
            placeLine(line, drawn, linePad(line, range, longStreak), lane, counts, starts, list,
                      spilled, tileCount, spillRoom, u, longStreak, range.x == 0u);
        }

        // `tileLinesCarried` where the flock's own time holds some of it back or a change of speed
        // leaves streaks: the parts it moves take their share of the step (`noteLocalTime`), every
        // particle's streak is worked out (`trailSpeeds`), and where each was goes to `previous`. A
        // half that is `behind` takes its share of that step too.
        kernel void tileLinesTimed(device float4 *positions [[buffer(0)]],
                                   device float4 *velocities [[buffer(1)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   constant uint2 &range [[buffer(3)]],
                                   device float4 *previous [[buffer(4)]],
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
                                   constant FlockUniforms &steered [[buffer(\(steeredIndex))]],
                                   constant uint3 &carry [[buffer(\(carryIndex))]],
                                   constant float2 &behind [[buffer(\(behindIndex.lines))]],
                                   device SampledParticle *sample [[buffer(\(sampleIndex))]],
                                   constant float4 *local [[buffer(\(localIndex))]],
                                   device half *lags [[buffer(\(lagsIndex))]],
                                   constant float4 *trails [[buffer(\(trailsIndex))]],
                                   texture3d<float, access::sample> atlas [[texture(3)]],
                                   texture3d<float, access::sample> field [[texture(4)]],
                                   texture3d<float, access::sample> freeze [[texture(\(freezeIndex))]],
                                   uint at [[thread_position_in_grid]],
                                   ushort lane [[thread_index_in_simdgroup]]) {
            uint id = carriedAt(at, carry);
            TileLine line = noLine();
            bool drawn = false;
            if (id < lineCount) {
                float4 stored = positions[id];
                float4 moving = velocities[id];
                float4 before = stored;
                half4 light = lights[id];
                uint identity = identities[id];
                bool coasts = carry.x != 0u && partCoasts(id, steered);
                float late = secondsBehind(id, behind);
                if (coasts) {
                    stored.xyz += moving.xyz * late;
                    float share = localShare(stored.xyz, identity, float(light.a), local, freeze,
                                             steered);
                    if (share < 1.0) stored.xyz = mix(before.xyz, stored.xyz, share);
                    before = stored;
                    carriedOn(id, stored, moving, positions, velocities, identities, atlas, field,
                              steered);
                    if (share < 1.0) {
                        stored.xyz = mix(before.xyz, stored.xyz, share);
                        positions[id] = stored;
                    }
                } else {
                    before = previous[id];
                }
                bool trailed = carry.x != 0u && speedTrails(identity, trails);
                if (trailed) {
                    before.w = speedTrailed(stored.xyz, moving, before.xyz, identity, lags, trails,
                                            steered, late);
                }
                if (coasts || trailed) previous[id] = before;
                if (carry.y > 0u && id % carry.y == 0u) {
                    device SampledParticle &taken = sample[id / carry.y];
                    taken.place = stored.xyz;
                    taken.v = half3(moving.xyz);
                    taken.number = half(stored.w);
                }
                if (drawnAnew(id, turn)) {
                    bool sprite = range.x != 0u && identity < range.x;
                    drawn = particleLine(line, stored, moving, before, light, sprite, range, u);
                }
            }
            if (!simd_any(drawn)) return;
            if (longStreak > 0.0 && isSprite(line)) {
                line = spotLine(line, as_type<float>(range.y));
            }
            placeLine(line, drawn, linePad(line, range, longStreak), lane, counts, starts, list,
                      spilled, tileCount, spillRoom, u, longStreak, range.x == 0u);
        }

        """
}

extension LineTiles {
    /// What the particles' lines carry on with them (`CarriedFlock`).
    struct Carry {
        /// The steer's uniforms of the step, and whether its other parts are still to move.
        var steered: FlockUniforms
        var moves: Bool
        /// The splat's sample and its stride, 0 for none.
        var sample: MTLBuffer?
        var stride: Int
        /// Where the flock's own time or its trails run; nil for neither.
        var timed: CarriedFlock.Timed?
        /// The half that is a step behind what the lines draw, and the half the kernel runs over,
        /// as its lines are the only ones drawn; 0 for the whole flock.
        var behind: CarriedFlock.Behind?
        var half: UInt32 = 0
        /// The density grid and its slope, which the balance reads.
        var grid: MTLTexture?
        var field: MTLTexture?

        /// Binds it on the lines' encoder; the lines listed `again` move nothing.
        func bind(_ encoder: MTLComputeCommandEncoder, again: Bool) {
            var steered = steered
            encoder.setBytes(
                &steered, length: MemoryLayout<FlockUniforms>.stride,
                index: CarriedFlock.steeredIndex)
            var lanes = moves && !again ? SIMD3(1, UInt32(stride), half) : SIMD3(0, 0, half)
            encoder.setBytes(
                &lanes, length: MemoryLayout<SIMD3<UInt32>>.size, index: CarriedFlock.carryIndex)
            var behind = CarriedFlock.Behind.lanes(behind)
            encoder.setBytes(
                &behind, length: MemoryLayout<SIMD2<Float>>.size,
                index: CarriedFlock.behindIndex.lines)
            encoder.setBuffer(sample, offset: 0, index: CarriedFlock.sampleIndex)
            encoder.setTexture(grid, index: 3)
            encoder.setTexture(field, index: 4)
            guard let timed else { return }
            // Lanes of zeros hold nothing back and trail none.
            let none = [SIMD4<Float>](repeating: .zero, count: 4)
            for (lanes, index) in [
                (timed.local, CarriedFlock.localIndex), (timed.trails, CarriedFlock.trailsIndex),
            ] {
                (lanes.isEmpty ? none : lanes).withUnsafeBytes {
                    encoder.setBytes($0.baseAddress!, length: $0.count, index: index)
                }
            }
            encoder.setBuffer(timed.lags, offset: 0, index: CarriedFlock.lagsIndex)
            encoder.setTexture(timed.freeze ?? grid, index: CarriedFlock.freezeIndex)
        }
    }
}

extension FlockRenderer {
    /// What the tiles of a frame with `uniforms` carry on; nil where they needn't, or where the
    /// hardware draws the lines, which reads the places settled first.
    func carryInTiles(_ uniforms: FlockUniforms, on commands: MTLCommandBuffer) -> LineTiles.Carry?
    {
        guard lineTiles != nil, canRaster(uniforms), !tuning.isOn(.trails) else {
            settleCarried(on: commands)
            return nil
        }
        var made = carried.tiles(
            device, stride: max(Int(uniforms.tone.w), 1), of: particleCount)
        made?.grid = grid
        made?.field = field
        return made
    }

    /// Notes that the tiles drew with `carry`.
    func drewCarried(_ carry: LineTiles.Carry?) {
        if let carry { carried.drew(carry, of: particleCount) }
    }

    /// Has the step of `steering` move on the half the last frame left, its part in the steer and the
    /// rest with their lines, or moves it now where the step can't.
    func takeOnHalfLeft(_ steering: inout FlockUniforms, on commands: MTLCommandBuffer) {
        if !carried.catchesUp(steering, turn: lineTurns.turn) { settleCarried(on: commands) }
        steering.gridShift.w = carried.behind?.seconds ?? 0
    }

    /// Before a sort that moves particles from one half to the other.
    func reorderLines(on commands: MTLCommandBuffer) {
        lineTurns.reorder()
        if carried.behind != nil { settleCarried(on: commands) }
    }

    /// Moves the parts of the flock still to move in the last step, and where the tiles moved
    /// them, writes where each was, for a pass that reads either; nothing otherwise.
    func settleCarried(on commands: MTLCommandBuffer) {
        guard var step = carried.step, let encoder = commands.makeComputeCommandEncoder()
        else { return }
        encoder.setBuffer(positions, offset: 0, index: 0)
        encoder.setBuffer(velocities, offset: 0, index: 1)
        encoder.setBuffer(previous, offset: 0, index: 4)
        encoder.setBuffer(lights, offset: 0, index: 5)
        encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
        encoder.setTexture(grid, index: 0)
        encoder.setTexture(field, index: 1)
        encoder.setBytes(&step, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encodeCarry(encoder, left: carried.left, behind: carried.behind)
        if let timed = carried.timed {
            if !timed.local.isEmpty { encodeHeldBack(encoder, timed.local, timed.freeze) }
            if !timed.trails.isEmpty {
                encodeSpeedTrails(encoder, timed.trails, lags: timed.lags)
            }
        }
        encoder.endEncoding()
        carried.settled()
    }

    /// The pass on an encoder with the flock's buffers and the step's uniforms bound.
    func encodeCarry(
        _ encoder: MTLComputeCommandEncoder, left: CarriedFlock.Left = .all,
        behind: CarriedFlock.Behind? = nil
    ) {
        var moved = left.rawValue
        encoder.setBytes(&moved, length: 4, index: CarriedFlock.movedIndex)
        setBehind(encoder, behind, index: CarriedFlock.behindIndex.strike)
        encodePass(.carryFlock, encoder)
    }

    /// Binds the half that is `behind` for a kernel that asks (`secondsBehind`).
    func setBehind(
        _ encoder: MTLComputeCommandEncoder, _ behind: CarriedFlock.Behind?, index: Int
    ) {
        var lanes = CarriedFlock.Behind.lanes(behind)
        encoder.setBytes(&lanes, length: MemoryLayout<SIMD2<Float>>.size, index: index)
    }
}
