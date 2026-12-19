import Testing

@testable import Analysis
@testable import Choreography

/// The evolving style while playback is paused (plan item 25, ADR 0455): at Evolving Style 0
/// a pause changes nothing; at 1 the genome drifts while paused, with no jump in a frame and
/// no formation or palette from the style; and once the snap back has run, the genome and
/// every direction are those of a run with no pause.
@Suite(.largeStack) struct EvolvingStylePauseTests {
    static let fps = DirectorTests.fps
    /// What the output gives while paused: tapped, silent.
    static let silence = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)

    struct Run {
        var directions: [Direction] = []
        var values: [TuningValues] = []
        /// The genome on screen each frame, nil before the first phrase.
        var genomes: [LookGenes?] = []
        /// Look changes the relay chose while paused.
        var relayedWhilePaused = 0
        var director: Director
    }

    /// `seconds` of `EvolvingStyleTests.sections` with `seed` at Evolving Style `weight`; from
    /// `pauseAt` for `pause` seconds the position holds and the output is silent, and the
    /// director hears of the pause only where `tells`, so a run that doesn't is the same
    /// input with no pause.
    static func run(
        seed: UInt32, weight: Double, seconds: Double, pauseAt: Double, pause: Double,
        tells: Bool
    ) -> Run {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(EvolvingStyleTests.sections)
        var base = TuningValues()
        base[.evolvingStyle] = weight
        var run = Run(director: director)
        var changes = director.looks.changes
        let dt = Float(1 / fps)
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let paused = time >= pauseAt && time < pauseAt + pause
            let position = time < pauseAt ? time : max(pauseAt, time - pause)
            let kept = director.keptNumbers(over: base)
            director.followPlayback(paused: tells && paused, base: kept)
            let values = director.evolvedNumbers(over: kept)
            let direction = director.step(
                features: paused ? silence : DirectorTests.hard(position), occupancy: nil,
                dt: dt, base: values, position: position)
            if paused, director.looks.changes != changes, director.looks.relayed {
                run.relayedWhilePaused += 1
            }
            changes = director.looks.changes
            run.directions.append(direction)
            run.values.append(values)
            run.genomes.append(director.style.onScreen(at: director.seconds))
        }
        run.director = director
        return run
    }

    /// At Evolving Style 0 a pause told changes no direction nor value.
    @Test func aPauseAtZeroChangesNothing() {
        let told = Self.run(seed: 3, weight: 0, seconds: 50, pauseAt: 20, pause: 20, tells: true)
        let not = Self.run(seed: 3, weight: 0, seconds: 50, pauseAt: 20, pause: 20, tells: false)
        #expect(told.values == not.values)
        #expect(told.directions == not.directions)
    }

    /// Paused two minutes at 1, the genome moves further than a bound from where it was at
    /// the pause, no value jumps in a frame, through the pause and the snap back, and the
    /// relay chooses nothing; the relay's gate is shut while paused.
    @Test func pausedTheGenomeDriftsWithoutJumps() {
        let fps = Self.fps
        let run = Self.run(seed: 7, weight: 1, seconds: 150, pauseAt: 20, pause: 120, tells: true)
        let atPause = run.genomes[Int(20 * fps)]!
        let atEnd = run.genomes[Int(140 * fps) - 1]!
        #expect(EvolvingStyle.distance(atPause, atEnd) > 0.1)
        #expect(run.relayedWhilePaused == 0)
        let numbers = Tune.genes.filter { !Tune.lookAxes.contains($0) }
        var jumps: [String] = []
        for index in Int(19 * fps)..<run.values.count - 1 {
            let (a, b) = (run.values[index], run.values[index + 1])
            for tune in numbers {
                let moved = abs(
                    EvolvingStyle.place(b[tune], of: tune) - EvolvingStyle.place(a[tune], of: tune))
                let step =
                    EvolvingStyle.place(tune.resolution, of: tune)
                    - EvolvingStyle.place(0, of: tune)
                if moved > step + 0.01 { jumps.append("\(tune) by \(moved) at frame \(index)") }
            }
        }
        #expect(jumps.isEmpty, "\(jumps.prefix(3))")
        var director = run.director
        var base = TuningValues()
        base[.evolvingStyle] = 1
        director.followPlayback(paused: true, base: base)
        #expect(director.shapeRelay(.section, among: nil, takeover: nil, base: base) == nil)
    }

    /// After the snap back, the genome and every direction and value equal a run's with no
    /// pause, for a short pause and a long one.
    @Test func afterResumeTheEvolutionIsAsWithNoPause() {
        for pause in [7.0, 45.0] {
            let told = Self.run(
                seed: 5, weight: 1, seconds: 45 + pause, pauseAt: 30, pause: pause, tells: true)
            let not = Self.run(
                seed: 5, weight: 1, seconds: 45 + pause, pauseAt: 30, pause: pause, tells: false)
            #expect(told.genomes[Int(30 * Self.fps) - 1] == not.genomes[Int(30 * Self.fps) - 1])
            #expect(told.genomes[Int((30 + pause) * Self.fps) - 1] != not.genomes.last!)
            // The snap is over within two seconds.
            let from = Int((32 + pause) * Self.fps)
            #expect(told.genomes[from...].elementsEqual(not.genomes[from...]), "\(pause) s")
            #expect(told.values[from...].elementsEqual(not.values[from...]), "\(pause) s")
            let differs = (from..<told.directions.count).first {
                told.directions[$0] != not.directions[$0]
            }
            #expect(differs == nil, "\(pause) s: \(Self.fields(told, not, differs))")
            #expect(told.director.style.recent == not.director.style.recent)
        }
    }

    /// The fields of the directions that differ at `index`, to name a failure.
    static func fields(_ a: Run, _ b: Run, _ index: Int?) -> String {
        guard let index else { return "" }
        let one = Mirror(reflecting: a.directions[index])
        let two = Mirror(reflecting: b.directions[index])
        let names = zip(one.children, two.children).filter {
            String(describing: $0.value) != String(describing: $1.value)
        }.map { "\($0.0.label ?? "?")" }
        return "frame \(index): " + names.joined(separator: "; ")
    }

    /// Smoke: a paused report reaches the director's position as paused, and the director
    /// drifts on it.
    @Test func aPausedReportDrifts() {
        var position = PlayPosition()
        position.report(12, playing: false, at: 100)
        let heard = position.position(at: 101)
        #expect(heard?.playing == false)
        var run = Self.run(seed: 9, weight: 1, seconds: 20, pauseAt: 30, pause: 0, tells: false)
        var base = TuningValues()
        base[.evolvingStyle] = 1
        run.director.followPlayback(paused: heard?.playing == false, base: base)
        #expect(run.director.style.drift != nil)
    }
}
