import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What hits leave in the flock (ADR 0551): marks that heal at their own pace, now and then and by
/// chance, and never so many that they pile up.
@Suite(.largeStack) struct ShapeMemoryTests {
    /// The frames and what was said over `seconds` with a hit of `size` each `gap`.
    static func run(size: Float, gap: Double, seconds: Double, seed: UInt32) -> (
        frames: [ShapeMemoryFrame], said: [String]
    ) {
        var memory = ShapeMemory()
        memory.startTrack(seed: seed)
        var (frames, said): ([ShapeMemoryFrame], [String]) = ([], [])
        for index in 0..<Int(seconds * 30) {
            let isHit = size > 0 && index % Int(gap * 30) == 0
            said +=
                memory.step(
                    ShapeMemory.Hit(size: isHit ? size : 0), formation: .sphere, open: 1, spin: 0,
                    calm: 0.1, dt: 1 / 30
                ).map { [$0] } ?? []
            frames.append(memory.frame)
        }
        return (frames, said)
    }

    @Test func hitsLeaveMarksThatHeal() {
        var (left, hits) = (0, 0)
        for seed in UInt32(1)...8 {
            let (frames, said) = Self.run(size: 0.8, gap: 13.6, seconds: 600, seed: seed)
            left += said.count
            hits += 45
            // Something is there for a good part of the time and nothing for some.
            let marked = frames.filter { $0.amount > 0.1 }.count
            print("memory \(seed): marked \(100 * marked / frames.count)%, \(said.count) of 45")
            #expect(marked > frames.count / 5)
            #expect(frames[300...].contains { $0.amount < 0.02 })
            // A mark only grows on a hit: between two it heals.
            #expect(Self.run(size: 0, gap: 1, seconds: 5, seed: seed).said.isEmpty)
        }
        // Some hits leave nothing.
        #expect(left > hits / 4 && left < hits * 3 / 4)
    }

    /// Under a kick each half second, whole ones and drops alike, what is there stays bounded.
    @Test func manyHitsDontPileUp() {
        for (size, gap) in [(Float(0.2), 0.5), (1, 0.5), (1, 4)] {
            let frames = Self.run(size: size, gap: gap, seconds: 300, seed: 4).frames
            let sums = frames.map { $0.marks.reduce(0) { $0 + $1.depth } }
            let mean = sums.reduce(0, +) / Float(sums.count)
            print("memory, hits of \(size) each \(gap): mean \(mean), most \(sums.max()!)")
            #expect(mean < 1.5)
            #expect(sums.max()! < 2.8)
        }
    }

    /// The director gives the marks over a track of swells, and none at Shape Memory 0.
    @Test func theDirectorRemembersOnlyWithTheLever() {
        for lever in [0.0, 1] {
            var director = Director()
            director.startTrack(nil, seed: 5)
            director.useMap(SongCycleTests.repeating)
            var base = TuningValues()
            base[.shapeMemory] = lever
            var marked = false
            for index in 0..<(200 * 15) {
                let at = Double(index) / 15
                let frame = SongCycleTests.repeating.frame(at: at)
                let direction = director.step(
                    features: LiveFeatures(
                        bands: SIMD16(repeating: 0.7 * frame.level), level: frame.level,
                        onsets: .zero, isTapped: true),
                    occupancy: nil, dt: 1 / 15, base: base, position: at)
                marked = marked || direction.shapeMemory != ShapeMemoryFrame()
            }
            #expect(marked == (lever > 0))
        }
    }
}
