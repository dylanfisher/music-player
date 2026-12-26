import simd

/// What lives past the old edge of the flock's space (plan entry 4ad B, ADR 0573). The owner: one
/// dense shape on an infinite canvas, with sparse hints of more at the empty side, and small dense
/// shapes that shoot particles far, off the screen.
///
/// A small share of the particles, picked by their own numbers, may leave the body for good when a
/// hit, a throw or an escaping strand sends them out (`LargerWorldShaders`); out there they flock
/// with each other and come home by turns. This says how many may, how far they go, toward which
/// side, and how closely they gather. The track's seed leans each, a change of look leans it
/// again, and the part's energy opens it, so one track is wide and busy outside and another nearly
/// bare. On calm music nothing throws, so none leave that way. Others are called out slowly, one by
/// one, to what the view leaves empty (`OpenSpace`, ADR 0578). Values in, values out.
package struct LargerWorld {
    /// The world past the edge now; `weight` 0 for none.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the world is open, 0 to 1. The lever turned to 0 lets it close over a few
        /// seconds, so what is out there comes home first.
        package var weight: Float = 0
        /// The share of `most` that may be out.
        package var share: Float = 0
        /// How far the furthest roam from the body's middle, in body radii.
        package var far: Float = 0
        /// The unit way in the world where they roam furthest and most of them.
        package var side = SIMD3<Float>(1, 0, 0)
        /// How far the side counts: 0 for all round.
        package var lean: Float = 0
        /// How closely they gather, 0 to 1: loose streams to small tight flocks.
        package var gather: Float = 0
        /// How far they are let be in what a flyby drew out (ADR 0577), 0 to 1: they neither gather
        /// nor part, or a tail let go would burst into a ball.
        package var wake: Float = 0
        /// What is usually out in the empty part of a view (ADR 0578).
        package var space = OpenSpace.Frame()
        /// What a kick that leads the music does to those out there (ADR 0601).
        package var answers = BackgroundAnswers.Frame()
        /// The flocks of their own out there (ADR 0603).
        package var flocks = SmallFlocks.Frame()
        /// What of the music they follow by themselves (ADR 0602).
        package var part = BackgroundPart.Frame()

        package var description: String {
            weight == 0
                ? "no larger world"
                : "world \(weight) share \(share) far \(far) side \(side) lean \(lean) "
                    + "gather \(gather) space \(space.share)"
        }
    }

    /// The most of the flock that may ever be out, so the body never thins by more.
    package static let most: Float = 0.06
    /// The share of `most` a track lets out at its loudest, by its draw: bare on some.
    static let shares: ClosedRange<Float> = 0.12...1
    /// How far a look moves that either way, as a factor.
    static let lookShares: ClosedRange<Float> = 0.55...1.25
    static let fars: ClosedRange<Float> = 2.4...5
    static let leans: ClosedRange<Float> = 0.35...0.9
    /// What a part of no energy keeps of the share.
    static let quietShare: Float = 0.4
    /// The seconds the values take to follow a new look or part, and the world to open or close.
    static let easeSeconds: Float = 5
    static let openSeconds: Float = 4
    /// How far a look turns the side from the track's own, as a share of a random way.
    static let turn: Float = 0.7
    static let salt: UInt32 = 0x0573_B0DE

    private(set) var frame = Frame()
    /// The part of the music those out there follow.
    var follows = BackgroundPart()
    private var seed: UInt32?
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    private var track = Frame()
    private var look = Frame()
    private var space = OpenSpace()
    var flocks = SmallFlocks()

    private static func lerp(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    private static func way(_ random: inout SeededRandom) -> SIMD3<Float> {
        let z = 2 * random.next() - 1
        let angle = 2 * Float.pi * random.next()
        let ring = (1 - z * z).squareRoot()
        return SIMD3(ring * cos(angle), ring * sin(angle), z)
    }

    /// Follows the director: a new seed draws the track's world, a new count of changes of look
    /// leans it again, and the part's `energy` opens it; `calm` is the music's.
    mutating func step(
        changes: Int, seed: UInt32, energy: Float, calm: Float = 0, lever: Float, dt: Float
    ) {
        let isNew = seed != self.seed
        if isNew {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
            track.share = Self.lerp(Self.shares, random.next())
            track.far = Self.lerp(Self.fars, random.next())
            track.lean = Self.lerp(Self.leans, random.next())
            track.gather = random.next()
            track.side = Self.way(&random)
        }
        if isNew || changes != self.changes {
            self.changes = changes
            look = track
            look.share *= Self.lerp(Self.lookShares, random.next())
            look.far *= Self.lerp(0.8...1.1, random.next())
            look.gather += 0.5 * (random.next() - 0.5)
            look.side = simd_normalize(track.side + Self.turn * Self.way(&random))
        }
        let lever = min(max(lever, 0), 1)
        guard lever > 0 || frame.weight > 0 else { return }
        let dt = max(dt, 0)
        let step = dt / Self.openSeconds
        let weight = min(max(lever > 0 ? 1 : 0, frame.weight - step), frame.weight + step)
        guard weight > 0 else {
            frame = Frame()
            return
        }
        // The values start where they belong and glide from there.
        let follow = frame.weight == 0 ? 1 : 1 - exp(-dt / Self.easeSeconds)
        let energy = min(max(energy, 0), 1)
        let share = look.share * (Self.quietShare + (1 - Self.quietShare) * energy) * lever
        space.step(changes: changes, seed: seed, energy: energy, calm: calm, dt: dt)
        frame.space = space.frame
        frame.space.share *= lever
        frame.weight = weight
        frame.share += follow * (min(share, 1) - frame.share)
        frame.far += follow * (look.far - frame.far)
        frame.lean += follow * (look.lean - frame.lean)
        frame.gather += follow * (min(max(look.gather, 0), 1) - frame.gather)
        let side = frame.side + follow * (look.side - frame.side)
        frame.side = simd_length(side) > 1e-3 ? simd_normalize(side) : look.side
    }
}

extension Director {
    /// Steps the world past the edge on the part at the map's `position`, nil with none, into
    /// `direction`. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepLargerWorld(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        largerWorld.step(
            changes: looks.changes, seed: trackSeed,
            energy: PartReading(plan: plan, position: position, live: intensity.value).energy,
            calm: shown.calm, lever: base.float(.largerWorld), dt: dt)
        direction.largerWorld = largerWorld.frame
        guard largerWorld.frame.weight > 0, impacts.wake > 0 else { return }
        // Some of what the tail carries out stays there for a while.
        direction.largerWorld.wake = impacts.wake
        direction.largerWorld.share = max(largerWorld.frame.share, impacts.wake)
    }
}
