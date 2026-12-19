import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The table of promoted looks and the director's weighing of its picks by it (ADR 0451): an
/// entry reads back as its keep's look; Kept Looks at 0 picks as before, bit for bit; at 1 a
/// promoted look near the reading comes more often.
@Suite(.largeStack) struct KeptLooksTests {
    typealias Part = SongPlanTests.Part
    static let fps = SongPlanTests.fps

    /// Two minutes of hard music in sections: mains, breakdowns and drops.
    static let sections = SongPlanTests.map(
        duration: 120,
        (0..<12).map { index in
            let kinds: [(SongSection.Kind, Float)] = [
                (.main, 0.7), (.breakdown, 0.3), (.drop, 0.95), (.main, 0.6),
            ]
            let (kind, intensity) = kinds[index % kinds.count]
            return Part(
                start: Double(index) * 10, kind: kind, intensity: intensity,
                dropRank: kind == .drop ? index / 4 + 1 : nil)
        })

    /// The looks the director changed to, in order, over `seconds` of `sections` with `seed`,
    /// Kept Looks at `kept`, the table `table` (the checked-in one when nil); and whether the
    /// promoted looks' numbers ever left the panel's.
    static func play(
        seed: UInt32, kept: Float, table: [PromotedLook.Read]? = nil, seconds: Double = 120
    ) -> (looks: [String], moved: Bool) {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(sections)
        if let table { director.looks.promoted = table }
        var base = TuningValues()
        base[.keptLooks] = Double(kept)
        // The scene director's picks: the evolving style's relay (ADR 0454) reads the table too.
        base[.evolvingStyle] = 0
        var looks: [String] = []
        var (changes, moved, finite) = (0, false, true)
        let dt = Float(1 / fps)
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let values = director.keptNumbers(over: base)
            if values != base {
                moved = true
                finite = finite && Tune.genes.allSatisfy { values[$0].isFinite }
            }
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: dt, base: values,
                position: time)
            if director.looks.changes != changes {
                changes = director.looks.changes
                looks.append(director.looks.look.description)
            }
        }
        #expect(finite, "seed \(seed): a number not finite")
        return (looks, moved)
    }

    /// A promoted look of `formation` near every reading, each tier, each section's kind, and
    /// intensities a band apart, its alignment not the panel's.
    static func everywhere(_ formation: Formation) -> [PromotedLook.Read] {
        var look = Look.start
        look.formation = formation
        var values = TuningValues()
        values[.alignment] = 0.5
        let genes = LookGenes.of(values, look: look)
        var numbers: [Tune: Double] = [:]
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) { numbers[tune] = genes[tune] }
        let tiers: [CameraTier] = [.calm, .medium, .hard]
        return tiers.flatMap { tier in
            SongSection.Kind.allCases.flatMap { kind in
                [0.125, 0.375, 0.625, 0.875].map { energy in
                    PromotedLook.Read(
                        keep: "\(tier)-\(kind)-\(energy)",
                        reading: .init(tier: tier, section: kind, energy: Float(energy)),
                        look: genes.look, numbers: numbers)
                }
            }
        }
    }

    /// A kept look promoted reads back as the keep's look, with the reading it was kept on
    /// and a middle's pair, and its source reads back as the same look.
    @Test func aPromotedEntryRoundTripsItsKeep() throws {
        var values = TuningValues()
        values[.alignment] = 0.37
        let look = Look(
            formation: .lattice, palette: .ember, law: .even, camera: .above,
            arrangement: .ring, orbs: 5)
        let genes = LookGenes.of(values, look: look)
        let snapshot = VisualizerSnapshot(
            note: "", taken: Date(timeIntervalSince1970: 1_800_000_000), commit: nil,
            track: .init(path: nil, artist: nil, title: "Resist", seconds: 92.5),
            tuning: TuningValues(),
            frame: .init(
                look: nil, directed: nil, camera: ["tier": .text("hard")],
                reading: ["section.kind": .text("drop"), "intensity": .number(0.9)]))
        let parent = LookKeep.Middle.Parent(keep: "2026-12-17T21-13-01", genes: genes.text)
        var keep = LookKeep(verdict: .kept, genes: genes, snapshot: snapshot)
        keep.middle = .init(parents: [parent, parent], share: 0.4, kind: .mingle)
        let entry = try PromotedLook.promoting(keep, name: "2026-12-18T10-00-00")
        #expect(try entry.look() == keep.look())
        #expect(entry.reading == .init(tier: .hard, section: .drop, energy: 0.9))
        #expect(entry.title == "Resist 1:32")
        #expect(entry.pair?.share == 0.4 && entry.pair?.kind == .mingle)
        // The source's genes, a line each, read back as the table reads them.
        let lines = entry.source.split(separator: "\n").filter { $0.hasPrefix("        ") }
        let text = lines.map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0 != "\"\"\")," }.joined(separator: "\n")
        let read = PromotedLook(
            keep: entry.keep, title: entry.title, reading: entry.reading, genes: text)
        #expect(try read.look() == keep.look())
    }

    /// Every entry of the checked-in table holds every gene and reads, each keep once.
    @Test func everyPromotedLookReads() throws {
        for entry in PromotedLook.table { _ = try entry.look() }
        #expect(Set(PromotedLook.table.map(\.keep)).count == PromotedLook.table.count)
    }

    /// Near is the same tier, the same section's kind where the music has one, and an
    /// intensity within the band.
    @Test func nearIsTheTierTheKindAndTheBand() {
        let kept = PromotedLook.Reading(tier: .hard, section: .drop, energy: 0.9)
        #expect(kept.near(tier: .hard, section: .drop, energy: 0.66))
        #expect(kept.near(tier: .hard, section: nil, energy: 1))
        #expect(!kept.near(tier: .medium, section: .drop, energy: 0.9))
        #expect(!kept.near(tier: .hard, section: .main, energy: 0.9))
        #expect(!kept.near(tier: .hard, section: .drop, energy: 0.6))
    }

    /// At Kept Looks 0 the director changes to the same looks as with no table at all, at 1,
    /// and the numbers stay the panel's: the old picks, bit for bit.
    @Test(arguments: [3, 8] as [UInt32])
    func keptLooksAtZeroPicksAsBefore(seed: UInt32) {
        let zero = Self.play(seed: seed, kept: 0)
        let none = Self.play(seed: seed, kept: 1, table: [])
        #expect(zero.looks.count >= 5)
        #expect(zero.looks == none.looks)
        #expect(!zero.moved && !none.moved)
    }

    /// At Kept Looks 1 a promoted formation near every reading comes at more of the changes,
    /// over seeds, than at 0; its numbers come with it.
    @Test func keptLooksAtOnePicksThePromotedMoreOften() {
        let seeds: [UInt32] = [1, 2, 3, 4]
        let promoted = Formation.lattice
        let table = Self.everywhere(promoted)
        func share(_ kept: Float) -> (share: Double, moved: Bool) {
            var (hits, all, moved) = (0, 0, false)
            for seed in seeds {
                let played = Self.play(seed: seed, kept: kept, table: table, seconds: 90)
                hits += played.looks.filter { $0.hasPrefix(promoted.rawValue + ",") }.count
                all += played.looks.count
                moved = moved || played.moved
            }
            return (Double(hits) / Double(max(all, 1)), moved)
        }
        let (zero, one) = (share(0), share(1))
        #expect(one.share > zero.share + 0.05, "\(zero.share) at 0, \(one.share) at 1")
        #expect(one.moved && !zero.moved)
    }

    /// The director stepped at Kept Looks 1 with the checked-in table runs without a crash,
    /// every number finite.
    @Test func keptLooksAtOneRuns() {
        #expect(Self.play(seed: 5, kept: 1, seconds: 60).looks.count >= 2)
    }
}
