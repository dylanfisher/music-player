import Foundation
import Log
import Metal

private let logger = moduleLogger()

/// The draw, sprite, tone and tile pipelines with the HDR accents' code (ADR 0257, 99t6), from
/// a second library compiled only the first time a frame has room for the accents, on a queue
/// of its own: a Mac whose screens never have that room, every SDR one and macOS 12, never pays
/// for the compile. Until they're ready, and for good if they don't compile, frames draw with
/// the plain pipelines, and the accents' ease (`FlockRenderer.accentEase`) makes the switch at
/// a frame's start show no jump under the knee.
///
/// `lock` guards `state`; the device and source are immutable.
final class FlockAccentPipelines: @unchecked Sendable {
    /// The pipelines, made once. Metal pipeline states are immutable once created.
    struct Built: @unchecked Sendable {
        let draw: MTLRenderPipelineState
        let sprite: MTLRenderPipelineState
        let tone: MTLRenderPipelineState
        let tiledTone: FlockPipelines.TiledTone
        /// The white count over the accents' tone (`countWhites`).
        let whites: MTLComputePipelineState
        /// The scene's fade that clears its alpha, for the first frame with the accents after
        /// frames without: the plain pipelines leave 1 a particle in the alpha of the trails
        /// the scene keeps, which the accents' tone pass would read as accent light.
        let fade: MTLRenderPipelineState
        /// Nil where the particles aren't drawn in tiles.
        let tiles: LineTiles.Accented?
    }

    private enum State {
        case unasked
        /// With the callers waiting on `built()`.
        case building([CheckedContinuation<Built?, Never>])
        case built(Built)
        case failed
    }

    private let device: MTLDevice
    private let source: String
    private let tiles: Bool
    private let lock = NSLock()
    private var state = State.unasked

    /// The accents for `device`, from `source`, the plain library's, and with `tiles`, for the
    /// particles' tiles too. Compiles nothing.
    init(device: MTLDevice, source: String, tiles: Bool) {
        self.device = device
        self.source = source
        self.tiles = tiles
    }

    /// Whether the compile was ever started.
    var wasAsked: Bool {
        lock.withLock {
            if case .unasked = state { return false }
            return true
        }
    }

    /// The pipelines once they're built, else nil; `wanted`, a frame with room for the
    /// accents, starts the compile if nothing has.
    func ready(wanted: Bool) -> Built? {
        lock.withLock {
            switch state {
            case .built(let built): return built
            case .unasked where wanted:
                state = .building([])
                start()
                return nil
            case .unasked, .building, .failed: return nil
            }
        }
    }

    /// The pipelines, compiled first if nothing has asked, or nil if they didn't compile. For
    /// a run that draws accents from its first frame, such as a clip's.
    func built() async -> Built? {
        await withCheckedContinuation { waiting in
            let now: Built?? = lock.withLock {
                switch state {
                case .built(let built): return .some(built)
                case .failed: return .some(nil)
                case .building(let waiters):
                    state = .building(waiters + [waiting])
                    return nil
                case .unasked:
                    state = .building([waiting])
                    start()
                    return nil
                }
            }
            if let now { waiting.resume(returning: now) }
        }
    }

    /// Compiles on a queue of its own, off the caller's thread. Called with `lock` held.
    private func start() {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let made: Built?
            do {
                made = try build()
            } catch {
                logger.error(
                    "the HDR accents didn't compile, so none are drawn: \(error, privacy: .public)")
                made = nil
            }
            let waiters: [CheckedContinuation<Built?, Never>] = lock.withLock {
                guard case .building(let waiters) = state else {
                    preconditionFailure("the HDR accents compiled twice")
                }
                state = made.map { .built($0) } ?? .failed
                return waiters
            }
            for waiter in waiters { waiter.resume(returning: made) }
        }
    }

    private func build() throws -> Built {
        let library = try device.makeLibrary(
            source: source, options: FlockPipelines.compileOptions(accents: true))
        let lit = try FlockPipelines.lit(in: library, device: device)
        return Built(
            draw: lit.draw, sprite: lit.sprite, tone: lit.tone, tiledTone: lit.tiledTone,
            whites: lit.whites,
            fade: try FlockPipelines.fade(in: library, device: device, clearsAlpha: true),
            tiles: tiles ? try LineTiles.Accented(device: device, library: library) : nil)
    }
}
