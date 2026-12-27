import Choreography
import Metal
import simd

/// The turning of the flocks that have parted from the body, in soft music (`Circling`, ADR 0642), on
/// their own grid (`TemperField`).
///
/// **How much of its own kind is round a place.** The tempers' sum spreads from cell to cell and fades,
/// so each cell holds what lies within `spread` of it, and its slope points to the middle of the flock. A
/// large flock has much there and a small one little; there is no size at which one turns into the other.
///
/// **The turning.** Each cell holds an axis, as long as the turning is strong, and shares it with those of
/// the same temper round it. What feeds it is held sound, how much is round it and how far the flock
/// already goes round its middle; the axis leans to one that wanders, each temper's own. It dies away
/// without them, and tires while it lasts, so it comes and goes on music that never stops.
///
/// **What reads it.** A particle goes round the axis at a pace of its own, the farther in the slower,
/// and the less it has round it the more it goes the way those beside it go, drawn out behind.
///
/// Before the first soft music, and at Circling Flocks 0, nothing runs and nothing is made.
final class CirclingField {
    /// The slots of its textures, no other's on the steer's encoder: what is round a cell, and its axis.
    static let (roundIndex, roundAfterIndex) = (29, 30)
    static let (axisIndex, axisAfterIndex) = (31, 32)
    static let firstLane = 5

    private var states: [(round: MTLTexture, axis: MTLTexture)] = []
    private var latest = 0
    private var isClear = true
    /// The seconds it has run for.
    private var ran: Float = 0

    var isMade: Bool { !states.isEmpty }
    /// Each cell's axis, as long as the turning is strong, and in w how tired it is.
    var axis: MTLTexture? { states.isEmpty ? nil : states[latest].axis }

    /// Its lanes, after the tempers' own.
    private func lanes(_ frame: Circling.Frame, _ u: FlockUniforms) -> [SIMD4<Float>] {
        [
            SIMD4(frame.amount, frame.held, ran, isClear ? 1 : 0),
            SIMD4(u.reach.x, 0, 0, 0),
        ]
    }

    /// Whether `frame` has anything to do; when it has none, the grid is as good as empty.
    fileprivate func runs(_ frame: Circling.Frame) -> Bool {
        if frame.amount <= 0 { isClear = true }
        return frame.amount > 0
    }

    /// Whether there is a grid for the particles to read.
    fileprivate func isRunning(_ frame: Circling.Frame) -> Bool { runs(frame) && !isClear }

    fileprivate func make(_ grid: () -> MTLTexture?) -> Bool {
        if states.isEmpty {
            let made = (0..<4).compactMap { _ in grid() }
            guard made.count == 4 else { return false }
            states = [(made[0], made[1]), (made[2], made[3])]
        }
        return true
    }

    /// Steps the cells by the whole step of `u`, bound with the tempers' own.
    fileprivate func encode(
        _ encoder: MTLComputeCommandEncoder, _ cells: MTLComputePipelineState,
        _ frame: Circling.Frame, _ u: FlockUniforms, after tempers: [SIMD4<Float>]
    ) {
        bind(encoder, frame, u, after: tempers)
        encoder.setTexture(states[1 - latest].round, index: Self.roundAfterIndex)
        encoder.setTexture(states[1 - latest].axis, index: Self.axisAfterIndex)
        encoder.setComputePipelineState(cells)
        let blocks = TemperField.cells / 4
        encoder.dispatchThreadgroups(
            MTLSize(width: blocks, height: blocks, depth: blocks),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        (latest, isClear) = (1 - latest, false)
        ran = (ran + u.motion.x).truncatingRemainder(dividingBy: 4096)
    }

    /// Binds what a particle reads.
    fileprivate func bind(
        _ encoder: MTLComputeCommandEncoder, _ frame: Circling.Frame, _ u: FlockUniforms,
        after tempers: [SIMD4<Float>]
    ) {
        encoder.setLanes(tempers + lanes(frame, u), index: TemperField.lanesIndex)
        encoder.setTexture(states[latest].round, index: Self.roundIndex)
        encoder.setTexture(states[latest].axis, index: Self.axisIndex)
    }
}

extension FlockRenderer {
    private var circlingFrame: Circling.Frame { direction?.circling ?? Circling.Frame() }

    /// The turning and the streaming of those that live by themselves, listed, after their own step.
    func encodeCirclingTurns(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, after lanes: [SIMD4<Float>]
    ) {
        let (field, frame) = (swarmGrid.circling, circlingFrame)
        guard field.isRunning(frame) else { return }
        field.bind(encoder, frame, steering, after: lanes)
        encodePass(.circlingParticles, encoder, threads: HalfSteer.partThreads(steering))
    }

    /// Steps the cells by the `whole` step, after the tempers' grid, all bound.
    func encodeCircling(
        _ encoder: MTLComputeCommandEncoder, whole: FlockUniforms, after lanes: [SIMD4<Float>],
        _ grid: () -> MTLTexture?
    ) {
        let (field, frame) = (swarmGrid.circling, circlingFrame)
        guard whole.motion.x > 0, field.runs(frame), !lanes.isEmpty,
            let cells = pipelines.optional[.circlingCells],
            pipelines.optional[.circlingParticles] != nil, field.make(grid)
        else { return }
        field.encode(encoder, cells, frame, whole, after: lanes)
    }
}
