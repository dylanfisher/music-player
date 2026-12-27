import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A hit's strikes without the code of the hits idle in them (ADR 0613).
@Suite(.serialized, .largeStack) struct LeanStrikeTests {
    /// Fails if a hit that is on, now or at the part's last turn, is taken for idle, which would
    /// leave its push out.
    @Test func aHitThatRunsKeepsItsCode() throws {
        let made = try HalfSteerTests.flock()
        try HalfSteerTests.step(made, 0..<1)
        var still = try #require(made.lastStep)
        (still.snare, still.hat, still.release) = (.zero, .zero, .zero)
        (still.swim.x, still.breath.z, still.breath.w) = (0, 0, 0)
        let changes: [(StrikeIdle, (inout FlockUniforms) -> Void)] = [
            (.snare, { $0.snare.x = -1 }), (.snare, { $0.snare.y = 0.1 }),
            (.snare, { $0.snare.z = 0.1 }), (.hat, { $0.hat.z = 0.1 }),
            (.release, { $0.release.x = 0.1 }), (.release, { $0.release.z = 0.1 }),
            (.swimmers, { $0.swim.x = 0.1 }), (.lumps, { $0.breath.z = -0.1 }),
            (.lumps, { $0.breath.w = 0.1 }),
        ]
        let noShocks = [Shock](repeating: .none, count: FlockEvents.shockCount)
        let noComets = [Comet](repeating: .none, count: FlockEvents.cometCount)
        func idle(
            _ u: FlockUniforms, was: FlockUniforms, shocks: [Shock]? = nil,
            comets: [Comet]? = nil, cometsWas: [Comet] = [], holds: Bool = false
        ) -> StrikeIdle {
            StrikeIdle(
                HalfSteer.Strike(u: u, was: was, comets: cometsWas), shocks: shocks ?? noShocks,
                comets: comets ?? noComets, holds: holds)
        }
        let all = StrikeIdle(StrikeIdle.groups)
        #expect(idle(still, was: still) == all)
        for (group, change) in changes {
            var struck = still
            change(&struck)
            #expect(idle(struck, was: still) == all.subtracting(group))
            #expect(idle(still, was: struck) == all.subtracting(group))
        }
        #expect(idle(still, was: still, holds: true) == all.subtracting(.held))
        var (shocks, comets) = (noShocks, noComets)
        shocks[1].shape = SIMD4(1, 0.1, 0.5, 0)
        comets[1].shape.y = 0.5
        #expect(idle(still, was: still, shocks: shocks) == all.subtracting(.shocks))
        #expect(idle(still, was: still, comets: comets) == all.subtracting(.comets))
        #expect(idle(still, was: still, cometsWas: comets) == all.subtracting(.comets))
        // A kick's wave, which the wave's own code takes.
        shocks[1].shape.w = 1
        #expect(idle(still, was: still, shocks: shocks) == all)
    }

    /// One flock and another handed its particles, then one struck step, with every hit's code in
    /// the kernel and without the idle ones': alike to the rounding, but for the few particles
    /// where the flocks' own density grids part. Fails if the lean kernel gives the third of the
    /// flock it strikes another push or light than the whole one.
    @Test(arguments: [false, true]) func aLeanStrikeGivesTheSame(
        withAnotherHit: Bool
    ) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        for flock in made {
            flock.halfSteer.strikesWhole = true
            // What each particle hears is handed on by lot (ADR 0640).
            flock.tuning[.listeningAreas] = 0
        }
        var frame = 240
        for flock in made { try HalfSteerTests.step(flock, 0..<frame) }
        // The next struck step of a kick, and one with at least a hit more in it.
        while frame < 1200 {
            let struck = made[0].halfSteer.struck
            let idle = struck.map {
                StrikeIdle($0, shocks: made[0].shocks, comets: made[0].comets, holds: false)
            }
            let kickAlone: StrikeIdle = [.snare, .hat, .shocks, .comets, .release]
            // The step after one that hands on fills the density grid (ADR 0646), of the particles
            // handed over in both flocks.
            if let first = idle.first, made[0].swarmGrid.handingTurns.isHanding,
                !withAnotherHit || !first.isSuperset(of: kickAlone)
            {
                break
            }
            for flock in made { try HalfSteerTests.step(flock, frame..<(frame + 1)) }
            frame += 1
        }
        try #require(frame < 1200)
        let commands = try #require(made[0].makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        for buffer in [\FlockRenderer.positions, \.velocities, \.previous, \.lights, \.identities] {
            let (from, to) = (made[0][keyPath: buffer], made[1][keyPath: buffer])
            blit.copy(from: from, sourceOffset: 0, to: to, destinationOffset: 0, size: from.length)
        }
        blit.endEncoding()
        commands.commit()
        await commands.completed()
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        made[1].halfSteer.strikesWhole = false
        for flock in made { try HalfSteerTests.step(flock, frame..<(frame + 1)) }
        try #require(!made[1].halfSteer.struck.isEmpty)
        func apart(_ values: (FlockRenderer) throws -> [SIMD4<Float>]) throws -> Float {
            let gaps = zip(try values(made[0]), try values(made[1])).map { simd_length($0 - $1) }
            return gaps.sorted()[gaps.count * 9 / 10]
        }
        let velocities = try apart { try $0.readVelocities() }
        let positions = try apart { try $0.readPositions() }
        let lights = try apart { try $0.readLights().map { SIMD4<Float>($0) } }
        print("a lean strike: velocities \(velocities), positions \(positions), lights \(lights)")
        #expect(velocities <= AfterSteerTests.sharing.speed)
        #expect(positions <= AfterSteerTests.sharing.place)
        #expect(lights <= 1e-3)
    }
}
