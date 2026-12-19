import Testing

@testable import Analysis
@testable import Choreography

/// The evolving style (plan item 25, ADR 0452): at Evolving Style 0 the director is as
/// before, bit for bit; one seed gives one evolution and two plays' seeds two; the genome
/// never jumps in a frame, moves away from where it was two minutes before, and never takes a
/// mutation under the sharpness floor that loosens.
@Suite(.largeStack) struct EvolvingStyleTests {
    typealias Part = SongPlanTests.Part
    static let fps = SongPlanTests.fps

    /// Three minutes of hard music in sections: mains, breakdowns, builds and drops.
    static let sections = SongPlanTests.map(
        duration: 180,
        (0..<18).map { index in
            let kinds: [(SongSection.Kind, Float)] = [
                (.main, 0.7), (.breakdown, 0.3), (.build, 0.6), (.drop, 0.95),
            ]
            let (kind, intensity) = kinds[index % kinds.count]
            return Part(
                start: Double(index) * 10, kind: kind, intensity: intensity,
                dropRank: kind == .drop ? index / 4 + 1 : nil)
        })

    struct Play {
        /// Each frame's direction and the values the director stepped on.
        var directions: [Direction] = []
        var values: [TuningValues] = []
        /// The genome taken at each phrase's mutation, in order.
        var taken: [LookGenes] = []
        var director: Director
    }

    /// `seconds` of `sections` with `seed` at Evolving Style `weight`; with `overlay` false
    /// the genome isn't laid over the panel's numbers, as if the renderer didn't read it, and
    /// the formations' relay (ADR 0454) is off, so only the numbers' evolution runs.
    static func play(
        seed: UInt32, weight: Double, seconds: Double, overlay: Bool = true,
        keep: Bool = false, promoted: [PromotedLook.Read] = PromotedLook.read
    ) -> Play {
        var director = Director()
        director.looks.promoted = promoted
        director.style.relay.isOn = overlay
        director.startTrack(nil, seed: seed)
        director.useMap(sections)
        var base = TuningValues()
        base[.evolvingStyle] = weight
        var play = Play(director: director)
        let dt = Float(1 / fps)
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let values = overlay ? director.evolvedNumbers(over: base) : base
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: dt, base: values,
                position: time)
            if keep {
                play.directions.append(direction)
                play.values.append(values)
            }
            if let to = director.style.to, play.taken.last != to { play.taken.append(to) }
        }
        play.director = director
        return play
    }

    /// At Evolving Style 0 the director's directions and values over two minutes equal those
    /// of a run where it evolves but nothing reads the genome: the style draws from no other
    /// part's random and changes nothing of its own at 0.
    @Test func evolvingStyleAtZeroIsAsBefore() {
        let zero = Self.play(seed: 3, weight: 0, seconds: 120, keep: true)
        let bypassed = Self.play(seed: 3, weight: 1, seconds: 120, overlay: false, keep: true)
        #expect(zero.taken.isEmpty)
        #expect(bypassed.taken.count >= 10)
        var base = TuningValues()
        base[.evolvingStyle] = 0
        #expect(zero.values.allSatisfy { $0 == base })
        #expect(zero.directions.count == bypassed.directions.count)
        for (a, b) in zip(zero.directions, bypassed.directions) {
            guard a == b else {
                Issue.record("a direction differs")
                return
            }
        }
    }

    /// One seed gives one evolution; over seeds, two plays' genomes go different ways.
    @Test func oneSeedOneEvolutionAndTwoPlaysTwo() {
        let seeds: [UInt32] = [11, 12, 13, 14, 15]
        let plays = seeds.map { Self.play(seed: $0, weight: 1, seconds: 60).taken }
        #expect(Self.play(seed: 11, weight: 1, seconds: 60).taken == plays[0])
        let ends = plays.map(\.last!)
        var differ = 0
        var pairs = 0
        for i in ends.indices {
            for j in ends.indices where j > i {
                pairs += 1
                if EvolvingStyle.distance(ends[i], ends[j]) > 0.1 { differ += 1 }
            }
        }
        #expect(Double(differ) / Double(pairs) >= 0.8, "\(differ) of \(pairs) pairs differ")
    }

    /// Over three minutes the values laid over the panel's never jump in a frame, are
    /// further than a bound from where they were two minutes before, and each mutation taken
    /// is over the floor or no looser than the genome before it.
    @Test func theGenomeEasesWandersAndKeepsItsEdge() {
        let play = Self.play(seed: 7, weight: 1, seconds: 180, keep: true)
        let numbers = Tune.genes.filter { !Tune.lookAxes.contains($0) }
        // The panel holds a value to its resolution, so an ease moves by whole steps of it.
        var jumps: [String] = []
        for (index, (a, b)) in zip(play.values, play.values.dropFirst()).enumerated() {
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
        let genes = play.values.map { LookGenes.of($0, look: .start) }
        let frames = Int(120 * Self.fps)
        var nearest = Double.infinity
        for index in stride(from: frames, to: genes.count, by: Int(Self.fps)) {
            nearest = min(nearest, EvolvingStyle.distance(genes[index], genes[index - frames]))
        }
        #expect(nearest > 0.2, "at most \(nearest) from two minutes before")
        for (before, after) in zip(play.taken, play.taken.dropFirst()) {
            let sharp = EvolvingStyle.sharpness(after)
            #expect(
                sharp >= EvolvingStyle.floor.lowerBound || sharp >= EvolvingStyle.sharpness(before))
        }
        #expect(numbers.allSatisfy { tune in play.values.allSatisfy { $0[tune].isFinite } })
    }

    /// A candidate under the floor and looser than the genome is never taken, however far it
    /// is; with none left, nothing is.
    @Test func aLooserCandidateUnderTheFloorIsNotTaken() {
        let current = LookGenes.of(TuningValues(), look: .start)
        let loose = current.with(.filaments, 0).with(.focalShell, 0).with(.edgeBand, 0)
            .with(.alignment, 0.6)
        let floor = EvolvingStyle.sharpness(current) + 0.05
        #expect(EvolvingStyle.sharpness(loose) < floor)
        #expect(
            EvolvingStyle.pick([loose], current: current, recent: [current], floor: floor, aim: 1)
                == nil)
        let tighter = current.with(.shapeShare, 0.85)
        #expect(
            EvolvingStyle.pick(
                [loose, tighter], current: current, recent: [current], floor: floor, aim: 1)
                == tighter)
    }

    /// A new track keeps the genome on screen: an album is one journey.
    @Test func theGenomeCarriesToTheNextTrack() {
        var director = Self.play(seed: 9, weight: 1, seconds: 30).director
        let genome = director.style.to
        #expect(genome != nil)
        director.startTrack(nil, seed: 10)
        #expect(director.style.to == genome)
    }

    /// The style alone over `seconds`, a phrase each 8 s on 2 s bars, in sections of three
    /// phrases whose roots are `roots`: the genome shown each frame at `fps`.
    static func evolve(
        seconds: Double, homes: [LookGenes], roots: [Int?] = [], fps: Double = 1
    ) -> (shown: [LookGenes], style: EvolvingStyle) {
        let start = LookGenes.of(TuningValues(), look: .start)
        var style = EvolvingStyle()
        var shown: [LookGenes] = []
        var phrases = 0
        for index in 0..<Int(seconds * fps) {
            let time = Float(Double(index) / fps)
            if time >= Float(phrases) * 8 {
                let section = phrases / 3
                var music = EvolvingStyle.Music(
                    energy: 0.7, sharpness: 0.5, kind: .main, barSeconds: 2)
                if section < roots.count { (music.section, music.root) = (section, roots[section]) }
                style.phrase(start: start, music: music, seconds: time, seed: 5, homes: homes)
                phrases += 1
            }
            shown.append(style.shown(at: time) ?? start)
        }
        return (shown, style)
    }

    /// With a home near every reading the genome stays closer to it than without, and still
    /// moves: it is further than the bound from where it was two minutes before.
    @Test func aHomeHoldsTheGenomeNearWithoutStoppingIt() {
        let home = LookGenes.of(TuningValues(), look: .start)
        let held = Self.evolve(seconds: 180, homes: [home]).shown
        let free = Self.evolve(seconds: 180, homes: []).shown
        func mean(_ shown: [LookGenes]) -> Double {
            shown.map { EvolvingStyle.distance($0, home) }.reduce(0, +) / Double(shown.count)
        }
        #expect(mean(held) < 0.7 * mean(free), "\(mean(held)) against \(mean(free))")
        let nearest = (120..<held.count).map {
            EvolvingStyle.distance(held[$0], held[$0 - 120])
        }.min()!
        #expect(nearest > 0.2, "at most \(nearest) from two minutes before")
    }

    /// With no home near, the evolution is the one with none: a promoted look whose reading
    /// is never near changes nothing.
    @Test func noHomeNearChangesNothing() {
        var never = PromotedLook.read[0]
        never.reading.energy = 5
        let none = Self.play(seed: 7, weight: 1, seconds: 120, promoted: []).taken
        let far = Self.play(seed: 7, weight: 1, seconds: 120, promoted: [never]).taken
        #expect(none.count >= 10)
        #expect(none == far)
    }

    /// A section that returns eases back to the genome its root opened with, a few bars in,
    /// with no jump in a frame, then evolves on.
    @Test func aReturningSectionLooksLikeItselfAgain() {
        let fps = 30.0
        let roots: [Int?] = [nil, nil, nil, 1, nil]
        let (shown, style) = Self.evolve(seconds: 120, homes: [], roots: roots, fps: fps)
        let opened = style.opened[1]!
        // Section 3 opens at its first phrase, 72 s; four 2 s bars later it is there.
        let returned = shown[Int(81 * fps)]
        #expect(EvolvingStyle.distance(returned, opened) < 0.02)
        #expect(EvolvingStyle.distance(shown[Int(71 * fps)], opened) > 0.2)
        #expect(EvolvingStyle.distance(shown.last!, opened) > 0.05)
        for (a, b) in zip(shown, shown.dropFirst()) {
            for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
                let moved = abs(
                    EvolvingStyle.place(b[tune], of: tune) - EvolvingStyle.place(a[tune], of: tune))
                #expect(moved < 0.02, "\(tune) by \(moved) in a frame")
            }
        }
    }

    /// Smoke, with the real table of promoted looks: the homes near the music change the
    /// evolution, and the genome still moves on.
    @Test func theRealTableGivesHomes() {
        let homed = Self.play(seed: 7, weight: 1, seconds: 180)
        let none = Self.play(seed: 7, weight: 1, seconds: 180, promoted: [])
        #expect(homed.taken != none.taken)
        #expect(homed.taken.count >= 15)
    }
}
