import Foundation
import simd

/// Flocks that part from the body and live by themselves (ADR 0629). Each particle carries a temper: how
/// tight, how fast and how turning it is, or the body's, which is none of its own. It hands it on to
/// its neighbors on the GPU (`TemperField`), like keeps with like, and a patch that differs leaves the
/// form and goes its own way.
///
/// This gives only what feeds that and what bounds it: now and then a new temper for one place, where
/// time and the hits have built up enough, and how much of the flock may be out of the body, a leaning
/// of the track, the look and the part, from none to most of it. No flock is listed or counted here.
/// Values in, values out.
package struct Tempers {
    /// A new temper for whatever is round one of the body's particles now, which the GPU picks by lot.
    package struct Gift: Equatable, Sendable {
        /// How far it reaches, in body radii.
        package var reach: Float = 0
        /// The temper, of unit length: x tight over loose, y fast over slow, z the way it turns.
        package var temper = SIMD3<Float>(0, 0, 1)
        /// Whether it goes to what is at the end of the voice's part (`VoiceManner`), by no lot.
        package var isSung = false
    }

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the flocks are let be, 0 to 1; 0 for none, the picture without them.
        package var weight: Float = 0
        /// The share of the flock that may be out of the body now.
        package var most: Float = 0
        /// How readily a particle takes on its neighbors' temper, in chances a second.
        package var rate: Float = 0
        /// How soft the music is, 0 to 1, eased (`softness`): the more, the wider and fewer the flocks.
        package var soft: Float = 0
        /// What is given in this step, nil for nothing, and how many were before it.
        package var gift: Gift?
        package var gifts = 0

        package var description: String {
            weight == 0
                ? "no tempers"
                : "tempers \(weight) most \(most) rate \(rate) soft \(soft) gifts \(gifts)"
        }
    }

    /// The most of the flock that may be out, where the leanings all say so.
    static let mostShare: Float = 0.7
    /// How much of that soft music leaves: with more, the few soft forms it has go to threads.
    static let calmKeeps: Float = 0.27
    /// The part's energy and the music's hardness between which it goes from soft to not: a quiet part
    /// of hard music is half as soft.
    static let softEnergies: ClosedRange<Float> = 0.3...0.7
    static let softHardness: ClosedRange<Float> = 0.2...0.5
    /// The sum of the track's, the look's and the part's leanings where none leaves and where all
    /// that may do.
    static let opens: ClosedRange<Float> = 0.22...0.8
    /// The gifts a second with no hits, on quiet and on full music, and what a full kick or snare adds.
    static let gifts: ClosedRange<Float> = 0.22...0.6
    static let hitGift: Float = 0.24
    /// How far a new temper reaches: most of them little, a few large.
    static let reaches: ClosedRange<Float> = 0.25...1.1
    /// The least it reaches in soft music, and the share of the gifts that come there.
    static let softReach: Float = 0.7
    static let softGifts: Float = 0.5
    /// The chances a second a temper is taken on, on quiet and on full music.
    static let rates: ClosedRange<Float> = 0.8...2
    /// How long the leanings take to follow, and how long the flocks out there have to come home
    /// once the lever is at 0.
    static let easeSeconds: Float = 4
    static let homeSeconds: Float = 6
    static let salt: UInt32 = 0x0629_7E3A

    private(set) var frame = Frame()
    private var seed: UInt32?
    private var random = SeededRandom(seed: 1)
    private var likes: Float = 0
    private var look: Float = 0
    private var part: Float = 0
    private var changes = 0
    private var section = 0
    /// What has built up toward the next gift, and what it takes.
    private var stored: Float = 0
    private var need: Float = 1

    /// The share that may be out where the track, the look and the part each lean so far, 0 to 1.
    static func share(track: Float, look: Float, part: Float, pressed: Float = 0) -> Float {
        mostShare * TrackCharacter.smooth(0.45 * track + 0.3 * look + 0.25 * part + pressed, opens)
    }

    /// How soft music of `calm`, `hardness` and a part's `energy` is.
    static func softness(energy: Float, hardness: Float, calm: Float) -> Float {
        let quiet = 1 - TrackCharacter.smooth(energy, softEnergies)
        let hard = TrackCharacter.smooth(hardness, softHardness)
        return max(quiet * (1 - 0.5 * hard), min(max(calm, 0), 1))
    }

    private static func leaning(_ seed: UInt32, _ number: Int, _ kind: UInt32) -> Float {
        var random = SeededRandom(
            seed: seed ^ salt ^ kind ^ UInt32(truncatingIfNeeded: number &* 0x9E37_79B9))
        return random.next()
    }

    /// Follows the director: `changes` counts the changes of look and `section` is the part's number.
    /// `pressures` add to how many may leave and multiply how often tempers are given.
    /// `hit` is the size of the kick or snare starting now, 0 for none.
    mutating func step(
        seed: UInt32, changes: Int, section: Int, energy: Float, calm: Float, hardness: Float,
        hit: Float, pressures: (leaves: Float, gives: Float) = (0, 1), lever: Float, dt: Float
    ) {
        let lever = min(max(lever, 0), 1)
        guard lever > 0 || frame.weight > 0 else {
            if self.seed != nil { self = Tempers() }
            return
        }
        let isNew = seed != self.seed
        if isNew {
            random = SeededRandom(seed: seed ^ Self.salt)
            likes = random.next()
            draw()
        }
        if isNew || changes != self.changes { look = Self.leaning(seed, changes, 0x100C) }
        if isNew || section != self.section { part = Self.leaning(seed, section, 0x9A27) }
        (self.seed, self.changes, self.section) = (seed, changes, section)
        let energy = min(max(energy, 0), 1) * (1 - 0.5 * min(max(calm, 0), 1))
        func between(_ range: ClosedRange<Float>, _ share: Float) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * share
        }
        frame.gift = nil
        guard dt > 0 else { return }
        let step = dt / Self.homeSeconds
        frame.weight = lever > 0 ? min(frame.weight + step, 1) : max(frame.weight - step, 0)
        let soft = Self.softness(energy: energy, hardness: hardness, calm: calm)
        frame.soft =
            isNew ? soft : frame.soft + SongCues.share(dt, Self.easeSeconds) * (soft - frame.soft)
        let most =
            lever
            * Self.share(track: likes, look: look, part: part, pressed: pressures.leaves)
            * (1 - (1 - Self.calmKeeps) * soft)
        frame.most += SongCues.share(dt, Self.easeSeconds) * (most - frame.most)
        frame.rate = min(
            max(between(Self.rates, energy) * pressures.gives, Self.rates.lowerBound),
            Self.rates.upperBound)
        stored +=
            (dt * pressures.gives * between(Self.gifts, energy) + Self.hitGift * min(max(hit, 0), 1))
            * (1 - (1 - Self.softGifts) * frame.soft)
        guard stored >= need, lever > 0 else { return }
        frame.gift = gift()
        frame.gifts += 1
        draw()
    }

    /// Gives `gift` in this step, which has none of its own.
    mutating func give(_ gift: Gift) {
        frame.gift = gift
        frame.gifts += 1
    }

    /// The next gift comes after a wait drawn as for things that happen by chance, now and then.
    private mutating func draw() {
        stored = 0
        need = -log(max(random.next(), 1e-3))
    }

    private mutating func way() -> SIMD3<Float> {
        let z = 2 * random.next() - 1
        let angle = 2 * Float.pi * random.next()
        let r = (1 - z * z).squareRoot()
        return SIMD3(r * cos(angle), r * sin(angle), z)
    }

    private mutating func gift() -> Gift {
        let size = random.next()
        let least =
            Self.reaches.lowerBound + (Self.softReach - Self.reaches.lowerBound) * frame.soft
        return Gift(
            reach: least + (Self.reaches.upperBound - least) * size * size,
            temper: way())
    }
}

extension Director {
    /// Steps the tempers into `direction`, on the hits as they go out. Out of line, so `step`'s frame
    /// stays small.
    @inline(never) mutating func stepTempers(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let section = position.flatMap { at in plan.map { $0.map.section(at: at) } }
        tempers.step(
            seed: trackSeed, changes: looks.changes,
            section: section.map { plan?.roots[$0] ?? $0 } ?? 0,
            energy: PartReading(plan: plan, position: position, live: intensity.value).energy,
            calm: shown.calm, hardness: shown.hardness,
            hit: max(direction.kickWave, direction.flash.size),
            pressures: pressures.tempers, lever: base.float(.manyFlocks), dt: dt)
        direction.tempers = tempers.frame
        direction.carriedLight = min(base.float(.carriedLight), 1) * tempers.frame.weight
        direction.turnGlint = min(base.float(.turnGlint), 1) * tempers.frame.weight
    }
}
