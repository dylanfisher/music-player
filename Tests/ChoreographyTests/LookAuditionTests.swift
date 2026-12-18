import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The audition of looks (ADR 0447): rolls, their ease in and out, their seed, and keeps.
@Suite(.largeStack) struct LookAuditionTests {
    static let fps: Float = 60
    static let beat: Float = 0.5

    /// The panel's values with every gene moved off its default, so a value handed on
    /// untouched can't pass for one set back to its default.
    static var moved: TuningValues {
        var base = TuningValues()
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
            guard case .number(let band) = tune.gene! else { continue }
            base[tune] = band.lowerBound + (band.upperBound - band.lowerBound) * 0.3
        }
        base[.mingleBars] = 3
        return base
    }

    /// `audition`'s values over `frames` frames of `base`.
    static func run(
        _ audition: inout LookAudition, _ base: TuningValues, frames: Int
    ) -> [TuningValues] {
        (0..<frames).map { _ in
            audition.values(over: base, dt: 1 / fps, beatSeconds: beat)
        }
    }

    /// The frames an ease takes at `beat`: a bar, at least Look Ease's floor.
    static var easeFrames: Int {
        let seconds = LookEase.floored(
            Float(Director.barBeats) * beat, beat: beat, lever: Float(Tune.lookEase.defaultValue))
        return Int((seconds * fps).rounded(.up))
    }

    /// Off, the panel's values pass untouched, on any values; and once left, after its ease
    /// back, they pass untouched again. Fails if the mode holds anything while off, such as
    /// the orbs' pick, or never lets go after leaving.
    @Test func offChangesNothing() {
        var never = LookAudition()
        for base in [TuningValues(), Self.moved] {
            #expect(Self.run(&never, base, frames: 30).allSatisfy { $0 == base })
        }
        var audition = LookAudition()
        _ = audition.press(.rollFar, base: Self.moved, look: .start, seed: 3)
        _ = Self.run(&audition, Self.moved, frames: Self.easeFrames)
        _ = audition.press(.leave, base: Self.moved, look: .start, seed: 3)
        _ = Self.run(&audition, Self.moved, frames: Self.easeFrames + 1)
        #expect(!audition.isActive)
        #expect(Self.run(&audition, Self.moved, frames: 30).allSatisfy { $0 == Self.moved })
        #expect(Self.run(&audition, TuningValues(), frames: 1) == [TuningValues()])
    }

    /// Every roll, R's and G's, moves genes only, each it moves to a value its gene gives; R
    /// moves a few and never the formation, palette or camera move; G a new formation or
    /// palette. The values drawn differ from the panel's only in genes and the orbs' pick.
    /// Fails if a roll leaves a gene's band or option, or moves anything else.
    @Test(arguments: 0..<4 as Range<UInt32>)
    func aRollMovesOnlyGenesWithinTheirBands(seed: UInt32) {
        var audition = LookAudition()
        let base = TuningValues()
        for press in 0..<40 {
            let far = press % 3 == 2
            _ = audition.press(far ? .rollFar : .roll, base: base, look: .start, seed: seed)
            let (before, after) = (audition.rolls[audition.index - 1], audition.rolls.last!)
            let changed = Tune.genes.filter { before[$0] != after[$0] }
            #expect(!changed.isEmpty)
            for tune in changed {
                #expect(tune.gene!.holds(after[tune]), "\(tune.rawValue) at \(after[tune])")
            }
            if far {
                #expect(changed.contains(.formation) || changed.contains(.palette))
            } else {
                #expect(changed.count <= LookAudition.rollGenes)
                #expect(Set(changed).isDisjoint(with: [.formation, .palette, .cameraMove]))
            }
            let drawn = Self.run(&audition, base, frames: Self.easeFrames).last!
            let outside = drawn.changes.filter { !Tune.genes.contains($0) }
            #expect(outside.allSatisfy { $0 == .directorOrbs }, "\(outside)")
        }
    }

    /// A roll eases in: no number steps further in a frame than the ease's steepest share of
    /// its move, and it arrives in about a bar. The axes go to the roll at once, for the
    /// director's hold to ease (below). Leaving eases the numbers back the same way while the
    /// axes hold the director's look from before. Fails if a roll or leaving lands in a frame.
    @Test func aRollNeverJumpsInAFrame() {
        var audition = LookAudition()
        let base = Self.moved
        let look = Look(
            formation: .sheets, palette: .ember, law: .even, camera: .orbit, arrangement: .ring,
            orbs: 3)
        _ = audition.press(.rollFar, base: base, look: look, seed: 11)
        let start = audition.rolls[0].applied(to: base)
        let rolled = audition.rolls[1]
        let frames = Self.run(&audition, base, frames: Self.easeFrames + 2)
        // Smootherstep's steepest slope is 15/8.
        let steepest = 15.0 / 8 / Double(Self.easeFrames)
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
            let move = abs(rolled[tune] - start[tune])
            var last = start[tune]
            for values in frames {
                #expect(
                    abs(values[tune] - last) <= move * steepest * 1.05 + tune.resolution,
                    "\(tune.rawValue) jumped")
                last = values[tune]
            }
            #expect(frames.last![tune] == rolled[tune])
            if move > 10 * tune.resolution {
                #expect(abs(frames[Self.easeFrames / 2][tune] - start[tune]) < move * 0.75)
            }
        }
        for tune in Tune.lookAxes { #expect(frames[0][tune] == rolled[tune]) }

        _ = audition.press(.leave, base: base, look: look, seed: 11)
        let leaving = Self.run(&audition, base, frames: Self.easeFrames + 1)
        let entered = LookGenes.of(base, look: look)
        for tune in Tune.lookAxes {
            let held = leaving.prefix(Self.easeFrames - 1)
            #expect(held.allSatisfy { $0[tune] == entered[tune] }, "\(tune)")
        }
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
            let move = abs(rolled[tune] - base[tune])
            var last = rolled[tune]
            for values in leaving {
                #expect(abs(values[tune] - last) <= move * steepest * 1.05 + tune.resolution)
                last = values[tune]
            }
        }
        #expect(leaving.last == base)
    }

    /// The director takes a far roll's axes over its hold, not in a frame: the look the frame
    /// after shows has barely begun its change, which lasts at least a bar.
    @Test func theDirectorEasesARollsAxes() {
        var director = Director(seed: 5)
        var shaping = AudioShaping()
        var audition = LookAudition()
        let dt = 1 / Self.fps
        func step(_ base: TuningValues, at time: Double) {
            let features = shaping.features(
                live: TestPattern.at(time), mode: .live, smoothingSeconds: 0, dt: Double(dt))
            _ = director.step(features: features, occupancy: nil, dt: dt, base: base)
        }
        for index in 0..<240 { step(TuningValues(), at: Double(index) / 60) }
        _ = audition.press(
            .rollFar, base: TuningValues(), look: director.lookStatus.look, seed: 9)
        let values = audition.values(
            over: TuningValues(), dt: dt, beatSeconds: director.clock.beatSeconds)
        step(values, at: 4)
        let status = director.lookStatus
        #expect(status.look == LookFrame.fixedLook(values))
        #expect(status.progress < 0.05)
        #expect(status.change.seconds >= Float(Director.barBeats) * director.clock.beatSeconds)
    }

    /// One seed gives one sequence of rolls, and another seed another; Left and Right step
    /// through them to the same looks. Fails if a roll draws from anything but the seed.
    @Test func oneSeedGivesOneSequence() {
        func rolls(_ seed: UInt32) -> [LookGenes] {
            var audition = LookAudition()
            for press: LookAudition.Press in [.roll, .rollFar, .roll, .roll, .rollFar] {
                _ = audition.press(press, base: TuningValues(), look: .start, seed: seed)
            }
            return audition.rolls
        }
        #expect(rolls(21) == rolls(21))
        #expect(rolls(21) != rolls(22))
        var audition = LookAudition()
        for _ in 0..<3 { _ = audition.press(.roll, base: TuningValues(), look: .start, seed: 4) }
        _ = audition.press(.back, base: TuningValues(), look: .start, seed: 4)
        _ = audition.press(.back, base: TuningValues(), look: .start, seed: 4)
        #expect(audition.onScreen == audition.rolls[1])
        _ = audition.press(.forward, base: TuningValues(), look: .start, seed: 4)
        #expect(audition.onScreen == audition.rolls[2])
    }

    static func snapshot(tuning: TuningValues, look: Look) -> VisualizerSnapshot {
        let status = LookStatus(
            look: look, from: .start, reason: .section, change: .ease(seconds: 3),
            progress: 1, elapsed: 3, since: 3, arrived: nil)
        return VisualizerSnapshot(
            note: "", taken: Date(timeIntervalSince1970: 1_800_000_000), commit: "0123abc",
            track: .init(path: "/m/a.flac", artist: "A", title: "One", seconds: 61.25),
            tuning: tuning,
            frame: .init(
                look: SnapshotValue.fields(of: status, named: ""), directed: nil, camera: [:],
                reading: ["section.index": .number(2)]))
    }

    /// A keep written and read back gives the look kept, its values as drawn; one seeded
    /// from a snapshot gives the snapshot's numbers and the director's look in it, and one
    /// from a snapshot that lacks a gene names it. Fails if a gene's value loses precision or
    /// an axis is read from the panel's choice in place of the look on screen.
    @Test func aKeepReadBackGivesTheSameLook() throws {
        var audition = LookAudition()
        let base = Self.moved
        for press: LookAudition.Press in [.rollFar, .roll, .roll] {
            _ = audition.press(press, base: base, look: .start, seed: 13)
        }
        let drawn = Self.run(&audition, base, frames: Self.easeFrames + 1).last!
        let genes = try #require(audition.onScreen)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let keeps = VisualizerSnapshots(
            folder: root.appendingPathComponent("visualizer-snapshots", isDirectory: true),
            commit: nil
        ).keeps
        let keep = LookKeep(
            verdict: .kept, genes: genes, snapshot: Self.snapshot(tuning: drawn, look: .start))
        let folder = try keeps.save(keep, png: Data([1]))
        #expect(folder.deletingLastPathComponent().lastPathComponent == "visualizer-keeps")
        let read = try LookKeep.decoded(
            Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.keepName)))
        #expect(read == keep)
        #expect(try read.look() == genes)
        #expect(try read.look().applied(to: base) == drawn)

        let look = Look(
            formation: .helix, palette: .duotone, law: .power, camera: .push, arrangement: .solid,
            orbs: 6)
        let liked = Self.snapshot(tuning: Self.moved, look: look)
        let seeded = try LookKeep.seeded(from: liked, verdict: .kept)
        #expect(try seeded.look() == LookGenes.of(Self.moved, look: look))
        var old = liked
        old.tuning.removeAll { $0.name == Tune.filaments.rawValue }
        #expect(throws: LookGenes.Missing(genes: [Tune.filaments.rawValue])) {
            try LookKeep.seeded(from: old, verdict: .kept)
        }
    }
}
