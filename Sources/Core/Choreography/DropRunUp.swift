import Analysis
import Foundation

/// The hits and the hush before a drop (ADR 0556, plan entry 4af). The owner, round 16, on Perc's
/// "Tension" at 3:39: "those pre-drop drum hits could hit a lot hard and be more impactful, could
/// strobe"; on "Can't Buy Love" at 0:46: "just as much after this and before the real drop
/// completely cool down before the drop".
///
/// Over the last bars before a drop the map gives, a loud part's hits harden toward it: the kick's
/// wave and throw and the snare's and the toms' throws near the tops of their ranges. By chance a
/// run-up may also flash the whole light on a few of them, one flash of `DropVerbs`' strobe each:
/// at most three, no two within a flash, and none for as long as the strobe itself rests. Where the
/// music falls to near silence instead, the light falls and what is left slows, as far as the
/// loudest of the last bars filled the picture; the drop lets it go at once and gives the light
/// back a little over what it was. Calm tracks have neither. At Run-up to a Drop 0 nothing changes.
/// Values in, values out.
struct DropRunUp {
    /// The bars before a drop its hits harden over, and the beats just before it with no flash, so
    /// it lands on a light that is down.
    static let bars: Float = 4
    static let clearBeats: Float = 1.5
    /// The intensity over which a hit there hardens.
    static let louds: ClosedRange<Float> = 0.3...0.6
    /// How far toward the tops of their ranges the hardest hits go.
    static let lift: Float = 0.8
    /// The most flashes, the chance a run-up on the hardest music has any, and that a hit in it is
    /// one, from its start to the drop.
    static let flashes = 3
    static let chance: Float = 0.75
    static let hitChances: ClosedRange<Float> = 0.05...0.65
    static let flashSizes: ClosedRange<Float> = 0.5...0.85
    /// The seconds before a drop a fall empties the picture in, the intensity it is near silence
    /// under, and how loud the music was, over `filledSeconds`, from which there is something to
    /// empty.
    static let hushSeconds: Double = 8
    static let silent: ClosedRange<Float> = 0.04...0.18
    static let filled: ClosedRange<Float> = 0.25...0.65
    static let filledSeconds: Float = 20
    /// The seconds the hush comes in over and lets go over.
    static let hushEases: (into: Float, out: Float) = (0.7, 0.05)
    /// The shares of the light and the speed a whole hush takes, and what the drop gives the light
    /// after it, and the seconds that falls over.
    static let dims: Float = 0.93
    static let slows: Float = 0.75
    static let gives: Float = 0.8
    static let givesSeconds: Float = 0.9
    static let salt: UInt32 = 0x0556_D20B

    /// How much harder a hit lands now, and how far the hush has emptied the picture, times the
    /// lever.
    private(set) var hardens: Float = 0
    private(set) var hush: Float = 0
    /// What the drop gives back, falling.
    private(set) var given: Float = 0
    /// This step's flash's size, nil for none.
    private(set) var flash: Float?
    private(set) var flashed = 0
    private var fill: Float = 0
    /// The drop run up to, the draw that says whether its run-up flashes, and the rest of them.
    private var drop: Double?
    private var draw: Float = 1
    private var random = SeededRandom(seed: 1)

    struct Moment {
        /// The seconds to the next drop, nil for none, and which it is.
        var left: Double?
        var drop: Double?
        /// The music's intensity as the map has it, and as a loud part's is lifted.
        var heard: Float
        var loud: Float
        var hard: Float
        /// How far the track is one that isn't calm.
        var free: Float
        var hit = false
        var mayFlash = true
        var beat: Float = 0.5
    }

    mutating func step(_ moment: Moment, lever: Float, seed: UInt32, dt: Float) {
        flash = nil
        if moment.drop != drop {
            // The drop itself, or a seek, which has no hush to let go of.
            given = max(given, hush)
            (drop, flashed) = (moment.drop, 0)
            let key = UInt32(truncatingIfNeeded: Int(1000 * (moment.drop ?? 0)))
            random = SeededRandom(seed: seed ^ Self.salt ^ (key &* 0x85EB_CA6B))
            draw = random.next()
        }
        guard dt > 0 else { return }
        fill = max(fill * exp(-dt / Self.filledSeconds), moment.loud)
        given *= exp(-dt / Self.givesSeconds)
        if given < 1e-3 { given = 0 }
        let bars = moment.left.map {
            Float($0) / (Self.bars * Float(Director.barBeats) * moment.beat)
        }
        let near = bars.map { max(1 - $0, 0) } ?? 0
        hardens = lever * moment.free * near * TrackCharacter.smooth(moment.loud, Self.louds)
        let empties = moment.left.map { $0 <= Self.hushSeconds } == true
        let target =
            empties
            ? lever * moment.free * TrackCharacter.smooth(fill, Self.filled)
                * (1 - TrackCharacter.smooth(moment.heard, Self.silent)) : 0
        hush +=
            (target - hush)
            * SongCues.share(dt, target > hush ? Self.hushEases.into : Self.hushEases.out)
        if target == 0, hush < 1e-3 { hush = 0 }
        guard moment.hit, moment.mayFlash, flashed < Self.flashes, hardens > 0.1,
            draw < Self.chance * TrackCharacter.smooth(moment.hard, LoudLead.hards),
            let left = moment.left, Float(left) > Self.clearBeats * moment.beat
        else { return }
        let chances = Self.hitChances
        let chance = chances.lowerBound + (chances.upperBound - chances.lowerBound) * near * near
        if random.next() < chance {
            let sizes = Self.flashSizes
            flash = sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * hardens
        }
    }

    mutating func countFlash() { flashed += 1 }

    /// The hardened hits, the hush and what the drop gives back, on `direction`.
    func apply(to direction: inout Direction) {
        if hardens > 0 {
            let share = Self.lift * hardens
            for tune in [Tune.kickThrow, .snareTwistPush, .hitLight] {
                // The snare's push goes to twice its usual, not the top of its range, four times.
                let top = tune == .snareTwistPush ? 0.35 * share : share
                direction.orchestrated[tune] = MomentAnswer.topped(
                    direction.orchestrated[tune], top, in: tune)
            }
            if direction.kickWave > 0 {
                direction.kickWave += (1 - direction.kickWave) * share
            }
            if direction.snareTwist != 0 {
                let size = abs(direction.snareTwist)
                direction.snareTwist *= (size + max(1 - size, 0) * share) / size
            }
        }
        if hush > 0 {
            direction.light *= 1 - Self.dims * hush
            direction.topSpeed = MomentAnswer.scaled(
                direction.topSpeed, 1 - Self.slows * hush, in: .topSpeed)
            direction.scaleNoise(1 - Self.slows * hush)
            direction.kick *= 1 - hush
        }
        if given > 0 { direction.light *= 1 + Self.gives * given }
        direction.dropRunUp = max(hardens, hush)
    }
}

extension Director {
    /// Steps a drop's run-up at the map's `position`, nil with none, with a drum's `hit` answered
    /// this step or not.
    mutating func stepRunUp(
        _ direction: inout Direction, hit: Bool, at position: Double?, _ base: TuningValues,
        _ dt: Float
    ) {
        let lever = min(base.float(.dropRunUp), 1)
        guard lever > 0, let plan, let position, !isIdle else {
            runUp = DropRunUp()
            return
        }
        let next = plan.events.first { $0.isDrop && $0.seconds > position }
        let heard = plan.map.frame(at: position).intensity
        // A lone swell is run up to by its size.
        let share = next.map { drop in
            drop.found == .swell ? drop.size + (1 - drop.size) * drop.swelling : 1
        }
        runUp.step(
            DropRunUp.Moment(
                left: next.map { $0.seconds - position }, drop: next?.seconds, heard: heard,
                loud: heard + plan.fierce.lift(at: position, lever: 1) * (1 - heard),
                hard: shown.hardness, free: plan.fierce.free, hit: hit,
                mayFlash: base.float(.strobe) > 0
                    && (runUp.flashed > 0 || !dropMoves.verbs.strobeRests),
                beat: clock.beatSeconds),
            lever: lever * (share ?? 1), seed: trackSeed, dt: dt)
        if let size = runUp.flash, dropMoves.verbs.flashOnce(size * lever) {
            runUp.countFlash()
        }
        runUp.apply(to: &direction)
    }
}
