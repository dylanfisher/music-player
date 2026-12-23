import Foundation

/// Small swimmers (ADR 0433): on a look the director chooses, a share of the particles, by
/// their own number, leave the formation and the music's large forces for the balance the
/// flock has when the song is paused, where it forms small head-and-tail cells that swim
/// round and through the body the rest still hold. The owner, 2026-12-16: "i wish we could
/// replicate this kind of slow emergent behavior in some of the director variations. i
/// imagine the effects of the drums and whatnot would be a bit more subtle, or could be
/// reflected in the sperm creatures shooting off".
///
/// A draw comes with each change of look, from a stream of its own, so the director's other
/// draws keep their order: whether the look has swimmers, likelier and larger on calm, slow
/// music and rare and small on hard driving music; their share; how far the body's own answers
/// to the drums are scaled down; and how often and how hard a kick or a snare shoots cells
/// off. The share shown eases from where it was to the draw's over one or two bars, so the
/// swimmers rise and fall through the change of look and none switches in a frame.
package struct Swimmers {
    /// One look's swimmers.
    package struct Draw: Equatable, Sendable {
        /// The share of the flock released, 0 for a look with none, 1 for a look of swimmers
        /// only.
        var share: Float = 0
        /// What the body's answers to the drums are multiplied by while the swimmers hold.
        var drums: Float = 1
        /// The share of the kicks and snares that shoot cells off, how hard, and the share
        /// of the swimmers each one shoots.
        var shootChance: Float = 0
        var shootSize: Float = 0
        var shootShare: Float = 0
        /// The bars the share eases over.
        var bars: Float = 1.5

        package static let none = Draw()
    }

    /// What the renderer reads each frame.
    package struct Frame: Equatable, Sendable {
        /// The share of the flock released now, eased.
        package var share: Float = 0
        /// What the body's answers to the drums are multiplied by now, eased; 1 for none.
        package var drums: Float = 1
        /// The size of a shoot-off to start this frame, 0 for none, and the share of the
        /// swimmers it shoots.
        package var shoot: Float = 0
        package var shootShare: Float = 0
        /// How much of the body the swimmers feel (ADR 0440): the panel's Swimmers feel the
        /// body, 0 to 1.
        package var feel: Float = 0
        /// Who the snare's throw takes (`SnareTarget`): the body unless swimmers are out and
        /// feel it.
        package var snare = SnareTarget.Who.body
        /// How hard the swimmers are drawn onto the body's dense parts and carried by them
        /// (ADR 0464): the panel's Swimmers Join, directed, 0 to 1.
        package var join: Float = 0
        /// The play's seed each swimmer's shape is drawn from (ADR 0478), 0 to 1.
        package var shapeSeed: Float = 0
        /// Swimmers in music (ADR 0497, `SwimmerMusic`): the share of the body's flow and
        /// circulation the swimmers take, the lever times the look's strength, eased; and the
        /// share of the drums' pushes, the lever.
        package var music: Float = 0
        package var musicDrums: Float = 0

        package static let none = Frame()
    }

    /// The share of looks with swimmers on the calmest, slowest music, and how much of that a
    /// hard track played hard keeps.
    static let calmChance: Float = 0.5
    static let leastChance: Float = 0.08
    static let drivenKeeps: Float = 0.25
    /// The share a swimmers look releases, from the least to the most, the most on calm, slow
    /// music; and the chance, on music at least `wholeQuiet` quiet, that a swimmers look is of
    /// swimmers only.
    static let shares: ClosedRange<Float> = 0.1...0.4
    static let wholeChance: Float = 0.2
    static let wholeQuiet: Float = 0.6
    /// The body's drum answers' scale, the chance a hit shoots, its size and its share.
    static let drumScales: ClosedRange<Float> = 0.3...0.7
    static let shootChances: ClosedRange<Float> = 0.3...0.7
    static let shootSizes: ClosedRange<Float> = 0.5...1
    static let shootShares: ClosedRange<Float> = 0.15...0.5
    static let easeBars: ClosedRange<Float> = 1...2
    /// The stream's salt, apart from the director's own.
    package static let salt: UInt32 = 0x0433_5A1D
    /// Swimmers Join's share of its lever at no drive and at the most, its wander's depth
    /// either way and its period in seconds, and its phase's salt (ADR 0464).
    static let joinShares: ClosedRange<Float> = 0.6...1
    static let joinWander: Float = 0.15
    static let joinSeconds: Float = 53
    static let joinSalt: UInt32 = 0x0464_501E
    /// The most of its span the join moves in a second, as the flash's level does.
    static let joinEaseSpans = FlashTravel.easeSpans

    private(set) var draw = Draw.none
    /// Set by a measure to hold one draw whatever the look.
    var pinned: Draw?
    private(set) var frame = Frame.none
    private var random = SeededRandom(seed: 1)
    private var music = SwimmerMusic()
    /// The hits' own stream, so how many hits a look heard moves no later look's draw.
    private var hits = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var changes = 0
    /// Swimmers Join's wander: its phase, drawn per track, and the seconds since the track
    /// began.
    private var joinPhase: Float = 0
    private var joinClock: Float = 0
    /// The ease from the values shown at the last change of look to the draw's: its start, its
    /// progress in seconds and its length.
    private var from = Frame.none
    private var elapsed: Float = 0
    private var seconds: Float = 1

    /// What a step reads of the music, as `PulsePeriod.Moment` does.
    struct Moment {
        var changes: Int
        var seed: UInt32
        var calm: Float
        var pace: Float
        var hardness: Float
        var drive: Float
        /// The beat's length in seconds, for the ease's bars.
        var beat: Float
        /// The panel's Swimmers: what the share and the departure from 1 of the drums' scale
        /// are multiplied by.
        var lever: Float
        /// The panel's Swimmers feel the body.
        var feel: Float = 0
        /// The panel's Swimmers Join.
        var join: Float = 0
        /// Under Slow Body (plan item 29) `calm` is the calm the body behaves as and this the
        /// music's own; nil for `calm`.
        var ownCalm: Float?
        /// The panel's Swimmers in music.
        var music: Float = 0
    }

    /// A particle's place in the order the swimmers are released in, 0 up to 1, by its own
    /// number: the steer pass's `swims`, the same hash, so a share releases the same
    /// particles all through a look and a larger share holds every one a smaller did.
    static func pick(_ identity: UInt32) -> Float {
        var x = identity &* 0x9E37_79B9 ^ salt
        x ^= x >> 16
        x &*= 0x7FEB_352D
        x ^= x >> 15
        x &*= 0x846C_A68B
        x ^= x >> 16
        return Float(x) * (1 / 4_294_967_296)
    }

    /// Whether `share` releases the particle `identity`.
    static func released(_ identity: UInt32, share: Float) -> Bool { pick(identity) < share }

    /// How quiet the music is for the draw, 0 to 1: calm, and slow.
    static func quiet(calm: Float, pace: Float) -> Float {
        min(max(0.6 * calm + 0.4 * (1 - pace), 0), 1)
    }

    /// The chance a look at `quiet` and `driving` (`PulsePeriod.driving`) has swimmers.
    static func chance(quiet: Float, driving: Float) -> Float {
        (leastChance + (calmChance - leastChance) * quiet) * (1 - (1 - drivenKeeps) * driving)
    }

    /// A look's draw from `random` for music at `quiet` and `driving`. Under Slow Body a look
    /// whose swimmers come only from the calm it carries, which at the music's own `chance`
    /// (`own`) would have none, leaves the drums' answers whole: the accents keep their size.
    static func draw(
        _ random: inout SeededRandom, quiet: Float, driving: Float, own: Float? = nil
    ) -> Draw {
        func within(_ range: ClosedRange<Float>, _ x: Float) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * x
        }
        // Each draw takes as many numbers whatever it decides, so a look's draw depends on
        // the music at that look alone.
        let roll = random.next()
        let has = roll < chance(quiet: quiet, driving: driving)
        let softens = roll < own ?? chance(quiet: quiet, driving: driving)
        let whole = random.next() < wholeChance && quiet >= wholeQuiet
        let reach = quiet * (1 - 0.6 * driving)
        let share = within(shares, reach * (0.5 + 0.5 * random.next()))
        let drums = within(drumScales, random.next())
        let chance = within(shootChances, random.next())
        let size = within(shootSizes, random.next())
        let shootShare = within(shootShares, random.next())
        let bars = within(easeBars, random.next())
        guard has else { return Draw(bars: bars) }
        return Draw(
            share: whole ? 1 : share, drums: softens ? drums : 1, shootChance: chance,
            shootSize: size, shootShare: shootShare, bars: bars)
    }

    /// Follows the director: a new seed starts the stream over; a new count of changes of look
    /// draws again and starts the ease from what is shown; the ease steps by `dt`.
    mutating func step(_ moment: Moment, dt: Float) {
        if moment.seed != seed {
            seed = moment.seed
            random = SeededRandom(seed: moment.seed ^ Self.salt)
            hits = SeededRandom(seed: moment.seed ^ Self.salt ^ 0x5EED_0B17)
            var phase = SeededRandom(seed: moment.seed ^ Self.joinSalt)
            joinPhase = 2 * Float.pi * phase.next()
            joinClock = 0
            frame.shapeSeed = phase.next()
            music.restart(seed: moment.seed)
        }
        if moment.changes != changes {
            changes = moment.changes
            func odds(_ calm: Float) -> (quiet: Float, driving: Float) {
                (
                    Self.quiet(calm: calm, pace: moment.pace),
                    PulsePeriod.driving(hardness: moment.hardness, calm: calm, drive: moment.drive)
                )
            }
            let (quiet, driving) = odds(moment.calm)
            let own = moment.ownCalm.map(odds).map {
                Self.chance(quiet: $0.quiet, driving: $0.driving)
            }
            draw = Self.draw(&random, quiet: quiet, driving: driving, own: own)
            music.draw()
            from = frame
            elapsed = 0
            seconds = max(draw.bars * 4 * moment.beat, 0.5)
        }
        if let pinned { draw = pinned }
        if dt > 0 { elapsed = min(elapsed + dt, seconds) }
        let lever = min(max(moment.lever, 0), 1)
        let x = elapsed / seconds
        let eased = x * x * (3 - 2 * x)
        let share = draw.share * lever
        let drums = 1 - (1 - draw.drums) * lever * (draw.share > 0 ? 1 : 0)
        frame.share = from.share + (share - from.share) * eased
        frame.drums = from.drums + (drums - from.drums) * eased
        frame.music = music.step(lever: moment.music, dt: dt)
        frame.musicDrums = min(max(moment.music, 0), 1)
        frame.shoot = 0
        frame.shootShare = draw.shootShare
        frame.feel = min(max(moment.feel, 0), 1)
        if dt > 0 { joinClock += dt }
        let join = Self.join(
            lever: moment.join, drive: moment.drive,
            wander: sin(2 * Float.pi * joinClock / Self.joinSeconds + joinPhase))
        // Eased, so a new track's wander or the director's start doesn't step it (rule 4);
        // the lever at 0 is 0 at once, as before the join.
        let most = Self.joinEaseSpans * max(dt, 0)
        frame.join = moment.join > 0 ? frame.join + min(max(join - frame.join, -most), most) : 0
    }

    /// Swimmers Join at `lever` on music at `drive`, with its wander at `wander`, -1 to 1:
    /// more of the lever the harder the music drives, when the kick's passes through the body
    /// are strongest, and swaying by `joinWander` either way.
    static func join(lever: Float, drive: Float, wander: Float) -> Float {
        let lever = min(max(lever, 0), 1)
        let drive = min(max(drive, 0), 1)
        let share = joinShares.lowerBound + (joinShares.upperBound - joinShares.lowerBound) * drive
        return min(lever * share * (1 + joinWander * wander), 1)
    }

    /// A kick or a snare of `size` heard this step: with the look's chance, a shoot-off of the
    /// look's size times `size`, while any swimmers are out.
    mutating func hit(size: Float) {
        guard frame.share > 0, size > 0 else { return }
        guard hits.next() < draw.shootChance else { return }
        frame.shoot = draw.shootSize * min(size, 1)
    }
}

extension Director {
    /// The swimmers of the look on screen (ADR 0433), before the drums' answers are sized: the
    /// share released, eased, and the body's answers to the drums scaled down by the share it
    /// has come in by, never the kick under the floor the beats after a drop hold. Out of
    /// line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepSwimmers(_ direction: inout Direction, base: TuningValues, dt: Float) {
        let body = BodyPace(base, shown, bodyWhen.share)
        heardSnare.swimmers.step(
            Swimmers.Moment(
                changes: looks.changes, seed: trackSeed, calm: body.calm, pace: shown.pace,
                hardness: shown.hardness, drive: drive, beat: clock.beatSeconds,
                lever: base.float(.swimmers), feel: base.float(.swimmersFeel),
                join: base.float(.swimmersJoin),
                ownCalm: shown.calm, music: base.float(.swimmerMusic)),
            dt: dt)
        // The beats after a drop keep their floor (ADR 0413): a swimmers look is often drawn
        // on the drop's own change of look, and its scale would take the drop's kick away.
        direction.kick = max(direction.kick * heardSnare.swimmers.frame.drums, afterDrop.kick)
    }

    /// A shoot-off of the swimmers on a kick or a snare heard this step (ADR 0433), after the
    /// drums' answers are sized.
    @inline(never)
    mutating func shootSwimmers(_ direction: inout Direction, hit: Bool) {
        // Half its size on the softest music, whole at the hardest kick, before the swimmers
        // scaled the kick: a calm track's hits still shoot.
        let kick = direction.kick / max(heardSnare.swimmers.frame.drums, 1e-3)
        if hit { heardSnare.swimmers.hit(size: 0.5 + 0.5 * min(kick, 1).squareRoot()) }
        direction.swimmers = heardSnare.swimmers.frame
        // A pinned draw is taken as it is given.
        if heardSnare.swimmers.pinned == nil {
            direction.swimmers.share *= answerBudget.quiet.swimmers
        }
        direction.swimmers.snare = heardSnare.target.who(direction.swimmers)
    }
}
