import Foundation
import simd

/// Rift punches (ADR 0499, plan entry 4m). The owner, round 9, on peakgabber at 2:05: "the
/// driving synth sound just punches holes through the middle of the frame ... hole punching
/// should be done in interesting ways where its not just the middle ... unique rifts, not just
/// consistent circles"; on Eastman at 2:08, "the piano holes are punched in the middle". A
/// note's glint and its punch push the flock away from the line of sight through the note's
/// place on the frame, a place near the frame's middle for the middle keys, so each opened a
/// round tunnel through the body there. Under Rift Punches the steer drops those two pushes
/// (their light stays) and each such note opens a rift instead: at a place of its own on the
/// body, drawn from the track's stream, off the body's centre and away from the last rift's
/// place round the frame, shaped as a short bent line the flock is pushed away from, which
/// the renderer tears with a noise of place and stretches along each particle's flow
/// (`RiftPunchShaders`). Some rifts, likelier after a slow note, keep a small push that eases
/// away over bars while the rift widens, so the parted regions drift apart. Values in, values
/// out; the places are in body radii on the camera's frame, which the renderer turns into the
/// world.
package struct RiftPunches {
    /// The rifts the steer reads at once: a new note takes the slot pushing least now.
    package static let slots = 4
    /// How far from the body's centre a rift's place lies across the frame, in body radii,
    /// drawn as a square root so most lie toward the far end; and how far toward or away
    /// from the eye.
    static let across: ClosedRange<Float> = 0.35...0.85
    static let depth: Float = 0.5
    /// The least turn round the frame's middle from the last rift's place to the next.
    static let leastTurn: Float = .pi / 3
    /// How flat a rift's place is: its height on the frame is this share of its width.
    static let flat: Float = 0.8
    /// A rift's half length and width, in body radii, and its bend at its middle as a share
    /// of its half length.
    static let halfLengths: ClosedRange<Float> = 0.2...0.5
    static let widths: ClosedRange<Float> = 0.07...0.13
    static let bends: ClosedRange<Float> = 0.15...0.6
    /// How far an axis leans toward or away from the eye: little, so its length shows.
    static let axisDepth: Float = 0.5
    /// The seconds a punch rises over, and the seconds it falls over, drawn per rift.
    static let riseSeconds: Float = 0.08
    static let openSeconds: ClosedRange<Float> = 0.3...0.6
    /// A note this soon after the last is the same run: it strengthens the last rift while that is
    /// open.
    static let runSeconds: Float = 0.12
    /// The chance a rift drifts apart, from just after the last note to a slow note's gap.
    static let driftChances: ClosedRange<Float> = 0.1...0.5
    static let slowGaps: ClosedRange<Float> = 0.25...1.5
    /// A drifting rift's bars, its push's share of the punch's, and how far its width grows
    /// over them, as a share of the width it opened at.
    static let driftBars: ClosedRange<Float> = 2...6
    static let driftShares: ClosedRange<Float> = 0.1...0.25
    static let widen: Float = 1.5
    /// The most rifts drifting at once, so a quick punch always finds a slot that has closed.
    static let mostDrifting = 2
    /// In a whole hold (`QuietBuild`): the bars from one rift to the next, a note between them
    /// keeping its light alone, and the share of its push and length a rift gives up.
    static let quietBars: Float = 2
    static let quietCut: Float = 0.6
    /// The stream's own salt, so drawing it moves no other pick.
    static let salt: UInt32 = 0x0499_A1F7

    /// One rift as the renderer reads it.
    package struct Rift: Equatable, Sendable {
        /// Its middle, in body radii from the body's centre: across the frame, up it, and
        /// toward the eye.
        package var place = SIMD3<Float>.zero
        /// Its long way, unit, on the same frame; and its bend, the move of its middle off
        /// the straight line, in body radii, across the long way.
        package var axis = SIMD3<Float>.zero
        package var bend = SIMD3<Float>.zero
        /// Its half length and width, in body radii; the width widens as it drifts.
        package var length: Float = 0
        package var width: Float = 0
        /// Its push now, 0 for none: Rift Punches times its note's size times its course.
        package var strength: Float = 0
        /// The share of the push that is the punch's own, which lights what it hits.
        package var punch: Float = 0
        /// Its tearing noise's seed, under 2^16 so the shader's float holds it exactly.
        package var seed: Float = 0
        var age: Float = 0
        var open: Float = 0
        /// 0 for a rift that closes at once.
        var driftSeconds: Float = 0
        var driftShare: Float = 0
        var size: Float = 0
        var opened: Float = 0
    }

    /// The rifts now.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var rifts = [Rift](repeating: Rift(), count: RiftPunches.slots)
        /// The edge of the rift a note struck this step opened or strengthened, on the outer
        /// side of its bend, placed as a rift is, where the note's light starts (ADR 0460);
        /// nil on any other step.
        package var edge: SIMD3<Float>?

        package init() {}

        package var description: String {
            let open = rifts.filter { $0.strength > 0 }
            return open.isEmpty
                ? "no rifts"
                : open.map { "\($0.place) \($0.strength)" }.joined(separator: " ")
        }
    }

    private(set) var frame = Frame()
    /// How many rifts have been drawn, and the last one's turn round the frame's middle.
    private(set) var count = 0
    private var turn: Float = 0
    private var random = SeededRandom(seed: 1)
    private var trackSeed: UInt32?
    private var strikes: Int?
    private var sinceNote = Float.infinity
    private var sinceRift = Float.infinity
    private var last: Int?

    /// Steps `dt`: `strikes` is the piano's count of notes struck, and `light` the newest
    /// note's light where it is a glint or a punch, 0 where its answer is another; `lever`
    /// is Rift Punches, `bar` a bar's seconds, `seed` the track's and `quiet` how far a slow
    /// build is held.
    mutating func step(
        strikes: Int, light: Float, lever: Float, bar: Float, seed: UInt32, quiet: Float = 0,
        dt: Float
    ) {
        if seed != trackSeed {
            random = SeededRandom(seed: seed ^ Self.salt)
            (trackSeed, self.strikes, last, sinceNote) = (seed, nil, nil, .infinity)
            frame = Frame()
        }
        frame.edge = nil
        for index in frame.rifts.indices { advance(index, lever: lever, dt: dt) }
        sinceNote += dt
        sinceRift += dt
        let struck = self.strikes != nil && strikes != self.strikes
        self.strikes = strikes
        guard struck, light > 0 else { return }
        // One that has closed is no rift to strengthen.
        let joined = last.flatMap {
            sinceNote < Self.runSeconds && frame.rifts[$0].size > 0 ? $0 : nil
        }
        if quiet > 0, joined == nil, sinceRift < quiet * Self.quietBars * bar { return }
        let size = (0.5 + 0.5 * min(light, 1)) * (1 - Self.quietCut * quiet)
        if let joined {
            frame.rifts[joined].size = max(frame.rifts[joined].size, size)
        } else {
            open(size: size, gap: sinceNote, bar: bar, quiet: quiet)
            sinceRift = 0
        }
        sinceNote = 0
        advance(last!, lever: lever, dt: 0)
        let rift = frame.rifts[last!]
        frame.edge = rift.place + rift.bend + simd_normalize(rift.bend) * rift.width
    }

    /// A new rift of `size` after a gap of `gap` seconds since the last note, in the slot
    /// pushing least; shorter, and seldom drifting, as far as it is `quiet`.
    private mutating func open(size: Float, gap: Float, bar: Float, quiet: Float) {
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        turn +=
            count == 0
            ? 2 * .pi * random.next()
            : drawn(
                Self.leastTurn...(2 * .pi - Self.leastTurn))
        count += 1
        let out =
            Self.across.lowerBound
            + (Self.across.upperBound - Self.across.lowerBound) * random.next().squareRoot()
        var rift = Rift()
        rift.place = SIMD3(
            out * cos(turn), Self.flat * out * sin(turn), Self.depth * (2 * random.next() - 1))
        let way = 2 * Float.pi * random.next()
        rift.axis = simd_normalize(
            SIMD3(cos(way), sin(way), Self.axisDepth * (2 * random.next() - 1)))
        rift.length = drawn(Self.halfLengths) * (1 - Self.quietCut * quiet)
        let side = simd_cross(
            rift.axis,
            simd_normalize(SIMD3(random.next(), random.next(), random.next()) - 0.5 + 1e-3))
        rift.bend = simd_normalize(side) * drawn(Self.bends) * rift.length
        rift.opened = drawn(Self.widths)
        rift.width = rift.opened
        rift.open = drawn(Self.openSeconds)
        rift.seed = Float(UInt32(random.next() * 65_535))
        rift.size = size
        let slow = min(
            max(
                (gap - Self.slowGaps.lowerBound)
                    / (Self.slowGaps.upperBound - Self.slowGaps.lowerBound), 0), 1)
        let chance =
            Self.driftChances.lowerBound
            + (Self.driftChances.upperBound - Self.driftChances.lowerBound) * slow
        let drifting = frame.rifts.filter { $0.driftSeconds > 0 && $0.strength > 0 }.count
        if random.next() < chance * (1 - quiet) && drifting < Self.mostDrifting {
            rift.driftSeconds = drawn(Self.driftBars) * bar
            rift.driftShare = drawn(Self.driftShares)
        }
        let slot = frame.rifts.indices.min { frame.rifts[$0].strength < frame.rifts[$1].strength }!
        frame.rifts[slot] = rift
        last = slot
    }

    /// Ages rift `index` by `dt` and sets its push and width from its course.
    private mutating func advance(_ index: Int, lever: Float, dt: Float) {
        var rift = frame.rifts[index]
        guard rift.size > 0 else { return }
        rift.age += dt
        let rising = Self.smooth(rift.age / Self.riseSeconds)
        let punch = rising * (1 - Self.smooth((rift.age - Self.riseSeconds) / rift.open))
        var drift: Float = 0
        if rift.driftSeconds > 0 {
            let course = (rift.age - Self.riseSeconds) / rift.driftSeconds
            drift = rift.driftShare * rising * (1 - Self.smooth(course))
            rift.width = rift.opened * (1 + Self.widen * Self.smooth(course))
        }
        rift.strength = lever * rift.size * (punch + drift)
        rift.punch = punch + drift > 0 ? punch / (punch + drift) : 0
        if rift.strength <= 0 && rift.age > Self.riseSeconds { rift = Rift() }
        frame.rifts[index] = rift
    }

    /// 0 to 1 over `x` from 0 to 1, eased at both ends; 0 before and 1 after.
    static func smooth(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

extension Director {
    /// Steps the rift punches (`RiftPunches`) on the piano's notes, after its glints and
    /// answers, and gives `direction` the rifts. At Rift Punches 0 nothing steps and
    /// `direction` keeps none. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepRiftPunches(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.riftPunch)
        guard lever > 0 else { return }
        let kind = PianoForm.Kind(rawValue: Int(direction.pianoLanes.kinds.x))
        let punches = kind == .glint || kind == .punch
        rifts.step(
            strikes: piano.strikeCount, light: punches ? direction.glints[2] : 0, lever: lever,
            bar: Float(Director.barBeats) * clock.beatSeconds, seed: trackSeed,
            quiet: answerBudget.quiet.hold, dt: dt)
        direction.riftPunches = rifts.frame
    }
}
