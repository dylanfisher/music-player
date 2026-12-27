import Foundation
import simd

/// What the camera looks at besides the flock's middle (ADR 0561, plan entry 4x). The owner: "there
/// is so much that can be done and such unique stories to tell with camera movement", and "i want to
/// make sure the journey is an emergent property". Nothing here lays a journey out: on a phrase's
/// first beat, once the last subject has been held a while, the next is drawn from what is there
/// now, weighed by the leanings the track drew for itself and by what was looked at lately. The
/// middle is one of the choices, and so is staying.
///
/// It says what to look at and whether to look now; `CameraLook` in the rig finds the place and turns
/// to it slowly. It answers no hit. While the flock gathers for a drop, or a drop's move or the look
/// round from inside has the camera, it lets go, and for the beats after a burst nothing new is
/// drawn, so a drop keeps its one move. Under Camera Explore; at 0 nothing is drawn and the camera
/// looks where it did. Values in, values out.
struct CameraSubject {
    enum Kind: Int, CaseIterable, Sendable {
        /// The flock's middle.
        case body
        /// Where the flock is far denser on one side, and the same in a showing of the swimmers.
        case knot, swimmers
        /// One part of a flock that has come apart, and a composition's second mass.
        case part, second
        /// What the body reaches out with for the line that leads.
        case lead
        /// The body's edge, and the empty space beside it.
        case edge, space
        /// The flock beside the body that stands out most (`FlockPlaces`, ADR 0643).
        case flock
    }

    /// What the rig takes each frame.
    struct Frame: Equatable, Sendable {
        var kind = Kind.body
        /// How far to look at it, 0 to 1.
        var share: Float = 0
        /// Which part, and for an edge or a space the way to it across the frame, right and up,
        /// and how far off the middle, in the flock's reaches.
        var part = 0
        var way = SIMD2<Float>(1, 0)
        var off: Float = 0
        /// How far the framing counts the flocks beside the body, whatever it looks at (`CameraFlocks`).
        var flocks: Float = 0
        /// A new number with each subject drawn, at which an edge or a space takes its place in the
        /// flock's space.
        var count = 0

        init() {}
    }

    /// What a step reads.
    struct Moment {
        /// How far each subject is there, 0 to 1, by `Kind`'s order.
        var there = [Float](repeating: 0, count: Kind.allCases.count)
        /// A phrase or a bar begins now; nothing new may be drawn; and the camera is another's.
        var phrase = false
        var barLine = false
        var holds = false
        var letsGo = false
        var calm: Float = 0
        var bar: Float = 2
    }

    /// How much the flock's middle weighs against a subject that is all there.
    static let middle: Float = 0.5
    /// How far a track's leanings go either way of even, as a power of e.
    static let leaning: Float = 0.9
    /// What a subject just looked at is weighed by, and the seconds over which that is forgotten.
    static let again: Float = 0.2
    static let forgetSeconds: Float = 60
    /// The bars a subject is held before another may be drawn, on music that isn't calm and
    /// calm; how likely one still there is then kept, falling with the time it has had.
    static let bars: ClosedRange<Float> = 4...14
    static let calmBars: Float = 1.5
    static let keeps: ClosedRange<Float> = 0.15...0.65
    static let keptSeconds: Float = 45
    /// How far it must be there to be drawn, and under which it is let go.
    static let least: Float = 0.25
    static let gone: Float = 0.1
    /// The share of the flock that may be out of the body where its flocks aren't worth looking for and
    /// where they are.
    static let flocked: ClosedRange<Float> = 0.02...0.25
    static let salt: UInt32 = 0x0561_5B1E
    static let flockSalt: UInt32 = 0x0643_F10C

    private(set) var frame = Frame()
    /// What the rig takes: the subject, let go while the camera is another's.
    private(set) var shown = Frame()
    private var random: SeededRandom
    /// The track's leanings: what each subject's weight is multiplied by, and how it stays.
    let leans: [Float]
    let stays: Float
    /// The seconds since each was last looked at.
    private var since = [Float](repeating: .infinity, count: Kind.allCases.count)
    /// A phrase has begun since the last draw was looked at: one that nothing could be drawn on is
    /// waited out to a bar's first beat.
    private var due = false
    private var held: Float = 0
    private var hold: Float = 0

    init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ Self.salt)
        var leans: [Float] = []
        for kind in Kind.allCases where kind != .flock {
            leans.append(exp(Self.leaning * (2 * random.next() - 1)))
        }
        // Of its own, so the others' draws are what they are without it.
        var own = SeededRandom(seed: seed ^ Self.flockSalt)
        leans.append(exp(Self.leaning * (2 * own.next() - 1)))
        self.leans = leans
        stays = BoundOutline.within(Self.keeps, random.next())
        // The first is drawn at the first phrase after a while on the whole.
        hold = BoundOutline.within(Self.bars, random.next())
    }

    /// The weight each subject is drawn by now.
    func weights(_ there: [Float]) -> [Float] {
        Kind.allCases.map { kind in
            let index = kind.rawValue
            let there = kind == .body ? Self.middle : there[index]
            guard there >= Self.least else { return 0 }
            let fresh = 1 - (1 - Self.again) * exp(-since[index] / Self.forgetSeconds)
            return there * leans[index] * fresh
        }
    }

    mutating func step(_ moment: Moment, lever: Float, dt: Float) {
        guard lever > 0 else {
            (frame, shown) = (Frame(), Frame())
            return
        }
        held += dt
        for index in since.indices { since[index] += dt }
        since[frame.kind.rawValue] = 0
        let there = frame.kind == .body ? 1 : moment.there[frame.kind.rawValue]
        // What has gone is let go at once, and stays let go until the next is drawn.
        if there < Self.gone { frame.share = 0 }
        let gone = frame.kind != .body && frame.share == 0
        if moment.phrase { due = true }
        if due, moment.barLine, !moment.holds, !moment.letsGo {
            due = false
            let bars = hold * (1 + (Self.calmBars - 1) * moment.calm)
            if gone || held >= bars * moment.bar { draw(moment, gone: gone) }
        }
        shown = frame
        shown.share *= moment.letsGo ? 0 : min(lever, 1)
    }

    /// The same count of numbers each time, whatever it decides.
    private mutating func draw(_ moment: Moment, gone: Bool) {
        let (stay, pick, turn, off, part, next) = (
            random.next(), random.next(), random.next(), random.next(), random.next(),
            random.next()
        )
        hold = BoundOutline.within(Self.bars, next)
        if !gone, stay < stays * exp(-max(held - 15, 0) / Self.keptSeconds) { return }
        let weights = weights(moment.there)
        var left = pick * weights.reduce(0, +)
        var kind = Kind.body
        for candidate in Kind.allCases where weights[candidate.rawValue] > 0 {
            kind = candidate
            left -= weights[candidate.rawValue]
            if left <= 0 { break }
        }
        held = 0
        guard kind != frame.kind || kind == .edge || kind == .space || gone else { return }
        frame.kind = kind
        frame.count += 1
        frame.share = kind == .body ? 0 : 1
        frame.part = Int(part * 2.999)
        // Flattened: the frame is wide, and a body off its top or bottom is soon out of it.
        let angle = 2 * Float.pi * turn
        frame.way = SIMD2(cos(angle), 0.55 * sin(angle))
        frame.off = off
    }
}

/// Where the rig finds the subject, and how it turns to it (ADR 0561): the point looked at follows
/// the subject on a critically damped spring, so it leaves, arrives and changes its mind at one
/// smooth speed, and comes home to the middle when the subject lets go.
struct CameraLook {
    /// The spring's time, in seconds, on music that isn't calm and calm.
    static let seconds: Float = 2.2
    static let calmSeconds: Float = 3.6
    /// How much of the way to each it looks, so that the body stays in the frame.
    static let shares: [CameraSubject.Kind: Float] = [
        .knot: 0.8, .swimmers: 0.8, .part: 0.75, .second: 0.55, .lead: 0.8, .edge: 1, .space: 1,
        .flock: 0.6,
    ]
    /// How far off the middle an edge and a space are, in the flock's reaches.
    static let edges: ClosedRange<Float> = 0.65...0.85
    static let spaces: ClosedRange<Float> = 0.35...0.65
    /// How far ahead of a flock it looks, in seconds of its way: the spring trails by about twice its time.
    static let ahead: Float = 1.5
    /// The farthest off the middle it looks, in the flock's reaches.
    static let most: Float = 0.85

    /// The point looked at, off the flock's middle, and how far the body's own place on the frame
    /// gives way to it, 0 to 1.
    private(set) var point = SIMD3<Float>.zero
    private(set) var given: Float = 0
    private var speed = SIMD4<Float>.zero
    private var count = 0
    private var way = SIMD3<Float>.zero

    /// Where the subject is now, off the flock's middle in the flock's space; nil where it can't be
    /// told, and for the middle itself. `facing` is the last frame's camera's.
    mutating func place(_ inputs: CameraRig.Inputs, facing: simd_float3x3) -> SIMD3<Float>? {
        let subject = inputs.move.subject
        guard subject.share > 0 else { return nil }
        let reach = inputs.floor.reach ?? FlockSpace.sphereRadius
        if subject.count != count {
            count = subject.count
            way = facing * SIMD3(subject.way, 0)
        }
        let found: SIMD3<Float>? =
            switch subject.kind {
            case .body: nil
            case .knot, .swimmers: inputs.knot
            case .part: FormBody.centers(inputs.body)[subject.part] * inputs.bound
            case .second: inputs.body.place.growth.second.at * inputs.bound
            case .lead: inputs.lead
            case .edge: way * BoundOutline.within(Self.edges, subject.off) * reach
            case .space: way * BoundOutline.within(Self.spaces, subject.off) * reach
            case .flock: inputs.flocks.drawn.map { $0.at + Self.ahead * $0.heading }
            }
        guard let found, let share = Self.shares[subject.kind] else { return nil }
        let to = found * share
        return to * min(1, Self.most * reach / max(simd_length(to), 1e-3))
    }

    /// Steps the point toward the subject, which `open`, 0 to 1, lets it look at: less as the camera
    /// is inside the flock, and none across a wide canvas.
    mutating func step(_ inputs: CameraRig.Inputs, open: Float, facing: simd_float3x3) {
        guard inputs.dt > 0 else { return }
        // A cut takes its view whole, and no eased move follows it to bring the point level.
        if inputs.move.cut { point = Self.level(point, back: facing.columns.2) }
        let place = place(inputs, facing: facing).map { Self.level($0, back: facing.columns.2) }
        // With nothing else to look at, a view from far off goes round the densest part. The body
        // keeps its place on the frame, which that part takes (`FarView`).
        let pivot = place == nil && inputs.knot != nil ? inputs.far.pivot * open : 0
        guard place != nil || given != 0 || pivot > 0 || point != .zero else { return }
        let isFlock = inputs.move.subject.kind == .flock
        // It lets go of a flock as that joins the body or thins out.
        let there = isFlock ? inputs.flocks.drawn?.sight ?? 0 : 1
        let share = place == nil ? 0 : inputs.move.subject.share * open * there
        var aim = SIMD4((place ?? .zero) * share, share)
        if pivot > 0, let knot = inputs.knot {
            let reach = inputs.floor.reach ?? FlockSpace.sphereRadius
            let near = min(1, Self.most * reach / max(simd_length(knot), 1e-3))
            aim = SIMD4(Self.level(knot * near, back: facing.columns.2) * pivot, 0)
        }
        // A flock moves, and may be let go for another: always as slowly as on calm music.
        let calm = isFlock ? 1 : inputs.calm
        let seconds = Self.seconds + (Self.calmSeconds - Self.seconds) * calm
        let off = SIMD4(point, given) - aim
        let push = (speed + off / seconds) * inputs.dt
        let left = exp(-inputs.dt / seconds)
        let next = aim + (off + push) * left
        speed = (speed - push / seconds) * left
        (point, given) = (SIMD3(next.x, next.y, next.z), next.w)
        // Home: the middle again, to the bit.
        if share == 0, pivot == 0, abs(given) < 1e-4, simd_length(point) < 1e-4,
            simd_length(speed) < 1e-4
        {
            (point, given, speed) = (.zero, 0, .zero)
        }
    }

    /// `point` as seen from the way `back`: one behind the middle would take the eye, which stands off
    /// it by the floor's distance, into the flock, so it is brought level with the middle.
    static func level(_ point: SIMD3<Float>, back: SIMD3<Float>) -> SIMD3<Float> {
        let along = simd_dot(point, back)
        let soft = 0.3 * simd_length(point)
        let kept = 0.5 * (along + (along * along + soft * soft).squareRoot())
        return point + (kept - along) * back
    }
}

extension Director {
    /// Steps what the camera looks at on what `direction` shows, after all that shapes it.
    @inline(never) mutating func stepCameraSubject(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.cameraCuts) > 0 ? base.float(.cameraExplore) : 0
        let timing = cuts.timing
        var moment = CameraSubject.Moment()
        (moment.phrase, moment.barLine) = (timing.downbeat, timing.downbeat || timing.barLine)
        moment.holds =
            timing.burst || timing.beatsSinceBurst < CameraCuts.afterBurstBeats || timing.assembling
            || cuts.rare.holds || cuts.arcs.isOn
        moment.letsGo =
            timing.preparation >= CameraCuts.preparing || direction.compression > 0
            || macro.isActive || field.isActive || cuts.explore.holding
            || (cuts.arcs.isOn && cuts.subject.frame.kind == .space)
        moment.calm = shown.calm
        moment.bar = CameraCuts.barSeconds(timing)
        let body = direction.body
        let look = looks.look
        let whole = look.formation.shapeKind.organicWhole
        let composed = body.place.share
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        func set(_ kind: CameraSubject.Kind, _ there: Float) {
            // A composition holds the body where it is, and leaves only its second mass to look at.
            // A flock beside it is one more, and draws the eye half as readily there.
            let gives: Float = kind == .second ? 0 : kind == .flock ? 0.5 : 1
            moment.there[kind.rawValue] = there * (1 - gives * composed)
        }
        let swimming = TrackCharacter.smooth(direction.swimmers.share, 0.2...0.6)
        set(.knot, (1 - 0.6 * direction.look.shape.formed) * (1 - swimming))
        set(.swimmers, swimming)
        set(.part, TrackCharacter.smooth(body.apart, 0.3...0.8) * (whole ? 0 : 1))
        set(.second, composed * (body.place.growth.second.share > 0 ? 1 : 0))
        set(.lead, TrackCharacter.smooth(leadPart.leading, 0.1...0.5))
        // An edge is worth looking at where it is hard, and space where the music leaves some.
        set(.edge, CameraStay.hasEdge(look) ? 0.4 + 0.6 * body.hardness : 0)
        set(.space, 0.3 + 0.5 * (1 - part.energy))
        let flocks = lever > 0 ? min(base.float(.cameraFlocks), 1) * tempers.frame.weight : 0
        set(.flock, flocks * TrackCharacter.smooth(tempers.frame.most, CameraSubject.flocked))
        cuts.subject.step(moment, lever: lever, dt: dt)
        direction.camera.subject = cuts.subject.shown
        direction.camera.subject.flocks = moment.letsGo ? 0 : flocks * min(lever, 1)
    }
}
