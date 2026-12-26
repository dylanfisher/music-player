import Choreography
import Foundation
import simd

/// The flock's forces at about 20 steps a second, whatever the display's rate (ADR 0536, ADR
/// 0558, ADR 0612). A big flock's steer and the passes after it take most of the frame, and the
/// forces change little from one frame to the next. So the flock takes turns: each step steers one
/// part of it, with the seconds of every part's step, and moves the others on at the velocity they
/// have (`CarriedFlock`).
/// Every particle still moves each step. The parts are blocks of particles in the sort's order,
/// six at 120 Hz and three at 60. Only a flock of `least` or more takes it; a smaller one steps
/// whole.
struct HalfSteer {
    /// The part of a step a turn may be short of one more, since frames are never quite even.
    static let slack: Float = 0.25
    /// The most parts, which a 240 Hz display takes.
    static let most = 16
    /// The particles in a row that take their turn together.
    static let block = 32

    /// The fewest particles stepped by parts: a smaller flock steps whole in the time it has.
    var least = 1_000_000
    /// Steps every particle whole, for the tests and the perf lane to hold the two apart.
    var isOff = false
    /// The seconds between one block's turns, nearly: the parts are as many steps as fit. A
    /// variable for the tests and the perf lane alone.
    var turn: Float = 1 / 20
    /// The same with nothing striking the flock, where slower forces don't show; and while a flash
    /// travels, whose light a part takes at its turns alone, while a burst or a comet
    /// scatters the flock, which flew wider with longer ones, or while a hit runs that no strike
    /// gives.
    static let restTurn: Float = 1 / 15
    static let shortTurn: Float = 1 / 30
    /// The seconds between the times a part feels the hits, at its turn or by a strike between two
    /// (`HitStrike`), in the `strikeSeconds` after one starts, and how long a hit no strike gives
    /// shortens the turns.
    static let hitTurn: Float = 1 / 60
    static let hitSeconds: Float = 0.08
    /// How long the strikes give a hit: past `hitSeconds`, where turns alone smeared what a kick
    /// adds over the next one's start (ADR 0612).
    static let strikeSeconds: Float = 0.14
    /// The steps with nothing striking the flock before it rests: the steps a turn's hits cover.
    static let restSteps = 12
    /// Whether the hits are struck between the turns; off, for the tests, the turns shorten.
    var strikes = true
    /// Strikes with every hit's code in the kernel, for the tests to hold the two apart.
    var strikesWhole = false
    /// Whether what strikes is all in `HitStrike`; the turns shorten for a hit that isn't.
    private var isPlain = false
    /// Whether the turns stay at `shortTurn` with the strikes between them.
    private var staysShort = false

    /// A strike of one part: its uniforms, and those and the comets, empty for none, of the last
    /// time the part felt the hits.
    struct Strike {
        var u: FlockUniforms
        var was: FlockUniforms
        var comets: [Comet]
    }
    /// This step's.
    private(set) var struck: [Strike] = []
    /// The seconds since a hit started.
    private var sinceHit = Float.infinity
    /// The steps since the last strike.
    private var unstruck = 0
    /// The display's interval, so one late frame doesn't change the parts; nil goes by the
    /// step's own seconds.
    var tick: Float?
    /// The steps since the flock last stepped whole.
    private var count = 0

    /// A part of the flock, one of `parts`.
    private struct Part {
        var parts: Int
        var number: Int
        /// Whether all of `other` is in it.
        func holds(_ other: Part) -> Bool {
            other.parts % parts == 0 && other.number % parts == number
        }
    }
    /// A step the flock took in parts: its uniforms before `joined`, its comets, the part steered
    /// and those struck.
    private struct Step {
        var u: FlockUniforms
        var comets: [Comet]
        var steered: Part
        var struck: [Part]
    }
    /// The latest last, and at most as many older ones.
    private var before: [Step] = []
    /// The parts `next` took, for `stepped` to note.
    private var taken: (steered: Part, struck: [Part])?

    /// How many steps of `seconds` fit in `turn`. Two long steps in a row, frames held for two of
    /// the display's, go by their own seconds.
    private func fitting(_ turn: Float, _ seconds: Float) -> Int {
        let steady = min(seconds, before.last?.u.motion.x ?? seconds)
        let interval = max(tick ?? steady, steady > 1.5 * (tick ?? steady) ? steady : 0)
        return min(max(Int(turn / interval + Self.slack), 1), Self.most)
    }

    /// Whether nothing has struck the flock for a while, and whether a hit has just started.
    private var rests: Bool { unstruck >= Self.restSteps }
    private var isHit: Bool { sinceHit < Self.hitSeconds }
    /// Whether the strikes still give a hit between the turns.
    private var isStruck: Bool { sinceHit < Self.strikeSeconds }

    /// How many parts the flock steps in at a step of `seconds`: 1 is whole.
    func parts(particles: Float, seconds: Float) -> Int {
        guard !isOff, seconds > 0, particles >= Float(least) else { return 1 }
        if isHit || !rests, !isPlain || !strikes {
            return fitting(min(isHit ? Self.hitTurn : Self.shortTurn, turn), seconds)
        }
        if rests, !isStruck { return fitting(max(Self.restTurn, turn), seconds) }
        let whole = fitting(staysShort ? min(Self.shortTurn, turn) : turn, seconds)
        // An even number, which the strikes can halve.
        return whole > 3 ? whole - whole % 2 : whole
    }

    /// The steps from one time a part feels the hits to the next, of its `parts`; nil where a part
    /// feels them at its turns alone.
    private func between(parts: Int, seconds: Float) -> Int? {
        guard strikes, isPlain, isStruck else { return nil }
        let steps = min(fitting(Self.hitTurn, seconds), parts)
        return (1...steps).last { parts % $0 == 0 }
    }

    /// Hears whether the step to come, of `seconds`, strikes the flock, whether a hit starts in
    /// it, whether what strikes is `plain`, all of it in `HitStrike`, and whether the turns stay
    /// `short` all the same.
    mutating func hears(
        strike: Bool, hit: Bool = false, plain: Bool = false, short: Bool = false,
        seconds: Float = 0
    ) {
        (isPlain, staysShort) = (plain, short)
        unstruck = strike ? 0 : unstruck + 1
        sinceHit = hit ? 0 : sinceHit + seconds
    }

    /// The steer's uniforms for the next part, or nil where the flock steps whole.
    mutating func next(_ u: FlockUniforms) -> FlockUniforms? {
        (struck, taken) = ([], nil)
        let parts = parts(particles: u.grid.w, seconds: u.motion.x)
        guard parts > 1 else { return nil }
        let part = Part(parts: parts, number: count % parts)
        // Just after the parts grew, a part last had its turn as long ago as before.
        let steps = since(part, most: parts) { $0.steered.holds(part) }
        let hits = min(sinceFelt(part), steps)
        var joined = Self.joined(before.suffix(steps - 1).map(\.u), u, hits: hits)
        joined.dense.w = Float(parts * Self.laneParts + part.number)
        var others: [Part] = []
        if let between = between(parts: parts, seconds: u.motion.x) {
            for ago in stride(from: between, to: parts, by: between) {
                let other = Part(parts: parts, number: (count + parts - ago) % parts)
                let steps = sinceFelt(other)
                guard steps <= before.count else { continue }
                var u = Self.joined(before.suffix(steps - 1).map(\.u), u, hits: steps)
                u.dense.w = Float(parts * Self.laneParts + other.number)
                let was = before[before.count - steps]
                struck.append(Strike(u: u, was: was.u, comets: was.comets))
                others.append(other)
            }
        }
        taken = (part, others)
        return joined
    }

    /// How many steps ago the last step that `took` was, `most` if none was sooner.
    private func since(_ part: Part, most: Int, _ took: (Step) -> Bool) -> Int {
        for (ago, step) in before.suffix(most - 1).reversed().enumerated() where took(step) {
            return ago + 1
        }
        return most
    }

    /// The steps whose hits `part` has yet to feel, this one among them.
    private func sinceFelt(_ part: Part) -> Int {
        since(part, most: part.parts) { step in
            step.steered.holds(part) || step.struck.contains { $0.holds(part) }
        }
    }

    /// Notes the step of `u`, before `next` changed them, by a part or whole.
    mutating func stepped(_ u: FlockUniforms, inParts: Bool, comets: [Comet] = []) {
        guard u.motion.x > 0 else { return }
        guard inParts, let taken else {
            (count, before, struck) = (0, [], [])
            return
        }
        count += 1
        before.append(
            Step(u: u, comets: comets, steered: taken.steered, struck: taken.struck))
        // Many at a time: each one dropped moves all the rest, 3 KB a step.
        if before.count >= 2 * Self.most { before.removeFirst(Self.most) }
    }

    /// `u` over its own seconds and those of the steps in `earlier`: the accelerations that give
    /// each step its share of a push are the mean of them all, so no part misses any of it, and a
    /// hit's light fades over them all. Of a hit's own pushes only the last `hits` steps' count,
    /// where a strike gave the earlier ones.
    static func joined(
        _ earlier: [FlockUniforms], _ u: FlockUniforms, hits: Int
    ) -> FlockUniforms {
        var joined = u
        // With no steps before it, a flock that has just stepped whole takes `u`'s own.
        let steps = earlier + [u]
        let seconds = steps.reduce(0) { $0 + $1.motion.x }
        let hits = steps.suffix(hits)
        func push(_ value: (FlockUniforms) -> Float) -> Float {
            hits.reduce(0) { $0 + value($1) * $1.motion.x } / seconds
        }
        joined.motion.x = seconds
        joined.dense.z = seconds - u.motion.x
        joined.hits.x = hits.reduce(1) { $0 * $1.hits.x }
        joined.swimMusic.z = 1 - push { _ in 1 }
        joined.release.x *= push { _ in 1 }
        joined.kick.y = push { $0.kick.y }
        joined.breath.x = push { $0.breath.x }
        joined.breath.z = push { $0.breath.z }
        joined.snare.x = push { $0.snare.x }
        joined.kickThrow.x = push { $0.kickThrow.x }
        joined.hat.x = push { $0.hat.x }
        joined.roam.0.x = push { $0.roam.0.x }
        joined.swim.y = push { $0.swim.y }
        joined.swimFeel.y = push { $0.swimFeel.y }
        joined.thrownPull = hits.reduce(.zero) { $0 + $1.thrownPull * $1.motion.x } / seconds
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
                strike: isStruck(whole), hit: startsHit, plain: isPlain(whole),
                short: events.scatter > 0 || comets.contains { $0.shape != .zero }
                    || passesAfterSteer(whole).contains(.flash),
                seconds: whole.motion.x)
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
        halfSteer.stepped(
            whole, inParts: joined != nil,
            comets: comets.contains { $0.shape != .zero } ? comets : [])
        return joined
    }

    /// Whether a kick, a snare or a tom, a comet or a burst starts in this step.
    private var startsHit: Bool {
        guard let direction else { return false }
        return direction.kickWave > 0 || direction.snareTwist != 0 || direction.comet > 0
            || direction.burst > 0
    }

    /// Whether a strike gives all of what a hit does in the step of `u` that the flock feels sooner
    /// than at its turn.
    private func isPlain(_ u: FlockUniforms) -> Bool {
        let passes = passesAfterSteer(u)
        // The flock's own time takes a turn's pushes back whole, and a chain finds its first place
        // after the strike.
        let isHeld = passes.contains(.localTime) && !passes.isDisjoint(with: .sudden)
        return pipelines.optional[.strikeParticles] != nil
            && u.kickTravel.x == 0 && !passes.contains(.rifts) && !isHeld
            && !detonation.starts
    }

    /// Whether anything sudden pushes or lights the flock in the step of `u`: a hit's own forces, a
    /// shock or a comet, or a pass after the steer but those that hold a form.
    private func isStruck(_ u: FlockUniforms) -> Bool {
        let holds: AfterSteer = [.growth, .outline, .rings, .variety, .light, .world]
        let pushes = [
            u.kick.y, u.kick.z, u.snare.x, u.snare.z, u.kickThrow.x, u.hat.x, u.hat.z,
            u.kickTravel.x, u.release.x, u.lightning.x, u.macro.x, u.pulse.x, u.notes.0.w,
            u.notes.1.w, u.notes.2.w, u.notes.3.w, u.roam.0.x,
        ]
        return pushes.contains { $0 != 0 } || simd_length(u.thrownPull) > 0
            || shocks.contains { $0.shape != .zero } || comets.contains { $0.shape != .zero }
            || !passesAfterSteer(u).isSubset(of: holds)
    }
}
