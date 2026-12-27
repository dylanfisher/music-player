import Choreography
import Foundation
import Log
import Metal

private let logger = moduleLogger()

/// Compiled Metal shader library and pipeline states for `FlockRenderer`, cached per GPU device
/// so tests and repeated window opens do not recompile MSL and rebuild 25 pipeline states on
/// every `FlockRenderer` init. Metal libraries and pipeline states are immutable once created.
final class FlockPipelines: @unchecked Sendable {
    let library: MTLLibrary
    let compiledTiles: Bool
    let tileProblem: String?
    let drawPipeline: MTLRenderPipelineState
    let spritePipeline: MTLRenderPipelineState
    let fadePipeline: MTLRenderPipelineState
    let trailPipeline: MTLRenderPipelineState
    let tonePipeline: MTLRenderPipelineState
    /// The last pass over the tiles something lights alone.
    let tiledTonePipeline: TiledTone
    /// The last pass's light counted (`WhiteCount`).
    let whitesPipeline: MTLComputePipelineState
    /// The draw, sprite, tone and tile pipelines with the HDR accents' code (99t6), compiled
    /// the first time a frame has room for them; the ones above have none of it.
    let accents: FlockAccentPipelines
    /// The steer kernel without the shape library's code, for a frame with no shape up: the
    /// one the flock draws with first.
    let steerPipeline: MTLComputePipelineState
    /// Every steer kernel, that one among them, the others filling in as they compile
    /// (ADR 0284): `steer(for:)` picks.
    let steers: FlockSteerPipelines
    /// Those kernels without the code of a frame's idle features (ADR 0505).
    let leanSteers: FlockLeanSteers
    /// The passes after the steer that run in a frame as one kernel (ADR 0526).
    let afterSteer: KernelsOnAsk<AfterSteer>
    /// A hit's strikes without the code of the hits idle in them (ADR 0613).
    let strikes: KernelsOnAsk<StrikeIdle>
    /// The swimmers' step and the flocks' without the code idle in them (ADR 0505).
    let leanSteps: LeanSteps
    let gradientPipeline: MTLComputePipelineState
    /// `CellForces`' fields, before the steer.
    let cellForcesPipeline: MTLComputePipelineState
    let countPipeline: MTLComputePipelineState
    let seedPipeline: MTLComputePipelineState
    /// The kernels one effect alone needs, and which of them failed.
    let optional: FlockOptionalPipelines
    let sort: ParticleSort.Pipelines
    let splat: GridSplat.Pipelines
    let particleTiles: LineTiles.Pipelines?
    let trailTiles: LineTiles.Pipelines?

    /// One set of pipelines a device, by its registry ID, compiled with `make` by the first to
    /// ask, once a device: `built(_:)` on a queue of its own however many wait, `get(_:)` on the
    /// caller's thread. A cache is asked one way or the other. A compile that fails keeps
    /// nothing, so the next asks again.
    ///
    /// `lock` guards `byDevice`, the cache's only mutable state; `make` is immutable.
    final class Cache: @unchecked Sendable {
        private enum Entry {
            /// With the callers waiting on `built(_:)`.
            case building([CheckedContinuation<FlockPipelines, Error>])
            case built(FlockPipelines)
        }

        typealias Make = @Sendable (MTLDevice) throws -> FlockPipelines
        private let make: Make
        private let lock = NSLock()
        private var byDevice: [UInt64: Entry] = [:]

        init(make: @escaping Make) { self.make = make }

        /// The device's pipelines, compiled here if the cache has none. Two that compile at once
        /// both get the first one's.
        func get(_ device: MTLDevice) throws -> FlockPipelines {
            let key = device.registryID
            if case .built(let cached) = lock.withLock({ byDevice[key] }) { return cached }
            let made = try make(device)
            return lock.withLock {
                if case .built(let first) = byDevice[key] { return first }
                byDevice[key] = .built(made)
                return made
            }
        }

        /// The device's pipelines, compiled off the caller's thread if no one has.
        func built(_ device: MTLDevice) async throws -> FlockPipelines {
            let key = device.registryID
            return try await withCheckedThrowingContinuation { waiting in
                let now: FlockPipelines? = lock.withLock {
                    switch byDevice[key] {
                    case .built(let built): return built
                    case .building(let waiters):
                        byDevice[key] = .building(waiters + [waiting])
                        return nil
                    case nil:
                        byDevice[key] = .building([waiting])
                        start(device)
                        return nil
                    }
                }
                if let now { waiting.resume(returning: now) }
            }
        }

        /// How many callers wait on the device's compile, for the tests.
        func waiting(_ device: MTLDevice) -> Int {
            lock.withLock {
                guard case .building(let waiters) = byDevice[device.registryID] else { return 0 }
                return waiters.count
            }
        }

        /// Compiles on a queue of its own, off the caller's thread. Called with `lock` held.
        private func start(_ device: MTLDevice) {
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                let made = Result { try make(device) }
                let key = device.registryID
                let waiters: [CheckedContinuation<FlockPipelines, Error>] = lock.withLock {
                    guard case .building(let waiters) = byDevice[key] else {
                        preconditionFailure("the flock's pipelines compiled twice")
                    }
                    // A failure keeps nothing: its waiters get the error, and the next asks again.
                    switch made {
                    case .success(let built): byDevice[key] = .built(built)
                    case .failure: byDevice[key] = nil
                    }
                    return waiters
                }
                for waiter in waiters { waiter.resume(with: made) }
            }
        }
    }

    /// The window's sets, whose kernels compile alongside.
    private static let cache = Cache {
        try FlockPipelines(device: $0, steers: .alongside(FlockSteerPipelines.compiler))
    }
    /// The sets of tests and tools, whose frames wait for the kernel they ask for. Kept apart:
    /// with the window's, the kernel that stepped a frame, and so its last bits, would hang on
    /// how far the compiles were (ADR 0569).
    private static let waitingCache = Cache { try FlockPipelines(device: $0) }

    /// The same two for a wide canvas (ADR 0538), whose kernels a frame that isn't wide never has.
    private static let wideCache = Cache {
        try FlockPipelines(
            device: $0, steers: .alongside(FlockSteerPipelines.compiler), wide: true)
    }
    private static let waitingWideCache = Cache { try FlockPipelines(device: $0, wide: true) }

    /// `forDevice(_:)`'s and `built(for:)`'s for a wide canvas.
    static func wide(forDevice device: MTLDevice) throws -> FlockPipelines {
        try waitingWideCache.get(device)
    }
    static func wide(builtFor device: MTLDevice) async throws -> FlockPipelines {
        try await wideCache.built(device)
    }

    /// Returns the compiled pipelines for `device`, every steer kernel among them, compiling
    /// once per device registry ID, on the caller's thread: for tests and tools. The window
    /// takes `built(for:)`'s.
    static func forDevice(_ device: MTLDevice) throws -> FlockPipelines {
        try waitingCache.get(device)
    }

    /// The compiled pipelines for `device`, compiled on a queue if no one has, so the main
    /// actor never waits on the compiles (the 2015 MacBook Pro took 33 s for 58). They come
    /// with the plain steer kernel, and the others compile alongside (ADR 0284).
    static func built(for device: MTLDevice) async throws -> FlockPipelines {
        try await cache.built(device)
    }

    /// Logs a line-tile setup failure and returns the fallback status message.
    static func logTileFailure(_ error: Error) -> String {
        logger.error("the line tiles couldn't be made: \(error, privacy: .public)")
        return "line tiles couldn't be made: lines drawn singly"
    }

    /// How the steer kernels other than the plain one are compiled (ADR 0284).
    enum SteerStage {
        /// Before the init returns, one after another; one that fails throws.
        case now
        /// Alongside, by the `Compile` made for the device and the library, started once
        /// the init's own compiles are done.
        /// The compile takes the source the library came from, which the rebuilt forms'
        /// kernel compiles again with `rebuiltOptions`.
        case alongside(@Sendable (MTLDevice, MTLLibrary, String) -> FlockSteerPipelines.Compile)
    }

    /// Compiles the pipelines for `device`, the steer kernels as `stage` says; `forDevice`
    /// keeps one set a device. `optionalKernel` is asked for each optional kernel's pipeline first,
    /// so a test can fail one; nil from it builds the kernel. `afterSteer` compiles the passes
    /// after the steer in place of the stage's own way, for a test too. `wide` compiles the wide
    /// canvas's code in.
    init(
        device: MTLDevice, steers stage: SteerStage = .now, wide: Bool = false,
        optionalKernel: ((String) throws -> MTLComputePipelineState?)? = nil,
        afterSteer: KernelsOnAsk<AfterSteer>.Compile? = nil
    ) throws {
        // Worked out here: the first frame to read it, a strand's or a snare's, took 27 ms more.
        _ = SnarePartMask.pieceLevels
        let options = Self.compileOptions(accents: false)
        func written(_ source: String) -> String { wide ? WideCanvasShaders.wide(source) : source }
        let library: MTLLibrary
        var compiledTiles = false
        var tileProblem: String?
        do {
            // The tiles' kernels are compiled where they're drawn; if they fail, the rest
            // still draws the lines as lines.
            if device.supportsFamily(.apple1) {
                do {
                    library = try device.makeLibrary(
                        source: written(FlockShaders.tileSource), options: options)
                    compiledTiles = true
                } catch {
                    logger.error(
                        "the line tiles' shaders didn't compile: \(error, privacy: .public)")
                    tileProblem = "line tiles didn't compile: lines drawn singly"
                    library = try device.makeLibrary(
                        source: written(FlockShaders.source), options: options)
                }
            } else {
                library = try device.makeLibrary(
                    source: written(FlockShaders.source), options: options)
            }
        } catch {
            throw VisualizerError(
                description:
                    "The visualizer's shaders didn't compile:\n\(error.localizedDescription)")
        }
        self.library = library
        self.compiledTiles = compiledTiles

        func function(_ name: String) throws -> MTLFunction {
            try FlockRenderer.function(name, in: library)
        }
        func pipeline(_ vertex: String, _ fragment: String, blend: MTLBlendFactor?) throws
            -> MTLRenderPipelineState
        {
            try Self.pipeline(vertex, fragment, blend: blend, in: library, device: device)
        }

        (drawPipeline, spritePipeline, tonePipeline, tiledTonePipeline, whitesPipeline) =
            try Self.lit(
                in: library, device: device)
        fadePipeline = try Self.fade(in: library, device: device)
        trailPipeline = try pipeline("trailVertex", "trailFragment", blend: .one)
        let source = written(compiledTiles ? FlockShaders.tileSource : FlockShaders.source)
        var rebuiltLibrary: MTLLibrary?
        func steer(_ kernel: SteerKernel) throws -> MTLComputePipelineState {
            var from = library
            if kernel.variant == .rebuilt {
                let rebuilt =
                    try rebuiltLibrary
                    ?? device.makeLibrary(source: source, options: Self.rebuiltOptions())
                rebuiltLibrary = rebuilt
                from = rebuilt
            }
            return try device.makeComputePipelineState(
                descriptor: Self.steerDescriptor(
                    from.makeFunction(
                        name: Self.steerName, constantValues: Self.steerConstants(kernel)),
                    device), options: [], reflection: nil)
        }
        steerPipeline = try steer(SteerKernel(.plain))
        gradientPipeline = try device.makeComputePipelineState(
            function: try function("gradientField"))
        cellForcesPipeline = try device.makeComputePipelineState(
            function: try function("fillCellForces"))
        countPipeline = try device.makeComputePipelineState(
            function: try function("countOccupied"))
        seedPipeline = try device.makeComputePipelineState(
            function: try function("seedParticles"))
        optional = FlockOptionalPipelines { name in
            try optionalKernel?(name)
                ?? AfterSteer.passes.first { $0.kernel.rawValue == name }
                .map {
                    try KernelsOnAsk<AfterSteer>.build(
                        AfterSteer.name, $0.pass.code, device, library)
                }
                ?? (name == HitStrike.name
                    ? KernelsOnAsk<StrikeIdle>.build(name, StrikeIdle([]).code, device, library)
                    : nil)
                ?? device.makeComputePipelineState(function: function(name))
        }
        sort = try ParticleSort.Pipelines(device: device, library: library)
        splat = try GridSplat.Pipelines(device: device, library: library)

        var particleTiles: LineTiles.Pipelines?
        var trailTiles: LineTiles.Pipelines?
        if compiledTiles {
            do {
                particleTiles = try LineTiles.Pipelines(
                    device: device, library: library, kind: .particles)
                trailTiles = try LineTiles.Pipelines(
                    device: device, library: library, kind: .trails)
            } catch {
                particleTiles = nil
                trailTiles = nil
                tileProblem = Self.logTileFailure(error)
            }
        }
        self.particleTiles = particleTiles
        self.trailTiles = trailTiles
        self.tileProblem = tileProblem
        switch stage {
        case .now:
            self.afterSteer = AfterSteer.kernels(
                waits: true,
                afterSteer ?? KernelsOnAsk.now(AfterSteer.name, device, library) { $0.code })
            strikes = StrikeIdle.kernels(
                waits: true, KernelsOnAsk.now(HitStrike.name, device, library) { $0.code })
            leanSteps = LeanSteps(waits: true) {
                KernelsOnAsk.now($0, device, library) { $0.helpersCode }
            }
            var made: [SteerKernel: MTLComputePipelineState] = [:]
            for kernel in SteerKernel.ordered where kernel != SteerKernel(.plain) {
                made[kernel] = try steer(kernel)
            }
            let compiled = made
            steers = FlockSteerPipelines(plain: steerPipeline) { kernel, done in
                done(.success(compiled[kernel]!))
            }
            let libraries = (library, rebuiltLibrary)
            leanSteers = FlockLeanSteers(waits: true) { lean, done in
                let from = lean.kernel.variant == .rebuilt ? libraries.1! : libraries.0
                done(
                    Result {
                        try device.makeComputePipelineState(
                            descriptor: Self.steerDescriptor(
                                from.makeFunction(
                                    name: Self.steerName,
                                    constantValues: lean.constants),
                                device), options: [], reflection: nil)
                    })
            }
        case .alongside(let compiler):
            self.afterSteer = AfterSteer.kernels(
                afterSteer ?? KernelsOnAsk.alongside(AfterSteer.name, device, library) { $0.code })
            strikes = StrikeIdle.kernels(
                KernelsOnAsk.alongside(HitStrike.name, device, library) { $0.code })
            leanSteps = LeanSteps {
                KernelsOnAsk.alongside($0, device, library) { $0.helpersCode }
            }
            steers = FlockSteerPipelines(
                plain: steerPipeline, compile: compiler(device, library, source))
            leanSteers = FlockLeanSteers(
                compile: FlockSteerPipelines.leanCompiler(
                    device: device, library: library, source: source))
        }
        accents = FlockAccentPipelines(
            device: device, source: compiledTiles ? FlockShaders.tileSource : FlockShaders.source,
            tiles: particleTiles != nil)
    }

    /// The last pass's pipelines for the picture's tiles: `plain` for those that neither an orb nor
    /// Dense Light touches, `whole` for the others (ADR 0628). Metal pipeline states are immutable
    /// once created.
    struct TiledTone: @unchecked Sendable {
        let whole: MTLRenderPipelineState
        let plain: MTLRenderPipelineState
    }

    /// The draw, sprite, tone and white count pipelines in `library`, the passes the HDR accents
    /// change.
    static func lit(in library: MTLLibrary, device: MTLDevice) throws -> (
        draw: MTLRenderPipelineState, sprite: MTLRenderPipelineState, tone: MTLRenderPipelineState,
        tiledTone: TiledTone, whites: MTLComputePipelineState
    ) {
        (
            try pipeline("drawVertex", "drawFragment", blend: .one, in: library, device: device),
            try pipeline(
                "spriteVertex", "spriteFragment", blend: .one, in: library, device: device),
            try pipeline("screenVertex", "toneFragment", blend: nil, in: library, device: device),
            TiledTone(
                whole: try pipeline(
                    "litTileVertex", "toneFragment", blend: nil, in: library, device: device),
                plain: try pipeline(
                    "litTileVertex", "tonePlainFragment", blend: nil, in: library, device: device)),
            try device.makeComputePipelineState(
                function: FlockRenderer.function("countWhites", in: library))
        )
    }

    /// The pass that fades the scene a frame keeps, in `library`; with `clearsAlpha`, one that
    /// sets the scene's alpha to 0 as well.
    static func fade(in library: MTLLibrary, device: MTLDevice, clearsAlpha: Bool = false) throws
        -> MTLRenderPipelineState
    {
        try pipeline(
            "screenVertex", "fadeFragment", blend: .blendColor, in: library, device: device,
            clearsAlpha: clearsAlpha)
    }

    /// The render pipeline of `vertex` and `fragment` in `library`. `blend`: what the
    /// destination is multiplied by before the fragment is added; nil to replace it.
    /// `clearsAlpha`: with a blend, writes 0 to the alpha.
    static func pipeline(
        _ vertex: String, _ fragment: String, blend: MTLBlendFactor?, in library: MTLLibrary,
        device: MTLDevice, clearsAlpha: Bool = false
    ) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = try FlockRenderer.function(vertex, in: library)
        descriptor.fragmentFunction = try FlockRenderer.function(fragment, in: library)
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = FlockRenderer.pixelFormat
        if let blend {
            color.isBlendingEnabled = true
            color.rgbBlendOperation = .add
            color.alphaBlendOperation = .add
            color.sourceRGBBlendFactor = .one
            color.sourceAlphaBlendFactor = clearsAlpha ? .zero : .one
            color.destinationRGBBlendFactor = blend
            color.destinationAlphaBlendFactor = clearsAlpha ? .zero : blend
        }
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// The indices of the steer kernel's function constants, `steerShapes`, `steerMusic`,
    /// `steerField`, `steerPlaces`, `steerFieldKind` and `steerMingle`.
    static let steerShapesIndex = 0
    static let steerMusicIndex = 1
    static let steerFieldIndex = 2
    static let steerPlacesIndex = 3
    static let steerFieldKindIndex = 4
    static let steerMingleIndex = 5
    /// The first of `SteerIdle.groups`' constants, `steerNotes`, and the rest after it.
    static let steerIdleIndex = 6
    static let steerPackedIndex = steerIdleIndex + SteerIdle.groups.count
    /// `ShapePair`'s two kinds, `steerPairLow` and `steerPairHigh`.
    static let steerPairIndex = steerPackedIndex + 1
    /// The constants that hold a shape's kind; the rest are on or off.
    static let steerKindIndices = [steerFieldKindIndex, steerPairIndex, steerPairIndex + 1]

    /// The shaders' compile options, with the HDR accents' code in (99t6) or without it.
    static func compileOptions(accents: Bool) -> MTLCompileOptions {
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        if accents { options.preprocessorMacros = [FlockShaders.accentMacro: NSNumber(value: 1)] }
        return options
    }

    /// The compile options of the library the rebuilt forms' kernel comes from: the mirror's
    /// planes and the tunnel's walls (ADR 0351, 0352).
    static func rebuiltOptions() -> MTLCompileOptions {
        let options = compileOptions(accents: false)
        options.preprocessorMacros = [FlockOrganicShaders.rebuiltMacro: NSNumber(value: 1)]
        return options
    }

    /// The steer kernel's function constants for a variant, by index, a flag as 0 or 1: with
    /// the shape library's code, the audio-reactive kinds', the field forms' and the shapes of
    /// places', and with `kind`, that field form's guide alone, and with a mingle's code;
    /// without the code of `idle`.
    static func steerCode(
        shapes: Bool, music: Bool, field: Bool, places: Bool, kind: ShapeKind? = nil,
        mingle: Bool = false, idle: SteerIdle = []
    ) -> [Int: UInt32] {
        var code: [Int: UInt32] = [
            steerMingleIndex: mingle ? 1 : 0, steerPackedIndex: idle.contains(.packed) ? 1 : 0,
            steerShapesIndex: shapes ? 1 : 0, steerMusicIndex: music ? 1 : 0,
            steerFieldIndex: field ? 1 : 0, steerPlacesIndex: places ? 1 : 0,
        ]
        for (index, group) in SteerIdle.groups.enumerated() {
            code[steerIdleIndex + index] = idle.contains(group) ? 0 : 1
        }
        if let kind { code[steerFieldKindIndex] = UInt32(kind.rawValue) }
        return code
    }

    /// `steerCode`'s constants as Metal takes them.
    static func steerValues(_ code: [Int: UInt32]) -> MTLFunctionConstantValues {
        let values = MTLFunctionConstantValues()
        for (index, value) in code {
            if steerKindIndices.contains(index) {
                var kind = value
                values.setConstantValue(&kind, type: .uint, index: index)
            } else {
                var flag = value != 0
                values.setConstantValue(&flag, type: .bool, index: index)
            }
        }
        return values
    }

    /// The steer kernel's function, which every `SteerKernel` specializes.
    static let steerName = "steerParticles"

    /// How many particles an Apple GPU's core has to be able to step at a time. Left to itself the
    /// compiler takes registers for as few as 384, and the core then stands idle while they wait
    /// for memory (ADR 0600).
    static let steerThreads = 512

    /// A steer kernel's pipeline from its `function`.
    static func steerDescriptor(_ function: MTLFunction, _ device: MTLDevice)
        -> MTLComputePipelineDescriptor
    {
        let descriptor = MTLComputePipelineDescriptor()
        descriptor.computeFunction = function
        if device.supportsFamily(.apple7) {
            descriptor.maxTotalThreadsPerThreadgroup = steerThreads
        }
        return descriptor
    }

    /// The function constants of `kernel`'s variant, without the code of `idle`, and with `pair`
    /// without that of every shape but its two.
    static func steerConstants(
        _ kernel: SteerKernel, idle: SteerIdle = [], pair: ShapePair? = nil
    ) -> MTLFunctionConstantValues {
        steerValues(steerCode(kernel, idle: idle, pair: pair))
    }

    /// The same, by index.
    static func steerCode(
        _ kernel: SteerKernel, idle: SteerIdle = [], pair: ShapePair? = nil
    ) -> [Int: UInt32] {
        var code = steerCode(whole: kernel, idle: idle)
        if let pair { (code[steerPairIndex], code[steerPairIndex + 1]) = (pair.low, pair.high) }
        return code
    }

    private static func steerCode(whole kernel: SteerKernel, idle: SteerIdle) -> [Int: UInt32] {
        if let form = kernel.pinned {
            let music = kernel.variant == .music
            return steerCode(
                shapes: true, music: music, field: !music, places: music, kind: form,
                mingle: kernel.mingle, idle: idle)
        }
        let (shapes, music, field, places, kind): (Bool, Bool, Bool, Bool, ShapeKind?) =
            switch kernel.variant {
            case .plain: (false, false, false, true, nil)
            case .shapes: (true, false, false, true, nil)
            case .music: (true, true, false, true, nil)
            case .field: (true, false, true, true, nil)
            case .musicField: (true, true, true, true, nil)
            case .fieldOnly: (true, false, true, false, nil)
            case .helix: (true, false, true, false, .helix)
            case .sphere: (true, false, true, false, .sphere)
            case .knot: (true, false, true, false, .torusKnot)
            case .landscape: (true, true, false, true, .landscape)
            case .rebuilt: (true, true, true, true, nil)
            }
        return steerCode(
            shapes: shapes, music: music, field: field, places: places, kind: kind,
            mingle: kernel.mingle, idle: idle)
    }

    /// The steer kernel for the uniforms `u`, `SteerKernel.kernel`'s for its shapes and the
    /// field forms' prominence, or nil while it compiles or if it didn't (ADR 0284). While a
    /// mingle runs, that one's twin with the mingle's code: the director starts a mingle at its
    /// share 0 and ends it at 1, where it changes nothing, so the switch is invisible. A pinned
    /// kernel not ready gives way to its variant's with every guide (ADR 0363).
    func steer(for u: FlockUniforms) -> MTLComputePipelineState? {
        let kernel = Self.kernel(for: u)
        guard kernel.pinned != nil else { return steers.pipeline(kernel) }
        return steers.pipeline(kernel)
            ?? steers.pipeline(SteerKernel(kernel.variant, mingle: kernel.mingle))
    }

    static func kernel(for u: FlockUniforms) -> SteerKernel {
        SteerKernel.kernel(
            kinds: u.shapeKinds, weights: SIMD2(u.shapeWeights.x, u.shapeWeights.y),
            field: u.organicA.x > 0, mingle: u.mingle.y > 0)
    }

    /// The kernel a frame steps with: `steerOrPlain(for:)`'s without the code of the features
    /// idle in `u` (ADR 0505) once that one is ready, and with it until then or if it failed.
    /// It is compiled the first time a frame asks, and only once every kernel of `steers` is
    /// done, so it holds none of those up. `isPacked` is whether it steps `PackedFlock`'s list
    /// of the body, which it does where `PackedFlock.runs`, or the whole flock.
    func leanSteer(for u: FlockUniforms) -> (kernel: MTLComputePipelineState, isPacked: Bool) {
        guard steers.isSettled, let whole = steer(for: u) else {
            return (steerOrPlain(for: u), false)
        }
        var idle = SteerIdle(u)
        let isPacked = PackedFlock.runs(u)
        if isPacked { idle.insert(.packed) }
        guard !idle.isEmpty else { return (whole, false) }
        let kernel = Self.kernel(for: u)
        let pair = ShapePair(u, in: kernel)
        if let lean = leanSteers.pipeline(kernel, idle, pair: pair)
            ?? leanSteers.closest(kernel, idle, pair: pair)
        {
            return (lean, isPacked)
        }
        // Over the list with all its code, rather than over the whole flock.
        if isPacked, let packed = leanSteers.pipeline(kernel, .packed) { return (packed, true) }
        // The whole flock's kernel would step what has a step of its own a second time.
        if FlockRenderer.hasWorld(u) || TemperField.runs(u), let plain = plainPacked {
            return (plain, true)
        }
        return (whole, false)
    }

    /// The plain kernel over the list, nil until it is ready: the larger world opens with it.
    var plainPacked: MTLComputePipelineState? {
        steers.isSettled ? leanSteers.pipeline(SteerKernel(.plain), .packed) : nil
    }

    /// `steer(for:)`'s kernel, or while it compiles the plain one, with which the frame steps
    /// as if no shape were up: the director picks only what is ready, so only a look the
    /// panel fixes asks for one still compiling.
    func steerOrPlain(for u: FlockUniforms) -> MTLComputePipelineState {
        steer(for: u) ?? steerPipeline
    }

    /// Each variant's kernel without a mingle's code, for the tests that hold one to another;
    /// nil while it compiles.
    var shapeSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.shapes)) }
    var musicSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.music)) }
    var fieldSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.field)) }
    var musicFieldSteerPipeline: MTLComputePipelineState? {
        steers.pipeline(SteerKernel(.musicField))
    }
    var fieldOnlySteerPipeline: MTLComputePipelineState? {
        steers.pipeline(SteerKernel(.fieldOnly))
    }
    var helixSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.helix)) }
    var sphereSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.sphere)) }
    var knotSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.knot)) }
    var landscapeSteerPipeline: MTLComputePipelineState? {
        steers.pipeline(SteerKernel(.landscape))
    }
    var rebuiltSteerPipeline: MTLComputePipelineState? { steers.pipeline(SteerKernel(.rebuilt)) }
    /// The kernel pinned to `form` (ADR 0363), nil too for a form without one.
    func pinnedSteerPipeline(_ form: ShapeKind) -> MTLComputePipelineState? {
        SteerKernel.pinned(to: form).flatMap(steers.pipeline)
    }
}
