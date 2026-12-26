import Analysis
import Foundation
import simd

/// The cannon (ADR 0511, plan entry 4i). The owner, round 8, on Traversable Wormhole at 5:35, a
/// frame of the rings look with its hoops stacked round a hollow core: "spherical cannon shape
/// that then funnels particles through its central shaft, or swimmers congregate and swim
/// through it". Some showings of the rings, drawn as the rings come in from the track's seed,
/// likelier the harder the part, open a shaft down the hoops' axis: part of the flock is drawn
/// in behind the breech, runs down the shaft, leaves the mouth as a plume and comes back round
/// the outside (`CannonShaders`). On some of them the swimmers gather and swim through, their
/// share raised through `SwimmerShowing`.
///
/// The stream's speed and girth follow the bass or the lead, whichever the showing drew, eased;
/// a kick sends a slug down the shaft; a drop fires the plume further for a few bars. The
/// camera's framing leans off the axis so the shaft and the plume both read; it answers no hit.
/// Values in, values out.
package struct Cannon {
    /// The chance a showing of the rings is a cannon, from the softest part to the hardest.
    static let chances: ClosedRange<Float> = 0.1...0.6
    /// The share of cannons the swimmers swim through, and the share of the cloud they take.
    static let swimChance: Float = 0.35
    static let swimShares: ClosedRange<Float> = 0.25...0.45
    /// The shaft's radius, the hoops' round it, and where along the axis the breech and the
    /// mouth are, in body radii from its centre.
    static let shafts: ClosedRange<Float> = 0.08...0.12
    static let walls: ClosedRange<Float> = 0.42...0.56
    static let breeches: ClosedRange<Float> = (-0.9)...(-0.75)
    static let mouths: ClosedRange<Float> = 0.25...0.4
    /// The share of the flock's body that runs in the stream.
    static let streams: ClosedRange<Float> = 0.32...0.45
    /// How fast the cannon comes in and out, and the most of the flock handed to the swimmers,
    /// or taken back, in a second.
    static let easePace: Float = 0.35
    static let releasePace: Float = 0.08
    /// How long the stream takes to follow its voice, in seconds, and the voice's levels
    /// between which it goes from its slowest to its fastest.
    static let voiceSeconds: Float = 0.5
    static let voiceRange: ClosedRange<Float> = 0.35...0.9
    /// How long a slug takes from behind the breech to past the mouth, in seconds, and the most
    /// under way at once.
    package static let slugSeconds: Float = 0.7
    package static let mostSlugs = 3
    /// How long a drop's plume takes to rise, in seconds, and to fall, in bars.
    static let fireRise: Float = 0.4
    static let fireBars: Float = 4
    private static let salt: UInt32 = 0x0511_CA20

    /// A slug under way.
    package struct Slug: Equatable, Sendable {
        /// How far it has come, 0 behind the breech to 1 past the mouth, and its kick's size.
        package var along: Float = 0
        package var size: Float = 0
        /// Its strength now: it swells as it starts and fades as it leaves.
        package var strength: Float {
            size * TrackCharacter.smooth(along, 0...0.25)
                * (1 - TrackCharacter.smooth(along, 0.75...1))
        }
    }

    /// What a showing draws.
    package struct Draw: Equatable, Sendable {
        package var shaft: Float = 0
        package var wall: Float = 0
        package var breech: Float = 0
        package var mouth: Float = 0
        package var stream: Float = 0
        /// Which way along the axis the mouth is, 1 or -1.
        package var sense: Float = 1
        /// The noises' seed, under 2^16 so the shader's float holds it exactly.
        package var seed: Float = 0
        /// Whether the lead drives the stream, the bass if not, and what the swimmers take, 0
        /// for a cannon without them.
        var isLead = false
        var swimmers: Float = 0
        /// How far the rings' look views from above, which its framing takes back.
        var above: Float = 0
    }

    /// The cannon now.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How hard the cannon's forces act, 0 for none, which runs nothing.
        package var amount: Float = 0
        package var draw = Draw()
        /// How strongly the voice the stream follows sounds, 0 to 1, eased.
        package var voice: Float = 0
        /// How far a drop fires the plume, 0 to 1.
        package var fire: Float = 0
        package var slugs: [Slug] = []
        /// The stream's own clock, in seconds at its slowest pace, which its patches ride.
        package var clock: Float = 0
        /// The share of the cloud's particles handed to the swimmers now, eased.
        var released: Float = 0
        /// Whether the swimmers swim through it.
        package var hasSwimmers: Bool { draw.swimmers > 0 }

        package var description: String {
            amount > 0 || released > 0
                ? "amount \(amount) \(draw) voice \(voice) fire \(fire) slugs \(slugs) "
                    + "clock \(clock) released \(released)"
                : "no cannon"
        }
    }

    /// What a step reads of the music and the look.
    struct Moment {
        /// Whether the look is the rings, how much of the picture they are, 0 to 1, and how
        /// much of it is free of what holds the whole flock: a takeover, a macro-event, a rest.
        var isRings: Bool
        var rings: Float
        var free: Float
        var above: Float = 0
        var changes: Int
        var seed: UInt32
        /// How hard the part is played and how hard it drives, 0 to 1 (`suit`).
        var suit: Float
        var bass: Float
        var lead: Float
        /// The size of a kick's wave starting now, 0 for none, and whether a drop
        /// bursts or a big hit strikes now.
        var kick: Float
        var drops: Bool
        var barSeconds: Float
        var lever: Float
        /// What the chance is multiplied by.
        var rare: Float = 1
    }

    private(set) var frame = Frame()
    /// How much of the camera's framing is the cannon's: the rings' own share, so the camera
    /// comes in and goes with the look in one motion, whatever the forces' ease.
    private(set) var framed: Float = 0
    /// The cannon showing, nil for none.
    private(set) var draw: Draw?
    private var wasRings = false
    private var fireAim: Float = 0
    /// Set by a test or a measure to make every showing of the rings a cannon, and that one's
    /// swimmers the test's own.
    var always = false
    var pinnedSwimmers: Bool?

    static func suit(partHardness: Float, pace: Float) -> Float {
        let suit = 0.7 * min(max(partHardness, 0), 1) + 0.3 * min(max(pace, 0), 1)
        return TrackCharacter.smooth(suit, 0.2...0.8)
    }

    static func chance(suit: Float, lever: Float) -> Float {
        min(max(lever, 0), 1) * within(chances, min(max(suit, 0), 1))
    }

    private static func within(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    /// The cannon the rings coming in at `moment` are, or nil for plain rings. From the seed
    /// and the count of changes alone, so it moves no other draw.
    static func drawn(_ moment: Moment, always: Bool = false) -> Draw? {
        var random = SeededRandom(
            seed: moment.seed ^ salt
                ^ (UInt32(truncatingIfNeeded: moment.changes) &* 0x9E37_79B9))
        let roll = random.next()
        guard moment.lever > 0,
            always || roll < chance(suit: moment.suit, lever: moment.lever) * moment.rare
        else { return nil }
        var made = Draw()
        made.shaft = within(shafts, random.next())
        made.wall = within(walls, random.next())
        made.breech = within(breeches, random.next())
        made.mouth = within(mouths, random.next())
        made.stream = within(streams, random.next())
        made.sense = random.next() < 0.5 ? -1 : 1
        made.seed = Float(Int(random.next() * 65_535))
        made.isLead = random.next() < 0.5
        let swims = random.next() < swimChance
        let share = within(swimShares, random.next())
        made.swimmers = swims ? share : 0
        return made
    }

    /// Follows the director: the rings coming in may draw a cannon, which goes as they do and
    /// eases out, never steps, under what holds the flock.
    mutating func step(_ moment: Moment, dt: Float) {
        guard moment.lever > 0 else {
            (draw, frame, wasRings, fireAim, framed) = (nil, Frame(), false, 0, 0)
            return
        }
        let dt = max(dt, 0)
        if moment.isRings, !wasRings || (always && draw == nil), draw == nil {
            draw = Self.drawn(moment, always: always)
            draw?.above = moment.above
            if let pinnedSwimmers {
                draw?.swimmers = pinnedSwimmers ? Self.swimShares.upperBound : 0
            }
            if let draw { (frame.draw, frame.clock, frame.fire, fireAim) = (draw, 0, 0, 0) }
        }
        wasRings = moment.isRings
        let lever = min(max(moment.lever, 0), 1)
        let held = min(max(moment.free, 0), 1) * min(max(moment.rings, 0), 1)
        framed = draw == nil ? 0 : lever * min(max(moment.rings, 0), 1)
        let aim = draw == nil ? 0 : lever * held
        frame.amount += Self.toward(aim - frame.amount, by: Self.easePace * dt)
        frame.released += Self.toward(
            (draw?.swimmers ?? 0) * aim - frame.released, by: Self.releasePace * dt)
        guard let draw else { return }
        let heard = TrackCharacter.smooth(draw.isLead ? moment.lead : moment.bass, Self.voiceRange)
        frame.voice += (heard - frame.voice) * SongCues.share(dt, Self.voiceSeconds)
        frame.clock += dt * (1 + frame.voice)
        for index in frame.slugs.indices { frame.slugs[index].along += dt / Self.slugSeconds }
        frame.slugs.removeAll { $0.along >= 1 }
        if moment.kick > 0, frame.amount > 0, frame.slugs.count < Self.mostSlugs {
            frame.slugs.append(Slug(along: 0, size: min(moment.kick, 1)))
        }
        if moment.drops { fireAim = 1 }
        fireAim *= Float(exp(Double(-dt / max(Self.fireBars * moment.barSeconds, 0.1))))
        frame.fire += (fireAim - frame.fire) * SongCues.share(dt, Self.fireRise)
        if !moment.isRings, framed <= 0, frame.amount <= 0, frame.released <= 0 {
            (self.draw, frame, fireAim) = (nil, Frame(), 0)
        }
    }

    private static func toward(_ change: Float, by most: Float) -> Float {
        min(max(change, -most), most)
    }
}

extension CameraFraming {
    /// The cannon's framing (ADR 0511) with its mouth at the `sense` end of the axis: toward
    /// the camera at an angle, so the hoops show as ellipses, the shaft runs across the frame
    /// between them and the plume leaves it on the near side.
    static func cannon(sense: Float) -> CameraFraming {
        CameraFraming(distanceScale: 1.05, end: 0.85 * sense)
    }
}

extension Director {
    /// The share of the orbs' pull and spin a whole cannon takes away: they drag its hoops apart.
    private static let cannonOrbs: Float = 0.7

    /// Steps the cannon (`Cannon`) on the part at the map's `position`, before the swimmer
    /// showing, which hands the particles it releases to the swimmers, and leans the framing
    /// off the axis and the flock's parts together by it.
    @inline(never) mutating func stepCannon(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        let before = cannon.draw
        func level(_ bands: Range<Int>) -> Float {
            bands.reduce(0) { $0 + features.bands[$1] } / Float(bands.count)
        }
        cannon.step(
            Cannon.Moment(
                isRings: looks.look.formation == .rings, rings: direction.look.shape.rings,
                free: (1 - min(heldShare(direction), 1)) * (1 - sleep.depth)
                    * (1 - answerBudget.quiet.hold),
                above: LookShape.of(looks.look).above, changes: looks.changes, seed: trackSeed,
                suit: Cannon.suit(
                    partHardness: part.hardness(of: shown.hardness), pace: shown.pace),
                bass: level(Orbs.groups[0]), lead: level(Orbs.groups[1]),
                kick: direction.kickWave, drops: direction.burst > 0 || impacts.struck > 0,
                barSeconds: Float(Self.barBeats) * clock.beatSeconds, lever: base.float(.cannon),
                rare: answerBudget.quiet.rare),
            dt: dt)
        if before == nil, let draw = cannon.draw {
            note(
                "the rings are a cannon, driven by \(draw.isLead ? "the lead" : "the bass")"
                    + (draw.swimmers > 0 ? ", swimmers through it" : ""))
        }
        direction.cannon = cannon.frame
        if let draw = cannon.draw {
            direction.look.shape.framing = direction.look.shape.framing.mixed(
                with: .cannon(sense: draw.sense), cannon.framed)
            // A view from above and one down the axis both let the framing go, and neither
            // shows the shaft and the plume. The rings' own part of the first is taken back
            // as it comes, so the eye never starts over the top and turns round.
            direction.look.shape.above = max(
                direction.look.shape.above - draw.above * cannon.framed, 0)
            direction.shapeOrganic.alongAxis *= 1 - cannon.framed
        }
        let amount = cannon.frame.amount
        guard amount > 0 else { return }
        direction.body.apart *= 1 - amount
        direction.body.nearer *= 1 - amount
        direction.body.hardness *= 1 - amount
        direction.orbAttraction *= 1 - Self.cannonOrbs * amount
        direction.orbSpin *= 1 - Self.cannonOrbs * amount
        // The orbs' push leaves round holes in the hoops.
        direction.orchestrated.orbRepulsion *= 1 - amount
    }
}
