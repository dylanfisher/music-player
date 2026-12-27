import Choreography
import Metal
import simd

/// The unseen predator and the fright that runs through the flocks from it (`Shoaling`, ADR 0636), on
/// the grid of those that have parted from the body (`TemperField`).
///
/// **The predator** goes for the densest cell near it that hasn't just fled, turning by a bounded rate,
/// as fast as its energy lets it, so it runs on through what it goes for and comes round.
///
/// **The fright.** Each cell holds a heading, how strong it is and the seconds since it came. The cells
/// the predator comes near take fright, and each takes it from the cells round it, after a wait by the
/// distance between them, sooner and with less loss where a flock is dense, and can't take another
/// until its pause is over. So it crosses a flock once and dies out, and can't feed itself.
///
/// **The turn.** A particle turns its own way to its cell's heading, by a bounded rate, and speeds up,
/// then turns back in to those like it. Nothing pushes it: only its way and its pace change.
///
/// **What is left** (ADR 0638). A particle that took fright stays shaken for some bars, by how strong the
/// fright was: it slows, lines up less and holds only to what is right beside it.
///
/// It runs only while there is energy or fright left; before the first, nothing is made.
final class ShoalField {
    /// The slots of its textures, no other's on the steer's encoder. Its lanes go on after
    /// `TemperField`'s, and the predator is in the last words of that field's votes.
    static let (beforeIndex, afterIndex) = (23, 24)
    static let firstLane = 5
    /// The predator's words: its place and speed, its way, and the best cell seen.
    static let words = 9
    /// How fast it goes at the most and how fast the fright runs, in radii a second, how fast it turns,
    /// in radians a second, and how near it frightens, in radii.
    static let pace: Float = 1.9
    static let speed: Float = 1.7
    static let turn: Float = 3
    static let near: Float = 0.3
    /// How much farther it frightens at the start of a lunge, and how much faster it goes.
    static let farther: Float = 0.3
    static let faster: Float = 0.5
    /// The seconds of a dart, those of the way back in after it, and the pause after both.
    static let dart: Float = 0.2
    static let back: Float = 0.45
    static let pause: Float = 0.5
    /// The least fright that shows or is handed on.
    static let least: Float = 0.1
    /// How many of its mean times the drain is waited for: under 1 in 100 are then still shaken.
    static let shakenLast: Float = 3

    private var states: [MTLTexture] = []
    private var latest = 0
    private var isClear = true
    /// The seconds left in which some particle may still turn.
    private var left: Float = 0
    /// The seconds left in which some may still be shaken.
    private var shaken: Float = 0
    /// The seconds it has run for.
    private var ran: Float = 0

    var isMade: Bool { !states.isEmpty }
    var isRunning: Bool { left > 0 && isMade }
    var isShaken: Bool { shaken > 0 && isMade }

    /// The lanes, for the seconds of `u`.
    private func lanes(_ frame: Shoaling.Frame, _ u: FlockUniforms) -> [SIMD4<Float>] {
        let radius = u.reach.x
        return [
            SIMD4(
                frame.energy, (Self.near + Self.farther * frame.lunge) * radius,
                Self.pace * (1 + Self.faster * frame.lunge) * radius, Self.turn),
            SIMD4(frame.start * radius, isClear ? 1 : 0),
            SIMD4(simd_normalize(frame.way), Self.speed * radius),
            SIMD4(
                Self.dart, Self.dart + Self.back + Self.pause,
                (0.3 + 1.9 * frame.energy) * radius, frame.seed),
            SIMD4(ran, radius, Self.back, frame.shakes),
        ]
    }

    fileprivate func make(_ device: MTLDevice, _ grid: () -> MTLTexture?) -> Bool {
        if states.isEmpty, let first = grid(), let second = grid() { states = [first, second] }
        return !states.isEmpty
    }

    /// Steps the predator and the fright by the whole step of `u`, bound with the tempers' own.
    fileprivate func encode(
        _ encoder: MTLComputeCommandEncoder,
        _ kernels: (move: MTLComputePipelineState, cells: MTLComputePipelineState),
        _ frame: Shoaling.Frame, _ u: FlockUniforms, after tempers: [SIMD4<Float>]
    ) {
        encoder.setLanes(tempers + lanes(frame, u), index: TemperField.lanesIndex)
        encoder.setTexture(states[latest], index: Self.beforeIndex)
        encoder.setTexture(states[1 - latest], index: Self.afterIndex)
        let one = MTLSize(width: 1, height: 1, depth: 1)
        encoder.setComputePipelineState(kernels.move)
        encoder.dispatchThreadgroups(one, threadsPerThreadgroup: one)
        encoder.setComputePipelineState(kernels.cells)
        let blocks = TemperField.cells / 4
        encoder.dispatchThreadgroups(
            MTLSize(width: blocks, height: blocks, depth: blocks),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        (latest, isClear) = (1 - latest, false)
        ran = (ran + u.motion.x).truncatingRemainder(dividingBy: 1024)
    }

    /// Binds what a particle's turn reads.
    fileprivate func bind(
        _ encoder: MTLComputeCommandEncoder, _ frame: Shoaling.Frame, _ u: FlockUniforms,
        after tempers: [SIMD4<Float>]
    ) {
        encoder.setLanes(tempers + lanes(frame, u), index: TemperField.lanesIndex)
        encoder.setTexture(states[latest], index: Self.beforeIndex)
    }

    /// Whether a step of `dt` seconds has anything to do for `frame`.
    fileprivate func runs(_ frame: Shoaling.Frame, dt: Float) -> Bool {
        let life = 3 / Self.speed + Self.dart + Self.back + Self.pause
        left = frame.energy > 0 ? life : max(left - dt, 0)
        shaken =
            left > 0 && frame.shakes > 0
            ? Self.shakenLast * ShoalShaders.shakenSeconds : max(shaken - dt, 0)
        if left == 0 { isClear = true }
        return left > 0
    }
}

extension FlockRenderer {
    private var shoalFrame: Shoaling.Frame { direction?.shoal ?? Shoaling.Frame() }

    /// The turn of those that live by themselves, listed, after their own step.
    func encodeShoalTurns(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, after lanes: [SIMD4<Float>]
    ) {
        let shoal = swarmGrid.shoal
        guard shoal.isRunning || shoal.isShaken else { return }
        shoal.bind(encoder, shoalFrame, steering, after: lanes)
        if shoal.isRunning {
            encodePass(.shoalParticles, encoder, threads: HalfSteer.partThreads(steering))
        }
        if shoal.isShaken {
            encodePass(.shakenParticles, encoder, threads: HalfSteer.partThreads(steering))
        }
    }

    /// Steps the predator and the fright by the `whole` step, after the tempers' grid, all bound.
    func encodeShoal(
        _ encoder: MTLComputeCommandEncoder, whole: FlockUniforms, after lanes: [SIMD4<Float>],
        _ grid: () -> MTLTexture?
    ) {
        let (shoal, frame) = (swarmGrid.shoal, shoalFrame)
        guard whole.motion.x > 0, shoal.runs(frame, dt: whole.motion.x),
            let move = pipelines.optional[.shoalMove], let cells = pipelines.optional[.shoalCells],
            pipelines.optional[.shoalParticles] != nil, shoal.make(device, grid)
        else { return }
        shoal.encode(encoder, (move, cells), frame, whole, after: lanes)
    }
}
