import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

extension TuningValues {
    /// The defaults with every drop playing its own move (`DropMoves`) into a new look, none
    /// acting on the one that is there.
    static var dropMoves: TuningValues {
        var values = TuningValues()
        values[.dropActs] = 0
        // These maps are as loud all through, which would lift their parts (ADR 0555).
        values[.fierceParts] = 0
        // Nor does a collision or a snap answer the drop (ADR 0566).
        (values[.collision], values[.snap], values[.flyby]) = (0, 0, 0)
        return values
    }
}

/// What a drop does to the look on screen where it keeps it (ADR 0543).
@Suite(.largeStack) struct DropActsTests {
    /// The run of the stop at 62.5 s of `FoundDropsTests.stopping`, from 55 s to `end`.
    struct Run {
        var act: DropActs.Act?
        var formations: [Formation] = []
        var amounts: [Float] = []
        var cameras: [CameraCuts.Frame] = []
        var looks: [Int] = []
    }

    static func run(seed: UInt32, lever: Double, to end: Int = 70) -> Run {
        var base = TuningValues()
        base[.dropActs] = lever
        base[.dropVerbs] = 0
        var director = Director()
        director.startTrack(nil, seed: seed)
        let map = FoundDropsTests.stopping()
        director.useMap(map)
        var run = Run()
        for index in 55 * 60..<end * 60 {
            let seconds = Double(index) / 60
            let frame = map.frame(at: seconds)
            let features = LiveFeatures(
                bands: SIMD16(repeating: 0.7 * frame.level), level: frame.level, onsets: .zero,
                isTapped: true)
            let step = director.step(
                features: features, occupancy: nil, dt: 1 / 60, base: base, position: seconds)
            run.act = director.dropMoves.acts.act
            run.formations.append(director.looks.look.formation)
            run.amounts.append(step.dropAct.amount)
            run.cameras.append(step.camera)
            run.looks.append(director.looks.changes)
        }
        return run
    }

    @Test func aKeptDropActsOnTheLookAndTheCameraEases() throws {
        let seed = try #require(
            (1...20 as ClosedRange<UInt32>).first {
                Self.run(seed: $0, lever: 1, to: 63).act != nil
            })
        let run = Self.run(seed: seed, lever: 1)
        let start = try #require(run.amounts.firstIndex { $0 > 0 })
        #expect(abs(55 + Double(start) / 60 - 62.5) < 0.6)
        #expect(run.amounts.max()! > 0.5)
        #expect(run.amounts.last == 0)
        // The look is the one before the drop for its bars after it.
        #expect(Set(run.looks[(start - 1)..<(start + 5 * 60)]).count == 1)
        // No value of the camera's jumps (rule 4).
        for (a, b) in zip(run.cameras, run.cameras.dropFirst()) where !b.cut {
            #expect(abs(b.push - a.push) < 0.05 && abs(b.elevation - a.elevation) < 0.1)
        }
        let off = Self.run(seed: seed, lever: 0)
        #expect(off.act == nil && off.amounts.allSatisfy { $0 == 0 })
        #expect(Set(off.looks[(start - 1)..<(start + 5 * 60)]).count > 1)
    }

    @Test func noActComesTwiceRunningAndTheTracksDiffer() {
        let events = FoundDropsTests.plan(FoundDropsTests.swelling).events
        var firsts: [[String]] = []
        for seed in 1...12 as ClosedRange<UInt32> {
            var acts = DropActs()
            var seen: [(DropActs.Act, DropActs.View)] = []
            for event in events {
                var random = DropActs.stream(event, seed: seed)
                guard DropActs.keeps(event, draw: random.next(), lever: 1) else { continue }
                _ = acts.start(
                    event, DropActs.Moment(size: event.size, spread: 0.5, calm: 0), at: 0,
                    seed: seed, random: &random)
                seen.append((acts.act!, acts.view!))
            }
            #expect(acts.count == seen.count)
            for (a, b) in zip(seen, seen.dropFirst()) {
                #expect(a.0 != b.0 && (a.1 != b.1 || b.1 == .none))
            }
            firsts.append(seen.map { "\($0.0) \($0.1)" })
        }
        // Most swells keep the look, and no two tracks answer them the same way.
        #expect(firsts.reduce(0) { $0 + $1.count } > 80)
        #expect(Set(firsts).count == firsts.count)
        #expect(!DropActs.keeps(events[0], draw: 0, lever: 0))
    }
}
