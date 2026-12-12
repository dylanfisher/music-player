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
    /// The draw, sprite, tone and tile pipelines with the HDR accents' code (99t6), compiled
    /// the first time a frame has room for them; the ones above have none of it.
    let accents: FlockAccentPipelines
    /// The steer kernel without the shape library's code, for a frame with no shape up, and
    /// with it, wave 1's shapes alone or the audio-reactive ones too, each without the field
    /// forms' code and with it, and with the field forms' code alone, without the places', and
    /// that with the helix's guide alone or the sphere's: `steer(for:)` picks.
    let steerPipeline: MTLComputePipelineState
    let shapeSteerPipeline: MTLComputePipelineState
    let musicSteerPipeline: MTLComputePipelineState
    let fieldSteerPipeline: MTLComputePipelineState
    let musicFieldSteerPipeline: MTLComputePipelineState
    let fieldOnlySteerPipeline: MTLComputePipelineState
    let helixSteerPipeline: MTLComputePipelineState
    let sphereSteerPipeline: MTLComputePipelineState
    /// Each of those with a mingle's code (ADR 0281), by the one it is a twin of.
    private let mingleSteerPipelines: [ObjectIdentifier: MTLComputePipelineState]
    let gradientPipeline: MTLComputePipelineState
    let countPipeline: MTLComputePipelineState
    let seedPipeline: MTLComputePipelineState
    let sort: ParticleSort.Pipelines
    let splat: GridSplat.Pipelines
    let swarm: SwarmGrid.Pipelines
    let particleTiles: LineTiles.Pipelines?
    let trailTiles: LineTiles.Pipelines?

    /// One set of pipelines a device, by its registry ID, made by `make`. `built(_:)` compiles
    /// on a queue of its own, once a device however many wait; `get(_:)` compiles on the
    /// caller's thread. A compile that fails keeps nothing, so the next asks again.
    ///
    /// `lock` guards `byDevice`, the cache's only mutable state; `make` is immutable.
    final class Cache: @unchecked Sendable {
        private enum Entry {
            /// With the callers waiting on `built(_:)`.
            case building([CheckedContinuation<FlockPipelines, Error>])
            case built(FlockPipelines)
        }

        private let make: @Sendable (MTLDevice) throws -> FlockPipelines
        private let lock = NSLock()
        private var byDevice: [UInt64: Entry] = [:]

        init(make: @escaping @Sendable (MTLDevice) throws -> FlockPipelines) {
            self.make = make
        }

        /// The device's pipelines, compiled here if there are none yet. While `built(_:)`
        /// compiles them this compiles its own and keeps neither: the queue's keeps its result.
        func get(_ device: MTLDevice) throws -> FlockPipelines {
            let key = device.registryID
            if case .built(let cached) = lock.withLock({ byDevice[key] }) { return cached }
            let built = try make(device)
            return lock.withLock {
                switch byDevice[key] {
                case .built(let existing): return existing
                case .building: return built
                case nil:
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

    private static let cache = Cache(make: FlockPipelines.init(device:))

    /// Returns the compiled pipelines for `device`, compiling once per device registry ID, on
    /// the caller's thread: for tests and tools. The window takes `built(for:)`'s.
    static func forDevice(_ device: MTLDevice) throws -> FlockPipelines {
        try cache.get(device)
    }

    /// The compiled pipelines for `device`, compiled on a queue if no one has, so the main
    /// actor never waits on the 58 compiles (the 2015 MacBook Pro's take 33 s).
    static func built(for device: MTLDevice) async throws -> FlockPipelines {
        try await cache.built(device)
    }

    /// Logs a line-tile setup failure and returns the fallback status message.
    static func logTileFailure(_ error: Error) -> String {
        logger.error("the line tiles couldn't be made: \(error, privacy: .public)")
        return "line tiles couldn't be made: lines drawn singly"
    }

    /// Compiles the pipelines for `device`; `forDevice` keeps one set a device.
    init(device: MTLDevice) throws {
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

        (drawPipeline, spritePipeline, tonePipeline) = try Self.lit(in: library, device: device)
        fadePipeline = try Self.fade(in: library, device: device)
        trailPipeline = try pipeline("trailVertex", "trailFragment", blend: .one)
        var mingleSteerPipelines: [ObjectIdentifier: MTLComputePipelineState] = [:]
        // Each variant and its mingle twin, compiled together here, so a mingle's start
        // never waits on one.
        func steer(
            shapes: Bool, music: Bool, field: Bool, places: Bool = true, kind: ShapeKind? = nil
        ) throws -> MTLComputePipelineState {
            func made(mingle: Bool) throws -> MTLComputePipelineState {
                try device.makeComputePipelineState(
                    function: library.makeFunction(
                        name: "steerParticles",
                        constantValues: Self.steerConstants(
                            shapes: shapes, music: music, field: field, places: places,
                            kind: kind, mingle: mingle)))
            }
            let plain = try made(mingle: false)
            mingleSteerPipelines[ObjectIdentifier(plain)] = try made(mingle: true)
            return plain
        }
        steerPipeline = try steer(shapes: false, music: false, field: false)
        shapeSteerPipeline = try steer(shapes: true, music: false, field: false)
        musicSteerPipeline = try steer(shapes: true, music: true, field: false)
        fieldSteerPipeline = try steer(shapes: true, music: false, field: true)
        musicFieldSteerPipeline = try steer(shapes: true, music: true, field: true)
        fieldOnlySteerPipeline = try steer(shapes: true, music: false, field: true, places: false)
        helixSteerPipeline = try steer(
            shapes: true, music: false, field: true, places: false, kind: .helix)
        sphereSteerPipeline = try steer(
            shapes: true, music: false, field: true, places: false, kind: .sphere)
        self.mingleSteerPipelines = mingleSteerPipelines
        gradientPipeline = try device.makeComputePipelineState(
            function: try function("gradientField"))
        countPipeline = try device.makeComputePipelineState(
            function: try function("countOccupied"))
        seedPipeline = try device.makeComputePipelineState(
            function: try function("seedParticles"))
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
        accents = FlockAccentPipelines(
            device: device, source: compiledTiles ? FlockShaders.tileSource : FlockShaders.source,
            tiles: particleTiles != nil)
    }

    /// The draw, sprite and tone pipelines in `library`, the passes the HDR accents change.
    static func lit(in library: MTLLibrary, device: MTLDevice) throws -> (
        draw: MTLRenderPipelineState, sprite: MTLRenderPipelineState, tone: MTLRenderPipelineState
    ) {
        (
            try pipeline("drawVertex", "drawFragment", blend: .one, in: library, device: device),
            try pipeline(
                "spriteVertex", "spriteFragment", blend: .one, in: library, device: device),
            try pipeline("screenVertex", "toneFragment", blend: nil, in: library, device: device)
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

    /// The shaders' compile options, with the HDR accents' code in (99t6) or without it.
    static func compileOptions(accents: Bool) -> MTLCompileOptions {
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        if accents { options.preprocessorMacros = [FlockShaders.accentMacro: NSNumber(value: 1)] }
        return options
    }

    /// The steer kernel's function constants for a variant: with the shape library's code,
    /// the audio-reactive kinds', the field forms' and the shapes of places', and with `kind`,
    /// that field form's guide alone, and with a mingle's code.
    static func steerConstants(
        shapes: Bool, music: Bool, field: Bool, places: Bool, kind: ShapeKind? = nil,
        mingle: Bool = false
    ) -> MTLFunctionConstantValues {
        let values = MTLFunctionConstantValues()
        var (shapes, music, field, places, mingle) = (shapes, music, field, places, mingle)
        values.setConstantValue(&mingle, type: .bool, index: steerMingleIndex)
        values.setConstantValue(&shapes, type: .bool, index: steerShapesIndex)
        values.setConstantValue(&music, type: .bool, index: steerMusicIndex)
        values.setConstantValue(&field, type: .bool, index: steerFieldIndex)
        values.setConstantValue(&places, type: .bool, index: steerPlacesIndex)
        if let kind {
            var raw = UInt32(kind.rawValue)
            values.setConstantValue(&raw, type: .uint, index: steerFieldKindIndex)
        }
        return values
    }
    /// Whether each kind, by its raw value, is drawn as a field (`ShapeKind.organicField`).
    private static let fieldKinds = ShapeKind.allCases.map(\.organicField)

    /// Whether the uniforms' `kind` is drawn as a field, taken to the nearest kind as the
    /// kernel's `organicHasField(uint(kind + 0.5))` does; a kind out of range, or not a number,
    /// isn't.
    private static func isField(_ kind: Float) -> Bool {
        guard kind >= 0, kind + 0.5 < Float(fieldKinds.count) else { return false }
        return fieldKinds[Int(kind + 0.5)]
    }

    /// Whether the uniforms' `kind` is a field form other than `form`. The helix and the
    /// sphere have kernels of their own: the galaxy's and the torus's guides compiled alone
    /// round a step's velocities up to 7e-7 and 1e-5 from the fields' kernel's.
    private static func isField(_ kind: Float, other form: ShapeKind) -> Bool {
        isField(kind) && Int(kind + 0.5) != form.rawValue
    }

    /// Whether a slot of kind `kind` at weight `weight` holds a shape of places, with the
    /// fields' code running: a kind up that is neither a field nor none, whose places
    /// `shapeDelta` has nothing for. A slot at weight 0 gives every particle a share of 0.
    private static func holdsPlaces(_ kind: Float, weight: Float) -> Bool {
        weight > 0 && !isField(kind) && !(kind > -0.5 && kind < 0.5)
    }

    /// The steer kernel for the uniforms `u`: with no shape up, the one without the shape
    /// library's code, whose registers would cost every particle; with an audio-reactive kind
    /// in either slot, the one with theirs; with a field form in either slot and the
    /// treatment's prominence over 0, as `shapeHold` reads them, the one with the fields';
    /// and with fields and no shape of places up, the one with the fields' code alone, or with
    /// no field form but the helix up, the helix's, or but the sphere, the sphere's. While a mingle runs, that one's twin with
    /// the mingle's code: the director starts a mingle at its share 0 and ends it at 1, where
    /// it changes nothing, so the switch is invisible.
    func steer(for u: FlockUniforms) -> MTLComputePipelineState {
        let plain = plainSteer(for: u)
        guard u.mingle.y > 0 else { return plain }
        guard let twin = mingleSteerPipelines[ObjectIdentifier(plain)] else {
            preconditionFailure("a steer kernel with no mingle twin")
        }
        return twin
    }

    /// The steer kernel for `u` without a mingle's code.
    private func plainSteer(for u: FlockUniforms) -> MTLComputePipelineState {
        guard u.shapeWeights.x > 0 || u.shapeWeights.y > 0 else { return steerPipeline }
        let music = Float(ShapeKind.cymatics.rawValue) - 0.5
        let field =
            u.organicA.x > 0 && (Self.isField(u.shapeKinds.x) || Self.isField(u.shapeKinds.z))
        if u.shapeKinds.x > music || u.shapeKinds.z > music {
            return field ? musicFieldSteerPipeline : musicSteerPipeline
        }
        guard field else { return shapeSteerPipeline }
        let places =
            Self.holdsPlaces(u.shapeKinds.x, weight: u.shapeWeights.x)
            || Self.holdsPlaces(u.shapeKinds.z, weight: u.shapeWeights.y)
        guard !places else { return fieldSteerPipeline }
        func alone(_ form: ShapeKind) -> Bool {
            !Self.isField(u.shapeKinds.x, other: form) && !Self.isField(u.shapeKinds.z, other: form)
        }
        if alone(.helix) { return helixSteerPipeline }
        return alone(.sphere) ? sphereSteerPipeline : fieldOnlySteerPipeline
    }
}
