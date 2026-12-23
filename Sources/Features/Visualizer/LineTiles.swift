import Log
import Metal

private let logger = moduleLogger()

/// Lines drawn in compute, tile by tile, on Apple GPUs (ADR 0251): worked out once a line,
/// listed in the scene's tiles, and added up a tile at a time in threadgroup memory. The
/// particles' lines go into `scene`, which the last pass reads in place of the drawn lines;
/// the slow trails' segments into the trails' counts, faded and added to in place.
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
    /// 0251); an entry keeps its line's index in `lineIndexBits` bits, the chunk's above.
    static let spriteChunk = 8
    static let lineIndexBits = 24
    /// The threads of the one threadgroup that scans the tiles' counts.
    static let scanThreads = 256
    /// A line as the shaders' `TileLine` holds it: two float2 ends and a half4 light.
    static let lineBytes = 24
    /// The buffer index the shaders read the trails' bare tiles at.
    static let bareIndex = 18
    /// The list's room, in entries a line, when made: a streak up to 48 pixels long crosses
    /// up to 16 tiles and a fast flock's average is 3 to 6; a slow trail's segment is short.
    /// `mostEntriesALine` bounds the memory a growing list may take; past it an over-full
    /// frame thins evenly across the tiles instead.
    static func entriesALine(_ kind: Kind) -> Int { kind == .particles ? 8 : 4 }
    static let mostEntriesALine = 16
    /// How much more than a frame's whole the list is grown to once a frame's lines overflow
    /// it, at least `minimumGrowth` times its size.
    static let headroom = 1.25
    static let minimumGrowth = 1.5

    private let device: MTLDevice
    private let kind: Kind
    private let linePipeline: MTLComputePipelineState
    private let scanPipeline: MTLComputePipelineState
    private let scatterPipeline: MTLComputePipelineState
    private let rasterPipeline: MTLComputePipelineState
    private let aroundPipeline: MTLComputePipelineState?
    private var lines: MTLBuffer
    private var list: MTLBuffer
    private var particles: Int
    /// The entries the list has to be grown to, when the GPU's last total didn't fit it.
    private var wanted = 0
    /// The lines wanted in the lists at the last frame the GPU finished, which the list is
    /// grown to hold.
    private var total: MTLBuffer
    /// The trails' list's threadgroups, which the scan writes for the lines the bin packed.
    private let packed: MTLBuffer
    /// Set while the list couldn't be grown or the tiles couldn't be made, so the caller draws
    /// the lines as lines; for the status line.
    private(set) var problem: String?
    /// Makes the growth of the list fail, for a test of the lines drawn singly instead.
    var failsToGrow = false
    private var reportedOverflow = false
    private var counts: MTLBuffer?
    private var starts: MTLBuffer?
    /// The planes each tile of the slow trails holds nothing in, a bit each, so the raster and
    /// the last pass skip them (ADR 0530); nil for the particles. 0, not known to be bare, until
    /// the raster has seen the tile, so trails cleared or made anew, all 0, leave it right.
    private(set) var bare: MTLBuffer?
    private var bareIsNew = false
    /// False reads and writes every tile of the trails in every plane, for a test to hold the
    /// skip to.
    var skipsBare = true
    private var size = (width: 0, height: 0)
    /// The particles' lines, for the last pass; nil for the trails.
    private(set) var scene: MTLTexture?
    /// The particles' figures a block of `LookAround.side` pixels a side, and around each, for
    /// the last pass (`LookAround`); nil for the trails.
    private var blocks: MTLTexture?
    private(set) var around: MTLTexture?

    /// The compute pipelines for one `Kind`, the last the particles' alone, cached per device
    /// in `FlockPipelines`. Metal compute pipeline states are immutable once created.
    struct Pipelines: @unchecked Sendable {
        let line: MTLComputePipelineState
        let scan: MTLComputePipelineState
        let scatter: MTLComputePipelineState
        let raster: MTLComputePipelineState
        let around: MTLComputePipelineState?

        init(device: MTLDevice, library: MTLLibrary, kind: Kind) throws {
            func pipeline(_ name: String) throws -> MTLComputePipelineState {
                try device.makeComputePipelineState(
                    function: FlockRenderer.function(name, in: library))
            }
            line = try pipeline(kind == .particles ? "tileLines" : "trailLines")
            scan = try pipeline("tileScan")
            scatter = try pipeline("tileScatter")
            raster = try pipeline(kind == .particles ? "tileRaster" : "trailRaster")
            around = kind == .particles ? try pipeline("lookAround") : nil
        }
    }

    /// The particles' bin, raster and look around from a library with the HDR accents' code
    /// (99t6), made by `FlockAccentPipelines`; the trails carry no accents. Metal compute
    /// pipeline states are immutable once created.
    struct Accented: @unchecked Sendable {
        let line: MTLComputePipelineState
        let raster: MTLComputePipelineState
        let around: MTLComputePipelineState

        init(device: MTLDevice, library: MTLLibrary) throws {
            line = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileLines", in: library))
            raster = try device.makeComputePipelineState(
                function: FlockRenderer.function("tileRaster", in: library))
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
        scanPipeline = pipelines.scan
        scatterPipeline = pipelines.scatter
        rasterPipeline = pipelines.raster
        aroundPipeline = pipelines.around
        guard let total = device.makeBuffer(length: 4, options: .storageModeShared) else {
            throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.")
        }
        total.contents().storeBytes(of: 0, as: UInt32.self)
        self.total = total
        guard let packed = device.makeBuffer(length: 12, options: .storageModePrivate) else {
            throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.")
        }
        self.packed = packed
        self.particles = particles
        (lines, list) = try Self.buffers(device, particles, entriesALine: Self.entriesALine(kind))
    }

    private static func buffers(_ device: MTLDevice, _ particles: Int, entriesALine: Int) throws
        -> (MTLBuffer, MTLBuffer)
    {
        guard
            let lines = device.makeBuffer(
                length: particles * lineBytes, options: .storageModePrivate),
            let list = device.makeBuffer(
                length: particles * entriesALine * 4, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.") }
        return (lines, list)
    }

    /// Makes the buffers again for `particles`, for a change of the count.
    func rebuild(particles: Int) throws {
        (lines, list) = try Self.buffers(device, particles, entriesALine: Self.entriesALine(kind))
        self.particles = particles
        wanted = 0
        problem = nil
        reportedOverflow = false
        total.contents().storeBytes(of: 0, as: UInt32.self)
    }

    /// The entries the list holds.
    var capacity: Int { list.length / 4 }
    /// The entries the last finished frame wanted in the list.
    var lastListed: Int { Int(total.contents().load(as: UInt32.self)) }

    /// Makes the list `entries` long, for a test of an over-full frame.
    func resizeList(entries: Int) throws {
        guard let made = device.makeBuffer(length: entries * 4, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.") }
        list = made
        wanted = 0
    }

    /// Grows the list when the last finished frame wanted more entries than it holds, noting
    /// it once; false while the list it needs can't be made, when the lines are drawn as lines.
    private func growList() -> Bool {
        let listed = Int(total.contents().load(as: UInt32.self))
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
            let grown = device.makeBuffer(length: wanted * 4, options: .storageModePrivate)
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
    /// it, named "bin", "scan", "list" and "raster", and for the particles "around"
    /// (`LookAround`). With `accented`, the particles' bin and raster carry the HDR accents into
    /// the scene's alpha. False when the GPU couldn't make what it needs.
    func encode(
        on commands: MTLCommandBuffer, uniforms: inout FlockUniforms,
        particles: (
            positions: MTLBuffer, velocities: MTLBuffer, previous: MTLBuffer, lights: MTLBuffer
        ), slots: MTLBuffer, identities: MTLBuffer, count: Int, width: Int, height: Int,
        range: SIMD2<UInt32> = .zero, trails: MTLBuffer? = nil, accented: Accented? = nil,
        stages: Stage? = nil
    ) -> Bool {
        // `trailRaster` reads and writes every plane of every pixel: a shorter buffer is
        // written past, into whatever memory lies beyond it.
        if let trails {
            let wanted = FlockRenderer.trailPlanes * width * height * MemoryLayout<UInt32>.size
            precondition(
                trails.length >= wanted, "trails of \(trails.length) bytes, \(wanted) wanted")
        }
        precondition(count < 1 << Self.lineIndexBits, "\(count) lines, past a list entry's index")
        guard prepare(width: width, height: height), let counts, let starts else { return false }
        // A frame whose lines overflowed the list drew a share of each tile's, evenly; the
        // list is grown to hold the next.
        guard growList() else { return false }
        let side = Self.tileSide
        let tiles = MTLSize(
            width: (width + side - 1) / side, height: (height + side - 1) / side, depth: 1)
        var tileCount = UInt32(tiles.width * tiles.height)
        var capacity = UInt32(list.length / 4)
        var lineCount = UInt32(count)
        var range = range
        var lineUniforms = uniforms
        let perLine = MTLSize(
            width: (count + Self.tileThreads - 1) / Self.tileThreads, height: 1, depth: 1)
        // Every kernel's arguments; the scan's own go past the indices the others read.
        func bind(_ encoder: MTLComputeCommandEncoder) {
            encoder.setBuffer(particles.positions, offset: 0, index: 0)
            encoder.setBuffer(particles.velocities, offset: 0, index: 1)
            encoder.setBytes(&lineUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setBytes(&range, length: MemoryLayout<SIMD2<UInt32>>.size, index: 3)
            encoder.setBuffer(particles.previous, offset: 0, index: 4)
            encoder.setBuffer(particles.lights, offset: 0, index: 5)
            encoder.setBuffer(lines, offset: 0, index: 6)
            encoder.setBuffer(counts, offset: 0, index: 7)
            encoder.setBuffer(list, offset: 0, index: 8)
            encoder.setBytes(&capacity, length: 4, index: 9)
            encoder.setBuffer(starts, offset: 0, index: 10)
            encoder.setBytes(&tileCount, length: 4, index: 11)
            encoder.setBuffer(total, offset: 0, index: 12)
            encoder.setBytes(&lineCount, length: 4, index: 13)
            encoder.setBuffer(trails, offset: 0, index: 14)
            encoder.setBuffer(packed, offset: 0, index: 16)
            encoder.setBuffer(bare, offset: 0, index: Self.bareIndex)
            encoder.setBuffer(slots, offset: 0, index: ParticleSort.slotsIndex)
            encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
            encoder.setTexture(scene, index: 0)
            encoder.setTexture(blocks, index: 1)
            encoder.setTexture(around, index: 2)
        }
        func zeroCounts(_ commands: MTLCommandBuffer) -> Bool {
            guard let blit = commands.makeBlitCommandEncoder() else { return false }
            blit.fill(buffer: counts, range: 0..<(Int(tileCount) + 1) * 4, value: 0)
            if bareIsNew || !skipsBare, let bare {
                blit.fill(buffer: bare, range: 0..<bare.length, value: 0)
            }
            bareIsNew = false
            blit.endEncoding()
            return true
        }
        precondition(accented == nil || kind == .particles, "accents asked of the trails")
        var kernels: [(name: String, pipeline: MTLComputePipelineState, groups: MTLSize)] = [
            (
                "bin", accented?.line ?? linePipeline,
                count > 0 ? perLine : MTLSize(width: 0, height: 1, depth: 1)
            ),
            ("scan", scanPipeline, MTLSize(width: 1, height: 1, depth: 1)),
            ("list", scatterPipeline, count > 0 ? perLine : MTLSize(width: 0, height: 1, depth: 1)),
            ("raster", accented?.raster ?? rasterPipeline, tiles),
        ]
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
            if kind == .trails && kernel.name == "list" {
                // Only the lines the bin packed, as many as it counted past the tiles'.
                encoder.setBuffer(counts, offset: Int(tileCount) * 4, index: 13)
                encoder.dispatchThreadgroups(
                    indirectBuffer: packed, indirectBufferOffset: 0,
                    threadsPerThreadgroup: MTLSize(width: threads, height: 1, depth: 1))
                encoder.setBytes(&lineCount, length: 4, index: 13)
                return
            }
            if kernel.name == "around" {
                let blocks = side / LookAround.side
                encoder.dispatchThreadgroups(
                    kernel.groups,
                    threadsPerThreadgroup: MTLSize(width: blocks, height: blocks, depth: 1))
                return
            }
            encoder.dispatchThreadgroups(
                kernel.groups, threadsPerThreadgroup: MTLSize(width: threads, height: 1, depth: 1))
        }
        guard let stages else {
            guard zeroCounts(commands), let encoder = commands.makeComputeCommandEncoder() else {
                return false
            }
            bind(encoder)
            for kernel in kernels { run(kernel, on: encoder) }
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
    /// (ADR 0533): the lines and the list hold a view's only until the next is drawn.
    struct Sized {
        fileprivate var size = (width: 0, height: 0)
        fileprivate var counts: MTLBuffer?
        fileprivate var starts: MTLBuffer?
        fileprivate var scene: MTLTexture?
        fileprivate var blocks: MTLTexture?
        fileprivate var around: MTLTexture?
        fileprivate var bare: MTLBuffer?
        fileprivate var bareIsNew = false
        fileprivate var total: MTLBuffer?
    }

    /// Puts `sized` in the place of what the tiles hold, and that in `sized`.
    func exchange(_ sized: inout Sized) {
        let total = sized.total ?? device.makeBuffer(length: 4, options: .storageModeShared)
        guard let total else { return }
        if sized.total == nil { total.contents().storeBytes(of: 0, as: UInt32.self) }
        sized.total = self.total
        self.total = total
        swap(&size, &sized.size)
        swap(&counts, &sized.counts)
        swap(&starts, &sized.starts)
        swap(&scene, &sized.scene)
        swap(&blocks, &sized.blocks)
        swap(&around, &sized.around)
        swap(&bare, &sized.bare)
        swap(&bareIsNew, &sized.bareIsNew)
    }

    /// The tiles' counts for a `width` by `height` scene, and the particles' lines' scene,
    /// made again only when the size changes; false when the GPU couldn't make them.
    private func prepare(width: Int, height: Int) -> Bool {
        if size == (width, height) { return true }
        let side = Self.tileSide
        let tiles = ((width + side - 1) / side) * ((height + side - 1) / side)
        counts = device.makeBuffer(length: (tiles + 1) * 4, options: .storageModePrivate)
        starts = device.makeBuffer(length: (tiles + 1) * 4, options: .storageModePrivate)
        if kind == .particles {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: FlockRenderer.pixelFormat, width: width, height: height,
                mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.shaderWrite, .shaderRead]
            scene = device.makeTexture(descriptor: descriptor)
            descriptor.pixelFormat = .rg16Float
            descriptor.width = (width + LookAround.side - 1) / LookAround.side
            descriptor.height = (height + LookAround.side - 1) / LookAround.side
            blocks = device.makeTexture(descriptor: descriptor)
            around = device.makeTexture(descriptor: descriptor)
            guard scene != nil, blocks != nil, around != nil else { return false }
        }
        if kind == .trails {
            bare = device.makeBuffer(length: tiles * 4, options: .storageModePrivate)
            bareIsNew = true
            guard bare != nil else { return false }
        }
        guard counts != nil, starts != nil else { return false }
        size = (width, height)
        return true
    }
}
