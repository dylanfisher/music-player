import Choreography
import Metal
import simd

/// The flash that travels (`FlashTravel`, ADR 0460) on the GPU: a grid channel of its own that a
/// hit seeds as a wide patch round the densest cell near it and that passes from cell to dense
/// cell by chance, weaker and narrower at each, and a pass after the steer where the particles it
/// reaches catch its light, each keeping its own (`held`) wherever it then goes (ADR 0539). Both run
/// only while a flash may be lit, so at Flash Travel 0 nothing runs and the steer kernel is the
/// one it was: any change to it, even a branch that never ran, moved the compiler's rounding
/// (ADR 0378).
final class FlashField {
    /// How fast the flash crosses the grid, in cells a second: a body of about 40 cells across
    /// in under half a second from its core. At most a cell a step, as the waves (ADR 0259).
    static let cellsPerSecond: Float = 56
    /// How far from the hit the seed looks for its densest cell, in the flock's radii.
    static let reach: Float = 0.6
    /// How long after its seed a hit's flash may still be lit, and a note's, after which
    /// nothing runs.
    static let life: Float = 2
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
    /// The buffers of the last step a cell of each block of `blockCells` a side was near a lit
    /// one, and of the step's number: a block that wasn't is skipped.
    static let (nearIndex, stepIndex) = (10, 11)
    static let blockCells = 8

    /// The dark a hard kick leaves, which runs just before.
    let drain = LightDrainField()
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
    private(set) var held: MTLBuffer?
    private var heldSlots: MTLBuffer?
    /// The densest cell each of the last seeds found, as its rank and index, `seedStride` bytes
    /// apart, and the slot the seed now takes: a slot is cleared as its seed is encoded, when
    /// the GPU may not have lit the flash before it yet.
    let densest: MTLBuffer
    static let seedSlots = 8
    static let seedStride = 256
    private(set) var seedSlot = 0
    static let nearLength: Int = {
        let blocks = FlockRenderer.gridCells / blockCells
        return blocks * blocks * blocks * MemoryLayout<UInt32>.stride
    }()
    let near: MTLBuffer
    private var step: UInt32 = 1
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
    /// The steps left in which the particles start with no light: two, since a flock steered by
    /// halves (ADR 0536) takes two to reach every particle.
    private var clearing = 0
    /// The flashes started, which draws each one's seed.
    var flashes: UInt32 = 0

    func use(_ pipelines: FlockOptionalPipelines) { self.pipelines = pipelines }

    init(device: MTLDevice, pipelines: FlockOptionalPipelines) throws {
        self.device = device
        self.pipelines = pipelines
        guard
            let densest = device.makeBuffer(
                length: Self.seedSlots * Self.seedStride, options: .storageModeShared),
            let near = device.makeBuffer(length: Self.nearLength, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the flash's seed.") }
        (self.densest, self.near) = (densest, near)
    }

    /// The lanes for a step of `dt` at `frame`, a hit's flash starting at `at` and a note's as
    /// `struck`: `flash` x the directed level, y the cells a second, z the seed's stage (the
    /// reach to find, -1 less the flash's seed to light, 0 none), w the flash's size;
    /// `flashOrigin` xyz its place, w 1 when the states start from nothing, plus 2 for a note
    /// and 4 when the particles start with no light.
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
        if isClear { clearing = 2 }
        defer { if dt > 0 { clearing = max(clearing - 1, 0) } }
        return (
            SIMD4(frame.level, Self.cellsPerSecond, lane, seeding.size),
            SIMD4(
                seeding.at,
                (isClear ? 1 : 0) + (seeding.isNote ? 2 : 0)
                    + (clearing > 0 ? 4 : 0))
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
        guard let field = pipelines[.flashField], make(side: atlas.width), hold(flock)
        else { return false }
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
        step += 1
        encoder.setBuffer(near, offset: 0, index: Self.nearIndex)
        encoder.setBytes(&step, length: MemoryLayout<UInt32>.stride, index: Self.stepIndex)
        overAtlas(encoder)
        latest = 1 - latest
        isClear = false
        encoder.setBuffer(held, offset: 0, index: Self.heldIndex)
        return true
    }

    /// Binds the particles' flashes again after a pass that took their slot.
    func bindHeld(_ encoder: MTLComputeCommandEncoder) {
        encoder.setBuffer(held, offset: 0, index: Self.heldIndex)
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
        // The flash that travels (`FlashField`, ADR 0460, 0539). Lengths are in cells.
        // How long a cell counts as lit, how long it then resists another flash, and how long it
        // gives its light to the particles that pass.
        constant float flashSeconds = 0.25;
        constant float flashRest = 0.6;
        constant float flashPulse = 0.07;
        constant float flashOver = 1.0;
        // The seed's patch: its radius, a hit's and a note's, and how uneven its edge is.
        constant float flashCore = 3.1;
        constant float flashNoteCore = 1.9;
        constant float flashUneven = 0.3;
        // The share of its light a step keeps: the first's, an arm's where few
        // run on and where they run far (`flashVigor`), and a note's; and the least light passed on.
        constant float flashLaunchCarry = 0.9;
        constant float flashCarry = 0.9;
        constant float flashLongCarry = 0.97;
        constant float flashNoteCarry = 0.93;
        constant float flashLeast = 0.05;
        // The chance a cell beside the seed's patch sets out as an arm, and that an arm goes on,
        // with its fall a step, a hit's and a note's.
        constant float flashLaunch = 0.0045;
        constant float flashNoteLaunch = 0.016;
        constant float flashChance = 1.9;
        constant float flashFall = 0.985;
        constant float flashNoteFall = 0.9;
        // An arm's chance where few run on, against where they run far.
        constant float flashStunted = 0.5;
        // An arm's way: how sharply the chance falls aside of it, and how much the noise and the
        // flock's flow turn it.
        constant float flashSharp = 10.0;
        constant float flashSwirl = 0.65;
        constant float flashFlow = 0.6;
        // The quickest and slowest crossing against the mean.
        constant float2 flashPace = float2(0.65, 1.25);
        constant int flashTouches = 1;
        // An arm's half width at its start and at its thinnest, and the steps between.
        constant float2 flashWidth = float2(1.5, 0.85);
        constant float2 flashNoteWidth = float2(1.3, 0.9);
        constant float flashThins = 12.0;
        // The steps over which the light turns from the hit's hue to the particle's own.
        constant float flashHueSteps = 22.0;
        constant float flashNotes = \(noteSeeds);
        // A particle's light: the seconds it falls to 1/e in, at the hit and at an arm's end.
        constant float2 flashLasts = float2(0.32, 0.22);
        // How much brighter it is at the hit and at an arm's end, and the light a dark particle
        // is lit from.
        constant float2 flashGain = float2(30.0, 9.0);
        constant float flashFloor = 0.05;
        // How far the place a particle reads the light at wanders, along its way too.
        constant float2 flashWarp = float2(0.55, 0.25);
        constant float flashSmear = 1.4;

        static uint flashCell(int3 cell, int cells) {
            return uint(cell.x) + uint(cells) * (uint(cell.y) + uint(cells) * uint(cell.z));
        }

        static float4 flashIn(int3 cell, texture2d<float, access::read> states, int cells,
                              int columns, bool clear) {
            if (clear || any(cell < 0) || any(cell >= cells)) return float4(0.0);
            return states.read(uint2(cell.z % columns * cells + cell.x,
                                     cell.z / columns * cells + cell.y));
        }

        // The steps from the seed in a cell's w, under 64, and above them the way to the cell its
        // flash came from, of the 27 round it, itself at 13, or in the seed's patch, at 0 steps,
        // its share of the patch's light in 26ths: whole numbers under 2,048, which a half float
        // holds.
        static float flashSteps(float w) { return float(uint(w) & 63u); }
        static int3 flashWay(uint way) {
            return int3(int(way % 3u), int(way / 3u % 3u), int(way / 9u)) - 1;
        }

        // Where an arm passes through a cell: a place of its own in it, so no arm runs along the
        // grid's lines.
        static float3 flashJoint(int3 cell, uint salt, int cells) {
            uint r = hash(flashCell(cell, cells) ^ salt);
            return float3(cell) + 0.7 * (float3(uint3(r, r >> 10, r >> 20) & 1023u)
                                         * (1.0 / 1023.0) - 0.5);
        }

        // A smooth way that turns over about ten cells, each flash's its own.
        static float3 flashTurn(float3 p, float seed) {
            float a = seed * 2.399;
            return 0.7 * (sin(p.yzx * float3(0.45, 0.41, 0.43) + a * float3(1.0, 3.0, 2.3))
                          + sin(p.zxy * float3(0.31, 0.33, 0.29) + a * float3(2.0, 1.7, 0.7)));
        }

        // How far a flash turns the hue of the particles it hits, in turns of the wheel: far
        // enough to be its own, near enough to stay in the palette.
        static float flashHue(uint seed) {
            uint r = hash(seed ^ 0x539u);
            float away = mix(0.02, 0.06, float(r >> 8 & 255u) * (1.0 / 255.0));
            return (r & 1u) != 0u ? away : -away;
        }

        // How far palette `index` (`paletteColor`) lights a hit in its one hue: where particles
        // side by side are gray or of hues that add up to white, their own don't show.
        static float flashShared(uint index) {
            return index == 1u || index == 6u ? 0.45 : index == 7u || index == 8u ? 0.8 : 0.0;
        }

        // That hue's light, turned by `turn`: of a palette's two or three, the farthest from
        // green, since a green light on a warm or a white body looks laid on. Two about as far
        // mix, so the light eases from one to the other as the palette's hues drift.
        static float3 flashLead(uint index, float turn, constant FlockUniforms &u) {
            float base = index == 6u ? u.tracer.w : u.stir.z;
            uint hues = index == 7u ? 2u : index == 8u ? 3u : 1u;
            // The scheme's: its accent over a gray body, else its dominant, support and way.
            bool schemed = u.scheme[0].w > 0.5 && index != 6u;
            float3 light = float3(0.0);
            float total = 0.0;
            for (uint i = 0; i < hues; i++) {
                float hue = base + float(i) / float(hues);
                if (schemed) {
                    hue = index == 1u ? u.scheme[5].w : i == 0u ? u.scheme[3].w
                        : i == 1u ? u.scheme[4].w : u.scheme[6].w;
                }
                float share = exp(30.0 * abs(fract(hue + 1.0 / 6.0) - 0.5));
                light += share * hueColor(hue + turn, 1.0);
                total += share;
            }
            return light / total;
        }

        // `color` as a hit lights it: its own hue, or its palette's, turned by `hue`, as
        // saturated as it goes, and lit more where that is dark for its brightest channel, as a
        // blue is. A gray in any other palette stays gray.
        static float3 flashStruck(float3 color, float hue, constant FlockUniforms &u) {
            float high = max(color.r, max(color.g, color.b));
            float low = min(color.r, min(color.g, color.b));
            float vivid = smoothstep(0.01, 0.07, (high - low) / max(high, 1e-4));
            float3 pure = (color - low) * (high / max(high - low, 1e-4));
            float angle = 6.2831853 * hue;
            float3 gray = float3(0.57735);
            pure = max(pure * cos(angle) + cross(gray, pure) * sin(angle)
                           + gray * dot(gray, pure) * (1.0 - cos(angle)), 0.0);
            uint to = uint(u.palette.y);
            float shared = mix(flashShared(uint(u.palette.x)), flashShared(to), u.palette.z);
            float3 lead = flashLead(to, hue, u) * high;
            pure = mix(mix(color, pure, vivid), lead, shared);
            return pure * clamp(0.35 * high / max(dot(pure, float3(0.2126, 0.7152, 0.0722)),
                                                  1e-4), 1.0, 2.0);
        }

        // How well a flash's arms run at a place, 0 to 1, over patches some ten cells wide: a few
        // arms run far and the rest die near the hit.
        static float flashVigor(float3 p, float seed) {
            float a = seed * 1.31;
            return smoothstep(-0.5, 0.9, sin(dot(p, float3(0.21, -0.16, 0.13)) + a)
                                         * sin(dot(p, float3(-0.12, 0.19, 0.2)) + 2.7 * a)
                                         + 0.4 * sin(dot(p, float3(0.27, 0.23, -0.25)) + 4.1 * a));
        }

        static uint flashBlock(int3 cell, int cells) {
            int blocks = cells / \(blockCells);
            int3 block = clamp(cell, int3(0), int3(cells - 1)) / \(blockCells);
            return uint(block.x + blocks * (block.y + blocks * block.z));
        }

        // One thread a cell. x is the flash a cell was reached by, y the seconds since, z its
        // flash's seed and w the steps from the seed and the way back. The seed lights a patch
        // of cells, uneven, most in its middle. A lit cell passes its flash on by a chance: from
        // the patch to a few cells beside it, each after a wait of its own, and along an arm
        // mostly on the way it came, turned by the flock's flow and by a smooth noise, and more
        // in a dense cell, so arms follow the streams. The roll hashes the seed, this cell, the
        // way and the step, integers only, and is taken once, on the step the flash arrives, so
        // each flash's chain is its own at any frame rate. A cell holding a stronger flash,
        // which rests over `flashRest`, takes none, so a flash never runs back; nor does one
        // that touches more than `flashTouches` cells of an arm that passed before, so arms
        // keep apart. Two that catch together fork.
        // A piano's note runs the same way, smaller, its seed from `flashNotes` up. A hit's
        // chain passes over a note's, a note's never takes or starts from a cell a hit's lit
        // within `flashSeconds`, and neither blocks the other.
        // `lit` is not the cells' light but the arms': at a cell's middle, by its distance from
        // the lines through the joints, which narrow with the steps. Its x is the hits', z the
        // notes', and of both y holds the turn to the particle's own hue and w the flash's hue,
        // each times the light. Only the blocks near a lit cell do any of this.
        kernel void flashField(texture2d<float, access::read> atlas [[texture(3)]],
                               texture2d<float, access::read> before [[texture(9)]],
                               texture2d<float, access::write> after [[texture(10)]],
                               texture3d<float, access::write> lit [[texture(11)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               device atomic_uint *densest [[buffer(\(densestIndex))]],
                               device atomic_uint *near [[buffer(\(nearIndex))]],
                               constant uint &count [[buffer(\(stepIndex))]],
                               uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            uint flags = uint(u.flashOrigin.w);
            bool clear = (flags & 1u) != 0u;
            uint last = atomic_load_explicit(&near[flashBlock(cell, cells)], memory_order_relaxed);
            bool runs = !clear && count - last <= 1u;
            if (!runs && u.flash.z == 0.0) {
                after.write(float4(0.0), pixel);
                lit.write(float4(0.0), uint3(cell));
                return;
            }
            float dt = u.motion.x;
            int3 dense = clamp(int3(round(float3(cell) + u.gridShift.xyz)), int3(0),
                               int3(cells - 1));
            float4 held4 = atlas.read(uint2(dense.z % columns * cells + dense.x,
                                            dense.z / columns * cells + dense.y));
            float crowd = held4.a / max(u.hits.w, 1e-3);
            float3 flow = held4.rgb / max(held4.a, 0.25);
            flow *= flashFlow / max(length(flow), 0.1);
            float4 here = flashIn(cell, before, cells, columns, clear);
            float flash = here.x;
            float age = here.y + dt;
            float seed = here.z;
            float steps = flashSteps(here.w);
            uint back = uint(here.w) >> 6;
            float crossing = 1.0 / max(u.flash.y, 1e-3);
            float held = flash * exp(-age / flashRest);
            uint index = flashCell(cell, cells);
            int2 touched = int2(0);
            bool noted = seed >= flashNotes;
            bool taken = (flags & 2u) != 0u && flash > 0.0 && !noted && age < flashSeconds;
            float2 dark = float2(1.0);
            float3 sum = float3(0.0);
            for (uint way = 0; way < 27u && runs; way++) {
                int3 step = flashWay(way);
                float4 there = way == 13u ? here : flashIn(cell + step, before, cells, columns,
                                                           clear);
                if (there.x <= 0.0) continue;
                float walked = flashSteps(there.w);
                bool note = there.z >= flashNotes;
                float since = there.y + dt;
                uint salt = hash(uint(there.z));
                int3 from = flashWay(uint(there.w) >> 6);
                if (walked > 0.0 && since < 8.0 * flashPulse) {
                    float3 a = flashJoint(cell + step, salt, cells);
                    float3 b = flashJoint(cell + step + from, salt, cells);
                    float3 along = b - a;
                    float3 off = float3(cell) - a;
                    off -= saturate(dot(off, along) / max(dot(along, along), 1e-3)) * along;
                    float2 widths = note ? flashNoteWidth : flashWidth;
                    float width = mix(widths.x, widths.y, saturate(walked / flashThins));
                    float inside = saturate(1.0 - dot(off, off) / (width * width));
                    float light = there.x * inside * inside * exp(-since / flashPulse);
                    dark *= note ? float2(1.0, 1.0 - light) : float2(1.0 - light, 1.0);
                    sum += light * float3(1.0 - exp(-walked / flashHueSteps),
                                          flashHue(uint(there.z)), 1.0);
                }
                if (way == 13u || crowd < 0.1) continue;
                int far = abs(step.x) + abs(step.y) + abs(step.z);
                float lone = rsqrt(float(far));
                // By a choice, not by an index: Intel's compiler fails or hangs on a vector
                // indexed by a bool.
                int touch = walked > 0.0 && since < flashSeconds && since > 1.6 * crossing ? 1 : 0;
                touched += note ? int2(0, touch) : int2(touch, 0);
                bool first = walked < 1.0;
                float vigor = note ? 0.0 : flashVigor(float3(cell), there.z);
                float carried = there.x * (first ? flashLaunchCarry : note ? flashNoteCarry
                                                 : mix(flashCarry, flashLongCarry, vigor));
                if (there.x < flashLeast || (note == noted && carried <= held)
                    || (note && !noted && flash > 0.0 && age < flashSeconds)) continue;
                uint roll = hash((index * 32u + way)
                                 ^ hash(uint(there.z) * 4096u + uint(walked)));
                uint wait = hash(roll);
                float pace = mix(flashPace.x, flashPace.y, float(wait & 1023u) * (1.0 / 1023.0));
                if (first) pace *= 1.0 + 3.0 * float(wait >> 10 & 1023u) * (1.0 / 1023.0);
                float reached = since - crossing * pace / lone;
                // On the step it arrives alone; the tenth is for the ages' half-float rounding.
                if (reached < 0.0 || reached > 1.1 * dt) continue;
                float chance = (note ? flashNoteLaunch : flashLaunch) * lone;
                if (!first) {
                    float3 came = -float3(from) * rsqrt(max(dot(float3(from), float3(from)), 1.0));
                    float3 on = came + flashSwirl * flashTurn(float3(cell), there.z) + flow;
                    float ahead = dot(-float3(step), on) * lone / max(length(on), 1e-3);
                    chance = flashChance * pow(saturate(ahead), flashSharp)
                        * (note ? pow(flashNoteFall, walked)
                                : pow(flashFall, walked) * mix(flashStunted, 1.0, vigor));
                }
                chance *= sqrt(min(crowd, 3.0));
                if (float(roll >> 8) * (1.0 / 16777216.0) >= chance) continue;
                flash = carried;
                // Under a crossing, so a long step doesn't take it past its own arrivals.
                age = min(reached, 0.6 * crossing);
                held = carried;
                seed = there.z;
                steps = min(walked + 1.0, 63.0);
                noted = note;
                back = way;
            }
            if ((noted ? touched.y : touched.x) > flashTouches) {
                flash = here.x;
                age = here.y + dt;
                seed = here.z;
                steps = flashSteps(here.w);
                back = uint(here.w) >> 6;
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
            } else if (u.flash.z < 0.0 && !taken) {
                // The next lights the patch round it, empty cells too, so none cuts its edge.
                uint found = atomic_load_explicit(densest, memory_order_relaxed);
                int place = int(found & 0x3FFFFu);
                int3 start = int3(place % cells, place / cells % cells, place / (cells * cells));
                float struck = -1.0 - u.flash.z;
                bool note = struck >= flashNotes;
                float3 off = float3(cell - start);
                float3 p = off + struck * 1.7;
                float away = length(canvasOut(off, u)) / (note
                    ? flashNoteCore * mix(1.0, \(PianoFormShaders.leadPatch), u.riftPunch.w) : flashCore);
                away *= 1.0 + flashUneven * (sin(p.x * 0.9) * sin(p.y * 0.8 + p.z * 0.3)
                                             + sin(p.z) * sin(p.x * 0.6 + p.y * 0.5));
                float share = saturate(1.0 - away * away);
                if (found != 0u && share > 0.02) {
                    flash = note ? u.flash.w : sqrt(saturate(4.0 * u.flash.w));
                    age = 0.0;
                    seed = struck;
                    steps = 0.0;
                    back = uint(rint(share * 26.0));
                }
            }
            if (age > flashOver) flash = 0.0;
            after.write(flash > 0.0 ? float4(flash, age, seed, steps + 64.0 * float(back))
                                    : float4(0.0), pixel);
            if (flash > 0.0) {
                if (steps < 1.0) {
                    float light = flash * float(back) * (1.0 / 26.0) * exp(-age / flashPulse);
                    dark *= seed >= flashNotes ? float2(1.0, 1.0 - light)
                                               : float2(1.0 - light, 1.0);
                    sum += light * float3(0.0, flashHue(uint(seed)), 1.0);
                }
                // The light and the chance reach a cell round, so the blocks a cell away run too.
                for (int corner = 0; corner < 8; corner++) {
                    int3 to = cell + int3(corner & 1, corner >> 1 & 1, corner >> 2) * 2 - 1;
                    atomic_store_explicit(&near[flashBlock(to, cells)], count,
                                          memory_order_relaxed);
                }
            }
            float2 light = 1.0 - dark;
            float2 mean = sum.xy / max(sum.z, 1e-6) * (light.x + light.y);
            lit.write(float4(light.x, mean.x, light.y, mean.y), uint3(cell));
        }

        // Each particle's light after the steer, `drawn` before it. It rises to the flash's
        // light where it is, over its own few hundredths of a second, and then falls on its own
        // clock, so the light goes where the particle goes; the longest at the hit. It reads the
        // field at a place moved by a smooth noise of about a cell, and by its own number along
        // its way, so neither the cells nor the lines show. At the hit it is the brightest and
        // in the flash's own hue; along an arm it turns to the particle's own, less saturated and
        // dimmer. Its place and its hit's alpha stay as they were.
        // `held` is by identity: the light in 16 bits, its turn to its own hue in 7, the flash's
        // hue in 8, whether it is a note's in 1; 0 for none.
        __attribute__((noinline))
        static half4 flashedLight(half4 drawn, float4 stored, float3 velocity, uint identity,
                                  constant FlockUniforms &u, device uint *held,
                                  texture3d<float, access::sample> lit) {
            uint had = held[identity];
            uint has = (uint(u.flashOrigin.w) & 4u) != 0u ? 0u : had;
            uint own = hash(as_type<uint>(stored.w));
            float3 at = cellOf(stored.xyz, u);
            float3 wander = flashWarp.x * sin(at.yzx * 1.1 + 1.3 * sin(at.zxy * 0.77)
                                              + float3(0.0, 1.7, 4.1));
            wander += flashWarp.y * sin(at.zxy * 2.7 + 1.3 * sin(at.yzx * 1.9)
                                        + float3(2.3, 0.4, 5.2));
            at += wander + velocity * (flashSmear * (float(own & 1023u) * (1.0 / 1023.0) - 0.5)
                                       / max(length(velocity), 1e-3));
            float4 cell = lit.sample(gridSampler, (at + 0.5) / u.grid.x);
            float given = cell.x + cell.z;
            if (has == 0u && given < 0.004) {
                if (had != 0u) held[identity] = 0u;
                return drawn;
            }
            float light = float(has & 65535u) * (1.0 / 65535.0);
            float turned = float(has >> 16 & 127u) * (1.0 / 127.0);
            float hue = float(has >> 23 & 255u) * (1.0 / 255.0) - 0.5;
            bool noted = (has >> 31) != 0u;
            float dt = u.motion.x;
            float lasting = mix(flashLasts.x, flashLasts.y, turned)
                * mix(0.6, 1.4, float(own >> 10 & 1023u) * (1.0 / 1023.0));
            light = max(light * exp(-dt / lasting) - 0.08 * dt, 0.0);
            float late = float(own >> 20 & 1023u) * (1.0 / 1023.0);
            float to = saturate(given * mix(1.2, 0.7, late));
            if (to > light) {
                float rise = (to - light) * (1.0 - exp(-dt / mix(0.01, 0.04, late)));
                light += rise;
                float share = rise / max(light, 1e-6);
                turned = mix(turned, saturate(cell.y / given), share);
                if (share > 0.3) {
                    hue = cell.w / given;
                    noted = cell.z > cell.x;
                }
            }
            has = light < 0.003 ? 0u
                : uint(rint(light * 65535.0)) | uint(rint(turned * 127.0)) << 16
                    | uint(rint(saturate(hue + 0.5) * 255.0)) << 23 | (noted ? 1u << 31 : 0u);
            if (has != had) held[identity] = has;
            float glow = noted ? light : light * u.flash.x;
            if (glow < 0.003) return drawn;
            float3 color = float3(drawn.rgb);
            float brightest = max(color.r, max(color.g, color.b));
            float level = max(brightest, flashFloor);
            float3 base = brightest > 1e-4 ? color * (level / brightest) : float3(level);
            float fresh = 1.0 - turned;
            float3 hot = mix(base, flashStruck(base, hue, u), fresh);
            // The middle of the hit is nearly white for the moment it is at its most.
            float white = fresh * smoothstep(0.5, 0.75, light);
            hot = mix(hot, float3(level), 0.8 * white);
            if (noted) {
                // A note's light is a glint's (`noteLight`), by its size where it was caught.
                color = mix(color, hot, saturate(3.0 * glow))
                    * (1.0 + glow * \(FlockRenderer.noteLight));
            } else {
                float gain = mix(flashGain.y, flashGain.x, fresh * fresh) * (1.0 + white);
                color = mix(color, hot * (1.0 + gain), glow);
            }
            return half4(half3(color), drawn.a);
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
                at: place,
                size: size
                    * PianoFormShaders.light(kind, lead: direction.pianoLanes.lead), isNote: true)
        }
        (uniforms.flash, uniforms.flashOrigin) = swarmGrid.flash.uniform(
            frame: frame, at: at, struck: struck, dt: dt)
    }
}
