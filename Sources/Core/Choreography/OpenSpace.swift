import Foundation
import simd

/// What is usually out in the empty part of a view from outside (plan entry 4w, ADR 0578). The
/// owner: "often we want the sense that it is one dense shape on a bigger infinite canvas".
///
/// Some of the particles that may leave the body (`LargerWorld`) are called out one by one, on calm
/// music too, and gather loosely about up to three uneven masses. Each showing of a look draws how
/// many, and each mass's share, how far out it lies, how long and how wide it is, from ranges wide
/// enough that one may be an offshoot of the body, a small far mass, a haze of loose particles or a
/// stream off the frame's edge. Now and then a showing draws next to nothing. `OpenSpaceView`
/// places them in the view.
package struct OpenSpace {
    /// One mass as drawn, in shares of the room between the body's edge and the frame's.
    package struct Mass: Equatable, Sendable {
        /// Its share of those out.
        package var share: Float = 0
        /// The angle on the frame it would lie at, and how far it holds to that over the emptiest
        /// way there is, 0 to 1.
        var angle: Float = 0
        var holds: Float = 0
        /// How far out its middle lies: 0 at the body's edge, 1 at the frame's.
        var out: Float = 0
        /// How far it reaches along its way and across it, and toward the eye or away.
        var length: Float = 0
        var width: Float = 0
        var depth: Float = 0
        /// How far its long side is turned from the way out, in radians.
        var slant: Float = 0
    }

    package struct Frame: Equatable, Sendable {
        /// The share of `LargerWorld.most` out in a view that is mostly empty.
        package var share: Float = 0
        /// The share of them a hit in a loud part throws off.
        package var thrown: Float = 0
        /// The showing's own number, which strews its masses anew.
        package var showing: Float = 0
        package var masses = [Mass](repeating: Mass(), count: OpenSpace.masses)
        var visit = Visit()
    }

    /// Some of what is out there called past the camera in a view from far off (`FarView`, ADR 0596).
    /// The smallest mass with any in it gets a place beyond the eye, to one side of it, and each
    /// particle makes for its own spot there at its own pace, so they pass one after another.
    struct Visit: Equatable, Sendable {
        var isOn = false
        /// Which side of the eye they pass, round the frame, and how far off it, in the world.
        var angle: Float = 0
        var aside: Float = 0

        static let asides: ClosedRange<Float> = 0.45...0.85
        /// How far past the eye its middle lies, and half its length and its width.
        static let past: Float = 0.7
        static let length: Float = 1.1
        static let width: Float = 0.35
        /// How fast its way turns round the body, a second.
        static let turning: Float = 0.35
        /// The least share of what is out that is worth calling.
        static let least: Float = 0.1
    }

    package static let masses = 3
    /// The share of showings with next to nothing out there, and what the rest draw.
    static let bare: Float = 0.15
    static let shares: ClosedRange<Float> = 0.25...0.7
    /// How far a track leans to more or fewer.
    static let leans: ClosedRange<Float> = 0.7...1.2
    static let outs: ClosedRange<Float> = 0.3...1.1
    static let lengths: ClosedRange<Float> = 0.25...1.1
    static let widths: ClosedRange<Float> = 0.15...0.7
    static let depths: ClosedRange<Float> = -0.5...0.35
    /// The energy a part needs for its hits to throw them, and the most of them one hit does.
    static let loud: ClosedRange<Float> = 0.5...0.85
    static let mostThrown: Float = 0.22
    /// How long a new showing's masses take to follow, and their number.
    static let seconds: Float = 7
    static let salt: UInt32 = 0x0578_0A5E

    private(set) var frame = Frame()
    private var drawn = Frame()
    private var seed: UInt32?
    private var changes = 0
    private var lean: Float = 1
    private var random = SeededRandom(seed: 1)

    private static func lerp(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    /// The same count of numbers each time, whatever they are.
    private mutating func draw() {
        let isBare = random.next() < Self.bare
        let share = lean * Self.lerp(Self.shares, random.next())
        drawn.share = isBare ? 0.02 : share
        frame.showing = Float(Int(random.next() * 4096))
        let first = 2 * Float.pi * random.next()
        var total: Float = 0
        for index in 0..<Self.masses {
            let roll = random.next()
            // The first two are always some of it, the third often little.
            let part = index == 0 ? 0.4 + 0.6 * roll : index == 1 ? 0.25 + 0.6 * roll : roll * roll
            // The second leans to the side across from the first.
            let across = index == 1 ? Float.pi + 1.6 * (random.next() - 0.5) : 5 * random.next()
            drawn.masses[index] = Mass(
                share: part, angle: index == 0 ? first : first + across,
                holds: index == 0 ? 0.25 * random.next() : 0.4 + 0.4 * random.next(),
                out: Self.lerp(Self.outs, random.next()),
                length: Self.lerp(Self.lengths, random.next()),
                width: Self.lerp(Self.widths, random.next()),
                depth: Self.lerp(Self.depths, random.next()),
                slant: 1.8 * (random.next() - 0.5))
            total += part
        }
        for index in 0..<Self.masses { drawn.masses[index].share /= total }
    }

    /// Follows the director: a new seed draws the track's lean, a new count of changes of look the
    /// next showing's masses, which ease in; `energy` is the part's and `calm` the music's.
    mutating func step(changes: Int, seed: UInt32, energy: Float, calm: Float, dt: Float) {
        let starts = self.seed == nil
        if seed != self.seed || changes != self.changes {
            if seed != self.seed {
                random = SeededRandom(seed: seed ^ Self.salt)
                lean = Self.lerp(Self.leans, random.next())
            }
            (self.seed, self.changes) = (seed, changes)
            draw()
        }
        let follow = starts ? 1 : SongCues.share(max(dt, 0), Self.seconds)
        func ease(_ value: inout Float, _ target: Float) { value += follow * (target - value) }
        ease(&frame.share, drawn.share)
        let thrown = Self.mostThrown * TrackCharacter.smooth(energy, Self.loud) * (1 - calm)
        ease(&frame.thrown, thrown)
        for (index, mass) in drawn.masses.enumerated() {
            ease(&frame.masses[index].share, mass.share)
            // Turned, not swept the long way round.
            frame.masses[index].angle +=
                follow * CameraCuts.wrapAngle(mass.angle - frame.masses[index].angle)
            ease(&frame.masses[index].holds, mass.holds)
            ease(&frame.masses[index].out, mass.out)
            ease(&frame.masses[index].length, mass.length)
            ease(&frame.masses[index].width, mass.width)
            ease(&frame.masses[index].depth, mass.depth)
            ease(&frame.masses[index].slant, mass.slant)
        }
    }
}

/// Where the masses of `OpenSpace` lie in the world: in what the view leaves empty round the body.
/// They follow the view slowly, round the body and never through it, so a turn or a cut finds them
/// where they were and they drift to the new empty side.
package struct OpenSpaceView {
    /// One mass in the world.
    package struct Place: Equatable, Sendable {
        /// The unit way its middle lies from the body's, and how far.
        package var way = SIMD3<Float>(1, 0, 0)
        package var far: Float = 0
        /// Its long side's unit way, half its length and half its width.
        package var along = SIMD3<Float>(1, 0, 0)
        package var length: Float = 0
        package var width: Float = 0
    }

    /// What the view shows: the body's middle on the frame and its edge, in half heights, the
    /// frame's aspect and half its height in the world at the body's depth.
    package struct View {
        var middle: SIMD2<Float>
        var reach: Float
        var aspect: Float
        var halfHeight: Float
        var facing: simd_float3x3
        /// Where the eye is in the world.
        var eyeAt: SIMD3<Float>
        /// How far off the eye stands, in the body's reaches, and how many times wider the body's
        /// space is than high.
        var eye: Float
        var stretch: Float = 1
        /// The share of the frame's cells the last count found lit.
        var lit: Float = 1

        /// The view through `projection`, the frame's whole one, of a body of `reach` about the
        /// world's middle; nil with that behind the eye.
        package init?(
            _ projection: simd_float4x4, facing: simd_float3x3, reach: Float, stretch: Float,
            lit: Float
        ) {
            let rows = projection.transpose
            func length(_ row: SIMD4<Float>) -> Float { simd_length(SIMD3(row.x, row.y, row.z)) }
            let middle = projection.columns.3
            guard middle.w > 1e-3, reach > 0 else { return nil }
            halfHeight =
                middle.w / max(length(rows.columns.1 - middle.y / middle.w * rows.columns.3), 1e-6)
            aspect =
                length(rows.columns.1 - middle.y / middle.w * rows.columns.3)
                / max(length(rows.columns.0 - middle.x / middle.w * rows.columns.3), 1e-6)
            self.middle = SIMD2(middle.x / middle.w * aspect, middle.y / middle.w)
            self.reach = reach / halfHeight
            eye = middle.w / reach
            (self.facing, self.stretch, self.lit) = (facing, max(stretch, 1), lit)
            // Everything on the line of sight's end is seen at no depth and off neither way.
            func part(_ row: SIMD4<Float>) -> SIMD3<Float> { SIMD3(row.x, row.y, row.z) }
            let seen = simd_float3x3(
                rows: [part(rows.columns.0), part(rows.columns.1), part(rows.columns.3)])
            guard abs(seen.determinant) > 1e-6 else { return nil }
            eyeAt = -(seen.inverse * SIMD3(middle.x, middle.y, middle.w))
        }

        init(
            middle: SIMD2<Float>, reach: Float, aspect: Float = 16.0 / 9, halfHeight: Float = 1.1,
            facing: simd_float3x3 = matrix_identity_float3x3, eye: Float = 3
        ) {
            (self.middle, self.reach, self.aspect) = (middle, reach, aspect)
            (self.halfHeight, self.facing, self.eye) = (halfHeight, facing, eye)
            eyeAt = eye * reach * halfHeight * facing.columns.2
        }

        /// The room between the body's edge and the frame's on the way `angle`, in half heights.
        func room(_ angle: Float) -> (edge: Float, room: Float) {
            let way = SIMD2(cos(angle), sin(angle))
            let x = (way.x > 0 ? aspect - middle.x : aspect + middle.x) / max(abs(way.x), 1e-3)
            let y = (way.y > 0 ? 1 - middle.y : 1 + middle.y) / max(abs(way.y), 1e-3)
            let edge = reach / simd_length(SIMD2(way.x / stretch, way.y))
            return (edge, max(min(x, y), 0) - edge)
        }

        /// The room on the way `mass` would take: the emptiest, leaned to its own angle.
        func way(for mass: OpenSpace.Mass) -> (angle: Float, edge: Float, room: Float) {
            var best = (angle: Float(0), edge: Float(0), room: -Float.infinity)
            var most = -Float.infinity
            for index in 0..<OpenSpaceView.ways {
                let angle = 2 * Float.pi * Float(index) / Float(OpenSpaceView.ways)
                let (edge, room) = room(angle)
                let score =
                    min(room, OpenSpaceView.enough)
                    * (1 + mass.holds * (cos(angle - mass.angle) - 1))
                if score > most { (most, best) = (score, (angle, edge, room)) }
            }
            return best
        }

        /// How much of the frame is empty in a view from outside, 0 to 1: by the most room on any
        /// side, or the share of the frame that is dark, as inside a ring.
        var empty: Float {
            let most =
                (0..<OpenSpaceView.ways).map {
                    room(2 * Float.pi * Float($0) / Float(OpenSpaceView.ways)).room
                }.max() ?? 0
            return TrackCharacter.smooth(eye, OpenSpaceView.outsideFrom)
                * max(
                    TrackCharacter.smooth(most, OpenSpaceView.emptyFrom),
                    TrackCharacter.smooth(1 - lit, OpenSpaceView.darkFrom))
        }
    }

    static let ways = 24
    /// The room over which one way is as good as another, and how much of it leaves the frame none
    /// and much of it empty, in half heights.
    static let enough: Float = 1.6
    static let emptyFrom: ClosedRange<Float> = 0.25...0.8
    /// How far off the eye stands, in the body's reaches, inside it and well out of it, and how much
    /// of the frame is dark where none and much of it is empty.
    static let outsideFrom: ClosedRange<Float> = 1.05...1.4
    static let darkFrom: ClosedRange<Float> = 0.4...0.7
    /// How long they take to come out and to go, how fast they turn round the body, a second, and
    /// how long the rest takes.
    static let seconds: Float = 6
    static let turning: Float = 0.18
    /// The furthest a mass's middle lies, and the most of the room it takes as its measure, in
    /// body radii.
    static let furthest: Float = 5
    static let widest: Float = 3.5

    /// The share of `LargerWorld.most` out now.
    package private(set) var share: Float = 0
    package private(set) var places = [Place](repeating: Place(), count: OpenSpace.masses)

    /// The mass on a visit, nil with none.
    private var visiting: Int?

    package init() {}

    /// The place of a mass on `visit`: past the eye, long along the line of sight.
    private static func visited(_ visit: OpenSpace.Visit, _ view: View) -> Place {
        let (right, up, back) = (
            view.facing.columns.0, view.facing.columns.1, view.facing.columns.2
        )
        let flat = cos(visit.angle) * right + sin(visit.angle) * up
        let at = view.eyeAt + OpenSpace.Visit.past * back + visit.aside * flat
        return Place(
            way: simd_normalize(at), far: min(simd_length(at), furthest),
            along: simd_normalize(back + 0.3 * flat), length: OpenSpace.Visit.length,
            width: OpenSpace.Visit.width)
    }

    package mutating func step(_ frame: OpenSpace.Frame, _ view: View, weight: Float, dt: Float) {
        let follow = SongCues.share(max(dt, 0), Self.seconds)
        let wasOut = share > 1e-3
        share += follow * (frame.share * weight * view.empty - share)
        let (right, up, back) = (
            view.facing.columns.0, view.facing.columns.1, view.facing.columns.2
        )
        if !frame.visit.isOn {
            visiting = nil
        } else if visiting == nil {
            visiting = frame.masses.indices.filter {
                frame.masses[$0].share >= OpenSpace.Visit.least
            }.min { frame.masses[$0].share < frame.masses[$1].share }
        }
        for (index, mass) in frame.masses.enumerated() {
            let found = view.way(for: mass)
            let room = min(max(found.room, 0.3) * view.halfHeight, Self.widest)
            let flat = cos(found.angle) * right + sin(found.angle) * up
            let far = found.edge * view.halfHeight + mass.out * room
            let at = far * flat + mass.depth * room * back
            let turned = found.angle + mass.slant
            var target = Place(
                way: simd_normalize(at), far: min(simd_length(at), Self.furthest),
                along: simd_normalize(
                    cos(turned) * right + sin(turned) * up + 0.4 * mass.depth * back),
                length: mass.length * room, width: mass.width * room)
            if index == visiting { target = Self.visited(frame.visit, view) }
            guard wasOut else {
                places[index] = target
                continue
            }
            let most = (index == visiting ? OpenSpace.Visit.turning : Self.turning) * max(dt, 0)
            places[index].way = Self.turn(places[index].way, to: target.way, by: most, 2 * follow)
            places[index].along = Self.turn(
                places[index].along, to: target.along, by: most, 2 * follow)
            places[index].far += follow * (target.far - places[index].far)
            places[index].length += follow * (target.length - places[index].length)
            places[index].width += follow * (target.width - places[index].width)
        }
    }

    /// The unit way `from` turned toward `to` by at most `most` radians, `follow` of it as it nears.
    static func turn(
        _ from: SIMD3<Float>, to: SIMD3<Float>, by most: Float, _ follow: Float
    ) -> SIMD3<Float> {
        let angle = acos(min(max(simd_dot(from, to), -1), 1))
        guard angle > 1e-4 else { return from }
        let step = min(most, follow * angle)
        let square = to - simd_dot(to, from) * from
        let side =
            simd_length(square) > 1e-3 ? simd_normalize(square) : FormBody.square(to: from)
        return simd_normalize(cos(step) * from + sin(step) * side)
    }
}
