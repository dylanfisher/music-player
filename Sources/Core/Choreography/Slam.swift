import Foundation
import simd

/// A slam (ADR 0562, plan entry 4u): the body is thrown at an unseen surface, flattens against it,
/// throws up an uneven crown and peels off. The surface has no edge or shade of its own: it is
/// where each particle is stopped, at a depth of its own over uneven ground, so nothing flat is
/// ever drawn. Which side it is on, how it leans, how long the body sticks and which way it peels
/// are drawn for each. This says where and when; the forces are `SlamShaders`'. Values in, values
/// out.
package struct Slam: Equatable, Sendable {
    /// What the renderer takes, in body radii.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How hard it holds the flock now and in the step before, 0 to 1.
        package var amount: Float = 0
        package var before: Float = 0
        /// The way to the surface as seen, right, up and toward the eye, of length 1, and how far
        /// round it, in radians, the peel goes, which the renderer sets in the flock's space as the
        /// slam starts.
        package var way = SIMD3<Float>(0, -1, 0)
        package var peelWay: Float = 0
        /// Seconds since the throw, how long the body sticks, and how long the peel takes to
        /// cross it.
        package var since: Float = 0
        package var sticks: Float = 0
        package var peels: Float = 0
        /// How far off the middle the surface is, and how large the slam is, 0 to 1.
        package var depth: Float = 0
        package var size: Float = 0
        /// The part of the body it takes: where, as seen like `way`, in body radii from its middle,
        /// and how far round it reaches; 0 for the whole body.
        package var place = SIMD3<Float>.zero
        package var span: Float = 0
        /// The seed of its ground and its crown, a whole number a float holds, new with each.
        package var seed: Float = 0

        package init() {}

        package var description: String {
            amount > 0 || before > 0
                ? "slam \(amount) way \(way) since \(since) size \(size) "
                    + "place \(place) span \(span) seed \(seed)" : "no slam"
        }
    }

    /// How long before the beat a slam the map foretells is thrown, so the body lands on it.
    package static let flightSeconds: Float = 0.16
    /// What each draws, and the size of the least.
    static let depths: ClosedRange<Float> = 0.4...0.7
    static let sticking: ClosedRange<Float> = 0.35...0.8
    static let peeling: ClosedRange<Float> = 0.7...1.5
    static let leastSize: Float = 0.35
    static let partSize: Float = 0.9
    /// The least the surface leans out of the picture's plane, and the most: seen edge on it would
    /// show as a line.
    static let leans: ClosedRange<Float> = 0.3...0.62
    /// The chance it is a floor or nearly, against any side.
    static let floorChance: Float = 0.35
    static let inSeconds: Float = 0.03
    static let outSeconds: Float = 0.8

    package private(set) var frame = Frame()
    /// The seconds it runs for, 0 for none.
    private(set) var length: Float = 0

    package var isRunning: Bool { length > 0 }

    /// Starts one of `size`, 0 to 1, from `random`, on the whole body or a part `aside` of it.
    mutating func start(
        _ size: Float, aside: ImpactPicks.Aside? = nil, random: inout SeededRandom
    ) {
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        let isFloor = random.next() < Self.floorChance
        let turn = random.next()
        let angle = isFloor ? -0.5 * .pi + 0.9 * (turn - 0.5) : 2 * .pi * turn
        let lean = drawn(Self.leans) * (random.next() < 0.5 ? -1 : 1)
        let across = (1 - lean * lean).squareRoot()
        frame = Frame()
        frame.way = SIMD3(across * cos(angle), across * sin(angle), lean)
        if let aside {
            (frame.place, frame.span) = (aside.place, aside.span)
            // Along the body's side and not out at the flock's bound or into its middle.
            let out = simd_normalize(aside.place)
            let along = frame.way - 0.8 * simd_dot(frame.way, out) * out
            if simd_length(along) > 0.2 { frame.way = simd_normalize(along) }
        }
        frame.peelWay = 2 * .pi * random.next()
        // A part's is small by its span: at a small force too, it didn't show.
        frame.size = min(max(size, aside == nil ? Self.leastSize : Self.partSize), 1)
        frame.depth = drawn(Self.depths)
        frame.sticks = drawn(Self.sticking) * (0.6 + 0.4 * frame.size)
        frame.peels = drawn(Self.peeling)
        frame.seed = Float(Int(random.next() * 1023) + 1)
        length = Self.flightSeconds + frame.sticks + frame.peels + Self.outSeconds
    }

    /// Lets it go, eased: a burst or a takeover takes the flock.
    mutating func letGo() {
        guard isRunning else { return }
        length = min(length, frame.since + 0.25)
    }

    mutating func step(lever: Float, dt: Float) {
        guard isRunning || frame != Frame(), dt > 0 else { return }
        guard isRunning, lever > 0 else {
            self = Slam()
            return
        }
        frame.before = frame.amount
        frame.since += dt
        let left = length - frame.since
        frame.amount =
            left <= 0
            ? 0
            : min(lever, 1) * TrackCharacter.smooth(frame.since, 0...Self.inSeconds)
                * TrackCharacter.smooth(left, 0...0.25)
        if left <= 0, frame.before == 0 { self = Slam() }
    }
}
