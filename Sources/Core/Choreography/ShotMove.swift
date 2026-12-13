import Foundation

/// A move (99v2b, ADR 0315): how the camera goes from one shot to the next, as a row of its
/// curve, its length and what it does to the trails. The plan says when, a shot says where,
/// a move says how.
struct ShotMove: Equatable {
    enum Kind: CaseIterable {
        case jump, whip, arrival, rotation, stutter, push, pull, roll, passThrough, hold, drift
    }

    /// The share of the way a move has gone, 0 to 1, over its length.
    enum Curve: Equatable {
        /// All of the way in the move's first frame.
        case cut
        /// Most of the way in the first eighth, then a settle.
        case whip
        /// A minimum-jerk curve that starts at the speed the last move left.
        case minimumJerk
        /// In `n` even steps, each in one frame, on the 8ths or 16ths.
        case steps(Int)
        /// None of the way: a stop is a move.
        case still
    }

    enum Length: Equatable {
        case beats(Float)
        case seconds(ClosedRange<Float>)
    }

    var curve: Curve
    var length: Length
    /// Whether the move starts the trails over: a jump does; an ease doesn't, and a stutter
    /// keeps them so the zoom smears.
    var clearsTrails: Bool
    /// Whether a calm signal may get it (rule 6): no jump, whip or stutter.
    var calm: Bool

    static func row(_ kind: Kind) -> ShotMove {
        switch kind {
        case .jump: ShotMove(curve: .cut, length: .beats(0), clearsTrails: true, calm: false)
        case .whip: ShotMove(curve: .whip, length: .beats(1), clearsTrails: false, calm: false)
        case .arrival:
            ShotMove(curve: .minimumJerk, length: .beats(2), clearsTrails: false, calm: true)
        case .rotation:
            ShotMove(curve: .minimumJerk, length: .beats(8), clearsTrails: false, calm: true)
        case .stutter:
            ShotMove(curve: .steps(3), length: .beats(1.5), clearsTrails: false, calm: false)
        case .push, .pull:
            ShotMove(curve: .minimumJerk, length: .beats(4), clearsTrails: false, calm: true)
        case .roll:
            ShotMove(curve: .minimumJerk, length: .beats(8), clearsTrails: false, calm: true)
        case .passThrough:
            ShotMove(curve: .minimumJerk, length: .beats(8), clearsTrails: false, calm: false)
        case .hold: ShotMove(curve: .still, length: .beats(4), clearsTrails: false, calm: true)
        case .drift:
            ShotMove(
                curve: .minimumJerk, length: .seconds(5...30), clearsTrails: false, calm: true)
        }
    }

    /// The whip's rate: `1 - exp(-rate · s)`, normalized, has gone 0.8 of the way at s = 1/8.
    static let whipRate: Float = 13

    /// Where a value moving `delta` along `curve` is, `s` (0 to 1) of the way through the move,
    /// starting at `speed`, in the value's units over the whole move's length (the speed a
    /// second times the length in seconds). A minimum-jerk curve carries it in and ends still;
    /// the others start from rest.
    static func moved(_ delta: Float, along curve: Curve, at s: Float, speed: Float) -> Float {
        let s = min(max(s, 0), 1)
        switch curve {
        case .cut:
            return delta
        case .whip:
            return delta * (1 - exp(-whipRate * s)) / (1 - exp(-whipRate))
        case .minimumJerk:
            // p(s) = V s + a3 s³ + a4 s⁴ + a5 s⁵ with p(1) = delta and p'(1) = p''(1) = 0.
            let rest = delta - speed
            let s3 = s * s * s
            return speed * s + s3
                * ((10 * rest + 4 * speed) + s
                    * ((-15 * rest - 7 * speed)
                        + s * (6 * rest + 3 * speed)))
        case .steps(let count):
            return delta * (s * Float(count)).rounded(.down) / Float(count)
        case .still:
            return 0
        }
    }

    /// How fast a value moving `delta` on a minimum-jerk curve from `speed` goes, `s` of the
    /// way through, in the same units as `moved`: what a move cut in on carries.
    static func minimumJerkSlope(_ delta: Float, at s: Float, speed: Float) -> Float {
        let s = min(max(s, 0), 1)
        let rest = delta - speed
        return speed + s * s
            * (3 * (10 * rest + 4 * speed) + s
                * (4 * (-15 * rest - 7 * speed) + s * 5 * (6 * rest + 3 * speed)))
    }

    /// A minimum-jerk move's fastest point over its mean speed, from rest: 15/8.
    static let minimumJerkPeak: Float = 1.875

    /// The shortest a minimum-jerk move from rest turning `turn` radians may take: its fastest
    /// point stays under `fastest` radians a second, and the bar of `bar` seconds it turns most
    /// in turns at most `ceiling` radians a second on average (the comfort ceiling, a directed
    /// value).
    static func leastSeconds(turn: Float, fastest: Float, ceiling: Float, bar: Float) -> Float {
        let turn = abs(turn)
        let peaked = minimumJerkPeak * turn / fastest
        guard turn > ceiling * bar else { return peaked }
        // Longer than a bar: the busiest bar is the middle one, the share `bar / length` of
        // the move about its middle. Halve the way to the shortest length that keeps it under.
        func busiest(_ seconds: Float) -> Float {
            let half = 0.5 * bar / seconds
            return turn
                * (moved(1, along: .minimumJerk, at: 0.5 + half, speed: 0)
                    - moved(1, along: .minimumJerk, at: 0.5 - half, speed: 0))
        }
        var (low, high) = (bar, minimumJerkPeak * turn / ceiling)
        for _ in 0..<24 {
            let middle = 0.5 * (low + high)
            if busiest(middle) > ceiling * bar { low = middle } else { high = middle }
        }
        return max(high, peaked)
    }

    /// Whether a jump due on a beat `timeToBeat` seconds ahead fires in a frame of `dt`: in the
    /// frame that contains the beat, so up to a frame early and never late. A picture ahead of
    /// its sound goes unnoticed to about 188 ms, behind it only to about 75 ms.
    static func fires(timeToBeat: Float, dt: Float) -> Bool {
        timeToBeat >= 0 && timeToBeat < dt
    }

    /// The length of an eased move starting now, near `seconds` and no shorter than `least`,
    /// that arrives on a beat: the next is `timeToBeat` ahead, then one each `beat`.
    static func arriving(
        _ seconds: Float, least: Float, timeToBeat: Float, beat: Float
    ) -> Float {
        let beats = max(
            ((seconds - timeToBeat) / beat).rounded(), ((least - timeToBeat) / beat).rounded(.up),
            0)
        return timeToBeat + beats * beat
    }

    /// The seconds before a beat that an eased move of `seconds` starts, so that it arrives on
    /// the beat; for a whip, so that its fastest point, its start, is on it.
    static func lead(_ curve: Curve, seconds: Float) -> Float {
        curve == .whip ? 0 : seconds
    }
}
