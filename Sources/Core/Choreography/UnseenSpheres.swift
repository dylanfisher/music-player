import Foundation
import simd

/// Spheres nothing draws (ADR 0544, plan entry 4v): each pulls the flock in, stops it at a hard
/// surface and gives some of it back, so its edge is the particles that land, slide round or
/// bounce (`UnseenSphereShaders`). A set is any number of them, drawn from the track's seed and
/// the count of sets: how many, how unequal, where, how each moves, pulls, bounces, holds,
/// spins and hides what is behind it.
///
/// By hand only so far: `roll` lets the set there go and brings the next in, a sphere at a time.
/// Each grows from nothing, stands, and lets its particles go before it shrinks away. Values in,
/// values out.
package struct UnseenSpheres {
    /// The most the pass takes at once, a set coming in over one going among them.
    package static let most = 12
    /// The largest radius of a set, in body radii: of one alone, and of many.
    static let alone: ClosedRange<Float> = 0.24...0.46
    static let among: ClosedRange<Float> = 0.2...0.36
    /// The least a sphere of a set may be.
    static let least: Float = 0.07
    /// The share of the flock that falls to the largest there may be.
    static let draws: ClosedRange<Float> = 0.1...0.3
    /// The share of the flock the largest may keep inside, and how fast it circles in there, in
    /// body radii a second.
    static let keeps: ClosedRange<Float> = 0.002...0.16
    static let paces: ClosedRange<Float> = 0.35...1.5
    /// How far off the body's middle one may stand, in body radii.
    static let reach: Float = 0.8
    /// How long one takes to come in and to go, and how long a set by hand stands, in seconds.
    static let rises: ClosedRange<Float> = 2.5...5
    static let falls: ClosedRange<Float> = 2.5...4
    static let stands: ClosedRange<Float> = 45...80
    /// The most seconds after the first that another of its set starts.
    static let late: Float = 4
    /// How far into its going a sphere pulls and holds nothing, so its particles leave a sphere
    /// still there and not one shrunk under them.
    static let letsGo: Float = 0.45
    /// The seconds after its start over which it comes to hide what is behind it: before
    /// particles have landed on it, a dark disc would look cut out.
    static let hides: ClosedRange<Float> = 3...8
    /// How fast a pair falls together, in seconds.
    static let meets: Float = 14
    private static let salt: UInt32 = 0x0544_BA11
    /// The surface's own, so a set keeps its other values whatever this draws.
    private static let softSalt: UInt32 = 0x0549_50F7
    private static let insideSalt: UInt32 = 0x0549_1D1E

    /// One sphere as the pass takes it, in body radii and seconds.
    package struct Sphere: Equatable, Sendable {
        /// Its own number, the same as long as it stands and no other's; whole, for a float.
        package var id: Float = 0
        package var place = SIMD3<Float>.zero
        package var radius: Float = 0
        /// The speed what falls to it from afar would land at, in body radii a second.
        package var pull: Float = 0
        /// The share of a landing's speed the liveliest particle keeps, turned back.
        package var bounce: Float = 0
        /// How long a particle stays on it, in seconds, on average; 0 holds none.
        package var hold: Float = 0
        /// Its axis, as long as the radians a second it turns what it holds.
        package var spin = SIMD3<Float>.zero
        /// How much of the light behind it it takes away, 0 to 1.
        package var hiding: Float = 0
        /// How soft its surface is: 0 for one crisp all round, 1 for one that frays.
        package var soft: Float = 0
        /// The share of the flock that falls to it, 0 to 1.
        package var draws: Float = 0
        /// The share of the flock it may keep inside, of those it draws.
        package var keeps: Float = 0
        /// How fast they circle in there, in body radii a second.
        package var pace: Float = 0
        /// How far apart their ways are and how much they are stirred, 0 for a disc to 1.
        package var wild: Float = 0
        /// How much of its middle they stay clear of, in its radii.
        package var eye: Float = 0
    }

    /// How many a set has and how they stand, for its label.
    enum Arrangement: String, CaseIterable, Sendable {
        case still, drifting, circling, meeting
    }

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var spheres: [Sphere] = []
        /// How far the furthest in of them is, 0 to 1: the panel's marker, and what the flock's
        /// other forces give way by.
        package var amount: Float = 0
        /// The clock of the particles' own turns on them, in seconds.
        package var clock: Float = 0

        package init() {}

        package var description: String {
            spheres.isEmpty
                ? "no spheres" : "amount \(amount) clock \(clock) spheres \(spheres)"
        }
    }

    /// A sphere's course as drawn.
    struct Drawn: Equatable {
        /// Itself at its fullest, where it starts.
        var sphere = Sphere()
        /// The axis it circles the body's middle about, as long as the radians a second.
        var turn = SIMD3<Float>.zero
        /// How far it wanders, in body radii, and its wander's own phase.
        var drift: Float = 0
        var phase: Float = 0
        /// Where it falls to, nil for one that stays.
        var meets: SIMD3<Float>?
        var late: Float = 0
        var rise: Float = 3
        var stand: Float = 60
        var fall: Float = 3
    }

    /// A set as drawn.
    struct Draw: Equatable {
        var arrangement = Arrangement.still
        var spheres: [Drawn] = []
    }

    private struct Standing {
        var drawn: Drawn
        var age: Float = 0
        /// Seconds since it began to go, nil while it stands.
        var going: Float?
        /// How far in it was then.
        var from: Float = 1
    }

    package private(set) var frame = Frame()
    /// What the last set is, for the window's label: "3 spheres, circling".
    private var label = "no spheres"
    package var caption: LookCaption { LookCaption(lines: [label]) }
    private var standing: [Standing] = []
    private var sets: UInt32 = 0
    private var ids: Int = 0

    package init() {}

    private static func at(_ share: Float, _ range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * share
    }

    /// The `count`th set of the track's `seed`.
    static func drawn(seed: UInt32, count: UInt32) -> Draw {
        var random = SeededRandom(seed: seed ^ salt ^ (count &* 0x9E37_79B9))
        var made = Draw()
        let roll = random.next()
        let number =
            switch roll {
            case ..<0.34: 1
            case ..<0.56: 2
            case ..<0.8: 3 + Int(random.next() * 3)
            default: 6 + Int(random.next() * Float(most - 5))
            }
        let ways: [Arrangement] =
            number == 2 ? [.meeting, .circling, .still, .meeting] : [.still, .drifting, .circling]
        made.arrangement = ways[Int(random.next() * Float(ways.count))]
        let largest = at(random.next(), number == 1 ? alone : among)
        // How fast sizes fall off: a set of nearly one size, or one large among specks.
        let unequal = at(random.next(), 0.35...1.6)
        let close = random.next()
        let pull = at(random.next(), 1.1...2.6)
        let hidden = random.next()
        let axis = FormBody.unit(random.next(), random.next())
        let turn = at(random.next(), 0.1...0.35) * (random.next() < 0.5 ? -1 : 1)
        for index in 0..<number {
            var one = Drawn()
            let share = pow(1 - Float(index) / Float(number) * at(random.next(), 0.7...1), unequal)
            one.sphere.radius = max(largest * share, least)
            one.sphere.place = place(for: one, among: made.spheres, close: close, &random)
            // A small one pulls less, so a large one near it starves it.
            one.sphere.pull =
                pull * at(random.next(), 0.6...1.3)
                * (one.sphere.radius / alone.upperBound).squareRoot()
            // Most give little back; about a third throw off much of what lands.
            one.sphere.bounce = random.next() < 0.33 ? at(random.next(), 0.5...0.9) : 0.25
            one.sphere.hold = at(pow(random.next(), 2), 2...14)
            let way = FormBody.unit(random.next(), random.next())
            one.sphere.spin = at(random.next(), 0.3...2.4) * way
            // Of a set that hides, some hide less; about one set in four hides nothing.
            one.sphere.hiding =
                hidden < 0.25 ? 0 : min(at(random.next(), 0.55...1.35), 1)
            one.phase = 40 * random.next()
            one.drift = made.arrangement == .drifting ? at(random.next(), 0.05...0.2) : 0.02
            if made.arrangement == .circling { one.turn = turn * axis }
            one.late = index == 0 ? 0 : late * random.next()
            one.rise = at(random.next(), rises)
            one.stand = at(random.next(), stands)
            one.fall = at(random.next(), falls)
            made.spheres.append(one)
        }
        var surface = SeededRandom(seed: seed ^ softSalt ^ (count &* 0x9E37_79B9))
        for index in made.spheres.indices {
            // One in about fifteen is near crisp.
            made.spheres[index].sphere.soft = 1 - 0.95 * pow(surface.next(), 7)
            // A larger sphere draws more, and none most of the flock.
            made.spheres[index].sphere.draws =
                at(surface.next(), draws) * (made.spheres[index].sphere.radius / alone.upperBound)
        }
        var inside = SeededRandom(seed: seed ^ insideSalt ^ (count &* 0x9E37_79B9))
        for index in made.spheres.indices {
            // Some nearly empty, some full, by a draw of their own; a small one keeps few.
            let size = made.spheres[index].sphere.radius / alone.upperBound
            made.spheres[index].sphere.keeps = min(
                at(pow(inside.next(), 1.3), keeps) * pow(size, 1.5),
                made.spheres[index].sphere.draws)
            made.spheres[index].sphere.pace = at(inside.next(), paces)
            made.spheres[index].sphere.wild = inside.next()
            made.spheres[index].sphere.eye = at(inside.next(), 0.04...0.3)
        }
        if made.arrangement == .meeting { meet(&made.spheres, about: turn * axis) }
        return made
    }

    /// A place for `one` clear of those `among` it, or as near one as it gets in some tries.
    private static func place(
        for one: Drawn, among: [Drawn], close: Float, _ random: inout SeededRandom
    ) -> SIMD3<Float> {
        guard !among.isEmpty else {
            return at(random.next(), 0.05...0.5) * FormBody.unit(random.next(), random.next())
        }
        var best = SIMD3<Float>.zero
        var room = -Float.infinity
        for _ in 0..<12 {
            let far = reach * pow(random.next(), 1 / 3)
            let tried = far * FormBody.unit(random.next(), random.next())
            let gap =
                among.map {
                    simd_distance($0.sphere.place, tried) - $0.sphere.radius - one.sphere.radius
                }.min() ?? 0
            // Past a gap of its own, no further off counts: close sets stay close.
            let wanted = min(gap, 0.03 + 0.3 * close)
            if wanted > room { (best, room) = (tried, wanted) }
        }
        return best
    }

    /// Has the pair fall together about its middle until it touches, circling as it does.
    private static func meet(_ pair: inout [Drawn], about turn: SIMD3<Float>) {
        guard pair.count == 2 else { return }
        let (a, b) = (pair[0].sphere, pair[1].sphere)
        // The larger moves less.
        let share = b.radius / (a.radius + b.radius)
        let middle = a.place + share * (b.place - a.place)
        let along = simd_normalize(b.place - a.place)
        let touch = (a.radius + b.radius) * 1.04
        pair[0].meets = middle - share * touch * along
        pair[1].meets = middle + (1 - share) * touch * along
        for index in pair.indices { (pair[index].turn, pair[index].late) = (turn, 0) }
    }

    /// Lets the set there go and brings in the next of the track's `seed`.
    package mutating func roll(seed: UInt32) {
        sets &+= 1
        for index in standing.indices { letGo(index) }
        let set = Self.drawn(seed: seed, count: sets)
        label =
            set.spheres.count == 1
            ? "1 sphere" : "\(set.spheres.count) spheres, \(set.arrangement.rawValue)"
        if standing.count + set.spheres.count > Self.most {
            // The ones longest gone make room.
            standing.sort { ($0.going ?? 0) < ($1.going ?? 0) }
            standing.removeLast(standing.count + set.spheres.count - Self.most)
        }
        for drawn in set.spheres {
            ids = ids % 4095 + 1
            var one = Standing(drawn: drawn)
            one.drawn.sphere.id = Float(ids)
            standing.append(one)
        }
    }

    /// Lets every sphere go.
    package mutating func giveWay() {
        for index in standing.indices { letGo(index) }
    }

    private mutating func letGo(_ index: Int) {
        guard standing[index].going == nil else { return }
        standing[index].from = Self.risen(standing[index])
        standing[index].going = 0
    }

    private static func risen(_ one: Standing) -> Float {
        TrackCharacter.smooth(one.age - one.drawn.late, 0...one.drawn.rise)
    }

    /// Steps the spheres by `dt` at the lever, with the panel's `hides` over their own hiding.
    package mutating func step(hides: SphereHiding, lever: Float, dt: Float) {
        guard lever > 0 else {
            if !standing.isEmpty || frame != Frame() {
                (standing, frame, label) = ([], Frame(), "no spheres")
            }
            return
        }
        guard dt > 0, !standing.isEmpty else { return }
        frame.clock += dt
        for index in standing.indices {
            standing[index].age += dt
            if let going = standing[index].going {
                standing[index].going = going + dt
            } else if standing[index].age > standing[index].drawn.late + standing[index].drawn.stand
            {
                letGo(index)
            }
        }
        standing.removeAll { ($0.going ?? 0) >= $0.drawn.fall }
        guard !standing.isEmpty else {
            frame = Frame()
            return
        }
        frame.amount = 0
        frame.spheres = standing.compactMap { one in
            let gone = min((one.going ?? 0) / one.drawn.fall, 1)
            let size =
                (one.going == nil ? Self.risen(one) : one.from)
                * (1 - TrackCharacter.smooth(gone, Self.letsGo...1))
            guard size > 0 else { return nil }
            let holds = 1 - TrackCharacter.smooth(gone, 0...Self.letsGo)
            var sphere = one.drawn.sphere
            sphere.place = Self.place(of: one.drawn, at: one.age)
            sphere.radius *= size
            sphere.pull *= min(size * 2, 1) * holds * min(lever, 1)
            sphere.hold *= holds > 0.5 ? 1 : 0
            // Going, it lets out a few at a time what it kept.
            sphere.keeps *= holds
            let hid: Float =
                switch hides {
                case .director: sphere.hiding
                case .always: 1
                case .never: 0
                }
            sphere.hiding =
                hid * TrackCharacter.smooth(one.age - one.drawn.late, Self.hides) * holds
            frame.amount = max(frame.amount, min(size, holds) * min(lever, 1))
            return sphere
        }
    }

    /// Where `drawn` is at `age`: circling, falling to where it meets and wandering a little.
    static func place(of drawn: Drawn, at age: Float) -> SIMD3<Float> {
        var place = drawn.sphere.place
        if let meets = drawn.meets {
            // Falling, so it starts slowly and lands at its fastest.
            let fallen = min(age / Self.meets, 1)
            place += (meets - place) * fallen * fallen
        }
        let speed = simd_length(drawn.turn)
        if speed > 0 {
            place = simd_quatf(angle: speed * age, axis: drawn.turn / speed).act(place)
        }
        let (a, phase) = (0.21 * age, drawn.phase)
        let wander = SIMD3(sin(a + phase), sin(0.83 * a + 2.1 * phase), sin(1.13 * a + 3.7 * phase))
        return place + drawn.drift * wander
    }
}

/// Whether the unseen spheres take the light from what is behind them.
package enum SphereHiding: String, TuneChoice {
    case director, always, never

    package var label: String { rawValue.capitalized }
}

extension Director {
    /// How far the orbs' pull, spin and push give way to a whole sphere: they drag the particles
    /// off it and through it.
    private static let sphereOrbs: Float = 0.7

    /// Steps the unseen spheres (`UnseenSpheres`) after the split, the cannon and the swimmers'
    /// showing, and has the orbs give way to them.
    @inline(never) mutating func stepUnseenSpheres(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        unseenSpheres.step(
            hides: base.choice(.sphereHiding, as: SphereHiding.self),
            lever: base.float(.unseenSpheres), dt: dt)
        direction.unseenSpheres = unseenSpheres.frame
        let amount = direction.unseenSpheres.amount
        guard amount > 0 else { return }
        direction.orbAttraction *= 1 - Self.sphereOrbs * amount
        direction.orbSpin *= 1 - Self.sphereOrbs * amount
        direction.orchestrated.orbRepulsion *= 1 - amount
    }
}
