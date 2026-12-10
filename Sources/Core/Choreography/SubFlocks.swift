import Foundation
import simd

/// The sub-flocks' centers (ADR 0260, wave 2): six slots on one seeded, wobbling loop inside
/// 0.7 R, each active one a share of the loop behind the next, so each chases the next round
/// it. How many are active follows how busy the arrangement is. A slot that goes inactive
/// glides onto an active partner over `mergeSeconds` and splits back out over as long when it
/// comes back, so a change of count moves no center at once (rule 4). Positions are in the
/// shapes' radius R.
struct SubFlocks {
    /// The slots the shader reads, and the fewest and most that are active.
    static let slots = 6
    static let fewest = 3
    /// Each sub-flock's radius, in R.
    static let radius: Float = 0.22
    /// The loop's speed in R a second at no drive, and the drive's addition.
    static let restingSpeed: Float = 0.2
    static let speedPerDrive: Float = 0.6
    /// How long a merge or a split takes.
    static let mergeSeconds: Float = 2
    /// How far busyness must pass a count's edge before the count changes.
    static let hysteresis: Float = 0.1
    /// The loop's radius and its wobble, in R: at most 0.7 R from the center.
    static let loopRadius: Float = 0.52
    static let wobble: Float = 0.18

    private(set) var count = SubFlocks.fewest
    /// Where along the loop the slots' common place has gone, in radians.
    private var phase: Float = 0
    /// Each slot's place behind the common one, in radians, easing toward `aims`.
    private var offsets: [Float]
    private var starts: [Float]
    private var aims: [Float]
    private var progress: [Float]
    /// The loop's seeded tilt and wobble phases.
    private var tilt: Float
    private var wobbles: SIMD3<Float>

    init(seed: UInt32 = 1) {
        var random = SeededRandom(seed: seed ^ 0x5F10_C4ED)
        tilt = 0.4 + 0.8 * random.next()
        wobbles = SIMD3(random.next(), random.next(), random.next()) * 2 * .pi
        let aims = Self.aims(count: Self.fewest)
        offsets = aims
        starts = aims
        self.aims = aims
        progress = [Float](repeating: 1, count: Self.slots)
    }

    /// Each slot's place behind the common one with `count` active: the active ones spread
    /// evenly round the loop, each inactive one on the active slot it merges into.
    static func aims(count: Int) -> [Float] {
        (0..<slots).map { slot in
            let rank = slot < count ? slot : slot % count
            return -2 * .pi * Float(rank) / Float(count)
        }
    }

    /// The count `busy`, 0 to 1, asks for from `count`, past the hysteresis either way.
    static func count(for busy: Float, from count: Int) -> Int {
        let up = fewest + Int((3 * (busy - hysteresis)).rounded())
        let down = fewest + Int((3 * (busy + hysteresis)).rounded())
        return min(max(up > count ? up : (down < count ? down : count), fewest), slots)
    }

    /// The point on the loop at `angle`, in R.
    func point(_ angle: Float) -> SIMD3<Float> {
        let ring = SIMD3(cos(angle), sin(angle) * cos(tilt), sin(angle) * sin(tilt))
        let wobble = SIMD3(
            sin(2 * angle + wobbles.x), sin(angle + wobbles.y), cos(2 * angle + wobbles.z))
        return Self.loopRadius * ring + Self.wobble / Float(3).squareRoot() * wobble
    }

    /// Steps `dt`: the loop turns at the drive's speed, and on `barBegan` the count may
    /// change to what `busy` asks.
    mutating func advance(dt: Float, drive: Float, busy: Float, barBegan: Bool) {
        if barBegan {
            let next = Self.count(for: busy, from: count)
            if next != count {
                count = next
                let next = Self.aims(count: count)
                for slot in 0..<Self.slots where next[slot] != aims[slot] {
                    // The nearer way round, so no center travels more than half the loop.
                    var aim = next[slot]
                    while aim - offsets[slot] > .pi { aim -= 2 * .pi }
                    while aim - offsets[slot] < -.pi { aim += 2 * .pi }
                    (starts[slot], aims[slot], progress[slot]) = (offsets[slot], aim, 0)
                }
            }
        }
        guard dt > 0 else { return }
        let speed = Self.restingSpeed + Self.speedPerDrive * min(max(drive, 0), 1)
        // The loop is about 2π times its radius long.
        phase = (phase + speed / Self.loopRadius * dt).truncatingRemainder(dividingBy: 2 * .pi)
        for slot in 0..<Self.slots where progress[slot] < 1 {
            progress[slot] = min(progress[slot] + dt / Self.mergeSeconds, 1)
            let x = progress[slot]
            offsets[slot] = starts[slot] + (aims[slot] - starts[slot]) * x * x * (3 - 2 * x)
        }
    }

    /// The six centers for the shader: xyz in R, w the radius in R.
    var centers: [SIMD4<Float>] {
        offsets.map { SIMD4(point(phase + $0), Self.radius) }
    }
}
