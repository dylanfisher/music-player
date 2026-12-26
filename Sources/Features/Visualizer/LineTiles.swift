import Log
import Metal

private let logger = moduleLogger()

/// Lines drawn in compute, tile by tile, on Apple GPUs (ADR 0251): worked out once a line and
/// listed in the scene's tiles at once, each tile with the room its last frame's lines ask for
/// (ADR 0564), then added up a tile at a time in threadgroup memory. The particles' lines go
/// into `scene`, which the last pass reads in place of the drawn lines; the slow trails'
/// segments into the trails' counts, faded and added to in place.
final class LineTiles {
    /// What the lines are: the particles' streaks, or the slow trails' segments.
    enum Kind {
        case particles, trails
    }

    /// A tile's side in pixels, and the threads that add one up: three counts a pixel of a
    /// 32 by 32 tile fill 12 KB of threadgroup memory.
    static let tileSide = 32
    static let tileThreads = 256
    /// A sprite's capsule is listed in a tile once a chunk of this many steps along its
    /// streak, so the threads that take a tile's entries draw about as many pixels each (ADR
    /// 0251).
    static let spriteChunk = 8
    /// The most entries a tile of sprites adds up in 16 bits a channel; more would leave each
    /// under some eight counts.
    static let mostPacked = 4096
    /// The same of lines, each of which lights a pixel once: four counts or more on average.
    static let mostPackedLines = 16384
    /// The threads of the one threadgroup that scans the tiles' counts.
    static let scanThreads = 256
    /// The sprites' radius `tileSpots` spreads light to, the takeover's by default; any other is
    /// drawn pixel by pixel. And the fewest particles it draws: a smaller flock has the time.
    static let spotRadius: Float = 2.2
    var leastSpots = 1_000_000
    /// The streak in pixels from which a spot is added up two columns at a time (ADR 0582);
    /// infinite for none.
    var longStreak: Float = 8
    /// A listed line as the shaders' `TileEntry` holds it, and as `SpilledEntry` does.
    static let entryBytes = 16
    static let spilledBytes = 24
    /// The entries of room a tile gets past a share of what it and those beside it hold.
    static let margin = 64
    /// The most entries that found no room in their tiles a frame draws from its spill: past it
    /// the lines are listed again, in room of their own.
    static let mostSpilled = 32_768
    /// The buffer indices the scan writes the lines wanted at and the next frame's room.
    static let totalIndex = 19
    static let nextIndex = 20
    /// The buffer index the trails' raster reads whose turn it is at (`TrailTurns`).
    static let turnIndex = 21
    /// The buffer index the shaders read the trails' bare tiles at.
    static let bareIndex = 18
    static let longStreakIndex = 25
    /// The list's room, in entries a line, when made. `mostEntriesALine` bounds the memory a
    /// growing list may take; past it an over-full frame thins evenly across the tiles instead.
    static func entriesALine(_ kind: Kind) -> Int { kind == .particles ? 3 : 1 }
    static let mostEntriesALine = 12
    /// How much more than a frame's whole the list is grown to once a frame's lines overflow
    /// it, at least `minimumGrowth` times its size.
    static let headroom = 1.25
    static let minimumGrowth = 1.5

    private let device: MTLDevice
    private let kind: Kind
    private let linePipeline: MTLComputePipelineState
    private let carriedPipeline: MTLComputePipelineState?
    private let timedPipeline: MTLComputePipelineState?
    private let scanPipeline: MTLComputePipelineState
    private let rasterPipeline: MTLComputePipelineState
    private let spotsPipeline: MTLComputePipelineState?
    private let packedPipeline: MTLComputePipelineState?
    private let packedLinesPipeline: MTLComputePipelineState?
    private let aroundPipeline: MTLComputePipelineState?
    private var list: MTLBuffer
    /// The entries whose tile had no room for them, and which it was.
    private let spilled: MTLBuffer
    private var particles: Int
    /// The entries the list has to be grown to, when the GPU's last total didn't fit it.
    private var wanted = 0
    /// The entries wanted at the last frame the GPU finished, and those with the tiles' room to
    /// spare, which the list is grown to hold.
    private var total: MTLBuffer
    /// The threadgroups that list the lines again, which the scan writes: none unless the spill
    /// overflowed; those that draw the tiles too full to be packed; and those that draw the packed
    /// ones once more, after lines listed again.
    private let again: MTLBuffer
    /// Set while the list couldn't be grown or the tiles couldn't be made, so the caller draws
    /// the lines as lines; for the status line.
    private(set) var problem: String?
    /// Makes the growth of the list fail, for a test of the lines drawn singly instead.
    var failsToGrow = false
    private var reportedOverflow = false
    private var counts: MTLBuffer?
    /// Where each tile's list starts, by the last frame's counts, and where in the next frame.
    private var starts: MTLBuffer?
    private var next: MTLBuffer?
    /// What the raster leaves of the lines a frame drew: every one, or a half (`LineTurns`).
    struct Drawn {
        /// Whether each tile of the slow trails holds nothing, so the raster and the last pass
        /// skip it (ADR 0530); for the particles whether the tile holds nothing,
        /// and nothing around it (`darkTile`). 0, not known to be bare, until the raster has seen
        /// the tile, so trails cleared or made anew, all 0, leave it right.
        fileprivate(set) var bare: MTLBuffer
        /// The particles' lines, for the last pass; nil for the trails.
        fileprivate(set) var scene: MTLTexture?
        /// The particles' figures a block of `LookAround.side` pixels a side, and around each,
        /// for the last pass (`LookAround`); nil for the trails.
        fileprivate var blocks: MTLTexture?
        fileprivate(set) var around: MTLTexture?
        /// The step a half was drawn in (`LineTurns.steps`), -1 for the whole flock, and whether
        /// `bare` has been zeroed.
        fileprivate var step = -1
        fileprivate var isCleared = false
    }
    /// The whole flock's lines or its first half's, and its second's, made when first drawn.
    private var halves: [Drawn] = []
    /// Which of `halves` the last frame drew, and whether the last pass adds the other.
    private var current = 0
    private(set) var isHalf = false
    private var drawn: Drawn? { halves.indices.contains(current) ? halves[current] : nil }
    var bare: MTLBuffer? { drawn?.bare }
    var scene: MTLTexture? { drawn?.scene }
    var around: MTLTexture? { drawn?.around }
    /// The other half as the frame before drew it, which the last pass adds; nil for none.
    var held: Drawn? { isHalf ? halves[1 - current] : nil }
    /// The lists made at a size of their own, and which of them `starts` gives room in: none of a
    /// new one's, which may be shorter.
    private var lists = 0
    private var listed = -1
    /// Whether the list holds the trails' lines of the frame before, a first turn's, for the tiles
    /// that rested in it (`TrailTurns`).
    private var holdsTurn = false
    /// Whether the counts may be other than 0 before the next lines are listed.
    private var leavesCounts = true
    /// False reads and writes every tile of the trails in every plane, for a test to hold the
    /// skip to.
    var skipsBare = true
    private var size = (width: 0, height: 0)

    /// The compute pipelines for one `Kind`, the last the particles' alone, cached per device
    /// in `FlockPipelines`. Metal compute pipeline states are immutable once created.
    struct Pipelines: @unchecked Sendable {
        let line: MTLComputePipelineState
        let carried: MTLComputePipelineState?
        let timed: MTLComputePipelineState?
        let scan: MTLComputePipelineState
        let raster: MTLComputePipelineState
        let spots: MTLComputePipelineState?
        let packed: MTLComputePipelineState?
        let packedLines: MTLComputePipelineState?
        let around: MTLComputePipelineState?

        init(device: MTLDevice, library: MTLLibrary, kind: Kind) throws {
            func pipeline(_ name: String) throws -> MTLComputePipelineState {
                try device.makeComputePipelineState(
                    function: FlockRenderer.function(name, in: library))
            }
            line = try pipeline(kind == .particles ? "tileLines" : "trailLines")
            carried = kind == .particles ? try pipeline("tileLinesCarried") : nil
            timed = kind == .particles ? try pipeline("tileLinesTimed") : nil
            scan = try pipeline("tileScan")
            raster = try pipeline(kind == .particles ? "tileRaster" : "trailRaster")
            spots = kind == .particles ? try pipeline("tileSpots") : nil
            packed = kind == .particles ? try pipeline("tilePackedSpots") : nil
            packedLines = kind == .particles ? try pipeline("tilePackedLines") : nil
            around = kind == .particles ? try pipeline("lookAround") : nil
        }
    }

    /// The particles' bin, raster and look around from a library with the HDR accents' code
    /// (99t6), made by `FlockAccentPipelines`; the trails carry no accents. Metal compute
    /// pipeline states are immutable once created.
    struct Accented: @unchecked Sendable {
        let line: MTLComputePipelineState
        let carried: MTLComputePipelineState
        let timed: MTLComputePipelineState
        let raster: MTLComputePipelineState
        let spots: MTLComputePipelineState
        let packed: MTLComputePipelineState
        let packedLines: MTLComputePipelineState
        let around: MTLComputePipelineState

        init(device: MTLDevice, library: MTLLibrary) throws {
            line = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileLines", in: library))
            carried = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileLinesCarried", in: library))
            timed = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileLinesTimed", in: library))
            raster = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileRaster", in: library))
            spots = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileSpots", in: library))
            packed = try device.makeComputePipelineState(
                function: FlockRenderer.function("tilePackedSpots", in: library))
            packedLines = try device.makeComputePipelineState(
                function: FlockRenderer.function("tilePackedLines", in: library))
            around = try device.makeComputePipelineState(
                function: FlockRenderer.function("lookAround", in: library))
        }
    }

    /// Tiles for `kind`'s lines, at most one a particle of `particles`.
    convenience init(device: MTLDevice, library: MTLLibrary, particles: Int, kind: Kind) throws {
        let pipelines = try Pipelines(device: device, library: library, kind: kind)
        try self.init(device: device, pipelines: pipelines, particles: particles, kind: kind)
    }

    /// Tiles for `kind`'s lines using precompiled `pipelines`.
    init(device: MTLDevice, pipelines: Pipelines, particles: Int, kind: Kind) throws {
        self.device = device
        self.kind = kind
        linePipeline = pipelines.line
        carriedPipeline = pipelines.carried
        timedPipeline = pipelines.timed
        scanPipeline = pipelines.scan
        rasterPipeline = pipelines.raster
        spotsPipeline = pipelines.spots
        packedPipeline = pipelines.packed
        packedLinesPipeline = pipelines.packedLines
        aroundPipeline = pipelines.around
        guard let total = Self.total(device),
            let again = device.makeBuffer(length: 36, options: .storageModePrivate),
            let spilled = device.makeBuffer(
                length: Self.mostSpilled * Self.spilledBytes, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.") }
        (self.total, self.again, self.spilled) = (total, again, spilled)
        self.particles = particles
        list = try Self.list(device, entries: particles * Self.entriesALine(kind))
    }

    private static func total(_ device: MTLDevice) -> MTLBuffer? {
        let made = device.makeBuffer(length: 8, options: .storageModeShared)
        made?.contents().storeBytes(of: 0, as: UInt64.self)
        return made
    }

    /// Room for `entries`, and past them for a tile's: where the scan gives the tiles new room, the
    /// tiles drawn beside it may read a start of the one and a count of the other.
    private static func list(_ device: MTLDevice, entries: Int) throws -> MTLBuffer {
        guard
            let list = device.makeBuffer(
                length: (entries + mostPackedLines) * entryBytes, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.") }
        return list
    }

    /// Makes the buffers again for `particles`, for a change of the count.
    func rebuild(particles: Int) throws {
        list = try Self.list(device, entries: particles * Self.entriesALine(kind))
        lists += 1
        holdsTurn = false
        self.particles = particles
        wanted = 0
        problem = nil
        reportedOverflow = false
        total.contents().storeBytes(of: 0, as: UInt64.self)
    }

    /// The entries the list holds.
    var capacity: Int { list.length / Self.entryBytes - Self.mostPackedLines }
    /// The spilled entries a frame draws: an eighth of a short list's.
    private var spillRoom: Int { min(Self.mostSpilled, capacity / 8) }
    /// The entries the last finished frame wanted in the list.
    var lastListed: Int { Int(total.contents().load(as: UInt32.self)) }

    /// Makes the list `entries` long, for a test of an over-full frame.
    func resizeList(entries: Int) throws {
        list = try Self.list(device, entries: entries)
        lists += 1
        holdsTurn = false
        wanted = 0
    }

    /// Grows the list when the last finished frame wanted more entries than it holds, noting
    /// it once; false while the list it needs can't be made, when the lines are drawn as lines.
    private func growList() -> Bool {
        let listed = Int(total.contents().load(fromByteOffset: 4, as: UInt32.self))
        if listed > capacity {
            let most = particles * Self.mostEntriesALine
            let target = min(
                max(
                    Int(Double(listed) * Self.headroom), Int(Double(capacity) * Self.minimumGrowth)),
                most)
            if target > capacity {
                if !reportedOverflow {
                    reportedOverflow = true
                    logger.notice(
                        "\(String(describing: self.kind), privacy: .public) tiles: \(listed) entries wanted, \(self.capacity) held; growing to \(target)"
                    )
                }
                wanted = target
            } else if !reportedOverflow {
                reportedOverflow = true
                logger.notice(
                    "\(String(describing: self.kind), privacy: .public) tiles: \(listed) entries wanted, the most held is \(self.capacity); thinning evenly"
                )
            }
        }
        guard wanted > capacity else {
            problem = nil
            return true
        }
        guard !failsToGrow,
            // Its failure is noted below, and the lines are drawn as lines.
            let grown = try? Self.list(device, entries: wanted)
        else {
            if problem == nil {
                logger.error("the lines' tiles couldn't grow to \(self.wanted) entries")
            }
            problem = "line tiles couldn't grow: lines drawn singly"
            return false
        }
        list = grown
        problem = nil
        return true
    }

    /// Encodes a stage of the tiles, named, by its body on a command buffer: `FlockPerfTests`
    /// gives each stage a command buffer of its own to time it (ADR 0251).
    typealias Stage = (String, (MTLCommandBuffer) -> Void) -> Void

    /// Encodes `count` lines of the particles, with `uniforms`, for a `width` by `height`
    /// scene: the particles' into `scene`, made when the size changes, which stays in `scene`,
    /// those whose identity is under `range`'s first as sprites of the radius whose float bits
    /// are its second; the trails', the trailing share from `range`'s first particle, into
    /// `trails`. The kernels share one encoder on `commands`, or with `stages` each goes through
    /// it, named "bin", "scan", "again" and "raster", with "redo" for the packed tiles once more and
    /// "full" for those too full to be packed, and for the particles "around" (`LookAround`).
    /// With `accented`, the particles' bin and raster carry the HDR accents into the scene's alpha. `turn` says which of the trails' tiles the frame takes (`TrailTurns`), 0
    /// for all: the first lists the lines of both turns, and the second adds them up. `half` which
    /// of the particles' lines and in which `step` (`LineTurns`), and `carry` what they move on their
    /// way. False when the GPU couldn't
    /// make what it needs.
    func encode(
        on commands: MTLCommandBuffer, uniforms: inout FlockUniforms,
        particles: (
            positions: MTLBuffer, velocities: MTLBuffer, previous: MTLBuffer, lights: MTLBuffer
        ), slots: MTLBuffer, identities: MTLBuffer, count: Int, width: Int, height: Int,
        range: SIMD2<UInt32> = .zero, trails: MTLBuffer? = nil, turn: UInt32 = 0,
        accented: Accented? = nil, carry: Carry? = nil, half: UInt32 = 0, step: Int = 0,
        stages: Stage? = nil
    ) -> Bool {
        // `trailRaster` reads and writes every pixel of every tile: a shorter buffer is
        // written past, into whatever memory lies beyond it.
        if let trails {
            let wanted = FlockRenderer.trailLength(width: width, height: height)
            precondition(
                trails.length >= wanted, "trails of \(trails.length) bytes, \(wanted) wanted")
        }
        guard prepare(width: width, height: height, half: half), let counts, var starts, let next,
            let drawn
        else { return false }
        let (bare, scene, blocks, around) = (drawn.bare, drawn.scene, drawn.blocks, drawn.around)
        halves[current].step = half == 0 ? -1 : step
        // The second turn's tiles have the last frame's list, unless another display's took its
        // place. A frame whose lines overflowed the list drew a share of each tile's, evenly; the
        // list is grown to hold the next.
        let hasList = turn == 2 && holdsTurn
        guard hasList || growList() else { return false }
        if hasList { starts = next }
        let side = Self.tileSide
        let tiles = MTLSize(
            width: (width + side - 1) / side, height: (height + side - 1) / side, depth: 1)
        var tileCount = UInt32(tiles.width * tiles.height)
        var capacity = UInt32(self.capacity)
        var spillRoom = UInt32(self.spillRoom)
        var lineCount = UInt32(count)
        var (range, turn, half) = (range, turn, half)
        // The trails' raster starts the count of each tile it takes over.
        let keepsCounts = kind == .trails && !leavesCounts && listed == lists
        holdsTurn = turn == 1
        leavesCounts = turn != 0 && !hasList
        var lineUniforms = uniforms
        // Every other block, the first half's one more of an odd number.
        let inBlocks = (count + HalfSteer.block - 1) / HalfSteer.block
        let lines =
            carry.map { $0.half > 0 } == true ? (inBlocks + 1) / 2 * HalfSteer.block : count
        let perLine = MTLSize(
            width: (lines + Self.tileThreads - 1) / Self.tileThreads, height: 1, depth: 1)
        // Close sprites as spots (ADR 0565).
        let spots = accented?.spots ?? spotsPipeline
        let isSpots =
            range.x > 0 && count >= leastSpots && spots != nil
            && Float(bitPattern: range.y) == Self.spotRadius
        var longStreak = isSpots ? longStreak : 0
        // Every kernel's arguments; the scan's own go past the indices the others read.
        func bind(_ encoder: MTLComputeCommandEncoder) {
            encoder.setBuffer(particles.positions, offset: 0, index: 0)
            encoder.setBuffer(particles.velocities, offset: 0, index: 1)
            encoder.setBytes(&lineUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setBytes(&range, length: MemoryLayout<SIMD2<UInt32>>.size, index: 3)
            encoder.setBuffer(particles.previous, offset: 0, index: 4)
            encoder.setBuffer(particles.lights, offset: 0, index: 5)
            encoder.setBuffer(spilled, offset: 0, index: 6)
            encoder.setBuffer(counts, offset: 0, index: 7)
            encoder.setBuffer(list, offset: 0, index: 8)
            encoder.setBytes(&spillRoom, length: 4, index: 9)
            encoder.setBuffer(starts, offset: 0, index: 10)
            encoder.setBytes(&tileCount, length: 4, index: 11)
            encoder.setBytes(&capacity, length: 4, index: 12)
            encoder.setBytes(&lineCount, length: 4, index: 13)
            encoder.setBuffer(trails, offset: 0, index: 14)
            encoder.setBuffer(again, offset: 0, index: 16)
            encoder.setBuffer(total, offset: 0, index: Self.totalIndex)
            encoder.setBuffer(next, offset: 0, index: Self.nextIndex)
            encoder.setBytes(&turn, length: 4, index: Self.turnIndex)
            encoder.setBuffer(bare, offset: 0, index: Self.bareIndex)
            encoder.setBuffer(slots, offset: 0, index: ParticleSort.slotsIndex)
            encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
            encoder.setBytes(&longStreak, length: 4, index: Self.longStreakIndex)
            encoder.setBytes(&half, length: 4, index: LineTurns.index)
            encoder.setTexture(scene, index: 0)
            encoder.setTexture(blocks, index: 1)
            encoder.setTexture(around, index: 2)
        }
        func zeroCounts(_ commands: MTLCommandBuffer) -> Bool {
            let clears = listed != lists || !skipsBare || !drawn.isCleared
            if keepsCounts && !clears { return true }
            guard let blit = commands.makeBlitCommandEncoder() else { return false }
            if !keepsCounts {
                blit.fill(buffer: counts, range: 0..<counts.length, value: 0)
            }
            if listed != lists { blit.fill(buffer: starts, range: 0..<starts.length, value: 0) }
            if clears { blit.fill(buffer: bare, range: 0..<bare.length, value: 0) }
            halves[current].isCleared = true
            listed = lists
            blit.endEncoding()
            return true
        }
        precondition(accented == nil || kind == .particles, "accents asked of the trails")
        let raster = (isSpots ? spots : nil) ?? accented?.raster ?? rasterPipeline
        let line =
            carry == nil || kind == .trails
            ? accented?.line ?? linePipeline
            : carry?.timed == nil
                ? accented?.carried ?? carriedPipeline ?? linePipeline
                : accented?.timed ?? timedPipeline ?? linePipeline
        var kernels: [(name: String, pipeline: MTLComputePipelineState, groups: MTLSize)] = [
            (
                "bin", line,
                count > 0 ? perLine : MTLSize(width: 0, height: 1, depth: 1)
            ),
            ("scan", scanPipeline, MTLSize(width: 1, height: 1, depth: 1)),
        ]
        // The tiles drawn packed don't wait for the scan, whose one threadgroup would leave the rest
        // of the GPU idle: it changes what they read only where the lines are listed again, and
        // then they are drawn again (ADR 0590).
        let packed =
            isSpots && range.x >= lineCount
            ? accented?.packed ?? packedPipeline
            : range.x == 0 ? accented?.packedLines ?? packedLinesPipeline : nil
        if let packed {
            kernels += [
                ("raster", packed, tiles), ("again", line, perLine), ("redo", packed, tiles),
                ("full", raster, tiles),
            ]
        } else {
            kernels += [("again", line, perLine), ("raster", raster, tiles)]
        }
        if hasList { kernels.removeAll { $0.name != "raster" } }
        if let aroundPipeline = accented?.around ?? aroundPipeline {
            kernels.append(("around", aroundPipeline, tiles))
        }
        func run(
            _ kernel: (name: String, pipeline: MTLComputePipelineState, groups: MTLSize),
            on encoder: MTLComputeCommandEncoder
        ) {
            guard kernel.groups.width > 0 else { return }
            encoder.setComputePipelineState(kernel.pipeline)
            let threads = kernel.name == "scan" ? Self.scanThreads : Self.tileThreads
            if ["bin", "again"].contains(kernel.name) {
                if let carry {
                    carry.bind(encoder, again: kernel.name == "again")
                } else {
                    // The trails' kernel asks which parts the step carried on: none.
                    var whole = uniforms
                    whole.dense.w = 0
                    encoder.setBytes(
                        &whole, length: MemoryLayout<FlockUniforms>.stride,
                        index: CarriedFlock.steeredIndex)
                    var behind = CarriedFlock.Behind.lanes(nil)
                    encoder.setBytes(
                        &behind, length: MemoryLayout<SIMD2<Float>>.size,
                        index: CarriedFlock.behindIndex.lines)
                }
            }
            if let offset = ["again": 0, "full": 12, "redo": 24][kernel.name] {
                encoder.dispatchThreadgroups(
                    indirectBuffer: again, indirectBufferOffset: offset,
                    threadsPerThreadgroup: MTLSize(width: threads, height: 1, depth: 1))
                return
            }
            if kernel.name == "around" {
                let blocks = side / LookAround.step(height: height)
                encoder.dispatchThreadgroups(
                    kernel.groups,
                    threadsPerThreadgroup: MTLSize(width: blocks, height: blocks, depth: 1))
                return
            }
            encoder.dispatchThreadgroups(
                kernel.groups, threadsPerThreadgroup: MTLSize(width: threads, height: 1, depth: 1))
        }
        // The room the scan gave is the next list's.
        defer { if !hasList { (self.starts, self.next) = (next, starts) } }
        guard let stages else {
            guard hasList || zeroCounts(commands),
                let encoder = commands.makeComputeCommandEncoder(dispatchType: .concurrent)
            else { return false }
            bind(encoder)
            for kernel in kernels {
                run(kernel, on: encoder)
                // The tiles too full to be packed are others than the packed.
                if packed == nil || !["scan", "redo"].contains(kernel.name) {
                    encoder.memoryBarrier(scope: [.buffers, .textures])
                }
            }
            encoder.endEncoding()
            return true
        }
        var encoded = true
        for kernel in kernels {
            stages(kernel.name) { own in
                guard kernel.name != "bin" || zeroCounts(own),
                    let encoder = own.makeComputeCommandEncoder()
                else {
                    encoded = false
                    return
                }
                bind(encoder)
                run(kernel, on: encoder)
                encoder.endEncoding()
            }
        }
        return encoded
    }

    /// What is made for one size of scene, for a display besides the one the tiles were made for
    /// (ADR 0533): the list and the spill hold a view's only until the next is drawn.
    struct Sized {
        fileprivate var size = (width: 0, height: 0)
        fileprivate var counts: MTLBuffer?
        fileprivate var starts: MTLBuffer?
        fileprivate var next: MTLBuffer?
        fileprivate var halves: [Drawn] = []
        fileprivate var current = 0
        fileprivate var isHalf = false
        fileprivate var listed = -1
        fileprivate var leavesCounts = true
        fileprivate var total: MTLBuffer?
    }

    /// Puts `sized` in the place of what the tiles hold, and that in `sized`.
    func exchange(_ sized: inout Sized) {
        guard let total = sized.total ?? Self.total(device) else { return }
        sized.total = self.total
        self.total = total
        swap(&size, &sized.size)
        swap(&counts, &sized.counts)
        swap(&starts, &sized.starts)
        swap(&next, &sized.next)
        swap(&halves, &sized.halves)
        swap(&current, &sized.current)
        swap(&isHalf, &sized.isHalf)
        swap(&listed, &sized.listed)
        swap(&leavesCounts, &sized.leavesCounts)
        holdsTurn = false
    }

    /// How many tiles cover a `width` by `height` scene.
    static func tiles(width: Int, height: Int) -> Int {
        ((width + tileSide - 1) / tileSide) * ((height + tileSide - 1) / tileSide)
    }

    /// Whether the half that isn't `half` was drawn in the step before `step`, at this size.
    func holdsOther(than half: UInt32, step: Int, width: Int, height: Int) -> Bool {
        let other = half == 1 ? 1 : 0
        return size == (width, height) && halves.count == 2 && halves[other].step == step - 1
    }

    /// The tiles' counts for a `width` by `height` scene, and what the raster leaves of `half`,
    /// made again only when the size changes; false when the GPU couldn't make them.
    private func prepare(width: Int, height: Int, half: UInt32) -> Bool {
        if size != (width, height) {
            let tiles = Self.tiles(width: width, height: height)
            counts = device.makeBuffer(length: (tiles + 2) * 4, options: .storageModePrivate)
            starts = device.makeBuffer(length: (tiles + 1) * 4, options: .storageModePrivate)
            next = device.makeBuffer(length: (tiles + 1) * 4, options: .storageModePrivate)
            (halves, current, isHalf) = ([], 0, false)
            (holdsTurn, leavesCounts) = (false, true)
            listed = -1
            guard counts != nil, starts != nil, next != nil else { return false }
            size = (width, height)
        }
        while halves.count < (half == 0 ? 1 : 2) {
            guard let made = makeDrawn(width: width, height: height) else {
                size = (0, 0)
                return false
            }
            halves.append(made)
        }
        (current, isHalf) = (half == 2 ? 1 : 0, half != 0)
        return true
    }

    private func makeDrawn(width: Int, height: Int) -> Drawn? {
        let tiles = Self.tiles(width: width, height: height)
        guard let bare = device.makeBuffer(length: tiles * 4, options: .storageModePrivate)
        else { return nil }
        var made = Drawn(bare: bare)
        guard kind == .particles else { return made }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FlockRenderer.pixelFormat, width: width, height: height,
            mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.shaderWrite, .shaderRead]
        made.scene = device.makeTexture(descriptor: descriptor)
        descriptor.pixelFormat = .rg16Float
        descriptor.width = (width + LookAround.side - 1) / LookAround.side
        descriptor.height = (height + LookAround.side - 1) / LookAround.side
        made.blocks = device.makeTexture(descriptor: descriptor)
        (descriptor.width, descriptor.height) = LookAround.size(width: width, height: height)
        made.around = device.makeTexture(descriptor: descriptor)
        return made.scene != nil && made.blocks != nil && made.around != nil ? made : nil
    }
}
