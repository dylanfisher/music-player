import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Two slots and the middle between them in the audition (ADR 0448): recalls, the share, its
/// ease, the middle's kind in the director, and a middle kept.
@Suite(.largeStack) struct LookMiddleTests {
    typealias Base = LookAuditionTests
    static let lookA = Look(
        formation: .sheets, palette: .ember, law: .even, camera: .orbit, arrangement: .ring,
        orbs: 3)
    static let lookB = Look(
        formation: .helix, palette: .duotone, law: .power, camera: .push, arrangement: .solid,
        orbs: 6)

    /// Two kept looks whose every number differs: A's on the panel's moved values, B's on
    /// the top of each band.
    static var parents: (a: LookGenes, b: LookGenes) {
        var high = Base.moved
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
            guard case .number(let band) = tune.gene! else { continue }
            high[tune] = band.upperBound
        }
        return (LookGenes.of(Base.moved, look: lookA), LookGenes.of(high, look: lookB))
    }

    static func recalled(_ genes: LookGenes, _ name: String) -> LookAudition.Press {
        .recall(.init(keep: name, genes: genes, label: name))
    }

    /// An audition with A and B recalled and eased in, B on screen.
    static func filled() -> LookAudition {
        var audition = LookAudition()
        let (a, b) = parents
        _ = audition.press(recalled(a, "a"), base: Base.moved, look: .start, seed: 1)
        _ = audition.press(recalled(b, "b"), base: Base.moved, look: .start, seed: 1)
        _ = Base.run(&audition, Base.moved, frames: Base.easeFrames + 1)
        return audition
    }

    static func press(_ audition: inout LookAudition, _ press: LookAudition.Press) {
        _ = audition.press(press, base: Base.moved, look: .start, seed: 1)
    }

    /// The frames' values at share 1 are B's exactly, and after scrolling all the way back
    /// A's exactly, with no middle for the director at either end. Fails if the share's ease
    /// never lands on its end (no snap), or a number at an end is mixed at all.
    @Test func shareZeroAndOneAreTheParentsExactly() {
        var audition = Self.filled()
        let (a, b) = Self.parents
        #expect(audition.shownShare == 1)
        #expect(Base.run(&audition, Base.moved, frames: 1)[0] == b.applied(to: Base.moved))
        #expect(audition.onScreen == b && audition.middle == nil)
        Self.press(&audition, .scroll(-3))
        let back = Base.run(&audition, Base.moved, frames: 180)
        #expect(audition.shownShare == 0)
        #expect(back.last == a.applied(to: Base.moved))
        #expect(audition.onScreen == a && audition.middle == nil)
    }

    /// A scroll's share eases: each frame closes at most its first-order share of the gap,
    /// so no number steps further in a frame than that share of its way from A to B, past
    /// the panel's resolution, which the values are held to, and
    /// the middle the director holds follows. Fails if the share jumps to where it's scrolled.
    @Test func theShareEases() {
        var audition = Self.filled()
        let (a, b) = Self.parents
        Self.press(&audition, .scroll(-1))
        let dt = 1 / Base.fps
        let most = Double(dt / LookAudition.shareSeconds) * 1.0001
        var (lastShare, lastValues) = (audition.shownShare, b.applied(to: Base.moved))
        for frame in 0..<120 {
            let values = Base.run(&audition, Base.moved, frames: 1)[0]
            #expect(lastShare - audition.shownShare <= most)
            if frame == 0 { #expect(audition.shownShare > 0.9) }
            if audition.shownShare > 0, audition.shownShare < 1 {
                #expect(audition.middle?.share == Float(audition.shownShare))
            }
            for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
                #expect(
                    abs(values[tune] - lastValues[tune])
                        <= abs(b[tune] - a[tune]) * most + tune.resolution,
                    "\(tune.rawValue) jumped")
            }
            (lastShare, lastValues) = (audition.shownShare, values)
        }
        #expect(audition.shownShare < 0.01)
    }

    /// A recall fills the slot filled longer ago: A, then B, then A again, then B, and shows
    /// the look it recalled at its end of the share. Fails if a recall always fills one slot.
    @Test func aRecallFillsTheSlotFilledLongerAgo() {
        var audition = LookAudition()
        let genes = Self.parents.a
        var filled: [[String?]] = []
        for name in ["1", "2", "3", "4"] {
            Self.press(&audition, Self.recalled(genes, name))
            filled.append(audition.slots.map { $0?.keep })
        }
        #expect(filled == [["1", nil], ["1", "2"], ["3", "2"], ["3", "4"]])
        #expect(audition.share == 1)
    }

    /// The director holds the middle: a change from A to B stopped at the share, B's
    /// formation with the shapes weighed by the share, A's orbs' arrangement under half, no
    /// change of its own meanwhile; W makes it a mingle at the share and back to a blend.
    /// Leaving the middle at its end eases to A's look. Fails if the director ignores the
    /// middle's kind, or W doesn't switch it.
    @Test func wSwitchesBlendAndMingle() throws {
        var director = Director(seed: 5)
        var shaping = AudioShaping()
        var audition = LookAudition()
        let dt = 1 / Base.fps
        var time = 0.0
        func step(_ frames: Int) {
            for _ in 0..<frames {
                let values = audition.values(
                    over: TuningValues(), dt: dt, beatSeconds: director.clock.beatSeconds)
                director.audition(middle: audition.middle)
                let features = shaping.features(
                    live: TestPattern.at(time), mode: .live, smoothingSeconds: 0,
                    dt: Double(dt))
                _ = director.step(features: features, occupancy: nil, dt: dt, base: values)
                time += Double(dt)
            }
        }
        func press(_ press: LookAudition.Press) {
            _ = audition.press(
                press, base: TuningValues(), look: director.lookStatus.look, seed: 9)
        }
        step(240)
        let (a, b) = Self.parents
        press(Self.recalled(a, "a"))
        step(Base.easeFrames * 3)
        press(Self.recalled(b, "b"))
        press(.scroll(-0.7))
        step(Base.easeFrames * 3 + 120)
        let share = try #require(audition.middle).share
        #expect(abs(share - 0.3) < 0.01)
        #expect(director.looks.middle?.share == share)
        #expect(director.looks.look.formation == Self.lookB.formation)
        #expect(director.looks.look.arrangement == Self.lookA.arrangement)
        let weights = director.looks.shape.shapes
        #expect(abs(weights.weight(of: Formation.helix.shapeKind) - share) < 1e-4)
        #expect(director.looks.mingle == nil)
        director.nextLook(base: TuningValues())
        #expect(director.looks.middle?.share == share)

        press(.middleKind)
        step(1)
        #expect(audition.kind == .mingle)
        #expect(director.looks.mingle?.share == director.looks.middle?.share)
        press(.middleKind)
        step(1)
        #expect(director.looks.mingle == nil)

        press(.scroll(-1))
        step(180 + Base.easeFrames * 2)
        #expect(director.looks.middle == nil)
        #expect(director.lookStatus.look.formation == Self.lookA.formation)
        #expect(director.lookStatus.progress == 1)
    }

    /// A keep of a middle, written and read back, gives its parents' keeps and genes, its
    /// share and its kind; and 1 to 9 name the newest keeps kept, never a rejected one.
    /// Fails if a keep drops its middle, or the keeps read oldest first.
    @Test func aKeepOfAMiddleReadBackGivesItsParents() throws {
        var audition = Self.filled()
        Self.press(&audition, .scroll(-0.6))
        Self.press(&audition, .middleKind)
        let drawn = Base.run(&audition, Base.moved, frames: 120).last!
        let middle = try #require(audition.keptMiddle)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let keeps = VisualizerSnapshots(
            folder: root.appendingPathComponent("visualizer-snapshots", isDirectory: true),
            commit: nil
        ).keeps
        var snapshot = Base.snapshot(tuning: drawn, look: .start)
        let keep = LookKeep(
            verdict: .kept, genes: try #require(audition.onScreen), snapshot: snapshot,
            middle: middle)
        let folder = try keeps.save(keep, png: Data([1]))
        let read = try LookKeep.decoded(
            Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.keepName)))
        let kept = try #require(read.middle)
        #expect(kept.parents.map(\.keep) == ["a", "b"])
        #expect(
            try kept.parents.map { try LookGenes(text: $0.genes) } == [
                Self.parents.a, Self.parents.b,
            ])
        #expect(kept.share == audition.shownShare && kept.kind == .mingle)

        snapshot.taken = snapshot.taken.addingTimeInterval(60)
        let rejected = try keeps.save(
            LookKeep(verdict: .rejected, genes: Self.parents.a, snapshot: snapshot), png: Data())
        snapshot.taken = snapshot.taken.addingTimeInterval(60)
        let newest = try keeps.save(
            LookKeep(verdict: .kept, genes: Self.parents.b, snapshot: snapshot), png: Data())
        let named = try keeps.readKept(LookMiddleTests.recallable).map(\.name)
        #expect(named == [newest.lastPathComponent, folder.lastPathComponent])
        #expect(!named.contains(rejected.lastPathComponent))
    }

    static let recallable = 9
}
