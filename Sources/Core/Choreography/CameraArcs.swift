import Foundation
import simd

/// Eased turns of 1 to 4 beats along a sphere round what the camera looks at, one running into the next
/// (plan entry 26 D, ADR 0633). The owner: "we can play with more relatively quick smooth/eased panning
/// style motions in a spherical shape around a subject, and chaining these together in unique ways".
///
/// Each arc sets off at the speed the last one left at and bends from its way by a drawn angle, so what a
/// chain draws, a loop, an S or a way back, is only what the bends add up to. Whether another follows is
/// drawn as each begins, from the part's energy and the track's own lean, less the more the camera has turned
/// lately (`spent`), which fades. The last comes to rest, or on hard music may end in a cut. In a
/// loop the draws are the bar's it repeats (`LoopDraw`). Values in, values out.
struct CameraArcs {
    /// One arc: how far it goes to the camera's right and up, in radians, over `seconds`, from the speed
    /// it starts at to the one it leaves at, in radians a second.
    struct Arc: Equatable {
        var turn: SIMD2<Float>
        var from: SIMD2<Float>
        var to = SIMD2<Float>.zero
        var seconds: Float
        var elapsed: Float = 0
        var end = End.rests
        /// Whether it only brings a chain to rest.
        var settles = false

        /// How far it has gone, and how fast it goes, `elapsed` into it.
        var gone: SIMD2<Float> {
            let s = min(elapsed / seconds, 1)
            return SIMD2(
                ShotMove.run(turn.x, at: s, from: from.x * seconds, to: to.x * seconds),
                ShotMove.run(turn.y, at: s, from: from.y * seconds, to: to.y * seconds))
        }
        var speed: SIMD2<Float> { speed(at: min(elapsed / seconds, 1)) }
        func speed(at s: Float) -> SIMD2<Float> {
            SIMD2(
                ShotMove.runSlope(turn.x, at: s, from: from.x * seconds, to: to.x * seconds),
                ShotMove.runSlope(turn.y, at: s, from: from.y * seconds, to: to.y * seconds))
                / seconds
        }
    }

    /// How an arc ends.
    enum End: Equatable { case goesOn, rests, cuts }

    /// What a step reads.
    struct Moment {
        var beat: Float
        /// The seconds to the next beat, and those there are before a drop gathers.
        var toBeat: Float
        var room: Float
        /// The part's energy, 0 to 1; whether the music may cut; and the chance's share.
        var energy: Float
        var mayCut: Bool
        var share: Float
    }

    /// The fastest an arc turns, in radians a second. The comfort ceiling of the slow moves
    /// (`Tune.cameraTurnCeiling`) doesn't hold it, since it is quick on purpose.
    static let ceiling: Float = 1.5
    /// Its mean speed, in a quiet part and in a loud one, and the least it lasts.
    static let speeds: ClosedRange<Float> = 0.3...0.85
    static let least: Float = 0.5
    static let beats = 4
    /// How far it may bend from the last one's way, in radians, and how much of the last bend it keeps.
    static let bend: Float = 2.2
    static let keeps: Float = 0.35
    /// The share of its mean speed it leaves at where another follows.
    static let leaves: ClosedRange<Float> = 0.4...1.1
    /// The chance of a chain on a bar's first beat and of one more arc, at the most, and how likely the last
    /// arc on hard music ends in a cut.
    static let starts: Float = 1
    static let follows: Float = 0.95
    static let endsInCut: Float = 0.35
    /// How much likelier a chain starts from a cut.
    static let afterCut: Float = 1.6
    /// The turning, in radians, that takes the wish to turn down by e, and the seconds it fades over.
    static let spends: Float = 3
    static let fades: Float = 24
    /// How far each track leans to them, drawn once.
    static let leanings: ClosedRange<Float> = 0.35...1
    static let salt: UInt32 = 0x26D0_A2C5
    /// The slot of a loop's draw, the bars between a chain and its return, and how far each return
    /// makes the next less likely.
    static let slot: UInt32 = 3
    static let apart = 4
    static let wear: Float = 0.08
    /// The log's words for a chain that ended.
    static let note = "camera arcs: "

    let seed: UInt32
    /// How far they are played (Camera Arcs), 0 to 1.
    var share: Float
    private let lean: Float
    private var random: SeededRandom
    private(set) var arc: Arc?
    private(set) var spent: Float = 0
    private var way: Float = 0
    private var bent: Float = 0
    /// The arcs and the turning of the chain under way, and of one that ended this step.
    private(set) var chain = (arcs: 0, turned: Float(0))
    private(set) var ended: (arcs: Int, turned: Float)?

    init(seed: UInt32, share: Float = 0) {
        (self.seed, self.share) = (seed, share)
        random = SeededRandom(seed: seed ^ Self.salt)
        lean = BoundOutline.within(Self.leanings, random.next())
    }

    /// Whether a chain has the camera.
    var isOn: Bool { arc != nil }

    /// How much the music asks for them now, 0 to 1.
    func wish(_ energy: Float) -> Float {
        lean * (0.35 + 0.65 * energy) * exp(-spent / Self.spends)
    }

    /// Fades what was spent.
    mutating func fade(dt: Float) {
        ended = nil
        spent *= exp(-dt / Self.fades)
    }

    /// Draws whether a chain starts now, from `drawn` where a loop has its own draw, and starts it.
    mutating func start(_ moment: Moment, drawn: SeededRandom?, fromCut: Bool) {
        guard arc == nil else { return }
        if let drawn { random = drawn }
        let (any, way, sense) = (random.next(), random.next(), random.next())
        let chance = moment.share * Self.starts * wish(moment.energy)
        guard any < chance * (fromCut ? Self.afterCut : 1) else { return }
        (self.way, bent, chain) = (2 * .pi * way, Self.bend * 0.5 * (2 * sense - 1), (0, 0))
        next(moment, from: .zero)
    }

    /// The next arc, from the speed the last one left at. The same count of numbers each time.
    private mutating func next(_ moment: Moment, from speed: SIMD2<Float>) {
        let (long, quick, bend, leaving, more, cut) = (
            random.next(), random.next(), random.next(), random.next(), random.next(),
            random.next()
        )
        let beats = 1 + min(Int(long * Float(Self.beats)), Self.beats - 1)
        let seconds = ShotMove.arriving(
            Float(beats) * moment.beat, least: Self.least, timeToBeat: moment.toBeat,
            beat: moment.beat)
        let side = 2 * bend - 1
        bent = Self.keeps * bent + Self.bend * side * abs(side).squareRoot()
        way += bent
        let toward = SIMD2(cos(way), sin(way))
        let mean = BoundOutline.within(Self.speeds, 0.5 * moment.energy + 0.5 * quick)
        // Another needs its own time, and the time to come to rest, before a drop gathers.
        let goesOn =
            more < moment.share * Self.follows * pow(wish(moment.energy), 0.2)
            && moment.room > seconds + Float(Self.beats + 1) * moment.beat
        let end: End =
            goesOn ? .goesOn : moment.mayCut && cut < moment.share * Self.endsInCut ? .cuts : .rests
        let leaves = end == .rests ? 0 : BoundOutline.within(Self.leaves, leaving)
        go(
            Arc(
                turn: toward * mean * seconds, from: speed, to: toward * mean * leaves,
                seconds: seconds, end: end))
    }

    /// Starts `arc`, shorter as far as it takes to stay under the ceiling.
    private mutating func go(_ arc: Arc) {
        var arc = arc
        func fastest() -> Float {
            (0...16).map { simd_length(arc.speed(at: Float($0) / 16)) }.max()!
        }
        while fastest() > 0.98 * Self.ceiling, simd_length(arc.turn) > 1e-3 {
            (arc.turn, arc.to) = (arc.turn * 0.9, arc.to * 0.9)
        }
        self.arc = arc
        chain.arcs += 1
    }

    /// Brings a chain that something else needs the camera from to rest, over about a beat.
    mutating func settle(beat: Float) {
        guard let last = arc, !last.settles else { return }
        let seconds = max(beat, Self.least)
        arc = Arc(
            turn: 0.5 * seconds * last.speed, from: last.speed, seconds: seconds, settles: true)
    }

    /// Ends the chain where it is, for a cut or a move that takes the camera on: its speed.
    mutating func leave() -> SIMD2<Float> {
        guard let arc else { return .zero }
        self.arc = nil
        ended = chain
        return arc.speed
    }

    /// Steps the chain: how far it turned the camera, and whether it ended in a cut.
    mutating func step(_ moment: Moment, dt: Float) -> (turn: SIMD2<Float>, cuts: Bool) {
        guard var arc else { return (.zero, false) }
        let before = arc.gone
        arc.elapsed += dt
        var turn = arc.gone - before
        let left = arc.elapsed - arc.seconds
        self.arc = arc
        var cuts = false
        if left >= 0 {
            cuts = arc.end == .cuts && moment.mayCut
            switch arc.end {
            case .goesOn: next(moment, from: arc.to)
            case .cuts where !cuts: settle(beat: moment.beat)
            case .rests, .cuts: (self.arc, ended) = (nil, chain)
            }
            // What the step has left is the next one's.
            self.arc?.elapsed = left
            turn += self.arc?.gone ?? .zero
        }
        spent += simd_length(turn)
        chain.turned += simd_length(turn)
        return (turn, cuts)
    }
}

extension ShotMove {
    /// Where a value that goes `delta` is, `s` of the way through, from one speed to another, both in its
    /// units over the whole move: a minimum-jerk curve that may leave at a speed as well as start at one.
    static func run(_ delta: Float, at s: Float, from: Float, to: Float) -> Float {
        moved(delta, along: .minimumJerk, at: s, speed: from)
            + to * s * s * s * (-4 + s * (7 - 3 * s))
    }

    /// How fast that value goes there.
    static func runSlope(_ delta: Float, at s: Float, from: Float, to: Float) -> Float {
        minimumJerkSlope(delta, at: s, speed: from) + to * s * s * (-12 + s * (28 - 15 * s))
    }
}

extension CameraCuts {
    /// Steps the arcs, where `rate` is how readily the camera cuts at all, `free` that nothing else holds
    /// it and `away` that another move takes it on.
    mutating func stepArcs(
        _ moment: Moment, dt: Float, rate: Float, free: Bool, away: Bool, barDue: Bool
    ) {
        if arcs.seed != seed {
            let speed = arcs.leave()
            arcs = CameraArcs(seed: seed, share: arcs.share)
            if speed != .zero { laid.home(at: speed) }
        }
        arcs.fade(dt: dt)
        let cut = frame.cut
        if cut {
            _ = arcs.leave()
        } else if away, arcs.isOn {
            // The move takes the camera on from the speed it has.
            laid.home(at: arcs.leave())
        }
        let ahead = moment.timeToBeat.map { $0 < 0.5 * moment.beatSeconds ? $0 : 0 } ?? 0
        let now = CameraArcs.Moment(
            beat: moment.beatSeconds, toBeat: ahead,
            room: moment.toPreparation ?? .infinity, energy: course.energy * (1 - still),
            mayCut: free && tier == .hard && !loop.isOn,
            share: min(arcs.share, 1) * min(2 * rate, 1) * micro.grounds(course.energy))
        if arcs.isOn {
            if !free { arcs.settle(beat: moment.beatSeconds) }
            let (turn, cuts) = arcs.step(now, dt: dt)
            laid.move(by: turn)
            if cuts {
                jump(moment)
                laid.level()
            }
        } else if free, !away, !laid.goesHome, barDue, now.share > 0,
            now.room > Float(2 * CameraArcs.beats) * moment.beatSeconds
        {
            arcs.start(now, drawn: arcDraw(moment, ahead: ahead), fromCut: cut)
        }
    }

    /// The bar's own draw, or that of the bar it repeats in a loop; nil with no bars read.
    private func arcDraw(_ moment: Moment, ahead: Float) -> SeededRandom? {
        guard let heard = loop.heard else { return nil }
        let half = heard.seconds + Double(ahead + 0.5 * moment.beatSeconds)
        guard let bar = heard.draw.loops.bar(at: half) else { return nil }
        let origin = heard.draw.origin(
            of: bar, slot: CameraArcs.slot, apart: CameraArcs.apart, wear: CameraArcs.wear)
        return heard.draw.random(origin, slot: CameraArcs.slot)
    }
}
