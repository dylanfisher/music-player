import simd

/// Calm music's camera (99v2d, ADR 0317): one continuous path through waypoints of the move's
/// angle, elevation, distance and roll, a leg of 5 to 30 s between two, longer and slower as
/// the music is calmer. The legs join on a monotone cubic Hermite (the Fritsch–Butland
/// tangents), so the speed carries through each waypoint instead of easing to rest there; the
/// angle turns one way the whole track, so its speed never reaches 0 at a waypoint. A leg's
/// speed stays under the comfort ceilings: a Hermite leg with those tangents goes at most three
/// times its mean speed. Each leg is drawn from a stream of its own, by its index, so the same
/// seed gives the same path. Values in, values out.
struct CalmPath: Equatable {
    /// A waypoint: the move's angle about the orbit, unwrapped, its elevation, its distance's
    /// factor and the roll, in radians but the distance.
    typealias Point = SIMD4<Float>

    /// What a leg is drawn with: the music's calm, the turn's and the roll's ceilings in
    /// radians a second, and whether the figure is read whole (ADR 0302), which keeps its one
    /// distance.
    struct Drawing {
        var calm: Float
        var turnCeiling: Float
        var rollCeiling: Float
        var whole: Bool
        /// How a waypoint's height leans to the melody's register (`CameraCuts.registerLean`).
        var lean: Float = 0
        /// The track's own leanings (`CameraCourse`), and how far the path follows them, 0 to 1.
        var leanings: CameraCourse.Leanings?
        var roams: Float = 0
    }

    /// The legs' lengths in seconds: about `shortLeg` at the calm tier's edge, `longLeg` at full
    /// calm, drawn ±30% and kept within `legs`.
    static let legs: ClosedRange<Float> = 5...30
    static let shortLeg: Float = 8
    static let longLeg: Float = 24
    /// The angle's mean speed on a leg, in radians a second, at the tier's edge and at full calm.
    static let fastTurn: Float = 0.05
    static let slowTurn: Float = 0.02
    /// How far the waypoints reach: the elevation either way, the distance's factor, the roll.
    static let elevationReach: Float = 0.12
    static let distances: ClosedRange<Float> = 1...1.1
    static let rollReach: Float = 0.06
    /// How much farther the elevation reaches where the path follows the track's leanings, and how
    /// far their height moves it; the farthest the distance's factor goes either way of 1, and how far
    /// their nearness moves it.
    static let roamsHigher: Float = 0.16
    static let leansHigher: Float = 0.3
    static let roamsOut: Float = 0.16
    static let leansNear: Float = 0.1
    /// A leg's mean speed is a third of its ceiling at most, so its fastest stays under it.
    static let peak: Float = 3

    private let seed: UInt32
    /// The way the angle turns, 1 or -1, for the whole track.
    let sign: Float
    /// The leg's ends, the next waypoint after it, their times from the path's start, the
    /// tangents at the leg's ends, and the index of the next waypoint to draw.
    private(set) var from: Point
    private var to: Point
    private var after: Point
    private(set) var times: SIMD3<Float>
    private var fromSlope: Point
    private var toSlope = Point.zero
    private var drawn = 0
    private(set) var seconds: Float = 0

    /// A path from `point` moving at `velocity` a second, its legs drawn from `seed`.
    init(seed: UInt32, from point: Point, velocity: Point, drawing: Drawing) {
        self.seed = seed
        var random = SeededRandom(seed: seed ^ 0xCA1E_7A70)
        sign = random.next() < 0.5 ? 1 : -1
        from = point
        fromSlope = velocity
        (to, after, times) = (point, point, .zero)
        (to, times.y) = draw(after: from, at: 0, drawing)
        (after, times.z) = draw(after: to, at: times.y, drawing)
        toSlope = Self.slope(from, to, after, times)
    }

    /// The point `dt` further on, and its velocity a second; a new leg's waypoint is drawn with
    /// `drawing` as one is passed.
    mutating func step(dt: Float, _ drawing: Drawing) -> (point: Point, velocity: Point) {
        seconds += dt
        while seconds >= times.y {
            (from, fromSlope) = (to, toSlope)
            to = after
            times.x = times.y
            times.y = times.z
            (after, times.z) = draw(after: to, at: times.y, drawing)
            toSlope = Self.slope(from, to, after, times)
        }
        return at(seconds)
    }

    /// The path's point and velocity `seconds` from its start, within the leg it is on.
    func at(_ seconds: Float) -> (point: Point, velocity: Point) {
        let length = times.y - times.x
        let s = (seconds - times.x) / length
        let (s2, s3) = (s * s, s * s * s)
        let point =
            (2 * s3 - 3 * s2 + 1) * from + (s3 - 2 * s2 + s) * length * fromSlope
            + (3 * s2 - 2 * s3) * to + (s3 - s2) * length * toSlope
        let velocity =
            (6 * s2 - 6 * s) * (from - to) / length + (3 * s2 - 4 * s + 1) * fromSlope
            + (3 * s2 - 2 * s) * toSlope
        return (point, velocity)
    }

    /// The tangent at `to`, between the legs from `from` and to `after`: the Fritsch–Butland
    /// weighted harmonic mean of the two legs' slopes where they go the same way, 0 where one
    /// turns back, so no value overshoots its waypoints.
    private static func slope(
        _ from: Point, _ to: Point, _ after: Point, _ times: SIMD3<Float>
    ) -> Point {
        let (h0, h1) = (times.y - times.x, times.z - times.y)
        let (d0, d1) = ((to - from) / h0, (after - to) / h1)
        let (w0, w1) = (2 * h1 + h0, h1 + 2 * h0)
        var slope = Point.zero
        for index in 0..<4 where d0[index] * d1[index] > 0 {
            slope[index] = (w0 + w1) / (w0 / d0[index] + w1 / d1[index])
        }
        return slope
    }

    /// The waypoint after `point` and its time, the leg's start being at `start`.
    private mutating func draw(
        after point: Point, at start: Float, _ drawing: Drawing
    ) -> (Point, Float) {
        drawn += 1
        var random = SeededRandom(seed: seed ^ 0x9A7B_0000 ^ UInt32(drawn) &* 0x2545_F491)
        let calm = TrackCharacter.smooth(drawing.calm, LookDirector.calmLooks...1)
        let mean = Self.shortLeg + (Self.longLeg - Self.shortLeg) * calm
        let length = min(
            max(mean * (0.7 + 0.6 * random.next()), Self.legs.lowerBound), Self.legs.upperBound)
        let speed =
            (Self.fastTurn + (Self.slowTurn - Self.fastTurn) * calm) * (0.8 + 0.4 * random.next())
        let (roams, leanings) = (drawing.roams, drawing.leanings)
        let height =
            CameraCuts.leaned(random.next() * 2 - 1, to: drawing.lean)
            * (Self.elevationReach + Self.roamsHigher * roams)
            + Self.leansHigher * roams * (leanings?.height ?? 0)
        var turn = SIMD2(sign * speed * length, height - point.y)
        let most = drawing.turnCeiling * length / Self.peak
        if simd_length(turn) > most { turn *= most / simd_length(turn) }
        let range = Self.distances
        var distance =
            drawing.whole
            ? 1 : range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        if roams > 0, !drawing.whole {
            // Of two, the one farther from where the path stands.
            let drawn = (0..<2).map { _ in
                1 + Self.roamsOut * (2 * random.next() - 1)
                    - Self.leansNear * (leanings?.near ?? 0)
            }
            let farther = abs(drawn[0] - point.z) > abs(drawn[1] - point.z) ? drawn[0] : drawn[1]
            distance += (farther - distance) * roams
        }
        let rolled = (random.next() * 2 - 1) * Self.rollReach - point.w
        let rollMost = max(drawing.rollCeiling, 0) * length / Self.peak
        let roll = point.w + min(max(rolled, -rollMost), rollMost)
        return (Point(point.x + turn.x, point.y + turn.y, distance, roll), start + length)
    }
}
