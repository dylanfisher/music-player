import Foundation

/// The nearest the camera comes to the flock (quality round 1): far enough that the flock's
/// reach, as the GPU last measured it, fits in the frame's height with black around it, so a
/// spread flock draws as a form and not as grain from edge to edge with the camera inside it.
/// A formation seen from inside the flock (the tunnel, a takeover) lowers the floor by how much
/// of the look it is; the inside move alone doesn't.
package struct CameraFloor: Equatable {
    /// The share of the flock's light inside its reach.
    static let reachShare: Float = 0.8
    /// How much of the frame's half height the flock's reach takes at the floor.
    static let fill: Float = 0.9
    /// How long the reach takes to follow a new count, so the camera eases back and in.
    static let seconds: Float = 1.5

    /// The flock's reach, eased, in world units; nil before the first count.
    package private(set) var reach: Float?

    package init() {}

    /// The radius inside which `reachShare` of the light lies, of `bins` each `width` wide from
    /// the center out; nil for bins holding nothing.
    package static func reach(of bins: [UInt32], width: Float) -> Float? {
        let total = bins.reduce(0) { $0 + Float($1) }
        guard total > 0 else { return nil }
        let wanted = reachShare * total
        var below: Float = 0
        for (index, bin) in bins.enumerated() {
            let held = Float(bin)
            if below + held >= wanted {
                let into = held > 0 ? (wanted - below) / held : 0
                return (Float(index) + into) * width
            }
            below += held
        }
        return Float(bins.count) * width
    }

    /// Eases toward `measured` over `dt`; the first count is taken at once.
    package mutating func follow(_ measured: Float?, dt: Float) {
        guard let measured else { return }
        guard let reach else {
            reach = measured
            return
        }
        self.reach = reach + (measured - reach) * (1 - exp(-max(dt, 0) / Self.seconds))
    }

    /// The least distance from the center at which a ball of `reach` takes `fill` of the frame's
    /// half height through a vertical field of view `fieldOfView`.
    package static func least(reach: Float, fieldOfView: Float) -> Float {
        let angle = atan(fill * tan(fieldOfView / 2))
        return reach / sin(angle)
    }

    /// `distance`, raised toward the floor for the eased reach by `outside`, 0 to 1: how much
    /// the look keeps the camera outside the flock. Before the first count, `distance`.
    package func distance(_ distance: Float, fieldOfView: Float, outside: Float) -> Float {
        guard let reach else { return distance }
        let floor = Self.least(reach: reach, fieldOfView: fieldOfView)
        guard floor > distance else { return distance }
        return distance + (floor - distance) * min(max(outside, 0), 1)
    }

    /// What the particles' light is multiplied by with the camera at `floored` where the look
    /// put it at `look`: a flock seen from farther covers less of the frame, so each pixel holds
    /// more of its light, by the square of the distance. The light was set for a camera no
    /// nearer than the panel's nearest, so a nearer look counts as that.
    package static func light(look: Float, floored: Float) -> Float {
        let set = max(look, Float(Tune.cameraDistance.range.lowerBound))
        guard floored > set else { return 1 }
        return set * set / (floored * floored)
    }
}
