import Foundation
import simd

/// How the flock uses a frame far wider than a display, as one picture across two (ADR 0538).
/// The flock's space is stretched along the screen's horizontal, so its bound, its grid and its
/// guard reach from edge to edge, and in that space a field like a composition's (`BodyGrowth`)
/// holds an uneven body: slow waves along the width make one, two or three unequal masses that
/// travel from side to side over many bars, and streams run along it. Forces take the particles
/// there (`WideCanvasShaders`); nothing moves where one is drawn.
///
/// Each look draws its own amounts from a stream of the track's seed. The count of lit cells on
/// either half of the frame leans the field toward a half that empties. Up to 16:9 the share is
/// 0 and nothing of it runs. Values in, values out.
package struct WideCanvas {
    /// What the renderer reads on a step.
    package struct Frame: Equatable, Sendable {
        /// How far the canvas is in, 0 to 1: by the frame's aspect and Wide Canvas, eased.
        package var share: Float = 0
        /// How many times wider than high the flock's space is.
        package var stretch: Float = 1
        /// The waves along the width: x and z their radians a reach, y and w their phases.
        package var waves = SIMD4<Float>.zero
        /// x the waves' height, y how far they tilt up the frame, z the streams' push, w their
        /// phase.
        package var shape = SIMD4<Float>.zero
        /// How many streams lie over each other, in radians a reach.
        package var layers: Float = 0
        /// How much of the stretch the field's noise keeps, 0 for round lumps to 1.
        package var streaks: Float = 0
        /// How hard the field leans along the axis, toward the emptier half: -1 to 1, and
        /// further each way toward one that stays empty.
        package var lean: Float = 0
        /// A drop's throw along the width, 1 at its start and fading.
        package var thrown: Float = 0
        /// How far the opening frees the flock's speed, as a burst's scatter does, 0 to 1.
        package var opening: Float = 0
        /// The body's field, which stands in for a composition's while the canvas is in.
        package var growth = BodyGrowth()

        package static let none = Frame()
    }

    /// What a step reads of the frame and the music.
    package struct Moment {
        package var aspect: Float
        package var lever: Float
        package var seed: UInt32
        /// The director's count of changes of look.
        package var changes: Int
        package var beat: Float
        /// Whether a drop bursts now.
        package var isDrop = false
        /// The share of the cells lit on the half of the frame the axis points from and the one
        /// it points to; nil before a count.
        package var sides: SIMD2<Float>?

        package init(
            aspect: Float, lever: Float, seed: UInt32, changes: Int, beat: Float,
            isDrop: Bool = false, sides: SIMD2<Float>? = nil
        ) {
            (self.aspect, self.lever, self.seed) = (aspect, lever, seed)
            (self.changes, self.beat, self.isDrop, self.sides) = (changes, beat, isDrop, sides)
        }
    }

    /// The aspect the canvas is all in from.
    static let whole: Float = 3
    /// The stretch as a share of the aspect: the body, framed at 0.9 of the half height, then
    /// reaches about 0.7 of the way to the sides, and its field's long ends the rest.
    static let cover: Float = 0.8
    /// How far a look's stretch lies either side of that, and how far it drifts about it.
    static let widths: ClosedRange<Float> = 0.9...1.12
    static let widthDrift: Float = 0.08
    /// The waves along the width, in radians a reach: from one mass to three.
    static let waves: ClosedRange<Float> = 1.4...5
    static let heights: ClosedRange<Float> = 0.25...0.65
    static let tilts: ClosedRange<Float> = -1.4...1.4
    static let streams: ClosedRange<Float> = 0.1...0.9
    static let layers: ClosedRange<Float> = 2...6
    static let streaks: ClosedRange<Float> = 0.1...0.65
    /// The bars a mass takes from one side to the other.
    static let crossings: ClosedRange<Float> = 14...40
    /// How long the canvas takes to come in and to go, and a look's amounts to ease to the
    /// next's.
    static let entrance: Float = 0.7
    static let seconds: Float = 2
    static let lookSeconds: Float = 6
    /// The share of the mean cell's particles a cell of the frame needs to count as lit here:
    /// more than the frame's own count, to which a haze too faint to see is lit.
    package static let litOfMean: Float = 0.5
    /// The lit share of a half under which the field leans toward it, whole at the lower end,
    /// and how long the lean takes.
    static let empty: ClosedRange<Float> = 0.1...0.35
    static let leanSeconds: Float = 1.5
    /// The lit share under which a half is dark, and how much harder the field leans toward one
    /// that stays under `empty`, and how long it takes to.
    package static let dark: Float = 0.1
    static let insistence: Float = 1.5
    static let insistSeconds: Float = 2
    /// How long a drop's throw rises and fades over.
    static let throwRise: Float = 0.12
    static let throwFade: Float = 1.8
    /// How long at most the opening's throw is held for a half that is still empty.
    static let openingSeconds: Float = 8
    static let salt: UInt32 = 0x0538_CA9A

    package private(set) var frame = Frame.none
    private var reached: Float = 0
    private var drawn = Frame.none
    private var width: Float = 1
    private var speed: Float = 0
    private var drift = SIMD3<Float>.zero
    private var clock: Float = 0
    private var throwing: Float = 0
    private var insisting: Float = 0
    private var opens = false
    /// How long the canvas has been opening, and how empty its emptier half is, 0 to 1.
    private var opened: Float = 0
    private var need: Float = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var changes = 0

    package init() {}

    /// How far a frame of `aspect` is a wide canvas: 0 up to 16:9, 1 from `whole`.
    package static func amount(aspect: Float) -> Float {
        TrackCharacter.smooth(aspect, CameraRig.broadest...whole)
    }

    /// A step of `dt`. While the frame isn't wide and the canvas has gone, nothing is drawn or
    /// kept but the count of looks.
    package mutating func step(_ moment: Moment, dt: Float) {
        let dt = max(dt, 0)
        let target = Self.amount(aspect: moment.aspect) * min(max(moment.lever, 0), 1)
        // Eased twice over, so it starts and ends at rest.
        let eased = SongCues.share(dt, target > reached ? Self.entrance : Self.seconds)
        reached += (target - reached) * eased
        frame.share += (reached - frame.share) * eased
        if target == 0, frame.share < 2e-3 {
            (reached, frame) = (0, .none)
            (seed, throwing, insisting, opens, opened, need) = (nil, 0, 0, false, 0, 0)
            return
        }
        let starts = seed == nil
        if moment.seed != seed || moment.changes != changes {
            if moment.seed != seed { random = SeededRandom(seed: moment.seed ^ Self.salt) }
            (seed, changes) = (moment.seed, moment.changes)
            draw()
        }
        ease(starts ? 1 : SongCues.share(dt, Self.lookSeconds))
        clock += dt
        // Two slow waves that don't repeat together.
        let drifted = 0.6 * sin(clock * 0.11) + 0.4 * sin(clock * 0.047 + 1)
        let broad = max(moment.aspect * Self.cover, 1) * (width + Self.widthDrift * drifted)
        frame.stretch = 1 + (max(broad, 1) - 1) * frame.share
        let crossing = speed / max(moment.beat, 0.25) * dt
        frame.waves.y = Self.wrapped(frame.waves.y + frame.waves.x * crossing)
        frame.waves.w = Self.wrapped(frame.waves.w - 0.6 * frame.waves.z * crossing)
        frame.shape.w = Self.wrapped(frame.shape.w + 0.07 * dt)
        frame.growth.place += drift * dt
        // The canvas opens with a throw, held until it is nearly in: the flock's own speed takes
        // ten seconds to get out there. Then it is held as far as a half is still empty, or the
        // ball the flock starts as opens over one display alone.
        opened += dt
        let entering = frame.share < 0.9 * target
        opens =
            (starts || opens) && target > 0
            && (entering || (need > 0 && opened < Self.openingSeconds))
        let held = moment.isDrop || (opens && entering) ? 1 : opens ? need : 0
        throwing = max(held, throwing * exp(-dt / Self.throwFade))
        frame.thrown += (throwing - frame.thrown) * SongCues.share(dt, Self.throwRise)
        let freed = opens ? held : 0
        frame.opening +=
            (freed - frame.opening)
            * SongCues.share(dt, freed > frame.opening ? Self.throwRise : Self.throwFade)
        lean(moment.sides, dt: dt)
    }

    private static func wrapped(_ phase: Float) -> Float {
        phase - 2 * .pi * (phase / (2 * .pi)).rounded()
    }

    private mutating func lean(_ sides: SIMD2<Float>?, dt: Float) {
        guard let sides else { return }
        let least = min(sides.x, sides.y)
        need = 1 - TrackCharacter.smooth(least, Self.empty)
        let off = (sides.x - sides.y) / max(sides.x + sides.y, 0.05)
        insisting += (need - insisting) * SongCues.share(dt, Self.insistSeconds)
        let target =
            need * min(max(2.5 * off, -1), 1) * (1 + Self.insistence * insisting * insisting)
        frame.lean += (target - frame.lean) * SongCues.share(dt, Self.leanSeconds)
    }

    /// A look's amounts, the same count of numbers each time.
    private mutating func draw() {
        func within(_ range: ClosedRange<Float>) -> Float {
            BoundOutline.within(range, random.next())
        }
        width = within(Self.widths)
        let wave =
            Self.waves.lowerBound
            * pow(Self.waves.upperBound / Self.waves.lowerBound, random.next())
        drawn.waves = SIMD4(
            wave, 2 * .pi * random.next(), wave * within(1.4...1.9), 2 * .pi * random.next())
        drawn.shape = SIMD4(within(Self.heights), within(Self.tilts), within(Self.streams), 0)
        drawn.layers = within(Self.layers)
        drawn.streaks = within(Self.streaks)
        let way: Float = random.next() < 0.5 ? -1 : 1
        speed = way * 2 / (within(Self.crossings) * Float(Director.barBeats))
        (drawn.growth, drift) = BodyGrowth.drawn(&random, against: SIMD2(1, 0))
        // The waves make the masses, and the canvas its own length.
        drawn.growth.second = BodyGrowth.SecondMass()
    }

    /// The frame's amounts toward the drawn ones, the phases and the noise's place where they
    /// are but at the first.
    private mutating func ease(_ share: Float) {
        if share == 1 {
            (frame.waves, frame.shape, frame.growth) = (drawn.waves, drawn.shape, drawn.growth)
        }
        let phases = SIMD2(frame.waves.y, frame.waves.w)
        frame.waves += (drawn.waves - frame.waves) * share
        (frame.waves.y, frame.waves.w) = (phases.x, phases.y)
        let turn = frame.shape.w
        frame.shape += (drawn.shape - frame.shape) * share
        frame.shape.w = turn
        frame.layers += (drawn.layers - frame.layers) * share
        frame.streaks += (drawn.streaks - frame.streaks) * share
        let way = frame.growth.way + (drawn.growth.way - frame.growth.way) * share
        if simd_length(way) > 1e-3 { frame.growth.way = simd_normalize(way) }
        frame.growth.lean += (drawn.growth.lean - frame.growth.lean) * share
        frame.growth.length += (drawn.growth.length - frame.growth.length) * share
        frame.growth.scale += (drawn.growth.scale - frame.growth.scale) * share
    }

    /// The kick's entry for a canvas `share` in: at one end of the body, so its front runs from
    /// one display to the other, or as drawn. `number` counts the kicks.
    package static func entry(_ travel: HitTravel.Frame, share: Float, number: Int)
        -> HitTravel.Frame
    {
        // Two kicks in three cross, from either side in turn; the rest enter where they did.
        guard share > 0.5, travel.share > 0, number % 3 != 2 else { return travel }
        var crossing = travel
        let side: Float = travel.way.x < 0 ? -1 : 1
        crossing.way = simd_normalize(SIMD3(side, 0.4 * travel.way.y, 0.4 * travel.way.z))
        crossing.out = 1
        return crossing
    }
}

extension Ikebana {
    /// The share of a wide canvas's field the body of a look that is a figure takes, and all of
    /// it for the rest: the figure keeps most of its own form.
    static let canvasFigure: Float = 0.6
}

extension Ikebana.Placement {
    /// The place with a wide canvas's field in for the composition's: one field holds the body.
    package func widened(by canvas: WideCanvas.Frame, _ shape: LookShape) -> Ikebana.Placement {
        guard canvas.share > 0 else { return self }
        var widened = self
        widened.share = max(share, canvas.share)
        let droop = growth.droop
        widened.growth = canvas.growth
        widened.growth.droop = droop * share
        widened.growth.share = Ikebana.figured(Ikebana.canvasFigure, shape)
        return widened
    }
}
