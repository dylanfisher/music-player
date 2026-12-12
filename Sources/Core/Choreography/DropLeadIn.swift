import Analysis
import Foundation

/// What the flock does before a drop the deep map read (99v-a, ADR 0249): over its build,
/// order, trails and speed rise with the tension toward the drop, a plainly different state
/// from the part before; in its stop, the flock holds its breath: its motion all but stops,
/// held for the rest, so the drop's move lands out of stillness. Neither changes the flock's
/// size or the camera, and both are gone within a tenth of a beat of the hit, so the drop
/// lands as large as it would without them.
/// Both come from the played position alone, so a seek into a build or a stop shows its state
/// there within a beat, and give way to a takeover, a macro-event or a drop's move holding the
/// flock. No light is raised for either.
struct DropLeadIn {
    /// How much of the build's order, trails and speed a build of no tension gets; one of
    /// full tension gets all.
    static let leastTension: Float = 0.5
    /// At a build's end: the swarm's noise against the transition's taken off, the alignment
    /// added, and the streaks and the top speed added. The build's weight rises as the square
    /// root of its progress, so its last two bars are near the whole.
    static let buildOrder: Float = 0.9
    static let buildAlignment: Float = 6
    static let buildTrails: Float = 3
    static let buildSpeed: Float = 0.6
    /// In a stop: the speeds, the swarm's noise and the streaks taken off. A stop that also
    /// condensed the flock and brought the camera in left the drop landing as a small ball:
    /// the flock's own pull takes longer than the hit to spread it again.
    static let stopSlow: Float = 0.85
    static let stopStill: Float = 0.9
    static let stopTrails: Float = 0.7
    /// The share of a stop it takes to come in, and the fewest seconds; the beats a build
    /// eases in over, and the share of a beat either lets go over at the hit.
    static let stopInShare = 0.25
    static let stopInLeast = 0.05
    static let buildEaseBeats: Float = 1
    static let releaseBeats: Float = 0.1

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
        return (progress.squareRoot() * (leastTension + (1 - leastTension) * next.tension), 0)
    }

    /// Eases toward `target` over `dt`: the build in over a beat of `beat` seconds, the stop
    /// in and either out over `releaseBeats`, so both let go at the hit and a seek into one
    /// eases in.
    mutating func step(_ target: (build: Float, stop: Float), dt: Float, beat: Float) {
        build.target = target.build
        stop.target = target.stop
        let release = SongCues.share(dt, Self.releaseBeats * beat)
        build.step(
            build.target >= build.value
                ? SongCues.share(dt, Self.buildEaseBeats * beat) : release)
        stop.step(release)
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
