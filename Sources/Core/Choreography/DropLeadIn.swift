import Analysis
import Foundation

/// What the flock does before a drop the deep map read (99v-a, ADR 0249): over its build,
/// order, trails and speed rise with the tension toward the drop, the flock tightening and the
/// camera leaning in, a plainly different state from the part before; in its stop, the flock
/// condenses and all but stops, held for the rest, so the drop's move lands out of stillness.
/// Both come from the played position alone, so a seek into a build or a stop shows its state
/// there within a beat, and give way to a takeover, a macro-event or a drop's move holding the
/// flock. No light is raised for either.
struct DropLeadIn {
    /// How much of the build's order, trails and speed a build of no tension gets; one of
    /// full tension gets all.
    static let leastTension: Float = 0.5
    /// At a build's end: the swarm's noise against the transition's taken off, the alignment
    /// added, the streaks and the top speed added, the spread taken off and the camera's
    /// distance.
    static let buildOrder: Float = 0.8
    static let buildAlignment: Float = 3
    static let buildTrails: Float = 1.2
    static let buildSpeed: Float = 0.5
    static let buildTighten: Float = 0.3
    static let buildLean: Float = 0.15
    /// In a stop: the speeds, the spread, the swarm's noise and the streaks taken off, the
    /// attraction added and the camera's distance taken off, so the condensed flock fills the
    /// frame rather than sitting as a ball on black.
    static let stopSlow: Float = 0.85
    static let stopCondense: Float = 0.7
    static let stopStill: Float = 0.9
    static let stopTrails: Float = 0.7
    static let stopPull: Float = 0.5
    static let stopLean: Float = 0.2
    /// The share of a stop it takes to condense, and the fewest seconds; the beats a build
    /// eases over and the share of a beat a stop eases over, letting go at the hit.
    static let stopInShare = 0.25
    static let stopInLeast = 0.05
    static let buildEaseBeats: Float = 1
    static let releaseBeats: Float = 0.25

    var build = Director.Eased(0)
    var stop = Director.Eased(0)
    /// Whether it acts on the flock: false only for the stills that show a drop without it
    /// (`DropStills`), as the app always has it true.
    var shown = true

    /// A new track starts from nothing, eased.
    mutating func startTrack() { (build.target, stop.target) = (0, 0) }

    /// How far into a build and a stop `seconds` is, of the drops `plan` read, fakes too: their
    /// builds and stops are the music's, though their hits fire nothing.
    static func target(at seconds: Double, plan: SongPlan) -> (build: Float, stop: Float) {
        let readings = (plan.events + plan.fakes).compactMap(\.reading).sorted {
            $0.seconds < $1.seconds
        }
        guard let next = readings.first(where: { $0.seconds > seconds }) else { return (0, 0) }
        if let stop = next.stopStart, seconds >= stop {
            let condense = max((next.seconds - stop) * stopInShare, stopInLeast)
            let into = Float(min((seconds - stop) / condense, 1))
            return (0, into * into * (3 - 2 * into))
        }
        guard let start = next.buildStart, seconds >= start else { return (0, 0) }
        let end = next.stopStart ?? next.seconds
        let progress = Float((seconds - start) / max(end - start, 1e-3))
        return (progress * (leastTension + (1 - leastTension) * next.tension), 0)
    }

    /// Eases toward `target` over `dt`, the build over a beat of `beat` seconds and the stop
    /// over a quarter of one, so it lets go at the hit and a seek into one eases in.
    mutating func step(_ target: (build: Float, stop: Float), dt: Float, beat: Float) {
        build.target = target.build
        stop.target = target.stop
        build.step(SongCues.share(dt, Self.buildEaseBeats * beat))
        stop.step(SongCues.share(dt, Self.releaseBeats * beat))
    }

    /// The build and the stop on `direction`, each times `1 - giveWay`, the share of the
    /// flock a takeover, a macro-event or a drop's move holds.
    func apply(to direction: inout Direction, giveWay: Float) {
        guard shown else { return }
        let open = 1 - min(max(giveWay, 0), 1)
        let built = build.value * open
        let held = stop.value * open
        guard built > 0.001 || held > 0.001 else { return }
        func scale(_ value: inout Float, _ tune: Tune, _ by: Float) {
            value = min(
                max(value * by, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
        }
        let slow = 1 - Self.stopSlow * held
        scale(
            &direction.swarmJitter, .swarmJitter,
            (1 - Self.buildOrder * built) * (1 - Self.stopStill * held))
        direction.swarm.alignment *= 1 + Self.buildAlignment * built
        scale(
            &direction.streakFrames, .streakFrames,
            (1 + Self.buildTrails * built) * (1 - Self.stopTrails * held))
        scale(&direction.topSpeed, .topSpeed, (1 + Self.buildSpeed * built) * slow)
        scale(&direction.lowestSpeed, .lowestSpeed, slow)
        scale(&direction.pathSpeed, .pathSpeed, slow)
        scale(&direction.flowSpeed, .flowSpeed, slow)
        scale(&direction.orbitSpeed, .orbitSpeed, slow)
        scale(
            &direction.spread, .spread,
            (1 - Self.buildTighten * built) * (1 - Self.stopCondense * held))
        scale(&direction.orbAttraction, .orbAttraction, 1 + Self.stopPull * held)
        scale(
            &direction.cameraDistance, .cameraDistance,
            (1 - Self.buildLean * built) * (1 - Self.stopLean * held))
    }
}

extension Director {
    /// A fake drop's hit, which fires nothing of a drop's: no burst, look, move or kick, and
    /// no draw of the moves' (`DropMoves`), so the real drop after it plays as it would.
    mutating func noteFake(_ fake: SongPlan.Event) {
        note(
            String(
                format: "%@: a fake, sure %.2f, fires nothing", fake.description,
                fake.reading?.fake ?? 0))
    }

    /// The build and the stop before the next drop the map read, at the map's `position`, on
    /// `direction` after every other stage but the drop's move (`DropLeadIn`).
    mutating func stepLeadIn(
        _ direction: inout Direction, position: Double?, dt: Float, beat: Float
    ) {
        let target = plan.flatMap { plan in position.map { DropLeadIn.target(at: $0, plan: plan) } }
        leadIn.step(target ?? (0, 0), dt: dt, beat: beat)
        let giveWay = max(
            direction.look.shape.takeover, direction.macro.weight, direction.field.weight,
            dropMoves.closing)
        leadIn.apply(to: &direction, giveWay: giveWay)
    }
}
