import Choreography
import Metal
import simd

/// The flash that travels (`FlashTravel`, ADR 0460) on the GPU: a grid channel of its own that a
/// hit seeds at the densest cell near it and that passes from cell to dense cell in branches,
/// losing a share at each, and a pass after the steer where the particles its front reaches catch
/// it, each keeping its own (`held`) wherever it then goes, toward white and brighter. Both run
/// only while a flash may be lit, so at Flash Travel 0 nothing runs and the steer kernel is the
/// one it was: any change to it, even a branch that never ran, moved the compiler's rounding
/// (ADR 0378).
final class FlashField {
    /// How fast the flash crosses the grid, in cells a second: a body of about 40 cells across
    /// in under half a second from its core. At most a cell a step, as the waves (ADR 0259).
    static let cellsPerSecond: Float = 48
    /// How far from the hit the seed looks for its densest cell, in the flock's radii.
    static let reach: Float = 0.6
    /// How long after its seed a hit's flash may still be lit, and a note's, after which
    /// nothing runs.
    static let life: Float = 1.2
    static let noteLife: Float = 2
    /// Where the snare's flash starts, out along its sweep's way, in the flock's radii.
    static let snareOut: Float = 0.5
    /// How many seeds a flash's chain draws from, which the half-float states hold exactly.
    static let seeds: UInt32 = 1024
    /// Where a note's seeds start, over every hit's, which tells their cells apart.
    static let noteSeeds: Float = 1024
    /// How far from its place a note's seed looks for its densest cell, in the flock's radii.
    static let noteReach: Float = 0.3
    /// The buffer and texture slots the kernels take beside the steer's. The particles' pass
    /// takes the particles' own flashes where the field's takes the densest cell.
    static let densestIndex = 9
    static let heldIndex = 9
    static let stateIndices = (before: 9, after: 10, grid: 11, atlas: 3)

    private let device: MTLDevice
    private var pipelines: FlockOptionalPipelines
    /// Each cell's flash and its age, two of them so a step reads the last one's.
    private var states: [MTLTexture] = []
    private var latest = 0
    /// Each cell's light, which the particles' pass samples.
    private(set) var grid: MTLTexture?
    /// The flash each particle has caught, by identity, so a sort leaves it where it is: 4 bytes
    /// a particle, 16 MB at 4M. Made when a flash first runs, and again for each flock made: its
    /// `slots` are the flock's it was made for.
    private var held: MTLBuffer?
    private var heldSlots: MTLBuffer?
    /// The densest cell each of the last seeds found, as its rank and index, `seedStride` bytes
    /// apart, and the slot the seed now takes: a slot is cleared as its seed is encoded, when
    /// the GPU may not have lit the flash before it yet.
    let densest: MTLBuffer
    static let seedSlots = 8
    static let seedStride = 256
    private(set) var seedSlot = 0
    /// The lines drawn along its arms (ADR 0537).
    let threads: FlashThreads
    /// A flash to start: its place and size, and whether a piano's note or a hit starts it.
    struct Start: Equatable {
        var at: SIMD3<Float>
        var size: Float
        var isNote = false
    }
    /// The flash being seeded and its stage: 1 to find the densest cell, 2 to light it, 0 for
    /// none; and the hit and the note that wait for it, since the seed's buffer holds one.
    private var stage = 0
    private var seeding = Start(at: .zero, size: 0)
    private var hit: Start?
    private var note: Start?
    /// The seconds since the last hit's flash was seeded, and the last note's.
    private var since = Float.infinity
    private var sinceNote = Float.infinity
    /// Whether the states hold nothing a step may read.
    private var isClear = true
    /// The flashes started, which draws each one's seed.
    var flashes: UInt32 = 0

    func use(_ pipelines: FlockOptionalPipelines) { self.pipelines = pipelines }

    init(device: MTLDevice, pipelines: FlockOptionalPipelines) throws {
        self.device = device
        self.pipelines = pipelines
        guard
            let densest = device.makeBuffer(
                length: Self.seedSlots * Self.seedStride, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the flash's seed.") }
        self.densest = densest
        threads = FlashThreads(device: device, pipelines: pipelines)
    }

    /// The lanes for a step of `dt` at `frame`, a hit's flash starting at `at` and a note's as
    /// `struck`: `flash` x the directed level, y the cells a second, z the seed's stage (the
    /// reach to find, -1 less the flash's seed to light, 0 none), w the flash's size;
    /// `flashOrigin` xyz its place, w 1 when the states start from nothing, plus 2 for a note
    /// and `FlashThreads.flag` with the threads.
    /// All 0 while no flash may be lit, which runs nothing. A note's flash is lit whatever the
    /// level.
    func uniform(frame: FlashTravel.Frame, at: SIMD3<Float>, struck: Start? = nil, dt: Float)
        -> (flash: SIMD4<Float>, origin: SIMD4<Float>)
    {
        if frame.level > 0 {
            if frame.size > 0, stage == 0 || seeding.isNote {
                hit = Start(at: at, size: frame.size)
            }
        } else {
            (hit, since) = (nil, .infinity)
            if !seeding.isNote { stage = 0 }
        }
        if let struck { note = struck }
        if stage == 0, let next = hit ?? note {
            if next.isNote { note = nil } else { hit = nil }
            (stage, seeding) = (1, next)
            seedSlot = (seedSlot + 1) % Self.seedSlots
        }
        since += dt
        sinceNote += dt
        var lane: Float = 0
        if stage == 1 {
            lane = (seeding.isNote ? Self.noteReach : Self.reach) * FlockSpace.sphereRadius
            stage = 2
        } else if stage == 2 {
            var random = SeededRandom(seed: flashes ^ 0x0460_C4A1)
            lane = -1 - (random.next() * Float(Self.seeds)).rounded(.down)
            if seeding.isNote { lane -= Self.noteSeeds }
            flashes &+= 1
            stage = 0
            if seeding.isNote { sinceNote = 0 } else { since = 0 }
        }
        guard lane != 0 || since < Self.life || sinceNote < Self.noteLife else {
            isClear = true
            return (.zero, .zero)
        }
        return (
            SIMD4(frame.level, Self.cellsPerSecond, lane, seeding.size),
            SIMD4(
                seeding.at,
                (isClear ? 1 : 0) + (seeding.isNote ? 2 : 0)
                    + (threads.make() ? FlashThreads.flag : 0))
        )
    }

    /// The field's step on the steer's encoder, its uniforms bound, over the density `atlas`,
    /// for the flock whose sort has these `slots`, and binds what the particles' light reads.
    /// False, and nothing encoded, if the textures or the particles' flashes can't be made.
    func encode(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, atlas: MTLTexture,
        slots flock: MTLBuffer,
        overAtlas: (MTLComputeCommandEncoder) -> Void
    ) -> Bool {
        let isNew = heldSlots !== flock
        guard let field = pipelines[.flashField], make(side: atlas.width), hold(flock)
        else { return false }
        threads.encode(encoder, held: held, fresh: isNew)
        let seedOffset = seedSlot * Self.seedStride
        if steering.flash.z > 0 {
            densest.contents().storeBytes(of: 0, toByteOffset: seedOffset, as: UInt32.self)
        }
        let slots = Self.stateIndices
        encoder.setComputePipelineState(field)
        encoder.setTexture(atlas, index: slots.atlas)
        encoder.setTexture(states[latest], index: slots.before)
        encoder.setTexture(states[1 - latest], index: slots.after)
        encoder.setTexture(grid, index: slots.grid)
        encoder.setBuffer(densest, offset: seedOffset, index: Self.densestIndex)
        overAtlas(encoder)
        latest = 1 - latest
        isClear = false
        encoder.setBuffer(held, offset: 0, index: Self.heldIndex)
        return true
    }

    /// Makes the particles' flashes for the flock with these `slots`, an identity each, if they
    /// are another's: a new buffer is zero, no flash. False if the GPU couldn't.
    private func hold(_ flock: MTLBuffer) -> Bool {
        guard heldSlots !== flock else { return true }
        guard let made = device.makeBuffer(length: flock.length, options: .storageModePrivate)
        else { return false }
        (held, heldSlots) = (made, flock)
        return true
    }

    /// Makes the states and the grid the first time a flash runs; false if the GPU couldn't.
    private func make(side: Int) -> Bool {
        guard states.isEmpty else { return true }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FlockRenderer.pixelFormat, width: side, height: side,
            mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.shaderRead, .shaderWrite]
        guard let first = device.makeTexture(descriptor: descriptor),
            let second = device.makeTexture(descriptor: descriptor),
            let grid = FlockRenderer.gridTexture(device)
        else { return false }
        (states, self.grid, isClear) = ([first, second], grid, true)
        return true
    }

    static let source = """
        \(FlashThreads.source)
        // The flash that travels (`FlashField`, ADR 0460).
        constant float flashSeconds = 0.25;
        constant float flashRest = 0.6;
        constant float flashCarry = 0.92;
        constant float flashThinCarry = 0.8;
        constant float flashLateCarry = 0.4;
        constant float flashLongCarry = 0.95;
        constant uint flashLongOf = 8u;
        constant float flashNoteCarry = 0.97;
        constant float flashLeast = 0.05;
        constant float flashChance = 0.55;
        constant float flashWhite = 0.8;
        constant float flashGain = 1.0;
        constant float flashSeedGain = 24.0;
        constant float flashSpark = 12.0;
        constant float flashBeside = 0.4;
        constant float flashFloor = 0.05;
        constant int flashTouches = 1;
        constant float flashLaunch = 0.8;
        constant float flashReachSteps = 14.0;
        constant float flashReachGain = 3.0;
        // How likely a hit's arm runs straight on, bends by about 45 degrees and turns farther,
        // against its chance.
        constant float flashStraight = 1.8;
        constant float flashFork = 0.6;
        constant float flashTurn = 0.1;
        constant float flashSeed = 1.5;
        constant float flashNarrow = 4.0;
        constant float flashWide = 8.0;
        // A particle's own firing (`flashFired`): the share that fire, how far along its way a
        // thread reaches and aside of it, in cells, and the least and most seconds one is lit, a
        // hit's and a note's.
        constant float flashShare = 0.8;
        constant float flashThread = 0.8;
        constant float flashAside = 0.4;
        constant float2 flashLit = float2(0.1, 0.3);
        constant float2 flashNoteLit = float2(0.08, 0.3);
        // The crossings after a cell is reached that a particle in it may catch the flash, how
        // much newer than its own another must be, in seconds, and the firing left under which it
        // lets one go.
        constant float flashCatch = 3.0;
        constant float flashAgain = 0.1;
        constant float flashSpent = 0.02;
        constant float flashHueSteps = 6.0;
        constant float flashNotes = \(noteSeeds);
        constant float flashNoteFall = 0.9;

        static float4 flashIn(int3 cell, texture2d<float, access::read> states, int cells,
                              int columns, bool clear) {
            if (clear || any(cell < 0) || any(cell >= cells)) return float4(0.0);
            return states.read(uint2(cell.z % columns * cells + cell.x,
                                     cell.z / columns * cells + cell.y));
        }

        // The steps from the seed in a cell's w, under 64, and above them the way to the cell its
        // flash came from, of the 27 round it, itself at 13: whole numbers under 2,048, which a
        // half float holds.
        static float flashSteps(float w) { return float(uint(w) & 63u); }
        static int3 flashWay(uint way) {
            return int3(int(way % 3u), int(way / 3u % 3u), int(way / 9u)) - 1;
        }

        // One thread a cell. x is the flash a cell was reached by, y the seconds since, z its
        // flash's seed and w the steps from the seed and the way back; its light is x fading over
        // `flashSeconds`. A lit neighbor passes its flash, times `flashCarry`, or
        // `flashLateCarry` past `flashReachSteps` steps, less where the cell is thin and more in
        // one flash of `flashLongOf`, by a chance:
        // lower in a thinner cell, none in an all but empty one, over the distance, and from
        // the seed `flashLaunch` of it, so few arms set out. The roll hashes the seed, this
        // cell, the way and the step, integers only, so each flash's chain is its own. It
        // arrives the distance's crossings after the neighbor was reached, and only then,
        // unless the cell holds a stronger flash, which rests over `flashRest`, so a flash
        // never runs back. A cell that touches more than `flashTouches` cells of a chain lit
        // within `flashSeconds` doesn't catch, so a chain can't fill in beside itself: its
        // arms keep apart, and fork, run on or die by the chance alone. The seed's own cells
        // don't count, or few beside them would catch.
        // A hit's chain holds a least reach: its arms' chance is `flashReachGain` times as high
        // for the first `flashReachSteps` steps from the seed, so few die there and leave a
        // flash too small to see. The rule on touching cells still keeps them apart.
        // A piano's note runs the same way, its seed from `flashNotes` up and its chance
        // falling by `flashNoteFall` a step, so its chain is small, and each cell passes on
        // `flashNoteCarry` of its light. A hit's chain passes over a
        // note's, a note's never takes or starts from a cell a hit's lit within
        // `flashSeconds`, and neither blocks the other.
        // The light's x is the hits', z the notes', y both, turned from the seed's white to the
        // particles' hue, and w both times the age, so that w over the light, sampled between
        // cells, is the lit ones' age alone.
        kernel void flashField(texture2d<float, access::read> atlas [[texture(3)]],
                               texture2d<float, access::read> before [[texture(9)]],
                               texture2d<float, access::write> after [[texture(10)]],
                               texture3d<float, access::write> lit [[texture(11)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               device atomic_uint *densest [[buffer(9)]],
                               device FlashThreads &threads [[buffer(\(FlashThreads.index))]],
                               uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            bool clear = int(u.flashOrigin.w) % 2 == 1;
            float dt = u.motion.x;
            float density = densityIn(int3(round(float3(cell) + u.gridShift.xyz)), atlas, cells,
                                      columns);
            float occupied = max(u.hits.w, 1e-3);
            float4 here = flashIn(cell, before, cells, columns, clear);
            float flash = here.x;
            float age = here.y + dt;
            float seed = here.z;
            float steps = flashSteps(here.w);
            uint back = uint(here.w) >> 6;
            float crowd = density / occupied;
            bool filled = crowd >= 0.1;
            float catches = crowd >= 0.1 ? flashChance * pow(saturate(crowd), 0.25) : 0.0;
            float crossing = 1.0 / max(u.flash.y, 1e-3);
            float held = flash * exp(-age / flashRest);
            uint index = uint(cell.x) + uint(cells) * (uint(cell.y) + uint(cells) * uint(cell.z));
            int2 touched = int2(0);
            uint from = index;
            bool reachedNow = false;
            bool noted = seed >= flashNotes;
            bool taken = (uint(u.flashOrigin.w) & 2u) != 0u && flash > 0.0 && !noted
                && age < flashSeconds;
            for (uint way = 0; way < 27u && filled && any(touched <= flashTouches); way++) {
                int3 step = flashWay(way);
                int far = abs(step.x) + abs(step.y) + abs(step.z);
                if (far == 0) continue;
                float4 there = flashIn(cell + step, before, cells, columns, clear);
                if (there.x <= 0.0) continue;
                float walked = flashSteps(there.w);
                bool note = there.z >= flashNotes;
                // By a choice, not by an index: Intel's compiler fails or hangs on a vector
                // indexed by a bool.
                int touch = walked > 0.0 && there.y < flashSeconds ? 1 : 0;
                touched += note ? int2(0, touch) : int2(touch, 0);
                float reached = there.y + dt - crossing * sqrt(float(far));
                bool lasts = hash(uint(there.z)) % flashLongOf == 0u;
                float dense = lasts ? flashLongCarry
                    : walked < flashReachSteps ? flashCarry : flashLateCarry;
                float thin = min(flashThinCarry, dense);
                float carried = there.x
                    * (note ? flashNoteCarry : mix(thin, dense, saturate(crowd)));
                if (there.x < flashLeast || reached < 0.0 || (note == noted && carried <= held)
                    || (note && !noted && flash > 0.0 && age < flashSeconds)) continue;
                // Past the step it arrives on; the tenth is for the ages' half-float rounding.
                if (reached > 1.1 * dt) continue;
                uint roll = hash((index * 32u + way)
                                 ^ hash(uint(there.z) * 4096u + uint(walked)));
                float arm = !note && walked < flashReachSteps ? flashReachGain : 1.0;
                // A hit's arm mostly runs on the way it came, or it curls into a clump. A note's
                // is a few cells long and dies if it may seldom turn.
                float3 came = float3(flashWay(uint(there.w) >> 6));
                float straight = dot(float3(step), came)
                    * rsqrt(float(far) * max(dot(came, came), 1.0));
                float bends = walked < 1.0 || note ? 1.0 : straight > 0.9 ? flashStraight
                    : straight > 0.55 ? flashFork : flashTurn;
                float chance = bends * catches / sqrt(float(far))
                    * (walked > 0.0 ? arm : flashLaunch)
                    * (note ? pow(flashNoteFall, walked) : 1.0);
                if (float(roll >> 8) * (1.0 / 16777216.0) >= chance) continue;
                flash = carried;
                // Under a crossing, so a long step doesn't take it past its own arrivals.
                age = min(reached, 0.9 * crossing);
                held = carried;
                seed = there.z;
                steps = min(walked + 1.0, 63.0);
                noted = note;
                back = way;
                int3 start = cell + step;
                from = uint(start.x)
                    + uint(cells) * (uint(start.y) + uint(cells) * uint(start.z));
                reachedNow = true;
            }
            if ((noted ? touched.y : touched.x) > flashTouches) {
                flash = here.x;
                age = here.y + dt;
                seed = here.z;
                steps = flashSteps(here.w);
                back = uint(here.w) >> 6;
                reachedNow = false;
            }
            if (u.flash.z > 0.0 && crowd >= 1.0 && !taken) {
                // The seed's first step finds the densest cell near the hit.
                float3 center = canvasOut(((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0)
                                          * u.grid.z, u);
                float away = length(center - u.flashOrigin.xyz) / u.flash.z;
                uint rank = uint(min(crowd * exp(-away * away) * 64.0, 16383.0));
                if (rank > 0u) {
                    atomic_fetch_max_explicit(densest, (rank << 18) | index,
                                              memory_order_relaxed);
                }
            } else if (u.flash.z < 0.0 && crowd >= 0.2) {
                // The next lights it and the dense cells within `flashSeed` cells of it.
                uint found = atomic_load_explicit(densest, memory_order_relaxed);
                int place = int(found & 0x3FFFFu);
                int3 start = int3(place % cells, place / cells % cells, place / (cells * cells));
                if (found != 0u && !taken && length(float3(cell - start)) <= flashSeed) {
                    flash = u.flash.w;
                    age = 0.0;
                    seed = -1.0 - u.flash.z;
                    steps = 0.0;
                    back = 13u;
                    from = uint(place);
                    reachedNow = true;
                }
            }
            if (age > 4.0 * flashRest) flash = 0.0;
            if (threadsRun(u)) {
                if (reachedNow) {
                    threadStarted(threads, index, from, flash, age, seed, steps);
                } else if (clear) {
                    atomic_store_explicit(&threads.of[index], 0u, memory_order_relaxed);
                } else {
                    uint of = atomic_load_explicit(&threads.of[index], memory_order_relaxed);
                    if ((of & threadFresh) != 0u) {
                        atomic_store_explicit(&threads.of[index], of & ~threadFresh,
                                              memory_order_relaxed);
                    }
                }
            }
            after.write(flash > 0.0 ? float4(flash, age, seed, steps + 64.0 * float(back))
                                    : float4(0.0), pixel);
            float fade = flash > 0.0 ? exp(-age / flashSeconds) : 0.0;
            float2 light = float2(flash * fade, 0.0);
            if (seed >= flashNotes) light = light.yx;
            lit.write(float4(light.x, (light.x + light.y) * steps / (steps + flashHueSteps),
                             light.y, (light.x + light.y) * age), uint3(cell));
        }

        // How far a particle fires, 0 to 1, `age` after the flash reached it: from its own
        // moment, within the crossings of a cell and of its thread, `along` its way from
        // where it reads the light, so the light runs out along the particles' ways, and for
        // its own while, short for most. Half of the seed's (`near` 1) fire on the hit.
        static float flashFired(float age, float along, float near, bool note, float late,
                                float lasting, float crossing) {
            float delay = mix(late + abs(along) * flashThread, max(late - 0.5, 0.0), near);
            float since = age - crossing * delay;
            if (since < 0.0) return 0.0;
            float2 seconds = note ? flashNoteLit : flashLit;
            return exp(-since / mix(seconds.x, seconds.y, lasting * lasting));
        }

        // The spark a thread's joint keeps: its particle's own light, as the thread fires.
        static half4 threadSpark(half4 drawn, const device ThreadArm &arm,
                                 constant FlockUniforms &u) {
            bool noted = arm.light < 0.0;
            float whole = abs(arm.light);
            float glow = threadFired(arm.age, arm.own) * saturate(flashNarrow * whole)
                * (noted ? 1.0 : u.flash.x);
            if (glow < 0.005) return drawn;
            float3 light = float3(drawn.rgb);
            float brightest = max(light.r, max(light.g, light.b));
            float level = max(brightest, flashFloor);
            float3 base = brightest > 1e-4 ? light * (level / brightest) : float3(level);
            float3 hot = washed(base, flashWhite * glow, max(u.tint.x, arm.hue), float3(level),
                                false) * (1.0 + flashSpark);
            return half4(half3(mix(light, hot, glow)), drawn.a);
        }

        // Each particle's light after the steer, `drawn` before it: whether the chain's front,
        // over the cell the particle is by, gives it a flash of its own, and the light of the
        // one it has. It keeps that flash,
        // with the light and the hue it was caught at, and fades it on its own clock, so the
        // light goes where the particle goes and the grid decides only who catches it. A share
        // catch, by their own numbers, fewer where the cells' light is less, so no cell's faces
        // show, and only while the cell was just reached, so a particle that drifts in behind
        // the front stays dark. It reads the grid a way of its own off along its velocity, and a
        // little aside, so the light comes in threads. A flash is caught over an older one, not
        // over the same chain's. Its light goes toward white near the seed and toward the
        // particle's own hue, more saturated, along the chain, at least a dim level so a dark
        // particle shows. Its place and its hit's alpha stay as they were.
        // `held` is by identity: the seconds since its cell was reached in 13 bits, 4096 a
        // second, the light it was caught at in 8, its hue's turn in 6, whether it is a note's in
        // 1; 0 for none.
        __attribute__((noinline))
        static half4 flashedLight(half4 drawn, float4 stored, float3 velocity, uint identity,
                                  constant FlockUniforms &u, device uint *held,
                                  device FlashThreads &threads,
                                  texture3d<float, access::sample> lit) {
            bool clear = (uint(u.flashOrigin.w) & 1u) != 0u;
            uint had = clear ? 0u : held[identity];
            uint has = had;
            if (had != 0u) {
                uint aged = min((had & 8191u) + uint(rint(u.motion.x * 4096.0)), 8191u);
                has = (had & ~8191u) | aged;
            }
            if (threadsRun(u)) {
                threadOffered(threads, cellOf(stored.xyz, u) + 0.5, identity);
                if ((has & threadHeld) != 0u) {
                    uint joint = has >> 13 & 0x3FFFu;
                    if (threadHas(threads, joint, identity)) {
                        threads.joints[joint].place = float4(stored.xyz, 1.0);
                        threads.joints[joint].light = float4(float3(drawn.rgb), 1.0);
                        if (has != had) held[identity] = has;
                        return threadSpark(drawn, threads.arms[joint / threadJoints], u);
                    }
                    has = 0u;
                }
            }
            uint number = hash(as_type<uint>(stored.w));
            uint other = hash(number);
            float along = float(number & 1023u) * (2.0 / 1023.0) - 1.0;
            float across = float(number >> 10 & 1023u) * (2.0 / 1023.0) - 1.0;
            float up = float(number >> 20 & 1023u) * (2.0 / 1023.0) - 1.0;
            float3 way = velocity / max(length(velocity), 1e-6);
            float3 aside = float3(across, up, across * up) * flashAside;
            float cellSize = 2.0 * u.grid.z / u.grid.x;
            float crossing = 1.0 / max(u.flash.y, 1e-3);
            float4 cell = gridAt(stored.xyz + (aside - way * (along * flashThread)) * cellSize,
                                 lit, u);
            float glowing = cell.x + cell.z;
            if (glowing > 0.002) {
                float age = cell.w / glowing;
                bool newer = has == 0u || float(has & 8191u) / 4096.0 > age + flashAgain;
                if (newer && age < max(flashCatch * crossing, 2.0 * u.motion.x)) {
                    // The light a cell was reached with, before its fade.
                    float whole = glowing * exp(age / flashSeconds);
                    float hue = cell.y / glowing;
                    bool noted = cell.z > cell.x;
                    float share = flashShare * saturate(flashWide * whole);
                    if (float(other & 1023u) * (1.0 / 1024.0) < share) {
                        has = min(uint(age * 4096.0), 8191u)
                            | max(uint(rint(saturate(whole) * 255.0)), 1u) << 13
                            | uint(rint(saturate(hue) * 63.0)) << 21 | (noted ? 1u << 27 : 0u);
                    }
                }
            }
            if (has == 0u) {
                if (clear) held[identity] = 0u;
                return drawn;
            }
            float whole = float(has >> 13 & 255u) * (1.0 / 255.0);
            float hue = float(has >> 21 & 63u) * (1.0 / 63.0);
            bool noted = (has >> 27 & 1u) != 0u;
            float near = max(1.0 - 2.0 * hue, 0.0);
            float since = float(has & 8191u) * (1.0 / 4096.0);
            float fired = flashFired(since, along, near, noted,
                                     float(other >> 10 & 1023u) * (1.0 / 1024.0),
                                     float(other >> 20 & 1023u) * (1.0 / 1024.0), crossing);
            // A spent flash is let go, so the particle is written no more.
            if (since > flashAgain && fired < flashSpent) has = 0u;
            if (has != had || clear) held[identity] = has;
            // Beside a hit's thread the rest of its cells' particles light far less, or they'd show
            // as the cells. A note's few cells keep theirs, or it doesn't look struck.
            if (threadsRun(u) && !noted) fired *= flashBeside;
            float glow = noted ? 0.0 : fired * sqrt(saturate(flashNarrow * whole)) * u.flash.x;
            // A note's light is a glint's (`noteLight`), by its size where it was caught.
            float note = noted ? fired * whole * \(FlockRenderer.noteLight) : 0.0;
            if (glow < 0.005 && note < 0.005) return drawn;
            float3 light = float3(drawn.rgb);
            hue = max(u.tint.x, hue);
            float brightest = max(light.r, max(light.g, light.b));
            if (glow >= 0.005) {
                float level = max(brightest, flashFloor);
                float3 base = brightest > 1e-4 ? light * (level / brightest) : float3(level);
                // The first firing's gain is far above the arms', so the hit outshines its chain.
                float gain = mix(flashGain, flashSeedGain, near * near);
                float3 hot = washed(base, flashWhite * glow, hue, float3(level), false)
                    * (1.0 + gain);
                light = mix(light, hot, glow);
            }
            light = washed(light, saturate(0.25 * note), hue, float3(brightest), false)
                * (1.0 + note);
            return half4(half3(light), drawn.a);
        }

        """
}

extension FlockRenderer {
    /// The flash's lanes from the director's frame: a kick's flash at its wave's centre, a
    /// snare's out along its sweep's way, as `camera` sees it; a note's at its rift's edge or
    /// its own place, at Flash Travel `lever`. After the notes' lanes, which it reads. None
    /// with the director off.
    func encodeFlash(
        _ uniforms: inout FlockUniforms, dt: Float, camera: FlockCamera,
        wave: SIMD3<Float>?, lever: Float
    ) {
        let frame = direction?.flash ?? .none
        var at = wave ?? .zero
        if frame.fromSnare, let direction {
            let sense: Float = direction.snareTwist < 0 ? -1 : 1
            let way = direction.snareWay * sense
            at =
                (way.x * camera.right + way.y * camera.up)
                * (FlashField.snareOut * FlockSpace.sphereRadius)
        }
        // A note's light is its glint's, at the lever, and the steer then gives none.
        uniforms.riftPunch.z = lever > 0 ? 1 : 0
        var struck: FlashField.Start?
        let size = lever * uniforms.notes.0.w / Self.noteLight
        if frame.note, size > 0, let direction {
            let kind = PianoForm.Kind(rawValue: Int(direction.pianoLanes.kinds.x)) ?? .glint
            var place = SIMD3(uniforms.notes.0.x, uniforms.notes.0.y, uniforms.notes.0.z)
            if let edge = direction.riftPunches.edge {
                place = RiftPunchShaders.world(
                    edge, right: camera.right, up: camera.up, look: uniforms.noteShape)
                place =
                    SIMD3(uniforms.thrown.x, uniforms.thrown.y, uniforms.thrown.z)
                    + uniforms.reach.x * place
            }
            struck = FlashField.Start(
                at: place, size: size * PianoFormShaders.light(kind), isNote: true)
        }
        (uniforms.flash, uniforms.flashOrigin) = swarmGrid.flash.uniform(
            frame: frame, at: at, struck: struck, dt: dt)
    }
}
