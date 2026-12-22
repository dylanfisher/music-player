import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The changes coming closer together while a dense break builds and apart again after its top
/// (plan entry 4d, ADR 0501's amendment), on `BreakIntensityTests`' breaks. No hit times them.
@Suite(.largeStack) struct BreakPaceTests {
    /// A plain beat with a break in bars 16 to 23: fuller each bar to its top at bar 20, four
    /// bars at it, then the plain beat again.
    static func breakdown(_ bar: Int) -> BreakIntensityTests.Bar {
        let snares = [[4, 12], [4, 10, 12], [4, 10, 12, 14], [4, 7, 10, 12, 14]]
        switch bar {
        case 16..<20: return .init(kicks: [0, 8], snares: Set(snares[bar - 16]))
        case 20..<24: return BreakIntensityTests.dense(bar)
        default: return BreakIntensityTests.sparse(bar)
        }
    }

    /// The beats, counted from the first, that a run's camera jumped and its look changed on,
    /// at Break Intensity `lever` over `bars` for 76 s; none may fall off the clock's beat.
    static func changes(
        _ bars: (Int) -> BreakIntensityTests.Bar, lever: Double, level: (Double) -> Float
    ) -> (cuts: [Int], looks: [Int], cameras: [CameraCuts.Frame]) {
        var base = TuningValues()
        base[.breakIntensity] = lever
        var director = Director(seed: 2)
        var (cuts, looks, cameras) = ([Int](), [Int](), [CameraCuts.Frame]())
        var look = director.looks.look
        for index in 0..<(76 * 60) {
            let time = Double(index) / 60
            var features = BreakIntensityTests.breakbeat(time, bars)
            features.level *= level(time)
            let direction = director.step(
                features: features, occupancy: nil, dt: BreakIntensityTests.dt, base: base)
            cameras.append(direction.camera)
            let beats = Float(director.clock.beats) + director.clock.phase
            if direction.camera.cut {
                cuts.append(Int(beats.rounded()))
                // The frame that holds the beat, on either side of it.
                #expect(abs(beats - beats.rounded()) < 0.07, "a jump off the beat at \(time)")
            }
            if director.looks.look != look {
                look = director.looks.look
                looks.append(director.clock.beats)
            }
        }
        return (cuts, looks, cameras)
    }

    /// Through the director: no jump before the break, one on every beat at its top and no
    /// closer, and each gap after the top at least the one before it, until they stop; the
    /// look's changes come on the bar line, closer than before the break. Fails if the pace
    /// isn't read, or if it lets go in one step.
    @Test func theChangesTightenToTheTopAndSpreadOutAfterIt() {
        let run = Self.changes(Self.breakdown, lever: 1) { _ in 1 }
        let during = run.cuts.filter { $0 >= 64 }
        #expect(run.cuts.allSatisfy { $0 >= 80 && $0 < 112 }, "\(run.cuts)")
        let gaps = zip(during, during.dropFirst()).map { $1 - $0 }
        #expect(gaps.min() == 1, "\(gaps)")
        let after = gaps[(gaps.lastIndex(of: 1) ?? 0)...]
        #expect(after.count >= 3 && after.max()! >= 4, "\(gaps)")
        #expect(zip(after, after.dropFirst()).allSatisfy { $0 <= $1 }, "\(gaps)")
        let looks = run.looks.filter { (80..<104).contains($0) }
        #expect(looks.count >= 3 && looks.allSatisfy { $0 % 4 == 0 }, "\(run.looks)")
        #expect(run.looks.filter { (40..<64).contains($0) }.count < looks.count, "\(run.looks)")
    }

    /// A build in the level alone, over a plain beat, moves the camera as it does with Break
    /// Intensity at 0, frame for frame: the calm build keeps its calm camera.
    @Test func aCalmBuildIsUnchanged() {
        let build = { (time: Double) in Float(0.5 + 0.5 * min(time / 60, 1)) }
        let on = Self.changes(BreakIntensityTests.sparse, lever: 1, level: build)
        let off = Self.changes(BreakIntensityTests.sparse, lever: 0, level: build)
        #expect(on.cameras == off.cameras && on.looks == off.looks)
    }

    /// The jumps of a break at its top while the flock gathers: on every beat where it gathers
    /// for the break's own top, none for another planned event (rule 8).
    @Test func aBreakLeadsToItsOwnTopAlone() {
        func jumps(nearTop: Bool) -> Int {
            var cuts = CameraCuts(seed: 3)
            return (0..<(32 * CameraTierTests.framesPerBeat)).count { index in
                var moment = CameraTierTests.moment(
                    index, hardness: 0.9, calm: 0.1, sectionBeats: 64, formation: .torus)
                (moment.breakStep, moment.preparation) = (3, 0.3)
                moment.nearBreakTop = nearTop
                return cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1).cut
            }
        }
        #expect(jumps(nearTop: true) == 32 && jumps(nearTop: false) == 0)
    }
}
