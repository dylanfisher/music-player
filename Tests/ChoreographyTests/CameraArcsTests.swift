import Testing
import simd

@testable import Choreography

/// Chained arcs round the subject (`CameraArcs`, ADR 0633), on the micro-cuts' hard music.
@Suite(.largeStack) struct CameraArcsTests {
    @Test func aChainsJoinsKeepTheSpeedUnderTheCeiling() {
        var chains: Set<[Int]> = []
        for seed: UInt32 in 1...3 {
            let frames = MicroCutsTests.run(seed: seed, lever: 0, arcs: 1)
            var (joins, sizes) = (0, [Int]())
            for index in 2..<frames.count {
                let (before, now) = (frames[index - 1], frames[index])
                if let ended = now.arcs.ended { sizes.append(ended.arcs) }
                guard let last = before.arcs.arc, let arc = now.arcs.arc, !now.frame.cut else {
                    continue
                }
                let speed = MicroCutsTests.turned(before, now) / MicroCutsTests.dt
                #expect(speed <= CameraArcs.ceiling + 0.01)
                if arc.turn != last.turn {
                    joins += 1
                    #expect(arc.settles || simd_distance(arc.from, last.to) < 1e-5)
                }
                guard frames[index - 2].arcs.isOn, !before.frame.cut else { continue }
                let was = MicroCutsTests.turned(frames[index - 2], before) / MicroCutsTests.dt
                #expect(abs(speed - was) < 0.2, "\(was) to \(speed) at \(index)")
            }
            #expect(joins > 5, "\(joins)")
            chains.insert(sizes)
        }
        #expect(chains.count == 3)
    }

    /// While a chain runs no other move of the camera starts, but for a cut, which ends it, and a small
    /// cut never comes in one.
    @Test func onlyOneMovesTheCamera() {
        for seed: UInt32 in 1...3 {
            let frames = MicroCutsTests.run(seed: seed, arcs: 1)
            #expect(frames.contains { $0.arcs.isOn })
            for (before, now) in zip(frames, frames.dropFirst()) where before.arcs.isOn {
                if now.frame.cut {
                    #expect(now.laid.frame.isLevel)
                } else {
                    #expect(now.tween == nil && now.activeSequence == nil && !now.rare.holds)
                    #expect(!now.arcs.isOn || !now.laid.goesHome)
                    #expect(!now.micro.began)
                }
            }
        }
    }

    /// A drop that gathers, and a burst, bring a chain to rest within a beat and start none.
    @Test func noChainRunsThroughADrop() {
        let frames = MicroCutsTests.run(seed: 2, arcs: 1) { index, moment in
            let beats = Float(index) * MicroCutsTests.dt / MicroCutsTests.beat
            if beats.truncatingRemainder(dividingBy: 32) >= 24 { moment.preparation = 0.5 }
        }
        #expect(frames.contains { $0.arcs.isOn })
        for (index, cuts) in frames.enumerated() {
            let beats = Float(index) * MicroCutsTests.dt / MicroCutsTests.beat
            if beats.truncatingRemainder(dividingBy: 32) >= 25.5 { #expect(!cuts.arcs.isOn) }
        }
    }

    @Test func calmMusicAndTheLeverAtZeroGetNone() {
        for seed: UInt32 in 1...3 {
            let calm = MicroCutsTests.run(seed: seed, arcs: 1, hardness: 0.1, calm: 0.9)
            #expect(calm.allSatisfy { !$0.arcs.isOn && $0.laid.frame.isLevel })
            let off = MicroCutsTests.run(seed: seed, lever: 0)
            #expect(off.allSatisfy { !$0.arcs.isOn && $0.laid.frame.isLevel })
        }
    }

    /// What is laid over the way goes home smoothly, from the speed it had.
    @Test func aMoveTakesTheTurnHomeInOneMotion() {
        var laid = CameraLaid()
        laid.move(by: SIMD2(1.2, -0.8), near: 0.9)
        laid.home(at: SIMD2(0.9, 0))
        var (last, was) = (laid.frame.turn, Float(0.9))
        for _ in 0..<900 {
            laid.step(dt: MicroCutsTests.dt)
            let step = last.inverse * laid.frame.turn
            let speed = 2 * asin(min(simd_length(step.imag), 1)) / MicroCutsTests.dt
            #expect(abs(speed - was) < 0.15)
            (last, was) = (laid.frame.turn, speed)
        }
        #expect(laid.frame.isLevel && !laid.goesHome)
    }
}
