import Choreography
import Foundation
import Log
import Metal
import simd

private let logger = moduleLogger()

/// What the renderer keeps for the wide canvas (`WideCanvas`, ADR 0538).
struct CanvasState {
    var wide = WideCanvas()
    /// The kernels of a frame that isn't wide, kept while the wide ones step the flock.
    fileprivate(set) var narrow: FlockPipelines?
    fileprivate var kernels = WideKernels()
    /// The kicks started, which take turns to cross.
    fileprivate var kicks = 0
    /// Compiles the wide kernels before a frame returns, for tests and tools.
    var compilesNow = false
    var isOn: Bool { narrow != nil }
}

/// The wide canvas's kernels, compiled off the frames' thread the first time a wide frame asks.
/// `lock` guards `state`.
private final class WideKernels: @unchecked Sendable {
    private enum State {
        case idle, compiling, failed
        case built(FlockPipelines)
    }
    private let lock = NSLock()
    private var state = State.idle

    /// The kernels once every one is compiled, or nil; the first call starts the compile.
    func ready(_ device: MTLDevice, now: Bool) -> FlockPipelines? {
        if now {
            do { return try FlockPipelines.wide(forDevice: device) } catch {
                Self.report(error)
                return nil
            }
        }
        let (starts, built): (Bool, FlockPipelines?) = lock.withLock {
            switch state {
            case .idle:
                state = .compiling
                return (true, nil)
            case .compiling, .failed: return (false, nil)
            case .built(let built): return (false, built)
            }
        }
        if starts {
            let held = Held(device: device)
            Task.detached { [self] in
                let made: State
                do { made = .built(try await FlockPipelines.wide(builtFor: held.device)) } catch {
                    Self.report(error)
                    made = .failed
                }
                lock.withLock { state = made }
            }
        }
        // The director picks what needs a steer kernel by what is ready, so all of them are.
        return built.flatMap { $0.steers.isSettled ? $0 : nil }
    }

    private static func report(_ error: any Error) {
        logger.error(
            """
            the wide canvas's kernels didn't compile, so the flock stays as in a narrow frame: \
            \(error, privacy: .public)
            """)
    }

    /// Carries the device to the compile's task with no lock: Metal's devices are thread-safe,
    /// though its header doesn't mark them as sendable.
    private struct Held: @unchecked Sendable { let device: MTLDevice }
}

extension FlockRenderer {
    /// Starts the wide canvas's compile, so it is there when a picture goes across displays.
    func prepareCanvas() { _ = canvas.kernels.ready(device, now: false) }

    /// Steps the wide canvas for a frame of `aspect`: takes its kernels once they are ready and
    /// gives them back once it has gone, spreads the orbs' places, and sends two kicks in three
    /// across. A frame that isn't wide, with no canvas to ease out, does nothing here.
    @inline(never)
    func followCanvas(aspect: Float, t: DirectedTuning, dt: Float) -> WideCanvas.Frame {
        let asked = direction == nil ? 0 : t.float(.wideCanvas)
        let wants = asked > 0 && WideCanvas.amount(aspect: aspect) > 0
        guard wants || canvas.isOn else { return .none }
        if !canvas.isOn {
            guard let made = canvas.kernels.ready(device, now: canvas.compilesNow) else {
                return .none
            }
            canvas.narrow = pipelines
            use(made)
        }
        var sides = occupancyCount.sides
        // The count's halves are the screen's, and the axis may point either way along it.
        if let counted = sides, simd_dot(rig.wideAxis, cameraRight) < 0 {
            sides = SIMD2(counted.y, counted.x)
        }
        canvas.wide.step(
            WideCanvas.Moment(
                aspect: aspect, lever: asked, seed: trackSeed ?? 0, changes: director.lookChanges,
                beat: director.clock.beatSeconds, isDrop: (direction?.burst ?? 0) > 0,
                sides: sides),
            dt: dt)
        let frame = canvas.wide.frame
        if frame.share == 0, let narrow = canvas.narrow {
            canvas.narrow = nil
            use(narrow)
            return .none
        }
        if let kick = direction?.kickWave, kick > 0, let travel = direction?.hitTravel {
            canvas.kicks += 1
            direction?.hitTravel = WideCanvas.entry(
                travel, share: frame.share, number: canvas.kicks)
        }
        return frame
    }
}
