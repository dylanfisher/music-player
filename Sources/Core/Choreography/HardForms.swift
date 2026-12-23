import Foundation
import simd

/// Hard forms that emerge (ADR 0514, plan entry 4). The owner, round 7, on Traversable Wormhole
/// at 1:29: "flat walls/cubes that collect some particles on them, like grains of sand that
/// just start to make out the hard edges ... mixed in such a way that they sometimes emerge
/// naturally". For a showing a few planes and a corner of a box stand unseen in the flock.
/// Particles that drift against a face settle on it, slide along it and pile toward its hard
/// edges, then let go, each in its own time (`HardFormShaders`).
///
/// How many, where, how tilted and how large come from the track's seed and the count of
/// showings. A showing may start every few bars, likelier on hard, sparse or dark parts and in
/// a look held long, seldom on calm music, and never at a burst or under what holds the whole
/// flock. It comes in over bars and dissolves over more; a kick shakes a few grains loose.
/// Values in, values out.
package struct HardForms {
    /// How often a showing may start, in bars, and the least rest between two.
    static let every: Float = 8
    static let rest: Float = 12
    /// The chance at each, from the part that suits it least to most.
    static let chances: ClosedRange<Float> = 0.06...0.4
    /// How much of the chance the calmest music takes away.
    static let calmCut: Float = 0.85
    /// A showing's bars: coming in, standing and dissolving, and the least seconds of the first
    /// and the last.
    static let rises: ClosedRange<Float> = 1.5...3
    static let stands: ClosedRange<Float> = 6...14
    static let falls: ClosedRange<Float> = 3...6
    static let leastRise: Float = 3
    static let leastFall: Float = 5
    /// How long a showing takes to give way to a drop or to what holds the flock, in seconds.
    static let yieldSeconds: Float = 1.5
    /// How long a kick's shake lasts, in seconds, and under what a new one may start, so the
    /// grains it picks don't change while it acts.
    static let shakeSeconds: Float = 0.12
    static let shaken: Float = 0.1
    package static let mostFaces = 5
    private static let salt: UInt32 = 0x0514_FACE

    /// One flat face: a rectangle from a corner along two square ways, in body radii from the
    /// body's centre.
    package struct Face: Equatable, Sendable {
        package var corner = SIMD3<Float>.zero
        /// The ways in from its hard edge and along it, and how far it reaches each way.
        package var across = SIMD3<Float>(1, 0, 0)
        package var along = SIMD3<Float>(0, 1, 0)
        package var size = SIMD2<Float>.zero
        /// Whether the edge the corner ends is hard too; every other side is torn.
        package var hardEnd = false
        /// How many of the particles near it it takes, 0 to 1.
        package var fill: Float = 0
        /// How far into the showing's rise it starts, 0 to 1.
        package var late: Float = 0
    }

    /// The hard forms now.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the showing is in, 0 for none, which runs nothing.
        package var amount: Float = 0
        package var faces: [Face] = []
        /// The showing's own clock, in seconds.
        package var clock: Float = 0
        /// How hard a kick shakes grains loose now, 0 to 1, and which.
        package var shake: Float = 0
        package var shakes: Int = 0
        /// The noises' seed, under 2^16 so the shader's float holds it exactly.
        package var seed: Float = 0

        package var description: String {
            amount > 0
                ? "amount \(amount) faces \(faces) clock \(clock) shake \(shake) "
                    + "shakes \(shakes) seed \(seed)" : "no hard forms"
        }
    }

    /// A showing as drawn, its lengths in bars.
    struct Draw: Equatable {
        var faces: [Face] = []
        var rise: Float = 0
        var stand: Float = 0
        var fall: Float = 0
        var seed: Float = 0
    }

    /// What a step reads of the music and the look.
    struct Moment {
        var seed: UInt32
        /// How well the part suits a showing (`suit`).
        var suit: Float
        /// Whether one may start: no burst, no build, nothing else in the frame.
        var opens: Bool
        /// How much of the picture is free of what holds the whole flock, 0 to 1.
        var free: Float
        var drops: Bool
        var kick: Float
        var barSeconds: Float
        var lever: Float
        /// What the chance is multiplied by.
        var rare: Float = 1
    }

    private(set) var frame = Frame()
    private(set) var draw: Draw?
    /// How many showings have been considered on the track, which seeds the next.
    private var considered = 0
    /// The bars since one was last considered, less a showing's rest.
    private var waited: Float = 0
    private var elapsed: Float = 0
    private var yields = false
    private var seed: UInt32?
    /// Set by a test or a measure to start a showing as soon as one may.
    var always = false

    /// How well a part suits hard forms, 0 to 1: played hard, sparse, dark, in a look held long,
    /// and seldom where it is calm.
    static func suit(
        partHardness: Float, onsetRate: Float, highs: Float, heldBars: Float, calm: Float
    ) -> Float {
        let sparse = 1 - TrackCharacter.smooth(onsetRate, 1.5...6)
        let dark = 1 - TrackCharacter.smooth(highs, 0.25...0.6)
        let held = TrackCharacter.smooth(heldBars, 8...24)
        let wanted = 0.4 * min(max(partHardness, 0), 1) + 0.2 * sparse + 0.2 * dark + 0.2 * held
        return wanted * (1 - calmCut * TrackCharacter.smooth(calm, 0.4...0.8))
    }

    static func chance(suit: Float, lever: Float) -> Float {
        // The chance's own floor falls with the suit under a fifth, so calm music has few.
        let suit = min(max(suit, 0), 1)
        return min(max(lever, 0), 1) * within(chances, suit) * min(suit / 0.2, 1)
    }

    private static func within(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    /// The showing considered at `moment`, the track's `count`th, or nil for none: from the seed
    /// and the count alone, so it moves no other draw.
    static func drawn(_ moment: Moment, count: Int, always: Bool = false) -> Draw? {
        var random = SeededRandom(
            seed: moment.seed ^ salt ^ (UInt32(truncatingIfNeeded: count) &* 0x9E37_79B9))
        let roll = random.next()
        guard moment.lever > 0,
            always || roll < chance(suit: moment.suit, lever: moment.lever) * moment.rare
        else { return nil }
        var made = Draw()
        made.rise = within(rises, random.next())
        made.stand = within(stands, random.next())
        made.fall = within(falls, random.next())
        made.seed = Float(Int(random.next() * 65_535))
        // A corner of a box, two or three of its faces, or none; and one or two planes alone.
        let roof = random.next()
        let corner = roof < 0.25 ? 0 : roof < 0.7 ? 2 : 3
        let planes = corner == 0 ? 2 : random.next() < 0.6 ? 1 : 2
        if corner > 0 { made.faces += box(&random, faces: corner) }
        for _ in 0..<planes { made.faces += box(&random, faces: 1) }
        // The first comes in at once, the others later, each in its own time.
        for index in made.faces.indices where index > 0 {
            made.faces[index].late = 0.5 * random.next()
        }
        return made
    }

    /// `faces` faces round one corner, 1 for a plane alone, at a place and a tilt of their own,
    /// their sizes uneven.
    private static func box(_ random: inout SeededRandom, faces: Int) -> [Face] {
        let first = FormBody.unit(random.next(), random.next())
        let side = FormBody.square(to: first)
        let turn = 2 * Float.pi * random.next()
        let second = cos(turn) * side + sin(turn) * simd_cross(first, side)
        let third = simd_cross(first, second)
        let ways = [first, second, third]
        let sizes = (0..<3).map { _ in within(0.45...1.15, random.next()) }
        let middle = within(0.05...0.4, random.next()) * FormBody.unit(random.next(), random.next())
        // Its corner is off the middle toward the open side, so the faces cross the body.
        let corner =
            middle - 0.5 * (sizes[0] * first + sizes[1] * second)
            - (faces > 1 ? 0.35 * sizes[2] * third : .zero)
        // Each pair of ways spans a face; the first two share the edge along the second way.
        let pairs = [(0, 1), (2, 1), (0, 2)]
        let hardEnd = random.next() < 0.5
        return pairs.prefix(faces).map { across, along in
            Face(
                corner: corner, across: ways[across], along: ways[along],
                size: SIMD2(sizes[across], sizes[along]), hardEnd: hardEnd || faces == 3,
                // Uneven: about one in four is hardly filled.
                fill: random.next() < 0.25
                    ? within(0.12...0.3, random.next()) : within(0.5...1, random.next()))
        }
    }

    /// Follows the director: every few bars with nothing in the way a showing may start; one
    /// under way rises, stands and dissolves by its own bars, or gives way early.
    mutating func step(_ moment: Moment, dt: Float) {
        guard moment.lever > 0 else {
            (draw, frame, waited, yields, seed) = (nil, Frame(), 0, false, moment.seed)
            return
        }
        if seed != moment.seed { (seed, considered, waited) = (moment.seed, 0, 0) }
        let dt = max(dt, 0)
        let bar = max(moment.barSeconds, 0.1)
        if draw == nil {
            waited += dt / bar
            guard moment.opens, always || waited >= Self.every else { return }
            waited = 0
            considered += 1
            guard let made = Self.drawn(moment, count: considered, always: always) else { return }
            (draw, elapsed, yields) = (made, 0, false)
            (frame.faces, frame.seed, frame.clock) = (made.faces, made.seed, 0)
        }
        guard let draw else { return }
        elapsed += dt
        frame.clock += dt
        let rise = max(draw.rise * bar, Self.leastRise)
        let fall = max(draw.fall * bar, Self.leastFall)
        if moment.drops || moment.free < 0.5 { yields = true }
        let lever = min(max(moment.lever, 0), 1)
        if yields {
            frame.amount -= dt / Self.yieldSeconds
        } else if elapsed < rise + draw.stand * bar {
            frame.amount = min(frame.amount + lever * dt / rise, lever)
        } else {
            frame.amount -= lever * dt / fall
        }
        frame.shake *= Float(exp(Double(-dt / Self.shakeSeconds)))
        if moment.kick > 0, frame.shake < Self.shaken {
            (frame.shake, frame.shakes) = (min(moment.kick, 1), frame.shakes + 1)
        }
        if frame.amount <= 0 {
            (self.draw, frame) = (nil, Frame())
            waited = -(Self.rest - Self.every)
        }
    }
}

extension Director {
    /// Steps the hard forms (`HardForms`) on the part at the map's `position`, after the split,
    /// the cannon and the swimmers' showing, each of which takes the frame from them.
    @inline(never) mutating func stepHardForms(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        let bar = Float(Self.barBeats) * clock.beatSeconds
        let taken = max(
            heldShare(direction), direction.cannon.amount, direction.cellSplit.amount,
            direction.swimmerShowing)
        let free = (1 - min(taken, 1)) * (1 - sleep.depth)
        let before = hardForms.draw
        hardForms.step(
            HardForms.Moment(
                seed: trackSeed,
                suit: HardForms.suit(
                    partHardness: part.hardness(of: shown.hardness),
                    onsetRate: intensity.onsetRate, highs: highs.value, heldBars: sinceLook / bar,
                    calm: shown.calm),
                opens: free > 0.95 && !holdsCadence(direction) && !isIdle,
                free: free, drops: direction.burst > 0, kick: direction.kickWave,
                barSeconds: bar, lever: base.float(.hardForms), rare: answerBudget.quiet.rare),
            dt: dt)
        if before == nil, let draw = hardForms.draw {
            note("hard forms: \(draw.faces.count) faces over \(Int(draw.stand)) bars")
        }
        direction.hardForms = hardForms.frame
    }
}
