import Foundation

/// The nearest the camera comes to the flock (quality round 1): far enough that the flock's
/// reach, as the GPU last measured it, fits in the frame's height with black around it, so a
/// spread flock draws as a form and not as grain from edge to edge with the camera inside it.
/// A formation seen from inside the flock (the tunnel, a takeover) lowers the floor by how much
/// of the look it is, as a drop's compression does as the camera closes in; the inside move
/// alone doesn't.
package struct CameraFloor: Equatable {
    /// The share of the flock's light inside its reach.
    static let reachShare: Float = 0.8
    /// How much of the frame's half height the flock's reach takes at the floor.
    static let fill: Float = 0.9
    /// How long the reach takes to follow a new count, so the camera eases back and in.
    static let seconds: Float = 1.5
    /// How often, in simulated seconds, the GPU counts the occupancy and the reach: about
    /// twice a second, and on every frame while a drop's compression is framed, so the camera
    /// follows the mass as it gathers. A count is skipped while the last is still on the GPU.
    static let countSeconds: Float = 0.5

    /// Whether the GPU counts on a frame `since` seconds after its last count, with a drop's
    /// compression framed by `compression` (`framed`).
    package static func counts(since: Float, compression: Float) -> Bool {
        compression > 0 || since >= countSeconds
    }

    /// How long the reach a drop's compression is framed on takes to follow a new count: the
    /// gathered mass as it is, without a jump at a count.
    static let massSeconds: Float = 0.03

    /// The fog the floor lets a calm frame show, as the count measures it
    /// (`fog(lit:spread:)`): the calm haze seen from inside, which the owner wants, measures
    /// 0.43 to 0.65 at 150,000 particles, and an even frame at 2 million over 0.7.
    static let fogAllowed: Float = 0.55
    /// How fast the floor comes in, or gives way, a second, for each unit the measured fog is
    /// over or under what's allowed.
    static let fogRate: Float = 1

    /// The fill the floor frames the flock's reach at when `FormBody` frames it nearest, on
    /// calm music, which the owner wants seen close (his fill stills, 1.3 to 2.2). Music that
    /// isn't calm keeps the whole ball's `fill`: nearer there, the frame turns to an even field
    /// of grain (his drop note, "all you see is a field of pixels"), and the count's fog
    /// doesn't see it. Over six foggy corpus tracks, frames of music that isn't calm with the
    /// frame's fog over 0.2 went from 263 of 2,050 at 0.9 to 345 with up to 1.3 and 306 with up
    /// to 1.1, the count's bound below on.
    static let calmFill: Float = 2
    /// The count's fog over which the nearer framing gives way on music that isn't calm, and
    /// how fast, a second, for each unit the fog is over or under it; on calm music the bound
    /// rises to `fogAllowed`, the calm haze's. Over the corpus, music that isn't calm with the
    /// nearer framing of 0.9 to 2 counted over 0.4 in 64% of its foggy frames (the frame's
    /// fog over 0.2) and 13% of the rest; the whole ball, in 75% and 9%.
    static let nearFog: Float = 0.4
    static let nearFogRate: Float = 2

    /// The flock's reach, eased, in world units; nil before the first count.
    package private(set) var reach: Float?
    /// The flock's reach eased over `massSeconds`, nil before the first count.
    private(set) var massReach: Float?
    /// How much of the floor applies, 0 to 1. On music that isn't calm it is all in, as quality
    /// round 1 set it. On calm music, which the owner wants seen from inside or close, it
    /// comes in only while the measured fog is over `fogAllowed` and gives way while it is
    /// under, so the camera stands back only as far as the frame needs. It eases in and out
    /// of its ends: `drive` moves at a steady rate and `engaged` is its smoothstep, so the
    /// camera starts to pull out or in gently.
    var engaged: Float { drive * drive * (3 - 2 * drive) }
    private var drive: Float = 1
    /// How much of the nearer framing the counted fog has taken back, 0 to 1.
    private(set) var heldBack: Float = 0

    package init() {}

    /// The fog the GPU's count measures: the share of the frame's cells lit, times one less
    /// the spread of the cells' particles' cube roots over their mean. That is the fog
    /// figure's form (ADR 0273), the cube root standing for lightness and the lit cells for
    /// the frame's share that isn't black.
    package static func fog(lit: Float, spread: Float) -> Float {
        min(max(lit, 0), 1) * max(1 - spread, 0)
    }

    /// Moves `engaged` and `heldBack` a step of `dt` by the last `fog` measured and how `calm`
    /// the music is, 0 to 1 (`Ambience.Frame.calm`); nil before the first count leaves them.
    package mutating func heed(fog: Float?, calm: Float, dt: Float) {
        guard let fog else { return }
        let calm = min(max(calm, 0), 1)
        // Music that isn't calm asks for the whole floor whatever the fog.
        let over = fog - Self.fogAllowed * calm + (1 - calm)
        drive = min(max(drive + over * Self.fogRate * max(dt, 0), 0), 1)
        let bound = Self.nearFog + (Self.fogAllowed - Self.nearFog) * calm
        heldBack = min(max(heldBack + (fog - bound) * Self.nearFogRate * max(dt, 0), 0), 1)
    }

    /// The fill the floor frames the reach at for a look framed `nearer`, 0 to 1 (`FormBody`),
    /// on music `calm`, 0 to 1: from the whole ball's `fill` toward `calmFill` by the calm, less
    /// what the counted fog has taken back.
    package func fill(nearer: Float, calm: Float) -> Float {
        let near = min(max(nearer, 0), 1) * min(max(calm, 0), 1) * (1 - heldBack)
        return Self.fill + (Self.calmFill - Self.fill) * near
    }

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
        func eased(_ reach: Float?, over seconds: Float) -> Float {
            guard let reach else { return measured }
            return reach + (measured - reach) * (1 - exp(-max(dt, 0) / seconds))
        }
        (reach, massReach) = (
            eased(reach, over: Self.seconds), eased(massReach, over: Self.massSeconds)
        )
    }

    /// The least distance from the center at which a ball of `reach` takes `fill` of the frame's
    /// half height through a vertical field of view `fieldOfView`; by default `Self.fill`, the
    /// ball whole with black round it.
    package static func least(reach: Float, fieldOfView: Float, fill: Float? = nil) -> Float {
        let angle = atan((fill ?? Self.fill) * tan(fieldOfView / 2))
        return reach / sin(angle)
    }

    /// How much a look of `shape` and `organic`'s views keep the camera outside the flock, 0
    /// to 1: all but as far as the formation is seen from inside (`LookShape.within`, which a
    /// drop's compression raises as it closes in), a takeover zooms into its field or a field
    /// form's view stands in its radii.
    package static func outside(_ shape: LookShape, organic: ShapeOrganic.Frame) -> Float {
        (1 - shape.within) * (1 - shape.takeover) * (1 - organic.follow)
    }

    /// `distance`, raised toward the floor for the eased reach by `outside`, 0 to 1: how much
    /// the look keeps the camera outside the flock, times how much of the floor the measured
    /// fog brought in. The floor frames the reach at `fill` of the half height, by default
    /// `Self.fill` (`fill(nearer:calm:)`). Before the first count, `distance`.
    package func distance(
        _ distance: Float, fieldOfView: Float, outside: Float, fill: Float? = nil
    ) -> Float {
        guard let reach else { return distance }
        let floor = Self.least(reach: reach, fieldOfView: fieldOfView, fill: fill)
        guard floor > distance else { return distance }
        return distance + (floor - distance) * min(max(outside, 0), 1) * engaged
    }

    /// The camera's distance as the renderer frames it: `distance` floored
    /// (`distance(_:fieldOfView:outside:fill:)`), drawn by `compression`, 0 to 1, toward where
    /// the flock's reach, eased over `massSeconds`, takes `DropMoves.compressFill` of the
    /// frame's half height: a drop's compression framed on the gathered mass as it is.
    package func framed(
        _ distance: Float, fieldOfView: Float, outside: Float, fill: Float? = nil,
        compression: Float
    ) -> Float {
        let floored = self.distance(
            distance, fieldOfView: fieldOfView, outside: outside, fill: fill)
        guard let massReach, compression > 0 else { return floored }
        let mass = Self.least(
            reach: massReach, fieldOfView: fieldOfView, fill: DropMoves.compressFill)
        return floored + (mass - floored) * min(compression, 1)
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
