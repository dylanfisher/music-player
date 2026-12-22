import Foundation
import Testing

@testable import Choreography

/// The build's order held by some hard looks outside a build (plan entry 4q, leaning 6, ADR
/// 0502's amendment).
@Suite(.largeStack) struct LookOrderTests {
    static let dt: Float = 1 / 60

    /// Over 300 seeds of ten looks each, about 15% of the hard looks hold the order and none
    /// of the others do; the share eases, and is gone two looks on.
    @Test func aboutOneHardLookInSevenHoldsTheOrder() {
        var (held, others, steepest) = (0, 0, Float(0))
        for seed in UInt32(1)...300 {
            var order = LookOrder()
            for look in 1...10 {
                let hard = look % 2 == 0
                var last = order.share
                for _ in 0..<160 {
                    order.step(changes: look, seed: seed, leans: hard, beat: 0.5, dt: 0.1)
                    steepest = max(steepest, abs(order.share - last))
                    last = order.share
                }
                guard order.share > 0.9 else { continue }
                if hard { held += 1 } else { others += 1 }
            }
        }
        let share = Float(held) / 1500
        #expect(abs(share - LookOrder.chance) < 0.03 && others == 0, "\(share) \(others)")
        #expect(steepest < 0.03, "\(steepest)")
    }

    /// Through the director, hard music on a hard form: a seed that draws it takes the swarm to
    /// a build's noise and alignment with no build, a little each frame, and with Praised
    /// Leanings off the same seed doesn't.
    @Test func aHardLookOrdersTheFlockWithNoBuild() throws {
        func run(_ seed: UInt32, seconds: Int, praised: Bool = true) -> [SwarmPhysics.Frame] {
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: .columns)!)
            base[.praisedLeanings] = praised ? 1 : 0
            var director = Director(seed: seed)
            return (0..<(seconds * 60)).map { index in
                director.step(
                    features: DirectorTests.hard(Double(index) / 60), occupancy: nil, dt: Self.dt,
                    base: base
                ).swarm
            }
        }
        let seed = try #require(
            (UInt32(1)...40).first { run($0, seconds: 8).last!.alignment > 2 }, "no seed drew it")
        let ordered = run(seed, seconds: 14)
        #expect(ordered.map(\.alignment).max()! > 4 && ordered.map(\.noise).min()! < 0.5)
        #expect(ordered.allSatisfy { $0.mood == .main })
        let steps = zip(ordered, ordered.dropFirst()).map { abs($1.alignment - $0.alignment) }
        #expect(steps.max()! < 0.05, "\(steps.max()!)")
        #expect(run(seed, seconds: 14, praised: false).allSatisfy { $0.alignment < 1.2 })
    }
}
