import Foundation
import simd

/// The flock's forces at about 30 steps a second, whatever the display's rate (ADR 0536, ADR
/// 0558). A big flock's steer and the passes after it take most of the frame, and the forces
/// change little from one frame to the next. So the flock takes turns: each step steers one part of
/// it, with the seconds of every part's step, and moves the others on at the velocity they have
/// (`CarriedFlock`).
/// Every particle still moves each step. The parts are blocks of particles in the sort's order,
/// four at 120 Hz and two at 60. Only a flock of `least` or more takes it; a smaller one steps
/// whole.
struct HalfSteer {
    /// The part of a step a turn may be short of one more, since frames are never quite even.
    static let slack: Float = 0.25
    /// The most parts, which a 240 Hz display takes.
    static let most = 8
    /// The particles in a row that take their turn together.
    static let block = 32

    /// The fewest particles stepped by parts: a smaller flock steps whole in the time it has.
    var least = 1_000_000
    /// Steps every particle whole, for the tests and the perf lane to hold the two apart.
    var isOff = false
    /// The seconds between one block's turns, nearly: the parts are as many steps as fit. A
    /// variable for the tests and the perf lane alone.
    var turn: Float = 1 / 30
    /// How many times longer a turn is while nothing strikes the flock (ADR 0565): slow forces lose
    /// nothing by it, and the step of a hit is back to `turn`. 1 never is, for the tests and the
    /// perf lane.
    var restTurns: Float = 2
    /// The steps without a strike before the turns lengthen, so a run of hits keeps them short.
    static let restSteps = 12
    /// How long after a hit starts the turns are shorter, and how short: at `turn` a kick's push
    /// reached the last of the flock 25 ms late and stood out less from the motion round it.
    static let hitSeconds: Float = 0.08
    var hitTurn: Float = 1 / 60
    /// The seconds since a hit started.
    private var sinceHit = Float.infinity
    /// The steps since the last strike.
    private var unstruck = 0
    /// The parts before they last grew, and the steps since, for `next`.
    private var grewFrom = 1
    private var sinceGrown = 0
    private var lastParts = 1
    /// The display's interval, so one late frame doesn't change the parts; nil goes by the
    /// step's own seconds.
    var tick: Float?
    /// The steps since the flock last stepped whole.
    private var count = 0
    /// Those steps' uniforms before `joined`, the latest last, and as many older ones at most.
    private var before: [FlockUniforms] = []

    /// How many parts the flock steps in at a step of `seconds`: 1 is whole. Two long steps in a
    /// row, frames held for two of the display's, go by their own seconds.
    func parts(particles: Float, seconds: Float) -> Int {
        guard !isOff, seconds > 0, particles >= Float(least) else { return 1 }
        let steady = min(seconds, before.last?.motion.x ?? seconds)
        let interval = max(tick ?? steady, steady > 1.5 * (tick ?? steady) ? steady : 0)
        let turn =
            sinceHit < Self.hitSeconds
            ? min(hitTurn, turn) : unstruck >= Self.restSteps ? turn * restTurns : turn
        return min(max(Int(turn / interval + Self.slack), 1), Self.most)
    }

    /// Hears whether the step to come, of `seconds`, strikes the flock, and whether a hit starts
    /// in it.
    mutating func hears(strike: Bool, hit: Bool = false, seconds: Float = 0) {
        unstruck = strike ? 0 : unstruck + 1
        sinceHit = hit ? 0 : sinceHit + seconds
    }

    /// The steer's uniforms for the next part, or nil where the flock steps whole.
    func next(_ u: FlockUniforms) -> FlockUniforms? {
        let parts = parts(particles: u.grid.w, seconds: u.motion.x)
        guard parts > 1 else { return nil }
        // Just after the parts grew, twofold, a part last had its turn as long ago as before.
        let (from, since) = parts > lastParts ? (lastParts, 0) : (grewFrom, sinceGrown)
        let steps = since < from ? min(from, parts) : parts
        var joined = Self.joined(before.suffix(steps - 1), u)
        joined.dense.w = Float(parts * Self.laneParts + count % parts)
        return joined
    }

    /// Notes the step of `u`, before `next` changed them, by a part or whole.
    mutating func stepped(_ u: FlockUniforms, inParts: Bool) {
        guard u.motion.x > 0 else { return }
        guard inParts else {
            (count, before) = (0, [])
            (lastParts, grewFrom, sinceGrown) = (1, 1, 0)
            return
        }
        let parts = parts(particles: u.grid.w, seconds: u.motion.x)
        if parts > lastParts { (grewFrom, sinceGrown) = (lastParts, 0) }
        if parts < lastParts { grewFrom = parts }
        sinceGrown += 1
        lastParts = parts
        count += 1
        before.append(u)
        // Many at a time: each one dropped moves all the rest, 3 KB a step.
        if before.count >= 2 * Self.most { before.removeFirst(Self.most) }
    }

    /// `u` over its own seconds and those of the steps in `earlier`: the accelerations that give
    /// each step its share of a push are the mean of them all, so no part misses any of it, and a
    /// hit's light fades over them all.
    static func joined(_ earlier: ArraySlice<FlockUniforms>, _ u: FlockUniforms) -> FlockUniforms {
        var joined = u
        // With no steps before it, a flock that has just stepped whole takes `u`'s own.
        let steps = earlier + [u]
        let seconds = steps.reduce(0) { $0 + $1.motion.x }
        func mean(_ value: (FlockUniforms) -> Float) -> Float {
            steps.reduce(0) { $0 + value($1) * $1.motion.x } / seconds
        }
        joined.motion.x = seconds
        joined.dense.z = seconds - u.motion.x
        joined.hits.x = steps.reduce(1) { $0 * $1.hits.x }
        joined.kick.y = mean { $0.kick.y }
        joined.breath.x = mean { $0.breath.x }
        joined.snare.x = mean { $0.snare.x }
        joined.kickThrow.x = mean { $0.kickThrow.x }
        joined.hat.x = mean { $0.hat.x }
        joined.swim.y = mean { $0.swim.y }
        joined.swimFeel.y = mean { $0.swimFeel.y }
        joined.thrownPull = steps.reduce(.zero) { $0 + $1.thrownPull * $1.motion.x } / seconds
        joined.thrownPull.w = u.thrownPull.w
        return joined
    }

    /// `dense.w` holds the parts times this, plus the part whose turn it is; 0 is the flock whole.
    static let laneParts = 16

    /// The share of the flock a step of `u` steers.
    static func share(_ u: FlockUniforms) -> Float {
        u.dense.w > 0 ? 1 / Float(Int(u.dense.w) / laneParts) : 1
    }

    /// The threads that cover the part a step of `u` steers: whole blocks.
    static func partThreads(_ u: FlockUniforms) -> Int {
        guard u.dense.w > 0 else { return Int(u.grid.w) }
        let turn = Int(u.dense.w) / laneParts * block
        return (Int(u.grid.w) + turn - 1) / turn * block
    }

    /// Whether particle `id` moves on with no forces this step, for the shaders.
    static let coasts = """
        (u.dense.w > 0.0 && id / \(block)u % (uint(u.dense.w) / \(laneParts)u) \
        != uint(u.dense.w) % \(laneParts)u)
        """
}

extension FlockRenderer {
    /// The uniforms to steer a part of the flock with this step, or nil to steer it whole: also
    /// until the kernel over a list, which the part is, is ready, and where the list's kernels
    /// weren't built.
    func part(of whole: FlockUniforms) -> FlockUniforms? {
        if whole.motion.x > 0 {
            halfSteer.hears(
                strike: isStruck(whole), hit: startsHit, seconds: whole.motion.x)
        }
        var joined = halfSteer.next(whole)
        if let part = joined,
            steerKernel != nil || pipelines.optional[.packFlock] == nil
                || pipelines.optional[.clearPacked] == nil
                || pipelines.optional[.carryFlock] == nil
                || !pipelines.leanSteer(for: part).isPacked
        {
            joined = nil
        }
        halfSteer.stepped(whole, inParts: joined != nil)
        return joined
    }

    /// Whether a kick, a snare or a tom, a comet or a burst starts in this step.
    private var startsHit: Bool {
        guard let direction else { return false }
        return direction.kickWave > 0 || direction.snareTwist != 0 || direction.comet > 0
            || direction.burst > 0
    }

    /// Whether anything sudden pushes or lights the flock in the step of `u`: a hit's own forces, a
    /// shock or a comet, or a pass after the steer but those that hold a form.
    private func isStruck(_ u: FlockUniforms) -> Bool {
        let holds: AfterSteer = [.growth, .outline, .rings, .variety, .light, .world]
        let pushes = [
            u.kick.y, u.kick.z, u.snare.x, u.snare.z, u.kickThrow.x, u.hat.x, u.hat.z,
            u.kickTravel.x, u.release.x, u.lightning.x, u.macro.x, u.pulse.x, u.notes.0.w,
            u.notes.1.w, u.notes.2.w, u.notes.3.w,
        ]
        return pushes.contains { $0 != 0 } || simd_length(u.thrownPull) > 0
            || shocks.contains { $0.shape != .zero } || comets.contains { $0.shape != .zero }
            || !passesAfterSteer(u).isSubset(of: holds)
    }
}
