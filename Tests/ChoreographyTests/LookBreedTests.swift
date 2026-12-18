import Foundation
import Testing

@testable import Choreography

/// Breeding in the audition (item 26, slice 3): H's child of A and B, its seed, a keep of it,
/// and the labels.
@Suite struct LookBreedTests {
    typealias Base = LookAuditionTests
    typealias Middle = LookMiddleTests

    /// Each gene of a child is A's or B's but the few the minor roll on top moved, never an
    /// axis; and both parents give some. Fails if a gene is mixed, or the roll is left out.
    @Test func everyGeneIsAParentsButTheRolled() {
        let (a, b) = Middle.parents
        for seed: UInt32 in 0..<20 {
            let child = LookAudition.bred(a, b, seed: seed, step: 0.15)
            let neither = Tune.genes.filter { child[$0] != a[$0] && child[$0] != b[$0] }
            #expect(neither.count <= LookAudition.rollGenes, "\(seed): \(neither)")
            #expect(!neither.isEmpty, "\(seed)")
            #expect(neither.allSatisfy { !Tune.lookAxes.contains($0) })
            #expect(Tune.genes.contains { child[$0] == a[$0] && a[$0] != b[$0] })
            #expect(Tune.genes.contains { child[$0] == b[$0] && a[$0] != b[$0] })
        }
    }

    /// The same play's seed gives the same children of the same parents, H after H, each one
    /// new; another seed others. Fails if a child's seed is drawn from the system.
    @Test func oneSeedGivesOneChildSequence() {
        func children(_ seed: UInt32) -> [LookGenes] {
            var audition = LookAudition()
            let (a, b) = Middle.parents
            for (genes, name) in [(a, "a"), (b, "b")] {
                _ = audition.press(
                    Middle.recalled(genes, name), base: Base.moved, look: .start, seed: seed)
            }
            return (0..<3).map { _ in
                _ = audition.press(.breed, base: Base.moved, look: .start, seed: seed)
                return audition.onScreen!
            }
        }
        let first = children(1)
        #expect(first == children(1))
        #expect(Set(first.map(\.text)).count == 3)
        #expect(first != children(2))
    }

    /// A keep of a bred look, written and read back, gives its parents and its seed, from which
    /// the child is bred again exactly; Left leaves the child and Right comes back to it.
    /// Fails if the keep drops the parents or the seed.
    @Test func aKeepOfABredLookGivesItsParentsAndSeed() throws {
        var audition = Middle.filled()
        Middle.press(&audition, .breed)
        let child = try #require(audition.onScreen)
        let drawn = Base.run(&audition, Base.moved, frames: Base.easeFrames + 1).last!
        let keep = LookKeep(
            verdict: .kept, genes: child, snapshot: Base.snapshot(tuning: drawn, look: .start),
            middle: audition.keptMiddle, bred: audition.keptBred)
        let read = try LookKeep.decoded(keep.encoded())
        let bred = try #require(read.bred)
        #expect(read.middle == nil)
        #expect(bred.parents.map(\.keep) == ["a", "b"])
        let parents = try bred.parents.map { try LookGenes(text: $0.genes) }
        #expect(parents == [Middle.parents.a, Middle.parents.b])
        let again = LookAudition.bred(
            parents[0], parents[1], seed: bred.seed, step: Base.moved[.rollStep])
        #expect(try read.look() == again)
        Middle.press(&audition, .back)
        #expect(audition.keptBred == nil)
        Middle.press(&audition, .forward)
        #expect(audition.keptBred == bred)
    }

    /// The labels: a child names its roll and parents under its scene; H without two looks
    /// says why, with the slots while the mode is on; a scroll's middle line follows the share
    /// on screen. Fails if a label is left as the key before it.
    @Test func theLabelsSayWhatHAndAScrollDid() {
        var audition = LookAudition()
        Middle.press(&audition, .breed)
        #expect(audition.caption?.lines == ["no breed: 1 to 9 recall kept looks into A and B"])
        let (a, b) = Middle.parents
        _ = audition.press(
            .recall(.init(keep: "a", genes: a, label: "1", title: "Alphawave 7:24")),
            base: Base.moved, look: .start, seed: 1)
        Middle.press(&audition, .breed)
        #expect(
            audition.caption?.lines == [
                "no breed: 1 to 9 recall kept looks into A and B", "A Alphawave 7:24 · B empty",
            ])
        _ = audition.press(
            .recall(.init(keep: "b", genes: b, label: "2", title: "Resist 1:32")),
            base: Base.moved, look: .start, seed: 1)
        _ = Base.run(&audition, Base.moved, frames: Base.easeFrames + 1)
        Middle.press(&audition, .scroll(-0.4))
        _ = Base.run(&audition, Base.moved, frames: 6)
        let shown = LookCaption.percent(audition.shownShare)
        #expect(shown < 100 && shown > 60)
        #expect(
            audition.caption?.lines[1] == "A Alphawave 7:24 ↔ B Resist 1:32 · \(shown)% · blend")
        Middle.press(&audition, .breed)
        let child = audition.onScreen!
        #expect(
            audition.caption?.lines == [
                LookCaption.scene(child.look), "roll 1 · bred: A Alphawave 7:24 × B Resist 1:32",
            ])
    }
}
