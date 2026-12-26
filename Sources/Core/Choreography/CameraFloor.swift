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

    /// How slowly the reach a drop's compression is framed on follows the counts, eased at both
    /// ends (`Glide`): fast while the camera closes in with the gathering mass, and slow over
    /// `settleSeconds` once it is there, so the front, the ringing and the kicks that change the reach
    /// move the flock and hardly the camera. At 0.03 s throughout it pumped with each of them (the
    /// owner: "unpleasant jerky camera movement during drop").
    static let massSeconds: ClosedRange<Float> = 0.05...0.4
    static let settleSeconds: ClosedRange<Float> = 0.5...1.1

    /// The fog the floor lets a calm frame show, as the count measures it
    /// (`fog(lit:spread:)`): the calm haze seen from inside, which the owner wants, measures
    /// 0.43 to 0.65 at 150,000 particles, and an even frame at 2 million over 0.7.
    static let fogAllowed: Float = 0.55
    /// How fast the floor comes in, or gives way, a second, for each unit the measured fog is
    /// over or under what's allowed.
    static let fogRate: Float = 1

    /// The fill the floor frames the flock's reach at when `FormBody` frames it nearest, on
    /// calm music, which the owner wants seen close (his fill stills, 1.3 to 2.2).
    static let calmFill: Float = 2
    /// The fill on music that isn't calm for a showing with the hardest edge, falling to the
    /// whole ball's `fill` for the softest: a hard ball is cut by the frame's edges rather
    /// than held whole on black, and a soft one may sit whole. Nearer than this, the body
    /// covers the frame from edge to edge with the camera still outside it, and the frame
    /// turns to an even field of grain (the owner's drop note, "all you see is a field of
    /// pixels"). On six corpus tracks (ADR 0276's fourth body round) the hard balls went from
    /// 27.3% of the time to 16.4% with this and 13.3% with 1.5, and frames with the frame's
    /// fog over 0.2 from 3.7% to 4.3% and 5.1%.
    static let notCalmFill: Float = 1.3
    /// The count's fog over which the nearer framing gives way on music that isn't calm, and
    /// how fast, a second, for each unit the fog is over or under it; on calm music the bound
    /// rises to `fogAllowed`, the calm haze's. On music that isn't calm framed nearer up to
    /// 1.5, the count was over 0.25 in 78% of the foggy frames (the frame's fog over 0.2) and
    /// 25% of the rest; at 0.4 the foggy frames on six tracks were 5.5%, at 0.25 5.1%.
    static let nearFog: Float = 0.25
    static let nearFogRate: Float = 2

    /// The flock's reach, eased, in world units; nil before the first count.
    package private(set) var reach: Float?
    /// The flock's reach gliding over `massSeconds`, nil before the first count.
    var massReach: Float? { reach == nil ? nil : mass.value }
    private var mass = Glide()
    /// The seconds a drop has been framed.
    private var framedSeconds: Float = 0
    /// How much of the floor applies, 0 to 1. On music that isn't calm it is all in, as quality
    /// round 1 set it. On calm music, which the owner wants seen from inside or close, it
    /// comes in only while the measured fog is over `fogAllowed` and gives way while it is
    /// under, so the camera stands back only as far as the frame needs. It eases in and out
    /// of its ends: `drive` moves at a steady rate and `engaged` is its smoothstep, so the
    /// camera starts to pull out or in gently.
    var engaged: Float { drive * drive * (3 - 2 * drive) }
    private var drive: Float = 1
    /// How much of the nearer framing the counted fog has taken back, 0 to 1.
    package private(set) var heldBack: Float = 0

    /// The count's fog over which the floor comes back to a field form's view, which let it go,
    /// on music that isn't calm; calm music's is `fogAllowed` (ADR 0531). And how fast, a second,
    /// for each unit over or under: slowly, since the view's own move is to stay the only one.
    static let formFog: Float = 0.25
    static let formFogRate: Float = 0.6
    /// How much of the floor the counted fog has brought back to such a view, 0 to 1, eased at
    /// its ends as `engaged` is.
    package var regained: Float { fogged * fogged * (3 - 2 * fogged) }
    private var fogged: Float = 0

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
    /// `takeover` is how far a takeover's field covers the frame, 0 to 1, whose fog isn't a
    /// form's.
    package mutating func heed(fog: Float?, calm: Float, dt: Float, takeover: Float = 0) {
        guard let fog else { return }
        let calm = min(max(calm, 0), 1)
        // Music that isn't calm asks for the whole floor whatever the fog.
        let over = fog - Self.fogAllowed * calm + (1 - calm)
        drive = min(max(drive + over * Self.fogRate * max(dt, 0), 0), 1)
        let bound = Self.nearFog + (Self.fogAllowed - Self.nearFog) * calm
        heldBack = min(max(heldBack + (fog - bound) * Self.nearFogRate * max(dt, 0), 0), 1)
        let allowed = Self.formFog + (Self.fogAllowed - Self.formFog) * calm
        let rate = Self.formFogRate * (1 - min(max(takeover, 0), 1))
        fogged = min(max(fogged + (fog - allowed) * rate * max(dt, 0), 0), 1)
    }

    /// The fill the floor frames the reach at for a showing framed `nearer`, 0 to 1, with an
    /// edge of `hardness`, 0 to 1 (`FormBody`), on music `calm`, 0 to 1: from the whole ball's
    /// `fill` toward `calmFill` by the calm and the nearness, and toward `notCalmFill` by the
    /// rest and the edge's hardness, less what the counted fog has taken back; then `wider`,
    /// 0 to 1, of the way to a swimmer showing's `SwimmerShowing.wideFill` (ADR 0488).
    package func fill(nearer: Float, calm: Float, hardness: Float, wider: Float = 0) -> Float {
        let calm = min(max(calm, 0), 1)
        let near =
            (Self.calmFill - Self.fill) * calm * min(max(nearer, 0), 1)
            + (Self.notCalmFill - Self.fill) * (1 - calm) * min(max(hardness, 0), 1)
        let fill = Self.fill + near * (1 - heldBack)
        guard wider > 0 else { return fill }
        return fill + (SwimmerShowing.wideFill - fill) * min(wider, 1)
    }

    /// The fill of the reach a close shot of the hardest edge may stand at (ADR 0561): from there
    /// the body runs off the frame, and its edge is what is seen. At `fill` such a shot and a full one
    /// landed at one distance.
    static let closeFill: Float = 2
    /// How much of the way there the softest showing of a hard shape goes.
    static let closeLeast: Float = 0.4

    /// `fill` taken toward `closeFill` by how far the shot is `close`, 0 to 1, on a showing whose edge
    /// is of `hardness`.
    static func closer(_ fill: Float, close: Float, hardness: Float) -> Float {
        guard close > 0 else { return fill }
        let way = close * (closeLeast + (1 - closeLeast) * min(max(hardness, 0), 1))
        return fill + max(closeFill - fill, 0) * way
    }

    /// The fill a composition frames the reach at (`Ikebana.Placement`), of its drawn `fill`: a
    /// body larger than the whole ball's `fill` gives back what the counted fog has taken, and a
    /// swimmer showing's `wider` holds it no nearer than that showing asks (ADR 0488).
    package func placed(_ fill: Float, wider: Float) -> Float {
        let held = fill > Self.fill ? fill + (Self.fill - fill) * heldBack : fill
        return held + (min(held, SwimmerShowing.wideFill) - held) * min(max(wider, 0), 1)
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

    /// Eases toward `measured` over `dt`, with a drop framed by `compression`; the first count is
    /// taken at once.
    package mutating func follow(_ measured: Float?, compression: Float = 0, dt: Float) {
        framedSeconds = compression > 0 ? framedSeconds + max(dt, 0) : 0
        guard let measured else { return }
        func eased(_ reach: Float?, over seconds: Float) -> Float {
            guard let reach else { return measured }
            return reach + (measured - reach) * (1 - exp(-max(dt, 0) / seconds))
        }
        if reach == nil { mass = Glide(value: measured) }
        let (fast, slow) = (Self.massSeconds.lowerBound, Self.massSeconds.upperBound)
        let settled = TrackCharacter.smooth(framedSeconds, Self.settleSeconds)
        mass.step(to: measured, over: fast + (slow - fast) * settled, dt: dt)
        reach = eased(reach, over: Self.seconds)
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
    /// form's view stands in its radii. A form's view gives `regained` of it back, 0 to 1, where
    /// the frame counts as fog, except in the tunnel's mouth.
    package static func outside(
        _ shape: LookShape, organic: ShapeOrganic.Frame, regained: Float = 0
    ) -> Float {
        let letGo = 1 - regained * (1 - organic.hard.mouth)
        return (1 - shape.within) * (1 - shape.takeover) * (1 - organic.follow * letGo)
    }

    /// The camera's distance in a field form's radii under which a view of it is one from
    /// inside, for a composition: the view along it is the nearest from outside.
    static let insideRadii: ClosedRange<Float> = 0.7...1.05

    /// How much a composition may place a look of `shape` and `organic`'s views on the frame, 0
    /// to 1: all but as far as it is seen from inside. A field form seen from outside may be,
    /// where the floor (`outside`) gives way to every one of its views.
    static func placeable(_ shape: LookShape, organic: ShapeOrganic.Frame) -> Float {
        let within = 1 - TrackCharacter.smooth(organic.formRadii, insideRadii)
        return (1 - shape.within) * (1 - shape.takeover) * (1 - organic.follow * within)
    }

    /// The formation pull under which a shape stops holding its particles, from its top, where
    /// it holds them all, to its bottom, where they are a cloud round it (quality round 2: a
    /// calm haze's push or a field takeover gives the pull away to a quarter, and the camera
    /// inside the form's reach then shows grain from edge to edge, no form and no dark).
    static let heldPull: ClosedRange<Float> = 0.35...0.7

    /// How loose the form a look shows is, 0 to 1: the share of the look a shape, a formation
    /// or the cells hold, times how far the ambience's `formationPull` is under `heldPull`,
    /// times `depth` (`Tune.insideNeedsForm`). A free look has no form to read, so it counts
    /// as held. The floor keeps the camera out of a loose form (`distance`).
    package static func loose(shape: LookShape, formationPull: Float, depth: Float) -> Float {
        guard depth > 0 else { return 0 }
        let held = min(max(shape.formed + shape.cells, 0), 1)
        return min(depth, 1) * held * (1 - TrackCharacter.smooth(formationPull, heldPull))
    }

    /// `distance`, raised toward the floor for the eased reach by `outside`, 0 to 1: how much
    /// the look keeps the camera outside the flock, times how much of the floor the measured
    /// fog brought in. The floor frames the reach at `fill` of the half height, by default
    /// `Self.fill` (`fill(nearer:calm:hardness:)`). Before the first count, `distance`.
    /// A `loose` form (`loose(shape:formationPull:depth:)`) takes back that share of what the
    /// look's inside views let go and of a fill nearer than `Self.fill`, framing the reach
    /// whole with black round it: a form whose particles are a cloud reads only from outside.
    /// Of the share `explored`, which the look round from inside let go, it takes back only as
    /// far as where the reach takes the near fill `calm` allows (`fill(nearer:calm:hardness:)`):
    /// a calm haze is seen close, filling the frame. A view from outside is left to the fog
    /// count, as without `loose`: on calm music with little fog the haze holds its lit share
    /// from where the look framed it (`Ambience`).
    package func distance(
        _ distance: Float, fieldOfView: Float, outside: Float, fill: Float? = nil,
        loose: Float = 0, calm: Float = 0, explored: Float = 0
    ) -> Float {
        guard let reach else { return distance }
        guard loose > 0 else {
            let floor = Self.least(reach: reach, fieldOfView: fieldOfView, fill: fill)
            guard floor > distance else { return distance }
            return distance + (floor - distance) * min(max(outside, 0), 1) * engaged
        }
        let loose = min(loose, 1)
        let outside = min(max(outside, 0), 1)
        let explored = min(max(explored, 0), 1 - outside)
        let asked = fill ?? Self.fill
        let held = asked > Self.fill ? asked + (Self.fill - asked) * loose : asked
        let floor = Self.least(reach: reach, fieldOfView: fieldOfView, fill: held)
        let share = outside * engaged
        var floored = distance
        if floor > distance {
            floored += (floor - distance) * (share + (1 - outside - explored) * loose)
        }
        let close = Self.least(
            reach: reach, fieldOfView: fieldOfView,
            fill: self.fill(nearer: 1, calm: calm, hardness: 0))
        if explored > 0, close > distance { floored += (close - distance) * explored * loose }
        return floored
    }

    /// The camera's distance as the renderer frames it: `distance` floored
    /// (`distance(_:fieldOfView:outside:fill:)`), drawn by `compression`, 0 to 1, toward where
    /// the flock's reach, gliding over `massSeconds`, takes `DropMoves.compressFill` of the
    /// frame's half height: a drop's compression framed on the gathered mass as it is. A
    /// composition's `placed`, 0 to 1, frames the reach at `placedFill` first, wherever the
    /// look or the floor had the eye.
    func framed(
        _ distance: Float, fieldOfView: Float, outside: Float, fill: Float? = nil,
        loose: Float = 0, calm: Float = 0, explored: Float = 0, placed: Float = 0,
        placedFill: Float = Self.fill, compression: Float
    ) -> Float {
        var floored = self.distance(
            distance, fieldOfView: fieldOfView, outside: outside, fill: fill, loose: loose,
            calm: calm, explored: explored)
        if placed > 0, let reach {
            let placement = Self.least(reach: reach, fieldOfView: fieldOfView, fill: placedFill)
            floored += (placement - floored) * min(placed, 1)
        }
        guard let massReach, compression > 0 else { return floored }
        let mass = Self.least(
            reach: massReach, fieldOfView: fieldOfView, fill: DropMoves.compressFill)
        return floored + (mass - floored) * min(compression, 1)
    }

    /// What the particles' light is multiplied by with the camera at `floored` where the look
    /// put it at `look`: a flock seen from farther covers less of the frame, so each pixel holds
    /// more of its light, by the square of the distance. The light was set for a camera no
    /// nearer than the panel's nearest, so a nearer look counts as that.
    /// It takes no more than `leastLight` leaves.
    package static func light(look: Float, floored: Float) -> Float {
        let set = max(look, Float(Tune.cameraDistance.range.lowerBound))
        guard floored > set else { return 1 }
        return max(set * set / (floored * floored), leastLight)
    }

    /// The least of the light a camera held farther out than its look leaves. A look that near
    /// has the eye inside the flock, whose light on a pixel falls by less than the square, and a
    /// small body on black in a loud part was at a tenth of its light.
    static let leastLight: Float = 0.3
}

/// A value that follows its aim with an eased start and end and never overshoots: a critically
/// damped spring, stepped exactly, so the frame rate doesn't change it.
struct Glide: Equatable {
    var value: Float = 0
    private var speed: Float = 0

    init(value: Float = 0) { self.value = value }

    /// Moves toward `aim` over `dt`, `seconds` the spring's time.
    mutating func step(to aim: Float, over seconds: Float, dt: Float) {
        guard dt > 0, seconds > 0 else { return }
        let off = value - aim
        let push = (speed + off / seconds) * dt
        let left = exp(-dt / seconds)
        value = aim + (off + push) * left
        speed = (speed - push / seconds) * left
    }
}
