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

    /// The frames a key's look takes at `beat`: N's beat (ADR 0449).
    static var rollFrames: Int {
        Int((LookEase.handBeats * beat * fps).rounded(.up))
    }

    /// The frames leaving takes at `beat`: a bar, at least Look Ease's floor.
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
        _ = audition.press(.rollMajor, base: Self.moved, look: .start, seed: 3)
        _ = Self.run(&audition, Self.moved, frames: Self.easeFrames)
        _ = audition.press(.toggle, base: Self.moved, look: .start, seed: 3)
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
            _ = audition.press(far ? .rollMajor : .roll, base: base, look: .start, seed: seed)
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
    /// its move, and it arrives in N's beat (ADR 0449). The axes go to the roll at once, for
    /// the director's hold to ease (below). Leaving eases the numbers back over a bar while the
    /// axes hold the director's look from before. Fails if a roll or leaving lands in a frame.
    /// G then four Rs before a frame, so the axes and a dozen numbers move in one ease.
    @Test func aRollNeverJumpsInAFrame() {
        var audition = LookAudition()
        let base = Self.moved
        let look = Look(
            formation: .sheets, palette: .ember, law: .even, camera: .orbit, arrangement: .ring,
            orbs: 3)
        _ = audition.press(.rollMajor, base: base, look: look, seed: 11)
        for _ in 0..<4 { _ = audition.press(.roll, base: base, look: look, seed: 11) }
        let start = audition.rolls[0].applied(to: base)
        let rolled = audition.rolls.last!
        let frames = Self.run(&audition, base, frames: Self.rollFrames + 2)
        // Smootherstep's steepest slope is 15/8.
        let steepest = 15.0 / 8 / Double(Self.rollFrames)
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
                #expect(abs(frames[Self.rollFrames / 2][tune] - start[tune]) < move * 0.75)
            }
        }
        for tune in Tune.lookAxes { #expect(frames[0][tune] == rolled[tune]) }

        _ = audition.press(.toggle, base: base, look: look, seed: 11)
        let leaving = Self.run(&audition, base, frames: Self.easeFrames + 1)
        let entered = LookGenes.of(base, look: look)
        for tune in Tune.lookAxes {
            let held = leaving.prefix(Self.easeFrames - 1)
            #expect(held.allSatisfy { $0[tune] == entered[tune] }, "\(tune)")
        }
        let leavingSteepest = 15.0 / 8 / Double(Self.easeFrames)
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
            let move = abs(rolled[tune] - base[tune])
            var last = rolled[tune]
            for values in leaving {
                #expect(
                    abs(values[tune] - last) <= move * leavingSteepest * 1.05 + tune.resolution)
                last = values[tune]
            }
        }
        #expect(leaving.last == base)
    }

    /// The director takes a major roll's axes over its hold, not in a frame: the look the
    /// frame after shows has barely begun its change, which lasts N's beat (ADR 0449), and is
    /// done a beat on.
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
            .rollMajor, base: TuningValues(), look: director.lookStatus.look, seed: 9)
        @discardableResult func frame(at time: Double) -> TuningValues {
            let values = audition.values(
                over: TuningValues(), dt: dt, beatSeconds: director.clock.beatSeconds)
            director.audition(audition)
            step(values, at: time)
            return values
        }
        let values = frame(at: 4)
        let status = director.lookStatus
        #expect(status.look == LookFrame.fixedLook(values))
        #expect(status.progress < 0.05)
        let beat = director.clock.beatSeconds
        #expect(status.change == .ease(seconds: LookEase.handBeats * beat))
        let frames = Int((LookEase.handBeats * beat * Self.fps).rounded(.up)) + 1
        for index in 1...frames { frame(at: 4 + Double(index) / 60) }
        #expect(director.lookStatus.progress == 1)
    }

    /// One seed gives one sequence of rolls, and another seed another; Left and Right step
    /// through them to the same looks. Fails if a roll draws from anything but the seed.
    @Test func oneSeedGivesOneSequence() {
        func rolls(_ seed: UInt32) -> [LookGenes] {
            var audition = LookAudition()
            for press: LookAudition.Press in [.roll, .rollMajor, .roll, .roll, .rollMajor] {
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
        for press: LookAudition.Press in [.rollMajor, .roll, .roll] {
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
        let defaulted = try LookKeep.seeded(from: old, verdict: .kept).look()
        #expect(defaulted[.filaments] == Tune.filaments.defaultValue)
    }

    /// A keep written before Strand Length and Ring Spread existed reads them at their panel
    /// defaults; one that holds them reads them back; a name that isn't a gene still throws.
    @Test func aKeepLackingAGeneReadsItAtItsDefault() throws {
        let genes = LookGenes.of(Self.moved, look: .start)
        var text = genes.text
        text[Tune.strandLength.rawValue] = nil
        text[Tune.ringSpread.rawValue] = nil
        let old = try LookGenes(text: text)
        #expect(old[.strandLength] == Tune.strandLength.defaultValue)
        #expect(old[.ringSpread] == Tune.ringSpread.defaultValue)
        #expect(old[.filaments] == genes[.filaments])

        let set = genes.with(.strandLength, 0.3).with(.ringSpread, 0.8)
        let read = try LookGenes(text: set.text)
        #expect(read == set)
        #expect(read[.strandLength] == 0.3 && read[.ringSpread] == 0.8)

        text["notAGene"] = "1"
        #expect(throws: LookGenes.Unknown(names: ["notAGene"])) { try LookGenes(text: text) }
    }

    /// G, the major roll, always changes an axis and never a number but the scheme's two; R, the minor roll, moves
    /// numbers and never an axis (ADR 0449); over a few seeds G reaches every axis and R every
    /// number. Fails if R moves a lesser axis, as before ADR 0449, or G never rolls one of
    /// the other axes.
    @Test func gIsMajorAndRIsMinor() {
        let numbers = Set(Tune.genes).subtracting(Tune.lookAxes)
        var (majors, minors) = (Set<Tune>(), Set<Tune>())
        for seed in 0..<4 as Range<UInt32> {
            var audition = LookAudition()
            for press in 0..<120 {
                let major = press % 2 == 1
                _ = audition.press(
                    major ? .rollMajor : .roll, base: TuningValues(), look: .start, seed: seed)
                let (before, after) = (audition.rolls[audition.index - 1], audition.rolls.last!)
                let changed = Set(Tune.genes.filter { before[$0] != after[$0] })
                if major {
                    #expect(!changed.isDisjoint(with: Tune.lookAxes), "seed \(seed)")
                    let scheme: Set<Tune> = [.schemeDraw, .schemeHue]
                    #expect(
                        changed.isDisjoint(with: numbers.subtracting(scheme))
                            && (changed.contains(.palette) || changed.isDisjoint(with: scheme)),
                        "\(changed)")
                    majors.formUnion(changed.subtracting(scheme))
                } else {
                    #expect(!changed.isEmpty && changed.count <= LookAudition.rollGenes)
                    #expect(changed.isDisjoint(with: Tune.lookAxes), "\(changed)")
                    minors.formUnion(changed)
                }
            }
        }
        #expect(majors == Set(Tune.lookAxes))
        #expect(minors == numbers, "\(numbers.subtracting(minors))")
    }

    /// A key's look lands in N's beat (ADR 0449): the numbers are the roll's a beat after R,
    /// after G the axes at once, after a step back too; leaving still takes its bar. Fails if
    /// a roll takes the bar-long ease of ADR 0447.
    @Test func aRollLandsWithinABeat() {
        var audition = LookAudition()
        let base = Self.moved
        _ = audition.press(.roll, base: base, look: .start, seed: 6)
        let rolled = audition.rolls[1].applied(to: base)
        #expect(Self.run(&audition, base, frames: Self.rollFrames + 1).last == rolled)
        _ = audition.press(.back, base: base, look: .start, seed: 6)
        let back = audition.rolls[0].applied(to: base)
        #expect(Self.run(&audition, base, frames: Self.rollFrames + 1).last == back)
        _ = audition.press(.toggle, base: base, look: .start, seed: 6)
        let leaving = Self.run(&audition, base, frames: Self.rollFrames + 1)
        #expect(audition.isActive && leaving.last != base)
    }

    /// The label after each key (ADR 0449): the scene, then what the key did; a minor roll
    /// names the numbers it moved with their way, a major one the axes that changed with their
    /// option, a middle both slots, the share and its kind, a keep its verdict. Fails if a
    /// label names a number's way backwards, or a middle leaves out its share.
    @Test func theLabelSaysWhatAKeyDid() {
        let look = Look(
            formation: .lattice, palette: .ember, law: .even, camera: .orbit, arrangement: .ring,
            orbs: 3)
        let from = LookGenes.of(TuningValues(), look: look)
        let minor = from.with(.trailSeconds, 0.9).with(.flowScale, 0.7)
        #expect(
            LookCaption.minor(roll: 7, from: from, to: minor).lines == [
                "Lattice · Ember · Orbit", "roll 7 · minor: flow scale down, trail length up",
            ])
        var helix = look
        (helix.formation, helix.orbs) = (.helix, 6)
        let major = LookGenes.of(TuningValues(), look: helix)
        #expect(
            LookCaption.major(roll: 8, from: from, to: major).lines == [
                "Helix · Ember · Orbit", "roll 8 · major: formation Helix, orbs 6",
            ])
        let slots: [LookAudition.Recalled?] = [
            .init(keep: "a", genes: from, label: "1", title: "Alphawave 7:24"),
            .init(keep: "b", genes: major, label: "2", title: "Resist 1:32"),
        ]
        #expect(
            LookCaption.slots(slots, share: 0.4, kind: .mingle, genes: from).lines[1]
                == "A Alphawave 7:24 ↔ B Resist 1:32 · 40% · mingle")
        #expect(
            LookCaption.slots([slots[0], nil], share: 0, kind: .blend, genes: from).lines[1]
                == "A Alphawave 7:24 · B empty")
        #expect(
            LookCaption.verdict(.kept, genes: from).lines == ["Lattice · Ember · Orbit", "kept"])
        #expect(LookCaption.verdict(.rejected, genes: from).lines[1] == "rejected")
    }

    /// Every key of the audition but a scroll leaves a new label, entering by R included, and
    /// a key while the mode is off leaves none. Fails if a key leaves the label before it.
    @Test func eachKeyLeavesALabel() {
        var audition = LookAudition()
        func press(_ press: LookAudition.Press) -> Int {
            _ = audition.press(press, base: TuningValues(), look: .start, seed: 2)
            return audition.captions
        }
        #expect(press(.back) == 0)
        let (a, b) = LookMiddleTests.parents
        let keys: [LookAudition.Press] = [
            .roll, .rollMajor, .back, .forward,
            .recall(.init(keep: "a", genes: a, label: "1", title: "One 0:10")),
            .recall(.init(keep: "b", genes: b, label: "2", title: "Two 0:20")), .middleKind,
        ]
        for (index, key) in keys.enumerated() { #expect(press(key) == index + 1, "\(key)") }
        #expect(audition.caption?.lines[1] == "A One 0:10 ↔ B Two 0:20 · 100% · mingle")
        #expect(press(.scroll(-0.5)) == keys.count)
        #expect(press(.toggle) == keys.count + 1)
        #expect(audition.caption?.lines == ["audition off · " + LookCaption.scene(.start)])
        #expect(press(.toggle) == keys.count + 2)
        #expect(audition.caption?.lines == ["audition on · " + LookCaption.scene(.start)])
    }

    /// A turns the mode on with no roll, the genes the director's look on the panel's numbers,
    /// drawn so from the first frame; A again turns it off and eases back over the bar; and on
    /// and off again work the same, twice running, from another look. Fails if A rolls as it
    /// turns the mode on, or a second on keeps the first's looks.
    @Test func aTurnsTheModeOnAndOffTwiceRunning() {
        let base = Self.moved
        let looks = [
            LookMiddleTests.lookA, LookMiddleTests.lookB, LookMiddleTests.lookA,
        ]
        var audition = LookAudition()
        for look in looks {
            _ = audition.press(.toggle, base: base, look: look, seed: 5)
            let held = LookGenes.of(base, look: look)
            #expect(audition.isOn && audition.rolls == [held])
            #expect(audition.onScreen == held)
            #expect(Self.run(&audition, base, frames: 1) == [held.applied(to: base)])
            _ = audition.press(.roll, base: base, look: look, seed: 5)
            let rolled = Self.run(&audition, base, frames: Self.rollFrames + 1).last!
            _ = audition.press(.toggle, base: base, look: look, seed: 5)
            #expect(!audition.isOn && audition.isActive)
            let leaving = Self.run(&audition, base, frames: Self.easeFrames + 1)
            let steepest = 15.0 / 8 / Double(Self.easeFrames)
            var last = rolled
            for values in leaving {
                for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
                    let move = abs(rolled[tune] - base[tune])
                    #expect(
                        abs(values[tune] - last[tune])
                            <= move * steepest * 1.05 + tune.resolution)
                }
                last = values
            }
            #expect(!audition.isActive && leaving.last == base)
        }
    }
}
