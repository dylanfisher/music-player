import Foundation
import simd

/// A view from far off that stays alive (ADR 0596). The owner: "a very slow orbit around the dense
/// or interesting shape", and "slowly zooming back in, or having particles come at us towards the
/// camera could help, or we just don't sit at this zoomed out view for very long. or [...] increase
/// the intensity of the physics/blasts/hits etc so that they look impactful when zoomed out, too".
///
/// While the body is small on the screen the camera goes slowly round its densest part, and after a
/// while it drifts back in; hits push harder by how small the body is; and now and then some of what
/// roams outside flies past the camera (`OpenSpace.Visit`). Each track draws how it leans to each,
/// and each far view how long it waits. It answers no hit, and lets go of the camera before a drop.
/// Under Camera Explore; at 0 there is none of it. Values in, values out.
struct FarView {
    /// What the rig takes each frame.
    struct Frame: Equatable, Sendable {
        /// How much faster the orbit goes, in radians a second, and how far the camera goes round the
        /// densest part and not the flock's middle, 0 to 1.
        var orbit: Float = 0
        var pivot: Float = 0
        /// How far the camera has drifted in, 0 to 1, to where the reach takes `fill` of the frame's
        /// half height.
        var near: Float = 0
        var fill: Float = CameraFloor.fill

        init() {}

        /// `distance` as the drift takes it, of a flock that reaches `reach`. By the distances'
        /// ratio, so the body grows on the screen at an even pace, and never further out.
        func drifted(_ distance: Float, reach: Float?, fieldOfView: Float) -> Float {
            guard near > 0, let reach else { return distance }
            let close = CameraFloor.least(reach: reach, fieldOfView: fieldOfView, fill: fill)
            guard close < distance else { return distance }
            return distance * pow(close / distance, near)
        }
    }

    /// What a step reads.
    struct Moment {
        /// How loud and fast the music is, 0 to 1, and how calm.
        var drive: Float = 0
        var calm: Float = 0
        /// Whether a drop or another move has the camera.
        var letsGo = false
    }

    /// The share of the frame's half height the reach takes where a view is wholly far, and where it
    /// isn't at all. The floor's whole ball stands at the second (`CameraFloor.fill`).
    static let sizes: ClosedRange<Float> = 0.45...0.85
    /// The orbit's speed on calm music and on loud and fast, and how a track leans.
    static let speeds: ClosedRange<Float> = 0.045...0.085
    static let turns: ClosedRange<Float> = 0.75...1.3
    /// The seconds a far view is held before the drift, on loud and fast music and on calm, how a
    /// track leans, and how much each view draws of its own.
    static let loudWait: Float = 9
    static let calmWait: Float = 42
    static let waits: ClosedRange<Float> = 0.7...1.4
    static let ownWaits: ClosedRange<Float> = 0.75...1.35
    /// The time of the spring the drift is on, a quarter or so of what it takes, the same way.
    static let loudDrift: Float = 3.5
    static let calmDrift: Float = 9
    /// How far in it goes, and the fill it goes toward.
    static let depths: ClosedRange<Float> = 0.65...1
    static let fills: ClosedRange<Float> = 0.95...1.3
    /// How much of the way to a composition's place the body keeps, less by this, once in.
    static let centered: Float = 0.35
    /// How far the formation's framing lets the orbit by.
    static let letBy: Float = 0.6
    /// The mean seconds between visits, on loud and fast music and on calm, for a track that leans to
    /// them wholly; under `line` a track has none. And how long one lasts.
    static let loudVisits: Float = 12
    static let calmVisits: Float = 36
    static let line: Float = 0.2
    static let visitSeconds: ClosedRange<Float> = 11...18
    /// How long the view's share takes to follow.
    static let seconds: Float = 1.6
    /// How much harder a hit pushes with the body smallest.
    static let harder: Float = 0.9
    /// The pushes it takes: each moves the particles it reaches, and none is light.
    static let pushes: [Tune] = [
        .kickWavePush, .shockKick, .snareTwistPush, .minorShocks, .burstKick, .cometKick,
    ]
    static let salt: UInt32 = 0x0596_FA21

    /// How the last frame was seen (`Director.saw`): how much of the frame's half height the reach
    /// took, and would have without the drift; whole before there is one.
    private(set) var size: Float = 1
    private(set) var asked: Float = 1
    private(set) var frame = Frame()
    private(set) var visit = OpenSpace.Visit()
    /// How far off the view is, 0 to 1: as drawn, and but for the drift.
    private var small = Glide()
    private var far = Glide()
    private var free = Glide(value: 1)
    private var drift = Glide()
    private var held: Float = 0
    private var wait: Float = 0
    private var depth: Float = 1
    private var seed: UInt32?
    private var random = SeededRandom(seed: 1)
    /// The track's leanings.
    private(set) var turning: Float = 1
    private(set) var patience: Float = 1
    private(set) var visits: Float = 0
    /// What is left until the next visit, 1 a mean, and of the one there is, in seconds.
    private var untilVisit: Float = 1
    private var visitLeft: Float = 0

    /// How small the body is on the screen, 0 to 1.
    var smallness: Float { small.value }

    /// The share of the frame's half height a ball of `reach` takes from `distance`.
    static func size(reach: Float, distance: Float, fieldOfView: Float) -> Float {
        let sine = min(reach / max(distance, 1e-3), 0.99)
        return sine / (1 - sine * sine).squareRoot() / tan(fieldOfView / 2)
    }

    /// Takes how the last frame was seen; across a `wide` canvas no view is far.
    mutating func saw(_ pose: CameraRig.Pose, reach: Float?, wide: Float) {
        guard let reach, wide < 0.5 else {
            (size, asked) = (1, 1)
            return
        }
        size = Self.size(reach: reach, distance: pose.floored, fieldOfView: pose.fieldOfView)
        asked = Self.size(reach: reach, distance: pose.asked, fieldOfView: pose.fieldOfView)
    }

    private mutating func within(_ range: ClosedRange<Float>) -> Float {
        BoundOutline.within(range, random.next())
    }

    /// Draws how the next far view goes: always the same count of numbers.
    private mutating func draw() {
        (held, wait) = (0, within(Self.ownWaits))
        (depth, frame.fill) = (within(Self.depths), within(Self.fills))
    }

    mutating func step(_ moment: Moment, seed: UInt32, lever: Float, dt: Float) {
        guard lever > 0 else {
            (frame, visit) = (Frame(), OpenSpace.Visit())
            (small, far, drift, visitLeft, self.seed) = (Glide(), Glide(), Glide(), 0, nil)
            return
        }
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
            (turning, patience) = (within(Self.turns), within(Self.waits))
            visits = max(random.next() - Self.line, 0) / (1 - Self.line)
            untilVisit = -log(1 - random.next())
            draw()
        }
        let lever = min(lever, 1)
        small.step(
            to: 1 - TrackCharacter.smooth(size, Self.sizes), over: Self.seconds, dt: dt)
        far.step(to: 1 - TrackCharacter.smooth(asked, Self.sizes), over: Self.seconds, dt: dt)
        free.step(to: moment.letsGo ? 0 : 1, over: Self.seconds, dt: dt)
        let drive = min(max(moment.drive, 0), 1)
        func mixed(_ calm: Float, _ loud: Float) -> Float { calm + (loud - calm) * drive }
        let isFar = far.value > 0.3
        if isFar {
            held += dt
        } else if far.value < 0.1, held > 0 {
            draw()
        }
        let goesIn = isFar && held > wait * patience * mixed(Self.calmWait, Self.loudWait)
        drift.step(
            to: goesIn ? depth * lever : 0, over: mixed(Self.calmDrift, Self.loudDrift), dt: dt)
        frame.near = drift.value < 1e-4 ? 0 : drift.value
        frame.pivot = far.value * free.value * lever
        frame.orbit = frame.pivot * turning * mixed(Self.speeds.lowerBound, Self.speeds.upperBound)
        stepVisit(isFar && !moment.letsGo, mean: mixed(Self.calmVisits, Self.loudVisits), dt: dt)
    }

    /// Starts a visit now and then, and ends the one there is.
    private mutating func stepVisit(_ isOpen: Bool, mean: Float, dt: Float) {
        visitLeft -= dt
        if visitLeft <= 0 { visit.isOn = false }
        guard isOpen, !visit.isOn, visits > 0 else { return }
        untilVisit -= dt * visits / mean
        guard untilVisit <= 0 else { return }
        untilVisit = -log(1 - random.next())
        visitLeft = within(Self.visitSeconds)
        visit = OpenSpace.Visit(
            isOn: true, angle: 2 * .pi * random.next(), aside: within(OpenSpace.Visit.asides))
    }

    /// Makes the hits on `direction` push harder by how small the body is, none on calm music, whose
    /// flock gets no shocks.
    func strengthen(_ direction: inout Direction, calm: Float, lever: Float) {
        let share = smallness * (1 - min(max(calm, 0), 1)) * min(max(lever, 0), 1)
        guard share > 0 else { return }
        let factor = 1 + Self.harder * share
        for tune in Self.pushes { direction.orchestrated[tune] *= factor }
        direction.kickThrowLift *= factor
    }
}

extension Director {
    /// Steps the far view on the part at the map's `position`, nil with none, after what else moves
    /// the camera and starts the hits. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepFarView(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.cameraCuts) > 0 ? base.float(.cameraExplore) : 0
        let timing = cuts.timing
        let calm = TrackCharacter.smooth(shown.calm, Ambience.calmRange)
        let energy = PartReading(plan: plan, position: position, live: intensity.value).energy
        farView.step(
            FarView.Moment(
                drive: (0.6 * energy + 0.4 * shown.pace) * (1 - calm), calm: calm,
                letsGo: timing.preparation >= CameraCuts.preparing || direction.compression > 0
                    || timing.burst || macro.isActive || field.isActive
                    || cuts.explore.holding || cuts.rare.holds),
            seed: trackSeed, lever: lever, dt: dt)
        direction.farView = farView.frame
        direction.largerWorld.space.visit = farView.visit
        farView.strengthen(&direction, calm: calm, lever: lever)
    }
}
