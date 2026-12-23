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
    let gradientPipeline: MTLComputePipelineState
    /// `CellForces`' fields, before the steer.
    let cellForcesPipeline: MTLComputePipelineState
    let countPipeline: MTLComputePipelineState
    let seedPipeline: MTLComputePipelineState
    /// The older formations' light, after the steer (ADR 0298).
    let formationLightPipeline: MTLComputePipelineState
    /// The swimmers' step, after the steer (ADR 0433).
    let swimPipeline: MTLComputePipelineState
    /// `PackedFlock`'s passes before them.
    let clearPackedPipeline: MTLComputePipelineState
    let packPipeline: MTLComputePipelineState
    /// The rings' stack opened (`RingSpread`), after the steer.
    let ringSpreadPipeline: MTLComputePipelineState
    /// The rings' and the lattice's variety (`FormVariety`), after the steer.
    let formVarietyPipeline: MTLComputePipelineState
    /// The bound's outline after the steer (`BoundOutlineShaders`, ADR 0462).
    let outlinePipeline: MTLComputePipelineState
    /// A hit's push in patches after the steer (`EdgePatchShaders`, ADR 0491).
    let edgePatchPipeline: MTLComputePipelineState
    /// The two in one, where both run and no rift or split between them.
    let edgeOutlinePipeline: MTLComputePipelineState
    /// A body dividing, after the steer (`CellSplitShaders`, ADR 0509).
    let splitPipeline: MTLComputePipelineState
    /// The stream through the rings, after the steer (`CannonShaders`, ADR 0511).
    let cannonPipeline: MTLComputePipelineState
    /// The faces the particles settle on, after the steer (`HardFormShaders`, ADR 0514).
    let hardFormPipeline: MTLComputePipelineState
    /// The rifts a note opens, after the steer (`RiftPunchShaders`, ADR 0499).
    let riftPipeline: MTLComputePipelineState
    /// A release of the outer shell alone, after the steer (`ReleaseShell`, ADR 0471).
    let releaseShellPipeline: MTLComputePipelineState
    let sort: ParticleSort.Pipelines
    let splat: GridSplat.Pipelines
    let swarm: SwarmGrid.Pipelines
    let particleTiles: LineTiles.Pipelines?
    let trailTiles: LineTiles.Pipelines?

    /// One set of pipelines a device, by its registry ID. `built(_:)` compiles with `make` on a
    /// queue of its own, once a device however many wait; `get(_:)` compiles with `whole`, on
    /// the caller's thread, and gives only a set whose steer kernels are all ready. A compile
    /// that fails keeps nothing, so the next asks again.
    ///
    /// `lock` guards `byDevice`, the cache's only mutable state; `make` and `whole` are
    /// immutable.
    final class Cache: @unchecked Sendable {
        private enum Entry {
            /// With the callers waiting on `built(_:)`.
            case building([CheckedContinuation<FlockPipelines, Error>])
            case built(FlockPipelines)
        }

        typealias Make = @Sendable (MTLDevice) throws -> FlockPipelines
        private let make: Make
        private let whole: Make
        private let lock = NSLock()
        private var byDevice: [UInt64: Entry] = [:]

        /// `whole` is `make` unless given.
        init(make: @escaping Make, whole: Make? = nil) {
            self.make = make
            self.whole = whole ?? make
        }

        /// The device's pipelines with every steer kernel ready, compiled here if the cache has
        /// none such: they replace a set whose kernels still compile, or one some failed. While
        /// `built(_:)` compiles, this compiles its own and keeps it to itself: the queue's
        /// keeps its result.
        func get(_ device: MTLDevice) throws -> FlockPipelines {
            let key = device.registryID
            if case .built(let cached) = lock.withLock({ byDevice[key] }), cached.steers.isComplete
            {
                return cached
            }
            let built = try whole(device)
            return lock.withLock {
                switch byDevice[key] {
                case .built(let existing) where existing.steers.isComplete: return existing
                case .building: return built
                case .built, nil:
                    byDevice[key] = .built(built)
                    return built
                }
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

    private static let cache = Cache(
        make: { try FlockPipelines(device: $0, steers: .alongside(FlockSteerPipelines.compiler)) },
        whole: { try FlockPipelines(device: $0) })

    /// Returns the compiled pipelines for `device`, every steer kernel among them, compiling
    /// once per device registry ID, on the caller's thread: for tests and tools. The window
    /// takes `built(for:)`'s.
    static func forDevice(_ device: MTLDevice) throws -> FlockPipelines {
        try cache.get(device)
    }

    /// The compiled pipelines for `device`, compiled on a queue if no one has, so the main
    /// actor never waits on the compiles (the 2015 MacBook Pro took 33 s for 58). They come
    /// with the plain steer kernel, and the other nineteen compile alongside (ADR 0284).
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
    /// keeps one set a device.
    init(device: MTLDevice, steers stage: SteerStage = .now) throws {
        // Worked out here: the first frame to read it, a strand's or a snare's, took 27 ms more.
        _ = SnarePartMask.pieceLevels
        let options = Self.compileOptions(accents: false)
        let library: MTLLibrary
        var compiledTiles = false
        var tileProblem: String?
        do {
            // The tiles' kernels are compiled where they're drawn; if they fail, the rest
            // still draws the lines as lines.
            if device.supportsFamily(.apple1) {
                do {
                    library = try device.makeLibrary(
                        source: FlockShaders.tileSource, options: options)
                    compiledTiles = true
                } catch {
                    logger.error(
                        "the line tiles' shaders didn't compile: \(error, privacy: .public)")
                    tileProblem = "line tiles didn't compile: lines drawn singly"
                    library = try device.makeLibrary(source: FlockShaders.source, options: options)
                }
            } else {
                library = try device.makeLibrary(source: FlockShaders.source, options: options)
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

        (drawPipeline, spritePipeline, tonePipeline, whitesPipeline) = try Self.lit(
            in: library, device: device)
        fadePipeline = try Self.fade(in: library, device: device)
        trailPipeline = try pipeline("trailVertex", "trailFragment", blend: .one)
        let source = compiledTiles ? FlockShaders.tileSource : FlockShaders.source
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
                function: from.makeFunction(
                    name: Self.steerName, constantValues: Self.steerConstants(kernel)))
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
        formationLightPipeline = try device.makeComputePipelineState(
            function: try function("lightFormations"))
        swimPipeline = try device.makeComputePipelineState(function: try function("swimParticles"))
        clearPackedPipeline = try device.makeComputePipelineState(
            function: try function("clearPacked"))
        packPipeline = try device.makeComputePipelineState(function: try function("packFlock"))
        ringSpreadPipeline = try device.makeComputePipelineState(
            function: try function("ringSpreadParticles"))
        formVarietyPipeline = try device.makeComputePipelineState(
            function: try function("formVarietyParticles"))
        outlinePipeline = try device.makeComputePipelineState(
            function: try function("outlineParticles"))
        edgePatchPipeline = try device.makeComputePipelineState(
            function: try function(EdgePatchShaders.name(outlines: false)))
        edgeOutlinePipeline = try device.makeComputePipelineState(
            function: try function(EdgePatchShaders.name(outlines: true)))
        splitPipeline = try device.makeComputePipelineState(
            function: try function("splitParticles"))
        cannonPipeline = try device.makeComputePipelineState(
            function: try function("cannonParticles"))
        hardFormPipeline = try device.makeComputePipelineState(
            function: try function("hardFormParticles"))
        riftPipeline = try device.makeComputePipelineState(function: try function("riftParticles"))
        releaseShellPipeline = try device.makeComputePipelineState(
            function: try function("releaseShellParticles"))
        sort = try ParticleSort.Pipelines(device: device, library: library)
        splat = try GridSplat.Pipelines(device: device, library: library)
        swarm = try SwarmGrid.Pipelines(device: device, library: library)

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
            var made: [SteerKernel: MTLComputePipelineState] = [:]
            for kernel in SteerKernel.ordered where kernel != SteerKernel(.plain) {
                made[kernel] = try steer(kernel)
            }
            let compiled = made
            steers = FlockSteerPipelines(plain: steerPipeline) { kernel, done in
                done(.success(compiled[kernel]!))
            }
            let libraries = (library, rebuiltLibrary)
            leanSteers = FlockLeanSteers { kernel, idle, done in
                let from = kernel.variant == .rebuilt ? libraries.1! : libraries.0
                done(
                    Result {
                        try device.makeComputePipelineState(
                            function: from.makeFunction(
                                name: Self.steerName,
                                constantValues: Self.steerConstants(kernel, idle: idle)))
                    })
            }
        case .alongside(let compiler):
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

    /// The draw, sprite, tone and white count pipelines in `library`, the passes the HDR accents
    /// change.
    static func lit(in library: MTLLibrary, device: MTLDevice) throws -> (
        draw: MTLRenderPipelineState, sprite: MTLRenderPipelineState, tone: MTLRenderPipelineState,
        whites: MTLComputePipelineState
    ) {
        (
            try pipeline("drawVertex", "drawFragment", blend: .one, in: library, device: device),
            try pipeline(
                "spriteVertex", "spriteFragment", blend: .one, in: library, device: device),
            try pipeline("screenVertex", "toneFragment", blend: nil, in: library, device: device),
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
    static let steerPackedIndex = 11

    /// The shaders' compile options, with the HDR accents' code in (99t6) or without it.
    static func compileOptions(accents: Bool) -> MTLCompileOptions {
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        if accents { options.preprocessorMacros = [FlockShaders.accentMacro: NSNumber(value: 1)] }
        return options
    }

    /// The compile options of the library the rebuilt forms' kernel comes from: the mirror's
    /// planes, the tunnel's walls, the columns' pillars and the rings' hoops (ADR 0351 to 0354).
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
            if index == steerFieldKindIndex {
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

    /// The function constants of `kernel`'s variant, without the code of `idle`.
    static func steerConstants(_ kernel: SteerKernel, idle: SteerIdle = [])
        -> MTLFunctionConstantValues
    {
        steerValues(steerCode(kernel, idle: idle))
    }

    /// The same, by index.
    static func steerCode(_ kernel: SteerKernel, idle: SteerIdle = []) -> [Int: UInt32] {
        if let form = kernel.pinned {
            return steerCode(
                shapes: true, music: false, field: true, places: false, kind: form,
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
    /// kernel not ready gives way to the rebuilt forms' kernel with every guide (ADR 0363).
    func steer(for u: FlockUniforms) -> MTLComputePipelineState? {
        let kernel = Self.kernel(for: u)
        guard kernel.pinned != nil else { return steers.pipeline(kernel) }
        return steers.pipeline(kernel)
            ?? steers.pipeline(SteerKernel(kernel.variant, mingle: kernel.mingle))
    }

    private static func kernel(for u: FlockUniforms) -> SteerKernel {
        SteerKernel.kernel(
            kinds: u.shapeKinds, weights: SIMD2(u.shapeWeights.x, u.shapeWeights.y),
            field: u.organicA.x > 0, mingle: u.mingle.y > 0)
    }

    /// The kernel a frame steps with: `steerOrPlain(for:)`'s without the code of the features
    /// idle in `u` (ADR 0505) once that one is ready, and with it until then or if it failed.
    /// It is compiled the first time a frame asks, and only once every kernel of `steers` is
    /// done, so it holds none of those up. `isPacked` is whether it steps `PackedFlock`'s list
    /// of the body, which it does while any swim, or the whole flock.
    func leanSteer(for u: FlockUniforms) -> (kernel: MTLComputePipelineState, isPacked: Bool) {
        guard steers.isSettled, let whole = steer(for: u) else {
            return (steerOrPlain(for: u), false)
        }
        var idle = SteerIdle(u)
        let isPacked = u.swim.x > 0
        if isPacked { idle.insert(.packed) }
        guard !idle.isEmpty, let lean = leanSteers.pipeline(Self.kernel(for: u), idle) else {
            return (whole, false)
        }
        return (lean, isPacked)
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
    /// The rebuilt forms' kernel pinned to `form` (ADR 0363).
    func pinnedSteerPipeline(_ form: ShapeKind) -> MTLComputePipelineState? {
        steers.pipeline(SteerKernel(.rebuilt, pinned: form))
    }
}
