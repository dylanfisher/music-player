import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// The shocks, bursts, comets and spread (ADR 0246): their bookkeeping on the CPU, and what
/// they do to the flock on this Mac's GPU, each against the same run without them, which
/// repeats exactly.
@Suite struct FlockEventsTests {
    static let quiet = LiveFeatures.untapped
    static let step: Float = 1.0 / 60
    /// Enough particles that a cell inside the sphere holds about two on average, so the
    /// occupancy means something.
    static let fieldParticles = 65536

    private func renderer(particles: Int = 16384, _ tuning: TuningValues = TuningValues())
        throws -> FlockRenderer
    {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning = tuning
        // What these tests check is the panel's values at work, with nothing moving them.
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        return made
    }

    /// Steps `renderer` `count` frames with no audio, calling `before` first.
    private func step(
        _ renderer: FlockRenderer, _ count: Int, before: (FlockRenderer) -> Void = { _ in }
    ) throws {
        let commands = try #require(renderer.makeCommandBuffer())
        before(renderer)
        for _ in 0..<count {
            renderer.encodeStep(features: Self.quiet, dt: Self.step, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
    }

    private func positions(_ renderer: FlockRenderer) throws -> [SIMD3<Float>] {
        try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
    }

    private func mean(_ values: [Float]) -> Float {
        values.reduce(0, +) / Float(max(values.count, 1))
    }

    // MARK: On the CPU

    @Test func aShockWidensAtItsSpeedAndEndsAtItsReach() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startShock(at: SIMD3(0.1, 0, 0), size: 1)
        events.advance(dt: 0.25, tuning: tuning)
        let shock = events.shapes.shocks[0]
        #expect(abs(shock.center.w - 0.25 * tuning.float(.shockSpeed)) < 1e-5)
        #expect(shock.center.x == 0.1)
        #expect(shock.shape.x > 0 && shock.shape.z > 0 && shock.shape.z < 1)
        let life = tuning.float(.shockReach) / tuning.float(.shockSpeed)
        events.advance(dt: life, tuning: tuning)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
    }

    @Test func aFullArrayReplacesTheShockWithLeastLeft() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        for index in 0..<FlockEvents.shockCount {
            events.startShock(at: SIMD3(Float(index), 0, 0), size: index == 2 ? 0.2 : 1)
        }
        events.startShock(at: SIMD3(9, 0, 0), size: 1)
        let centers = events.shapes.shocks.map(\.center.x)
        #expect(centers.contains(9))
        #expect(!centers.contains(2))
        #expect(centers.count == FlockEvents.shockCount)
    }

    /// Each rise of an onset starts a shock at each of its orbs, the mid and high ones weaker;
    /// a falling onset, or one that rose during a step of zero, starts none.
    @Test func anOnsetRiseStartsAShockAtItsOrbs() {
        let tuning = TuningValues()
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        var events = FlockEvents()
        events.advance(dt: Self.step, tuning: tuning)
        events.follow(onsets: .zero, isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        var started = events.shapes.shocks.filter { $0 != .none }
        #expect(started.count == 1)
        #expect(started.first?.center.x == orbs.orbs[0].center.x)
        events.follow(onsets: SIMD3(0.4, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(0.4, 1, 0), isTapped: true, orbs: orbs, dt: 0)
        #expect(events.shapes.shocks.filter { $0 != .none }.count == 1)
        events.follow(onsets: SIMD3(0.4, 1, 1), isTapped: true, orbs: orbs, dt: Self.step)
        started = events.shapes.shocks.filter { $0 != .none }
        // The high onset's orb, and nothing for the mid one, which rose while paused.
        #expect(started.count == 2)
        #expect(started[1].shape.z < started[0].shape.z)
    }

    /// The first step with something tapped only notes the onsets: a pulse still decaying from
    /// before isn't a new onset.
    @Test func theFirstTappedStepStartsNoShock() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        var events = FlockEvents()
        events.advance(dt: Self.step, tuning: TuningValues())
        events.follow(onsets: SIMD3(0.9, 0.9, 0.9), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
        events.follow(onsets: .zero, isTapped: false, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(0.9, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
    }

    /// A retrigger while the pulse is still high is the same hit.
    @Test func aRetriggerSoonAfterAnOnsetStartsNoSecondShock() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        var events = FlockEvents()
        events.advance(dt: Self.step, tuning: TuningValues())
        events.follow(onsets: .zero, isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(0.6, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.filter { $0 != .none }.count == 1)
        events.follow(onsets: SIMD3(0.1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.filter { $0 != .none }.count == 2)
    }

    @Test func theScatterEasesFromOneToZeroOverItsTime() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        #expect(events.scatter == 0)
        events.startBurst(size: 1)
        #expect(events.scatter == 1)
        let seconds = tuning.float(.burstSeconds)
        var last: Float = 1
        for _ in 0..<10 {
            events.advance(dt: seconds / 10 - 1e-4, tuning: tuning)
            #expect(events.scatter < last)
            last = events.scatter
        }
        events.advance(dt: 1e-2, tuning: tuning)
        #expect(events.scatter == 0)
    }

    /// A running event keeps the values it started with (rule 3): the director moving its
    /// values while a burst, a shock and a comet run changes none of them.
    @Test func aRunningEventKeepsTheValuesItStartedWith() {
        let start = TuningValues()
        var moved = start
        moved[.burstSeconds] = start[.burstSeconds] / 3
        moved[.shockSpeed] = start[.shockSpeed] * 2
        moved[.shockWidth] = start[.shockWidth] * 2
        moved[.shockReach] = start[.shockReach] / 2
        moved[.shockKick] = start[.shockKick] * 2
        moved[.cometSeconds] = start[.cometSeconds] / 2
        moved[.cometRadius] = start[.cometRadius] * 2
        func run(_ later: TuningValues) -> [(Float, FlockEvents.Shapes)] {
            var events = FlockEvents()
            events.advance(dt: 0, tuning: start)
            events.startBurst(size: 1)
            events.startShock(at: SIMD3(0.2, 0, 0), size: 1)
            events.startComet(size: 1)
            var out: [(Float, FlockEvents.Shapes)] = []
            for _ in 0..<90 {
                events.advance(dt: Self.step, tuning: later)
                out.append((events.scatter, events.shapes))
            }
            return out
        }
        let kept = run(start)
        let changed = run(moved)
        for (index, (a, b)) in zip(kept, changed).enumerated() {
            #expect(a.0 == b.0, "scatter at frame \(index): \(a.0) against \(b.0)")
            #expect(a.1.shocks == b.1.shocks, "shocks at frame \(index)")
            #expect(a.1.comets == b.1.comets, "comets at frame \(index)")
        }
    }

    /// A takeover's bar shake never replaces a burst already running, or starting this step.
    @Test func aShakeKeepsTheDirectorsBurst() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startBurst(size: 1)
        events.advance(dt: 0.5, tuning: tuning)
        let scatter = events.scatter
        let shocks = events.shapes.shocks
        events.startShake(size: 0.3)
        #expect(events.scatter == scatter && events.shapes.shocks == shocks)
        // Alone it shakes, and a second shake restarts the first.
        var alone = FlockEvents()
        alone.advance(dt: 0, tuning: tuning)
        alone.startShake(size: 0.3)
        #expect(alone.scatter == 0.3)
        // Once the burst's scatter has ended, a shake evicts no one else's shock; its scatter
        // still shakes the flock.
        var full = FlockEvents()
        full.advance(dt: 0, tuning: tuning)
        full.startBurst(size: 0.2)
        full.advance(dt: tuning.float(.burstSeconds) + 0.01, tuning: tuning)
        #expect(full.scatter == 0)
        for _ in 0..<FlockEvents.shockCount { full.startShock(at: .zero, size: 3) }
        full.advance(dt: 0.1, tuning: tuning)
        let held = full.shapes.shocks
        #expect(held.allSatisfy { $0 != .none }, "a shock ended before the shake")
        full.startShake(size: 0.3)
        #expect(full.shapes.shocks == held && full.scatter == 0.3)
    }

    /// A parting shock takes only free slots and other parting shocks' slots.
    @Test func aPartingShockNeverEvictsADropsShock() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        for _ in 0..<FlockEvents.shockCount { events.startShock(at: .zero, size: 0.1) }
        let before = events.shapes.shocks
        events.startPart(size: 1)
        #expect(events.shapes.shocks == before)
        var mixed = FlockEvents()
        mixed.advance(dt: 0, tuning: tuning)
        mixed.startShock(at: .zero, size: 0.1)
        for _ in 0..<(FlockEvents.shockCount + 3) { mixed.startPart(size: 1) }
        let shocks = mixed.shapes.shocks
        #expect(shocks.allSatisfy { $0 != .none })
        #expect(shocks.contains { $0.center.x == 0 && $0.center.y == 0 && $0.center.z == 0 })
    }

    @Test func aCometCrossesInItsTime() throws {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startComet(size: 1)
        let start = try #require(events.shapes.comets.first { $0 != .none })
        #expect(simd_length(SIMD3(start.head.x, start.head.y, start.head.z)) > 1)
        events.advance(dt: tuning.float(.cometSeconds) * 0.999, tuning: tuning)
        let end = try #require(events.shapes.comets.first { $0 != .none })
        #expect(simd_length(SIMD3(end.head.x, end.head.y, end.head.z)) > 1)
        events.advance(dt: tuning.float(.cometSeconds) * 0.01, tuning: tuning)
        // Past its flight it hits nothing, but its swirl stays along its path and fades.
        let after = try #require(events.shapes.comets.first { $0 != .none })
        #expect(after.shape.y == 0 && after.direction.w == 0)
        #expect(after.swirl.x > 0.9 * tuning.float(.cometSpin))
        #expect(after.swirl.y > 2 * FlockRenderer.gridHalfWidth * 0.99)
        events.advance(dt: tuning.float(.cometSpinSeconds) / 2, tuning: tuning)
        let fading = try #require(events.shapes.comets.first { $0 != .none })
        #expect(abs(fading.swirl.x - tuning.float(.cometSpin) / 2) < 0.05)
        events.advance(dt: tuning.float(.cometSpinSeconds) / 2, tuning: tuning)
        #expect(events.shapes.comets.allSatisfy { $0 == .none })
    }

    // MARK: On the GPU

    /// A shock from the low orb, where particles gather, moves outward the particles its
    /// shell has passed, and leaves those it hasn't reached where they'd be without it; and
    /// it brightens the frame.
    @Test func aShockMovesOnlyWhatItsShellPassedAndLightsIt() throws {
        let tuning = TuningValues()
        let steps = 12
        let radius = tuning.float(.shockSpeed) * Self.step * Float(steps)
        let width = tuning.float(.shockWidth)
        var center = SIMD3<Float>.zero
        func run(shock: Bool) throws -> (positions: [SIMD3<Float>], light: Float) {
            let renderer = try renderer()
            try step(renderer, 300)
            center = renderer.orbs.orbs[0].position
            try step(renderer, steps) {
                if shock { $0.events.startShock(at: center, size: 1) }
            }
            let target = try renderer.makeTarget(width: 96, height: 64)
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: Self.quiet, dt: 0, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return (try positions(renderer), try renderer.pixels(of: target).reduce(0, +))
        }
        let calm = try run(shock: false)
        let shocked = try run(shock: true)
        var passed: [Float] = []
        var ahead: [Float] = []
        for (was, now) in zip(calm.positions, shocked.positions) {
            let distance = simd_length(was - center)
            let outward = simd_dot(now - was, (was - center) / max(distance, 1e-4))
            if distance < radius + width / 2 { passed.append(outward) }
            if distance > radius + 4 * width { ahead.append(abs(outward)) }
        }
        #expect(passed.count > 100 && ahead.count > 100)
        #expect(mean(passed) > 0.02, "passed moved \(mean(passed))")
        #expect(mean(ahead) < mean(passed) / 10, "ahead \(mean(ahead)), passed \(mean(passed))")
        #expect(shocked.light > calm.light * 1.1, "\(shocked.light) against \(calm.light)")
    }

    /// A comet moves the particles near its path along it, and leaves those far from it.
    @Test func aCometDragsWhatItPassesAlongItsPath() throws {
        let tuning = TuningValues()
        let steps = Int(tuning.float(.cometSeconds) / 2 / Self.step)
        var path: (head: SIMD3<Float>, direction: SIMD3<Float>)?
        func run(comet: Bool) throws -> [SIMD3<Float>] {
            let renderer = try renderer()
            try step(renderer, 300)
            try step(renderer, steps) {
                if comet { $0.events.startComet(size: 1) }
            }
            if comet {
                let shape = try #require(renderer.events.shapes.comets.first { $0 != .none })
                path = (
                    SIMD3(shape.head.x, shape.head.y, shape.head.z),
                    SIMD3(shape.direction.x, shape.direction.y, shape.direction.z)
                )
            }
            return try positions(renderer)
        }
        let calm = try run(comet: false)
        let hit = try run(comet: true)
        let (head, direction) = try #require(path)
        let radius = tuning.float(.cometRadius)
        var near: [Float] = []
        var far: [Float] = []
        for (was, now) in zip(calm, hit) {
            let offset = was - head
            let along = simd_dot(offset, direction)
            let aside = simd_length(offset - along * direction)
            let moved = simd_dot(now - was, direction)
            // Behind the head, which has passed it.
            if aside < radius, along < 0 { near.append(moved) }
            if aside > 2 * radius { far.append(abs(moved)) }
        }
        #expect(near.count > 50 && far.count > 100, "\(near.count) near, \(far.count) far")
        #expect(mean(near) > 0.05, "near moved \(mean(near))")
        #expect(mean(far) < mean(near) / 5, "far \(mean(far)), near \(mean(near))")
    }

    /// A burst loosens the flock into more of the sphere, and it stays loosened while the
    /// scatter lasts.
    @Test func aBurstRaisesTheOccupancyThroughItsScatter() throws {
        let tuning = TuningValues()
        let scatterSteps = Int(tuning.float(.burstSeconds) / Self.step)
        func occupancies(burst: Bool) throws -> [Float] {
            let renderer = try renderer(particles: Self.fieldParticles)
            try step(renderer, 600)
            try step(renderer, 60) { if burst { $0.events.startBurst(size: 1) } }
            let early = try renderer.readOccupancy()
            try step(renderer, scatterSteps * 3 / 4 - 60)
            return [early, try renderer.readOccupancy()]
        }
        let calm = try occupancies(burst: false)
        let burst = try occupancies(burst: true)
        #expect(burst[0] > calm[0] * 1.2, "\(burst) against \(calm)")
        #expect(burst[1] > calm[1] * 1.2, "\(burst) against \(calm)")
    }

    @Test func spreadOneFillsMoreOfTheSphereThanSpreadZero() throws {
        func occupancy(spread: Double) throws -> Float {
            var tuning = TuningValues()
            tuning[.spread] = spread
            let renderer = try renderer(particles: Self.fieldParticles, tuning)
            try step(renderer, 600)
            return try renderer.readOccupancy()
        }
        let ribbons = try occupancy(spread: 0)
        let field = try occupancy(spread: 1)
        #expect(field > ribbons * 1.5, "\(field) against \(ribbons)")
        #expect(field <= 1)
    }

    /// The lit share sees the frame: the seed's few clumps leave most of it black, a full
    /// field lights most of it, and none of it is lit with the flock behind the camera.
    @Test func theLitShareIsTheFrameTheFlockCovers() throws {
        var tuning = TuningValues()
        tuning[.spread] = 1
        let renderer = try renderer(particles: Self.fieldParticles, tuning)
        try step(renderer, 1)
        let clumps = try renderer.readCounts().lit
        try step(renderer, 600)
        let field = try renderer.readCounts().lit
        #expect(clumps < 0.4, "clumps light \(clumps)")
        #expect(field > 0.6 && field <= 1, "a field lights \(field)")
        #expect(field > clumps * 1.6, "\(field) against \(clumps)")
    }

    /// The renderer counts the occupancy as it draws, and the count arrives without a wait in
    /// the frame.
    @Test func theOccupancyArrivesAfterAFrame() throws {
        let renderer = try renderer()
        #expect(renderer.occupancy == nil)
        let target = try renderer.makeTarget(width: 96, height: 64)
        let commands = try #require(renderer.makeCommandBuffer())
        renderer.encodeFrame(
            into: target, features: Self.quiet, dt: Self.step, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        // The completion handler runs on a Metal thread, at most a little after the wait.
        for _ in 0..<100 where renderer.occupancy == nil {
            Thread.sleep(forTimeInterval: 0.01)
        }
        let share = try #require(renderer.occupancy)
        #expect(share > 0 && share <= 1)
        #expect(abs(share - (try renderer.readOccupancy())) < 1e-6)
    }

    // MARK: Light and the director

    /// The light a frame of `renderer` adds up to, drawn with no step.
    private func frameLight(_ renderer: FlockRenderer) throws -> Float {
        let target = try renderer.makeTarget(width: 96, height: 64)
        let commands = try #require(renderer.makeCommandBuffer())
        renderer.encodeFrame(into: target, features: Self.quiet, dt: 0, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let pixels = try renderer.pixels(of: target)
        // The color, not the alpha the last pass sets to 1.
        return pixels.indices.reduce(0) { $1 % 4 == 3 ? $0 : $0 + pixels[$1] }
    }

    @Test func theOccupancysLightRisesOverTheRibbonsAndStopsAtItsMost() {
        let power = TuningValues().float(.spreadLight)
        #expect(FlockRenderer.occupancyLight(FlockRenderer.ribbonOccupancy, power: power) == 1)
        #expect(FlockRenderer.occupancyLight(0.05, power: power) == 1)
        #expect(FlockRenderer.occupancyLight(0.4, power: power) > 2)
        #expect(
            FlockRenderer.occupancyLight(1, power: 2) == FlockRenderer.mostOccupancyLight)
        #expect(FlockRenderer.occupancyLight(0.9, power: 0) == 1)
    }

    /// A field at spread 1 spreads the same light over more of the picture, and the light
    /// rises to make up for it once the occupancy counts arrive.
    @Test func theLightKeepsUpWithTheSpread() throws {
        func light(follows: Bool) throws -> Float {
            var tuning = TuningValues()
            tuning[.spread] = 1
            // Dim, so the tone curve doesn't hold either picture at white.
            tuning[.brightness] = Tune.brightness.range.lowerBound
            if !follows { tuning[.spreadLight] = 0 }
            let renderer = try renderer(particles: Self.fieldParticles, tuning)
            // A buffer a frame, as the view commits them, so the counts arrive.
            for index in 0..<600 {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(features: Self.quiet, dt: Self.step, on: commands)
                commands.commit()
                if index % 30 == 29 { commands.waitUntilCompleted() }
            }
            return try frameLight(renderer)
        }
        let fixed = try light(follows: false)
        let following = try light(follows: true)
        #expect(following > fixed * 2.5, "\(following) against \(fixed)")
    }

    /// A burst's scatter raises the light at once, before the counts see it.
    @Test func aBurstsScatterRaisesTheLight() throws {
        let renderer = try renderer()
        try step(renderer, 300)
        #expect(renderer.occupancyLight < 1.01)
        try step(renderer, 60) { $0.events.startBurst(size: 1) }
        #expect(renderer.occupancyLight > 2, "\(renderer.occupancyLight)")
    }

    @Test func aCometsHeadIsLit() throws {
        let steps = Int(TuningValues().float(.cometSeconds) / 2 / Self.step)
        func light(glow: Bool) throws -> Float {
            var tuning = TuningValues()
            if !glow { tuning[.cometGlow] = 0 }
            let renderer = try renderer(tuning)
            try step(renderer, 300)
            try step(renderer, steps) { $0.events.startComet(size: 1) }
            return try frameLight(renderer)
        }
        let dark = try light(glow: false)
        let lit = try light(glow: true)
        #expect(lit > dark * 1.05, "\(lit) against \(dark)")
    }

    @Test func theDirectorRunsOnlyWhileItsOn() throws {
        let renderer = try renderer()
        try step(renderer, 2)
        #expect(renderer.direction == nil)
        renderer.tuning[.director] = 1
        try step(renderer, 2)
        let direction = try #require(renderer.direction)
        #expect(direction != Direction(base: renderer.tuning))
    }
}
