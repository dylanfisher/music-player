import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The cells look (ADR 0275): its conditions stay in their ranges, ease at their pace, spread
/// wide over showings, reach the frame the director gives the renderer, and weigh more in a
/// calm part or a breakdown.
@Suite(.largeStack) struct CellsLookTests {
    static let fps: Float = 60

    /// Over 200 s of each of 20 showings, every value stays in its range and moves at most
    /// `pace` of its range a second, and the look comes in at most `pace` a second.
    @Test func theValuesStayInTheirRangesAndEaseAtTheirPace() {
        let span = CellsLook.high - CellsLook.low
        let dt = 1 / Self.fps
        for seed in UInt32(1)...20 {
            var random = SeededRandom(seed: seed)
            var cells = CellsLook()
            var moved = SIMD8<Float>.zero
            for step in 0..<Int(200 * Self.fps) {
                // A new showing every 50 s, easing from the last.
                if step % Int(50 * Self.fps) == 0 { cells.draw(&random, jump: false) }
                let presence = cells.presence
                let before = cells.shown
                cells.step(dt: dt, toward: 1)
                var change = SIMD8<Float>.zero
                for index in 0..<8 { change[index] = abs(cells.shown[index] - before[index]) }
                moved = pointwiseMax(moved, change)
                #expect(cells.presence - presence <= CellsLook.pace * dt * 1.0001)
                for value in CellsLook.Value.allCases {
                    let index = value.rawValue
                    #expect(
                        cells.shown[index] >= CellsLook.low[index] - 1e-5
                            && cells.shown[index] <= CellsLook.high[index] + 1e-5,
                        "seed \(seed): \(value) at \(cells.shown[index])")
                    #expect(
                        change[index] <= CellsLook.pace * span[index] * dt * 1.0001 + 1e-6,
                        "seed \(seed): \(value) moved \(change[index]) in a step")
                }
            }
            #expect(cells.presence == 1)
            // It moves at all: a showing's wander isn't a constant.
            #expect(moved[CellsLook.Value.settle.rawValue] > 0, "seed \(seed) never moved")
        }
    }

    /// Over 40 showings the values reach both ends of their ranges: few large cells and many
    /// small, streaming and barely forming.
    @Test func showingsSpreadOverTheRanges() {
        var random = SeededRandom(seed: 7)
        var seen: [SIMD8<Float>] = []
        for _ in 0..<40 {
            var cells = CellsLook()
            cells.draw(&random, jump: true)
            seen.append(cells.shown)
        }
        for value in CellsLook.Value.allCases {
            let index = value.rawValue
            let low = CellsLook.low[index]
            let quarter = 0.25 * (CellsLook.high[index] - low)
            let values = seen.map { $0[index] }
            #expect(values.min()! < low + quarter, "\(value): lowest \(values.min()!)")
            #expect(
                values.max()! > CellsLook.high[index] - quarter,
                "\(value): highest \(values.max()!)")
        }
    }

    /// With the panel's formation fixed to cells, once its ease is done the frame carries the
    /// look's noise, alignment and escaping cells in place of the part's, and its settling
    /// density, and no Density Drag; with shells, the part's own and the drag.
    @Test func aCellsLookSetsTheSwarmsConditions() {
        func run(_ formation: Formation) -> (Direction, Director) {
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            var director = Director(seed: 3)
            var shaping = AudioShaping()
            var direction: Direction?
            for index in 0..<Int(40 * DirectorTests.fps) {
                let time = Double(index) / DirectorTests.fps
                let features = shaping.features(
                    live: DirectorTests.ambient(time), mode: .live, smoothingSeconds: 0.3,
                    dt: 1 / DirectorTests.fps)
                direction = director.step(
                    features: features, occupancy: nil, dt: Float(1 / DirectorTests.fps),
                    base: base)
            }
            return (direction!, director)
        }
        let (cells, director) = run(.cells)
        let (shells, _) = run(.shells)
        #expect(director.looks.shape.cells == 1)
        let look = director.looks.cells
        #expect(abs(cells.swarm.noise - look[.jitter]) < 1e-4)
        #expect(abs(cells.swarm.alignment - look[.alignment]) < 1e-4)
        #expect(abs(cells.swarm.cells - look[.escape]) < 1e-4)
        #expect(cells.swarm.noise != shells.swarm.noise)
        #expect(cells.swarmJitter < shells.swarmJitter, "cells \(cells.swarmJitter)")
        #expect(cells.cellEscape > shells.cellEscape, "cells \(cells.cellEscape)")
        #expect(cells.value(of: .densityDrag) == 0 && shells.value(of: .densityDrag)! > 0)
    }

    /// Picked in the panel partway through a track, the cells look draws its showing on the
    /// step that brings it in, as a pick of the director's does, so each track's seed gives a
    /// showing of its own at once; without the draw every seed's showing was the ranges'
    /// middle until the next pick.
    @Test func cellsPickedInThePanelDrawTheirShowingAtOnce() {
        var shown: [SIMD8<Float>] = []
        for seed in UInt32(1)...6 {
            var director = Director(seed: seed)
            director.startTrack(nil, seed: seed)
            var shaping = AudioShaping()
            var base = TuningValues()
            var steps = 0
            while director.looks.look.formation != .cells || steps < Int(5 * DirectorTests.fps) {
                if steps == Int(5 * DirectorTests.fps) {
                    // The director's own pick of the cells would have drawn already.
                    guard director.looks.look.formation != .cells else { break }
                    base[.formation] = Double(Formation.allCases.firstIndex(of: .cells)!)
                }
                let features = shaping.features(
                    live: DirectorTests.ambient(Double(steps) / DirectorTests.fps), mode: .live,
                    smoothingSeconds: 0.3, dt: 1 / DirectorTests.fps)
                _ = director.step(
                    features: features, occupancy: nil, dt: Float(1 / DirectorTests.fps),
                    base: base)
                steps += 1
            }
            if steps > Int(5 * DirectorTests.fps) { shown.append(director.looks.cells.shown) }
        }
        #expect(shown.count >= 4, "\(shown.count) seeds didn't start on the cells")
        #expect(Set(shown.map { "\($0)" }).count == shown.count, "\(shown)")
    }

    /// Picked from a section's change, the cells look comes about three times as often in a
    /// breakdown or a calm part as in a main part.
    @Test func calmAndBreakdownPartsPickTheCellsMoreOften() {
        func picks(_ mood: SwarmPhysics.Mood) -> Int {
            var random = SeededRandom(seed: 11)
            var count = 0
            for _ in 0..<3000 {
                var looks = LookDirector()
                looks.mood = mood
                let look = looks.change(
                    .section, traits: .neutral, fixed: nil, over: 1, random: &random)
                if look.formation == .cells { count += 1 }
            }
            return count
        }
        let main = picks(.main)
        #expect(main > 0)
        #expect(picks(.breakdown) > 2 * main, "main \(main)")
        #expect(picks(.calm) > 2 * main, "main \(main)")
    }
}
