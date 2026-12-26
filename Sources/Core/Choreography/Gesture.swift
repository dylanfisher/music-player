import Foundation
import simd

/// What makes pushes that follow close on one another read as one moving gesture (ADR 0542): how
/// quick the run of them is, and the one direction they share, which turns from the last one's at a
/// limited rate, on a slow curve of its own. Pushes far apart each go their own way. The owner,
/// round 23, on "Love Alive": "it happens so quickly and in sucession, moving in all different
/// ways. if there was more of a logic to it (going in a particular direction and gradually change
/// direction) ... it might look better". Used by the loud drums' gusts (`LoudLead`) and the bass's
/// notes (`BassNotes`). Values in, values out; ways are units on the camera's frame.
struct Gesture {
    /// The seconds between two pushes at which they are one run, and at which each is alone.
    static let gaps: ClosedRange<Float> = 0.35...0.7
    /// How far a push moves the reading of the run toward its own gap's, up and down: two close
    /// together are no run yet.
    static let learns: (up: Float, down: Float) = (0.45, 0.7)
    /// The fastest the direction turns in a run, in radians a second, and among pushes alone.
    static let turnRate: Float = 1
    static let freeRate: Float = 14
    /// How fast a run's own curve turns, drawn, and the seconds until it draws another.
    static let curves: ClosedRange<Float> = 0.3...0.75
    static let curveSeconds: ClosedRange<Float> = 4...9
    static let curveEase: Float = 1.5

    /// How far the pushes are one run, 0 to 1.
    private(set) var quick: Float = 0
    /// The last push's way, nil before the first.
    private(set) var way: SIMD3<Float>?
    private var since: Float = .infinity
    /// The seconds from the last push to the one before it, at most a lone one's.
    private var gap: Float = 0
    /// The curve now, signed, in radians a second, the one it eases to and how long that holds.
    private var curve: Float = 0
    private var bends: Float = 0
    private var left: Float = 0

    /// The fastest the direction turns at `quick`, in radians a second.
    static func rate(_ quick: Float) -> Float {
        turnRate + (freeRate - turnRate) * (1 - quick) * (1 - quick)
    }

    mutating func step(dt: Float) {
        since += dt
        left -= dt
        curve += (bends - curve) * SongCues.share(dt, Self.curveEase)
    }

    /// Counts a push that starts now; one a part `alone` of the run counts for less in it.
    mutating func start(alone: Float = 0) {
        let near = 1 - TrackCharacter.smooth(since, Self.gaps)
        let target = near * (1 - alone)
        quick += (target - quick) * (target > quick ? Self.learns.up : Self.learns.down)
        if quick < 0.02 { quick = 0 }
        (gap, since) = (min(since, Self.gaps.upperBound), 0)
    }

    /// The way of the push that `start` counted, which on its own would go `asked`; `random` draws
    /// the run's curve.
    mutating func turn(toward asked: SIMD3<Float>, random: inout SeededRandom) -> SIMD3<Float> {
        guard let last = way, quick > 0 else {
            way = asked
            return asked
        }
        if left <= 0 {
            func drawn(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
            }
            // Mostly on the way it already bends, so it seldom turns back.
            let side: Float = random.next() < 0.75 ? (bends < 0 ? -1 : 1) : (bends < 0 ? 1 : -1)
            bends = side * drawn(Self.curves)
            left = drawn(Self.curveSeconds)
        }
        let (sine, cosine) = (sin(curve * gap), cos(curve * gap))
        let curved = SIMD3(
            cosine * last.x - sine * last.y, sine * last.x + cosine * last.y, last.z)
        let goal = curved * quick + asked * (1 - quick)
        let next = Self.turned(
            last, toward: simd_length(goal) > 0.05 ? simd_normalize(goal) : curved,
            by: Self.rate(quick) * gap)
        way = next
        return next
    }

    /// `way` turned toward `goal` by at most `angle` radians.
    static func turned(_ way: SIMD3<Float>, toward goal: SIMD3<Float>, by angle: Float)
        -> SIMD3<Float>
    {
        let along = min(max(simd_dot(way, goal), -1), 1)
        if acos(along) <= angle { return goal }
        var across = goal - along * way
        // Straight back has no side to turn by, so it turns in the picture's plane.
        if simd_length(across) < 1e-3 {
            across = SIMD3(-way.y, way.x, 0)
            if simd_length(across) < 1e-3 { across = SIMD3(1, 0, 0) }
        }
        return simd_normalize(cos(angle) * way + sin(angle) * simd_normalize(across))
    }
}
