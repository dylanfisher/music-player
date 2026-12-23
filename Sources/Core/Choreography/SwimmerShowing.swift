import Foundation

/// Swimmers as the subject (ADR 0488, plan entry 4e). The owner, round 8, at Tree Hopping 0:30:
/// "i like how this scene looked before the softer particle cloud was overlaid on the swimmers
/// ... big fields or emergent flocking swimmers/boids/other shapes"; round 2 asked for swimmers
/// as a look. Some showings of a look, drawn per change of look from a stream of the track's
/// seed, become swimmer showings: the share of the flock the swimmers take (`Swimmers.Frame
/// .share`) rises toward all of it, so the cloud keeps the rest, and the camera floor frames
/// the reach wider than the whole ball (`FormBody.Frame.wider`), its nearer framing let go, so
/// the school reads at scale. The share is the only trade the swimmers have with the cloud: a
/// swimmer is a particle the cloud no longer holds, and its light is the paused flock's.
///
/// A showing is likelier where the part suits it: quiet, slow music and a part played soft
/// (`PartReading`). How far it goes eases in and out over the change of look, as the swimmers'
/// own draw does, so nothing jumps, a new track's first look and the director's first frame
/// included. Swimmer Showings times the panel's Swimmers scales the chance and the depth, so
/// with no swimmers there is no swimmer showing; at 0 the director is as before,
/// bit for bit. Values in, values out.
struct SwimmerShowing {
    /// The chance a showing is a swimmer showing where the part suits it least and most. The
    /// least is a fifth, so hard and medium music show them too, where the owner praised them
    /// at 0.6 to 1 (plan entry 4q).
    static let chances: ClosedRange<Float> = 0.2...0.4
    /// How far a swimmer showing goes, drawn: the share of the cloud's particles it hands to
    /// the swimmers, and the share of the way the floor goes to `wideFill`.
    static let depths: ClosedRange<Float> = 0.6...1
    /// The bars the ease takes, and the least seconds, so a fast track's change still glides.
    static let easeBars: Float = 2
    static let leastSeconds: Float = 3
    /// The fill of the frame's half height the floor frames the reach at in a whole swimmer
    /// showing: under the whole ball's `CameraFloor.fill`, so the school has room round it.
    static let wideFill: Float = 0.6
    /// The stream's salt, apart from the director's own and the swimmers' draw.
    static let salt: UInt32 = 0x0488_5C11

    /// How far the showing is a swimmer showing now, before the lever, 0 to 1.
    private(set) var shown: Float = 0
    /// Whether the last change of look drew a swimmer showing, and its depth.
    private(set) var drawn = false
    private(set) var depth: Float = 0
    private var from: Float = 0
    private var elapsed: Float = 0
    private var seconds: Float = 1
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var lever: Float = 0

    /// How well the music suits a swimmer showing, 0 to 1: as quiet as the swimmers' own draw
    /// reads it (`Swimmers.quiet`), and the part played soft.
    static func suit(calm: Float, pace: Float, partHardness: Float) -> Float {
        let soft = 1 - min(max(partHardness, 0), 1)
        return 0.5 * Swimmers.quiet(calm: calm, pace: pace) + 0.5 * soft
    }

    /// The chance a showing at `suit` is a swimmer showing under Swimmer Showings `lever`.
    static func chance(suit: Float, lever: Float) -> Float {
        let lever = min(max(lever, 0), 1)
        return lever * (chances.lowerBound + (chances.upperBound - chances.lowerBound) * suit)
    }

    /// Follows the director: a new seed starts the stream over and leaves what is shown to
    /// ease on; a new count of changes of look draws again and eases from what is shown over
    /// `easeBars` of a beat `beat` long; the ease steps by `dt`. `rare` scales the
    /// chance: at 0, near a whole hold of a slow build (`QuietBuild`), a showing that is in goes
    /// too, and waits for its next draw rather than for the hold to open.
    mutating func step(
        changes: Int, seed: UInt32, suit: Float, lever: Float, rare: Float = 1, beat: Float,
        dt: Float
    ) {
        self.lever = min(max(lever, 0), 1)
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
        }
        if changes != self.changes {
            self.changes = changes
            // Two numbers each draw, whatever it decides, so a showing's draw depends on the
            // music at that showing alone.
            let roll = random.next()
            let x = random.next()
            drawn = roll < Self.chance(suit: suit, lever: lever) * rare
            depth = Self.depths.lowerBound + (Self.depths.upperBound - Self.depths.lowerBound) * x
            (from, elapsed) = (shown, 0)
            seconds = max(Self.easeBars * Float(Director.barBeats) * beat, Self.leastSeconds)
        }
        if rare == 0, drawn {
            (drawn, from, elapsed) = (false, shown, 0)
            seconds = max(Self.easeBars * Float(Director.barBeats) * beat, Self.leastSeconds)
        }
        if dt > 0 { elapsed = min(elapsed + dt, seconds) }
        let x = elapsed / seconds
        let target = drawn ? depth : 0
        shown = from + (target - from) * x * x * (3 - 2 * x)
    }

    /// How far the showing is a swimmer showing now, under the lever.
    var share: Float { shown * lever }

    /// `share` less the depth of a rest: a rest keeps its own picture, which swimmers drawn
    /// onto the dense parts would gather into clumps, so `awake`, 1 less the depth, scales it.
    func share(awake: Float) -> Float { share * min(max(awake, 0), 1) }

    /// `swimmers` and `body` taken toward a swimmer showing by the share: the swimmers' share
    /// toward the whole flock, the floor's nearer framing let go and its fill toward
    /// `wideFill`. `released` is the share of the cloud a split body hands over
    /// (`CellSplit`, ADR 0509) or a cannon calls for (`Cannon`, ADR 0511), on top of the
    /// showing's.
    func apply(
        to swimmers: inout Swimmers.Frame, _ body: inout FormBody.Frame, awake: Float = 1,
        released: Float = 0
    ) {
        var share = self.share(awake: awake)
        if released > 0 { share += (1 - share) * min(released, 1) }
        guard share > 0 else { return }
        swimmers.share += (1 - min(swimmers.share, 1)) * share
        body.nearer *= 1 - share
        body.hardness *= 1 - share
        body.wider = share
    }
}

extension Director {
    /// Steps the swimmer showing (`SwimmerShowing`) on the part at the map's `position`, nil
    /// with none, and takes `direction`'s swimmers and framing toward it. Out of line, so
    /// `step`'s frame stays small.
    @inline(never) mutating func stepSwimmerShowing(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        // The panel's Swimmers at 0 means no swimmers at all, so no showing of them either.
        let lever = base.float(.swimmerShowings) * base.float(.swimmers)
        swimmerShowing.step(
            changes: looks.changes, seed: trackSeed,
            suit: SwimmerShowing.suit(
                calm: shown.calm, pace: shown.pace,
                partHardness: part.hardness(of: shown.hardness)),
            lever: lever, rare: answerBudget.quiet.rare, beat: clock.beatSeconds, dt: dt)
        // A slow build lets a showing go as a rest does.
        let awake = (1 - sleep.depth) * (1 - answerBudget.quiet.hold)
        swimmerShowing.apply(
            to: &direction.swimmers, &direction.body, awake: awake,
            released: max(direction.cellSplit.released, direction.cannon.released)
                * base.float(.swimmers))
        direction.swimmerShowing = swimmerShowing.share(awake: awake)
    }
}
