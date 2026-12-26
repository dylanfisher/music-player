import Foundation

/// Tracers as the look (ADR 0500, plan entry 4o). The owner, round 9, at Acid Schroeder 0:57:
/// "encourage this more for faster and medium songs, too. there's a lot of room to explore what
/// can be done with tracers (how many, what color, how long, etc)"; at 1:08 and 1:16, the
/// strobe and the tracers "in monochrome". ADR 0434 thinned the tracers on fast music because
/// many of them "immediately blur the image"; what worked was a few long lines over a dark
/// body. So the tracers are not raised everywhere: some showings of a look, drawn per change of
/// look from a stream of the track's seed, make them the look.
///
/// Per showing it draws how many particles are tracers (a sparse share, from a handful of lines
/// to a moderate share), how much longer their lines are, their color (a hue of their own, the
/// palette's, or white), how far the body dims under them, and whether the palette turns
/// monochrome. The tracers' line keeps its light while the body dims, and the fewer lines there
/// are the brighter each is, so they read over a dark body. The strobe is left to the look. A showing is likelier on faster music.
///
/// A showing grows in over `easeBars`, holds through the look, and falls back with it; a new
/// showing drawn while one is in waits until it has fallen back, so no drawn value changes
/// while the showing is in. Tracer Showings scales the chance; at 0 none is drawn and the
/// director is as before, bit for bit. Values in, values out.
package struct TracerShowing {
    /// What the renderer reads (`FlockTracerShaders.uniform`); 0 and 1s with none in.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the showing is in, 0 to 1, times the lever.
        package var share: Float = 0
        /// What a tracer's lengthening (`Tracers.longer`) and its line's light
        /// (`Tracers.light`) are multiplied by.
        package var longer: Float = 1
        package var light: Float = 1
        /// How far a tracer's color goes to the tint, 0 for its own; the tint's hue, 0 up to
        /// 1, or -1 for white.
        package var tint: Float = 0
        package var hue: Float = 0

        package init() {}

        init(share: Float, longer: Float, light: Float, tint: Float, hue: Float) {
            (self.share, self.longer, self.light, self.tint, self.hue) =
                (share, longer, light, tint, hue)
        }

        package var description: String {
            share == 0
                ? "no tracer showing"
                : "\(share) longer \(longer) light \(light) tint \(tint) hue \(hue)"
        }
    }

    /// One drawn showing's values, before the share.
    struct Drawn: Equatable {
        var drawn = false
        var share: Float = 0
        var longer: Float = 1
        var dim: Float = 0
        var tint: Float = 0
        var hue: Float = 0
        var mono = false
    }

    /// The chance a showing makes the tracers the look, on the calmest and the fastest music.
    static let chances: ClosedRange<Float> = 0.1...0.25
    /// The pace over which the chance rises from its low end to its top.
    static let paces: ClosedRange<Float> = 0.3...0.8
    /// The share of the flock that are tracers, drawn evenly in its logarithm: at the low end
    /// a few thousand lines at 2,000,000 particles, at the top the slowest music's default.
    static let shares: ClosedRange<Float> = 0.0005...0.03
    /// What the tracers' lengthening is multiplied by; the 48-pixel cap still holds.
    static let longers: ClosedRange<Float> = 1.5...3
    /// How far the body's light falls under the lines.
    static let dims: ClosedRange<Float> = 0.4...0.6
    /// The tracers' share under which each line is brighter, as the root of how few there are, and
    /// at most by how much: at the fewest, lines as bright as ever left next to nothing to see.
    static let sparse: Float = 0.01
    static let brightest: Float = 4
    /// The chances of a hue of their own and of white; the rest keep the palette's color.
    static let hueChance: Float = 0.45
    static let whiteChance: Float = 0.3
    /// The chance a showing turns the palette monochrome, where it isn't mono or tracer fire.
    static let monoChance: Float = 0.5
    /// The bars the ease takes, and the least seconds, so a fast track's showing still glides.
    static let easeBars: Float = 1.5
    static let leastSeconds: Float = 2
    /// The stream's salt, apart from the director's own and every other showing's draw.
    static let salt: UInt32 = 0x0500_7AC3

    /// How far the showing is in now, before the lever, 0 to 1.
    private(set) var shown: Float = 0
    /// The showing in or easing, and one drawn while another falls back.
    private(set) var active = Drawn()
    private var pending: Drawn?
    private var from: Float = 0
    private var target: Float = 0
    private var elapsed: Float = 0
    /// The seconds the ease takes on this track.
    private(set) var seconds: Float = 1
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    /// The palette the look had when the showing turned it mono, to ease back to.
    var monoFrom: Palette?
    private var lever: Float = 0

    /// The chance a showing on music of `pace` makes the tracers the look under `lever`.
    static func chance(pace: Float, lever: Float) -> Float {
        let fast = TrackCharacter.smooth(pace, paces)
        return min(max(lever, 0), 1)
            * (chances.lowerBound + (chances.upperBound - chances.lowerBound) * fast)
    }

    /// Follows the director: a new seed starts the stream over; a new count of changes of look
    /// draws again, and the showing falls back before a new one grows in, over `easeBars` of a
    /// beat `beat` long; the ease steps by `dt`. True on the frame a drawn showing starts to
    /// grow in. `rare` scales the chance: at 0, near a whole hold of a slow build (`QuietBuild`),
    /// one that is in falls back, and one drawn waits no longer.
    @discardableResult mutating func step(
        changes: Int, seed: UInt32, pace: Float, lever: Float, rare: Float = 1, beat: Float,
        dt: Float
    ) -> Bool {
        self.lever = min(max(lever, 0), 1)
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
        }
        seconds = max(Self.easeBars * Float(Director.barBeats) * beat, Self.leastSeconds)
        var began = false
        if changes != self.changes {
            self.changes = changes
            pending = draw(chance: Self.chance(pace: pace, lever: lever) * rare)
            if shown == 0 {
                began = begin()
            } else {
                (from, target, elapsed) = (shown, 0, 0)
            }
        }
        if rare == 0 {
            pending?.drawn = false
            if target > 0 { (from, target, elapsed) = (shown, 0, 0) }
        }
        if dt > 0 { elapsed = min(elapsed + dt, seconds) }
        let x = elapsed / seconds
        shown = from + (target - from) * x * x * (3 - 2 * x)
        if shown == 0, target == 0, pending != nil { began = begin() }
        return began
    }

    /// Takes the pending draw as the active one and grows it in, if it was drawn.
    private mutating func begin() -> Bool {
        guard let next = pending else { return false }
        pending = nil
        active = next
        (from, target, elapsed) = (0, next.drawn ? 1 : 0, 0)
        return next.drawn
    }

    /// Seven numbers each draw, whatever it decides, so a showing's draw depends on the music
    /// at that showing alone.
    private mutating func draw(chance: Float) -> Drawn {
        let numbers = (0..<7).map { _ in random.next() }
        let color = numbers[5]
        return Drawn(
            drawn: numbers[0] < chance,
            share: Self.shares.lowerBound
                * pow(Self.shares.upperBound / Self.shares.lowerBound, numbers[1]),
            longer: Self.within(Self.longers, numbers[2]),
            dim: Self.within(Self.dims, numbers[3]),
            tint: color < Self.hueChance + Self.whiteChance ? 1 : 0,
            hue: color < Self.hueChance ? numbers[4] : -1,
            mono: numbers[6] < Self.monoChance)
    }

    private static func within(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    /// How much brighter each line is where the tracers are `share` of the flock.
    static func lineLight(at share: Float) -> Float {
        min(max((sparse / max(share, 1e-6)).squareRoot(), 1), brightest)
    }

    /// Whether the showing is falling back or out.
    var falling: Bool { target == 0 }

    /// How far the showing is in now, under the lever.
    var share: Float { shown * lever }

    /// `direction` with the showing in by its share: the tracers' share toward the drawn one,
    /// the body's light down, and the frame the renderer reads. The tracers at 0, or at 1,
    /// where every particle draws its streak as before ADR 0434, are left alone. The body gets
    /// `givenBack` of its dim back, 0 to 1, where a loud part has stayed dark (`LoudLight`).
    func apply(to direction: inout Direction, givenBack: Float = 0) {
        let share = share
        guard share > 0, direction.tracers > 0, direction.tracers < 1 else { return }
        let dim = active.dim * share * (1 - min(max(givenBack, 0), 1))
        direction.tracers += (active.share - direction.tracers) * share
        direction.light *= 1 - dim
        direction.tracerShowing = Frame(
            share: share, longer: 1 + (active.longer - 1) * share,
            light: (1 + (Self.lineLight(at: active.share) - 1) * share) / (1 - dim),
            tint: active.tint * share, hue: active.hue)
    }
}

extension Director {
    /// Steps the tracer showing (`TracerShowing`) and takes `direction` toward it; a showing
    /// drawn monochrome turns the palette to mono as it grows in, where the track's cast holds mono, and back as it falls. Out of line, so `step`'s
    /// frame stays small.
    @inline(never) mutating func stepTracerShowing(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let began = tracerShowing.step(
            changes: looks.changes, seed: trackSeed, pace: shown.pace,
            lever: base.float(.tracerShowings), rare: answerBudget.quiet.rare,
            beat: clock.beatSeconds, dt: dt)
        let palette = looks.look.palette
        if let was = tracerShowing.monoFrom, tracerShowing.falling {
            // The showing falls back: the palette eases to the look's own again, if still mono.
            tracerShowing.monoFrom = nil
            if palette == .mono { looks.usePalette(was, over: tracerShowing.seconds) }
        }
        // Only a mono the track's cast holds, so the look keeps to the cast (rule 15).
        if began, tracerShowing.active.mono, ![.mono, .tracer, .melody].contains(palette),
            cast.map({ [$0.home, $0.contrast].contains(.mono) }) ?? true
        {
            tracerShowing.monoFrom = palette
            looks.usePalette(.mono, over: tracerShowing.seconds)
        }
        tracerShowing.apply(to: &direction, givenBack: loudLight.stops / LoudLight.most)
    }
}
