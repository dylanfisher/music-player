import Foundation
import simd

/// Ikebana's design ideas as a composition any scene can take on (ADR 0523, plan entry 4t).
/// The owner: "our main goal is unique and asymettrical compositions", growth "in any
/// direction", and not "to look like a flower composition, but instead the design and
/// aesthetic philosphy". What is taken from it is the empty space that counts as much as the
/// form, mass on one side, and taking away; no line, ratio, angle or picture is copied.
///
/// Some showings of a look, drawn per change of look from a stream of the track's seed, hold
/// the body at a place off the frame's center: any way round the frame, from a small mass far
/// out in a dark field to one larger than the frame, cut by its edge (`Placement`). Each also
/// draws how uneven the body's bound is, how its parts share it, and how much of the rest pares
/// back, often none of it.
/// The place is held, not drifted through, until the look changes, and the body grows unevenly
/// out of its own edge meanwhile, with the music's course (`BodyGrowth`, ADR 0525).
///
/// One owner a value while a showing is in: the place stands in for the body's drift and the
/// lead's aim (`CameraRig`), its size for the fill the camera floor frames
/// (`CameraFloor.placed`), and the ambience's push to keep a calm frame lit gives way
/// (`Ambience.emptied`). A view from inside has no aim: none starts there, and one that is in
/// goes. It eases in and out as one slow motion, and is gone before a drop. Ikebana scales the
/// chance and how far a showing goes; at 0 none is drawn and the director is as before, bit
/// for bit. Values in, values out.
package struct Ikebana {
    /// Where a showing holds the body on the frame, and how large.
    package struct Placement: Equatable, Sendable, CustomStringConvertible {
        /// How far the place holds, 0 to 1.
        package var share: Float = 0
        /// The unit way from the frame's center, x to the right, y up.
        package var way = SIMD2<Float>(1, 0)
        /// How much of the frame's half height the body's reach takes, over 1 for a body
        /// larger than the frame.
        package var fill: Float = CameraFloor.fill
        /// How far out the body stands between the nearest and the farthest its size allows.
        package var off: Float = 0
        /// How the body grows out of its own edge while the place holds.
        package var growth = BodyGrowth()

        package init() {}

        init(share: Float, way: SIMD2<Float>, fill: Float, off: Float) {
            (self.share, self.way, self.fill, self.off) = (share, way, fill, off)
        }

        package var description: String {
            share == 0 ? "no place" : "\(share) way \(way) fill \(fill) off \(off) grown \(growth)"
        }

        /// The body's center on a frame of `aspect`, in frame halves, with its reach framed at
        /// `fill`. The nearest place leaves at least half of the frame's side across from the
        /// body empty; the farthest keeps a small body's center in the frame and part of a
        /// large one.
        package func aim(aspect: Float, fill: Float) -> SIMD2<Float> {
            let edge = min(aspect / max(abs(way.x), 1e-3), 1 / max(abs(way.y), 1e-3))
            let near = max(Ikebana.nearest * edge, fill - Ikebana.emptied * edge)
            let far = max(Ikebana.farthest * edge, near + Ikebana.play * edge)
            return way * (near + (far - near) * off) / SIMD2(aspect, 1)
        }

        /// The renderer's copy eased toward the director's `target` by `share`: the place is
        /// taken whole while none shows, and stays where it is as one goes. `facing` is the
        /// camera's right, up and back, which set where a second mass comes in.
        static func follow(
            _ shown: Placement, toward target: Placement, by share: Float, facing: simd_float3x3
        ) -> Placement {
            var followed = shown
            followed.share += (target.share - shown.share) * share
            if target.share == 0 {
                if followed.share < 1e-4 { followed.share = 0 }
                return followed
            }
            let by = shown.share == 0 ? 1 : share
            let way = shown.way + (target.way - shown.way) * by
            followed.way = simd_length(way) > 1e-3 ? simd_normalize(way) : target.way
            followed.fill += (target.fill - shown.fill) * by
            followed.off += (target.off - shown.off) * by
            followed.growth = target.growth
            // The second mass keeps the place it came in at.
            followed.growth.second.at =
                shown.share == 0
                ? facing * target.growth.second.from : shown.growth.second.at
            return followed
        }
    }

    /// One drawn showing.
    struct Drawn: Equatable {
        var place = Placement()
        /// How much the rest pares back, 0 for none of it.
        var pare: Float = 0
        /// The bound's stretch and its lobes' depth, and how far the bound takes them.
        var stretch: Float = 0
        var lobes: Float = 0
        var uneven: Float = 0
        /// How far apart the body's parts lie, and how many, under 2 for one far smaller than
        /// the other.
        var apart: Float = 0
        var parts: Float = 2
    }

    enum Stage { case idle, waiting, growing, holding, falling }

    /// The chance a look is a showing where the music suits it least and most.
    static let chances: ClosedRange<Float> = 0.15...0.3
    /// The body's size on the frame, drawn evenly in its logarithm.
    static let fills: ClosedRange<Float> = 0.4...1.7
    /// The nearest and the farthest the body's center stands from the frame's, as shares of
    /// the way to the frame's edge; how much of that way stays empty across from a large body;
    /// and the least play between the two.
    static let nearest: Float = 0.3
    static let farthest: Float = 0.8
    static let emptied: Float = 0.5
    static let play: Float = 0.2
    /// The share of showings that pare the rest back, and how far.
    static let pareChance: Float = 0.6
    static let pares: ClosedRange<Float> = 0.3...1
    /// The bound's stretch and its lobes' depth, past what `BoundOutline` draws, and how far
    /// the bound takes them on any music.
    static let stretches: ClosedRange<Float> = 0.1...0.5
    static let lobes: ClosedRange<Float> = 0.2...0.6
    static let unevens: ClosedRange<Float> = 0.6...1
    /// The body's parts, in place of `FormBody`'s even split, which comes and goes: in calm
    /// music the flock gathers well inside its bound, so its outline alone leaves it a ball.
    static let aparts: ClosedRange<Float> = 0.3...1
    static let parts: ClosedRange<Float> = 1.15...2.6
    /// The bars a showing eases in and out over, and the least seconds of either.
    static let easeBars: Float = 4
    static let leastSeconds: Float = 6
    /// How long a drawn showing waits for a view from outside, in seconds.
    static let waitSeconds: Float = 10
    /// The bars before a drop by which a showing is gone, and the seconds a showing must have
    /// left to hold for one to start.
    static let clearBars: Float = 1
    static let leastHold: Float = 10
    /// How far outside the camera stands for a showing to start, and under which it goes.
    static let outside: Float = 0.9
    static let inside: Float = 0.6
    /// What a whole paring takes away of the swimmers and the tracers.
    static let swimmersCut: Float = 0.75
    static let tracersCut: Float = 0.7
    /// The stream's salt, apart from the director's own and every other showing's draw.
    static let salt: UInt32 = 0x0523_1CEB

    /// What a step reads of the music and the view.
    struct Moment {
        var changes: Int
        var seed: UInt32
        /// The look's formation, which says how its body grows.
        var formation = Formation.field
        /// How well the music suits a showing, 0 to 1.
        var suit: Float
        /// How calm it is, 0 to 1.
        var calm: Float = 0
        /// How far the camera is outside the flock, 0 to 1, with nothing else holding it: a
        /// pause's rest has a look of its own.
        var outside: Float
        /// Seconds to the next drop, infinite with none known; whether a drop is here now, or
        /// a build toward one is heard.
        var toDrop: Float = .infinity
        var drops = false
        var beat: Float
        /// The body's length and droop the music asks for (`GrowthCourse.target`).
        var growth = SIMD2<Float>(GrowthCourse.part.lowerBound, 0)
        /// The body's own growth with no composition, whose field a showing goes on from.
        var free = FreeGrowth.Frame()
    }

    private(set) var stage = Stage.idle
    private(set) var active = Drawn()
    private var next: Drawn?
    /// How far the showing is in, before the lever, 0 to 1.
    private(set) var shown: Float = 0
    private var from: Float = 0
    private var clock: Float = 0
    private var seconds: Float = 1
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    /// The growths' draws, in a stream of their own, the shown one, and its field's drift.
    private var growing = SeededRandom(seed: 1)
    private(set) var growth = BodyGrowth()
    private(set) var drift = SIMD3<Float>.zero
    private(set) var course = GrowthCourse()
    private var seed: UInt32?
    private var lever: Float = 0
    /// How calm the music is now, through the ambience's gate, 1 for all calm music: a showing
    /// slows and gathers the flock as far as it isn't.
    private var calm: Float = 0
    /// Set by a test or a measure to make every showing one, from its next step.
    var always = false { didSet { seed = nil } }

    /// How well the music suits a showing, 0 to 1: calm and sparse, and all of it in a
    /// breakdown or a slow build's `hold`.
    static func suit(calm: Float, energy: Float, isBreakdown: Bool, hold: Float) -> Float {
        let quiet = 0.5 * min(max(calm, 0), 1) + 0.5 * (1 - min(max(energy, 0), 1))
        return isBreakdown ? 1 : max(quiet, min(hold, 1))
    }

    /// The chance a look at `suit` is a showing under Ikebana `lever`.
    static func chance(suit: Float, lever: Float) -> Float {
        min(max(lever, 0), 1)
            * (chances.lowerBound + (chances.upperBound - chances.lowerBound) * suit)
    }

    private static func within(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    /// Whether a showing is in or waits to come in: no look round from inside starts.
    var holds: Bool { stage != .idle || next != nil }

    /// How far the showing is in, under the lever.
    var share: Float { shown * lever }

    /// The same count of numbers each draw, whatever it decides, so a showing's draw depends
    /// on the music at that showing alone.
    private mutating func draw(chance: Float) -> Drawn? {
        let roll = random.next()
        let angle = 2 * Float.pi * random.next()
        let fill =
            Self.fills.lowerBound
            * pow(Self.fills.upperBound / Self.fills.lowerBound, random.next())
        let off = random.next()
        let (pares, pare) = (random.next() < Self.pareChance, random.next())
        let drawn = Drawn(
            place: Placement(
                share: 0, way: SIMD2(cos(angle), sin(angle)), fill: fill, off: off),
            pare: pares ? Self.within(Self.pares, pare) : 0,
            stretch: Self.within(Self.stretches, random.next()),
            lobes: Self.within(Self.lobes, random.next()),
            uneven: Self.within(Self.unevens, random.next()),
            apart: Self.within(Self.aparts, random.next()),
            parts: Self.within(Self.parts, random.next()))
        return always || roll < chance ? drawn : nil
    }

    /// Follows the director a frame of `dt`: a new track or change of look draws again, and a
    /// showing that is in goes before the next one comes.
    mutating func step(_ moment: Moment, lever: Float, dt: Float) {
        self.lever = min(max(lever, 0), 1)
        calm = TrackCharacter.smooth(moment.calm, Ambience.calmRange)
        course.step(toward: moment.growth, beat: moment.beat, dt: dt)
        guard lever > 0 else {
            (stage, next, shown) = (.idle, nil, 0)
            return
        }
        if moment.seed != seed || moment.changes != changes {
            if moment.seed != seed {
                random = SeededRandom(seed: moment.seed ^ Self.salt)
                growing = SeededRandom(seed: moment.seed ^ BodyGrowth.salt)
            }
            (seed, changes) = (moment.seed, moment.changes)
            next = draw(chance: Self.chance(suit: moment.suit, lever: lever))
            leave()
        }
        seconds = max(
            Self.easeBars * Float(Director.barBeats) * moment.beat, Self.leastSeconds)
        let clear = Self.clearBars * Float(Director.barBeats) * moment.beat
        if moment.drops || moment.toDrop < seconds + clear || moment.outside < Self.inside {
            if stage != .waiting { leave() }
        }
        clock += max(dt, 0)
        if stage == .idle, let next {
            (active, self.next, stage, clock) = (next, nil, .waiting, 0)
            (growth, drift) = BodyGrowth.drawn(&growing, against: active.place.way)
            growth = growth.shaped(for: moment.formation)
        }
        growth.place += drift * max(dt, 0)
        switch stage {
        case .idle: shown = 0
        case .waiting:
            let room = moment.toDrop > 2 * seconds + clear + Self.leastHold
            if moment.outside > Self.outside, room, !moment.drops {
                (stage, clock) = (.growing, 0)
                if moment.free.share > 0 {
                    (growth.place, drift) = (moment.free.growth.place, moment.free.drift)
                }
            } else if clock >= Self.waitSeconds {
                stage = .idle
            }
        case .growing:
            shown = Self.eased(clock / seconds)
            if clock >= seconds { stage = .holding }
        case .holding: shown = 1
        case .falling:
            shown = from * (1 - Self.eased(clock / seconds))
            if clock >= seconds { (stage, shown) = (.idle, 0) }
        }
    }

    /// Starts the showing's ease out from where it is, or drops one that hasn't started.
    private mutating func leave() {
        switch stage {
        case .growing, .holding: (stage, clock, from) = (.falling, 0, shown)
        case .waiting: stage = .idle
        case .idle, .falling: break
        }
    }

    private static func eased(_ x: Float) -> Float {
        let x = min(max(x, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// `direction` with the showing in by its share: the body's place, its bound more uneven,
    /// and what pares back.
    /// A camera drifted `near` to it, 0 to 1 (`FarView`), sees it larger, so it keeps its light.
    func apply(to direction: inout Direction, near: Float = 0) {
        let share = share
        guard share > 0 else { return }
        direction.body.place = active.place
        direction.body.place.share = share
        direction.body.place.growth = growth
        direction.body.place.growth.length *= course.shown.x
        direction.body.place.growth.share = Self.figured(growth.share, direction.look.shape)
        // The camera frames the body's reach, so its size on the frame goes with the length:
        // the camera holds, and the body is seen to grow and fall back.
        direction.body.place.fill *= course.shown.x.squareRoot()
        direction.body.place.growth.droop = course.shown.y
        direction.look.shape.within *= 1 - min(direction.look.shape.cells, 1) * share
        let uneven = active.uneven * share
        direction.body.outline.amount += max(uneven - direction.body.outline.amount, 0)
        direction.body.outline.stretch += (active.stretch - direction.body.outline.stretch) * share
        direction.body.outline.lobes += (active.lobes - direction.body.outline.lobes) * share
        direction.body.apart += (active.apart - direction.body.apart) * share
        direction.body.parts += (active.parts - direction.body.parts) * share
        gather(&direction, by: share * (1 - calm))
        // A small body holds as many particles on far fewer pixels: its light comes down, so
        // what is in it still shows.
        var small = min(active.place.fill / CameraFloor.fill, 1)
        small += (1 - small) * near
        direction.light *= 1 + (small - 1) * share
        let pare = active.pare * share
        guard pare > 0 else { return }
        // A look the swimmers or the tracers are the subject of keeps them.
        let subject = min(2 * direction.swimmerShowing / SwimmerShowing.depths.lowerBound, 1)
        direction.swimmers.share *= 1 - Self.swimmersCut * pare * (1 - subject)
        if direction.tracers < 1 { direction.tracers *= 1 - Self.tracersCut * pare }
    }
}

extension Director {
    /// Steps the composition (`Ikebana`) on the part at the map's `position`, nil with none,
    /// and takes `direction` toward it. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepIkebana(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        let toDrop = position.flatMap { at in
            plan?.events.first { $0.seconds > at && $0.isDrop }.map { Float($0.seconds - at) }
        }
        // The cells are half seen from inside only to fill the frame, which a composition's
        // place does instead.
        var shape = direction.look.shape
        shape.within *= 1 - min(shape.cells, 1)
        let outside =
            CameraFloor.placeable(shape, organic: direction.shapeOrganic)
            * (1 - direction.camera.explore) * (1 - min(heldShare(direction), 1))
            * (1 - sleep.depth)
        ikebana.step(
            Ikebana.Moment(
                changes: looks.changes, seed: trackSeed, formation: looks.look.formation,
                suit: Ikebana.suit(
                    calm: shown.calm, energy: part.energy, isBreakdown: cues.isBreakdown,
                    hold: answerBudget.quiet.hold),
                calm: shown.calm, outside: outside, toDrop: toDrop ?? .infinity,
                drops: sinceBurst < clock.beatSeconds
                    || (position == nil && build.value > 0.5),
                beat: clock.beatSeconds,
                growth: GrowthCourse.target(
                    plan: plan, position: position, live: intensity.value,
                    isBreakdown: cues.isBreakdown),
                free: direction.body.free),
            lever: base.float(.ikebana), dt: dt)
        // A free body lengthens and hangs with the music as a composition's does.
        direction.body.free.growth.length *= ikebana.course.shown.x
        direction.body.free.growth.droop = ikebana.course.shown.y
        if ikebana.share > 0 {
            shapes.body.free.adopt(ikebana.growth, drift: ikebana.drift)
        }
        ikebana.apply(to: &direction, near: farView.frame.near)
        ambience.emptied = ikebana.share
        direction.ikebana = ikebana.share
    }
}
