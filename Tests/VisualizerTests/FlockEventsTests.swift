import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The shocks, bursts, comets and spread (ADR 0246): their bookkeeping on the CPU, and what
/// they do to the flock on this Mac's GPU, each against the same run without them, which
/// repeats exactly.
@Suite(.largeStack) struct FlockEventsTests {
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
        #expect(after.swirl.y > 2 * FlockSpace.gridHalfWidth * 0.99)
        events.advance(dt: tuning.float(.cometSpinSeconds) / 2, tuning: tuning)
        let fading = try #require(events.shapes.comets.first { $0 != .none })
        #expect(abs(fading.swirl.x - tuning.float(.cometSpin) / 2) < 0.05)
        events.advance(dt: tuning.float(.cometSpinSeconds) / 2, tuning: tuning)
        #expect(events.shapes.comets.allSatisfy { $0 == .none })
    }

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

    /// The renderer dims a burst's light on the galaxy it shows, and on no other form (ADR 0514).
    @Test func aBurstsLightFollowsTheShapeShown() throws {
        func light(_ formation: Formation) throws -> Float {
            var tuning = TuningValues()
            tuning[.formation] = Double(try #require(Formation.allCases.firstIndex(of: formation)))
            let renderer = try renderer(particles: 1024, tuning)
            try step(renderer, 2)
            return renderer.events.burstLight
        }
        #expect(try light(.galaxy) == FlockEvents.flatLight)
        #expect(try light(.torus) == 1)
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

    /// A burst throws particles at several times the top speed toward the grid's edge, where
    /// nothing steers them back; they slow over the frames before it, not in the one step that
    /// reaches it (item 7, rule 4). Measured over 8,192 particles, two bursts and 1.5 s, the
    /// largest drop of speed in one frame of a particle past 0.9 of the grid's reach, over the
    /// top speed, with Soft Speed Limits off and on: 2.63 and 4.53 with the guard alone, 0.49
    /// and 2.31 braked (on, the rest is the ceiling's own ease past a hit). Fails with
    /// `gridEdgeBrake` returning 0. Under 1 s.
    @Test(arguments: [false, true]) func aThrownParticleSlowsBeforeTheGridsEdge(_ soft: Bool)
        throws
    {
        var tuning = TuningValues()
        tuning[.softLimits] = soft ? 1 : 0
        let renderer = try renderer(particles: 8192, tuning)
        try step(renderer, 60)
        var before = try renderer.readVelocities()
        var (largest, reached) = (Float(0), 0)
        for frame in 0..<90 {
            try step(renderer, 1) { if frame % 45 == 0 { $0.events.startBurst(size: 1) } }
            let top = try #require(renderer.lastStep).motion.y
            let after = try renderer.readVelocities()
            for (index, point) in try positions(renderer).enumerated()
            where simd_length(point) > 0.9 * FlockSpace.gridHalfWidth {
                let was = before[index]
                let now = after[index]
                let drop =
                    simd_length(SIMD3(was.x, was.y, was.z))
                    - simd_length(SIMD3(now.x, now.y, now.z))
                largest = max(largest, drop / top)
                reached += 1
            }
            before = after
        }
        print("EDGE soft \(soft): largest drop \(largest) of the top, \(reached) past 0.9")
        #expect(reached > 0, "no particle was thrown near the edge")
        #expect(largest <= (soft ? 3.5 : 1), "\(largest)")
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

    /// The count measures the flock's reach: a spread field's light reaches farther from the
    /// center than the ribbons', about the sphere's radius, and the camera stands back from it
    /// past the floor, so the field is a form with black around it (quality round 1); seen
    /// from inside, as the tunnel is, the camera stays where the look put it.
    @Test func theCameraStandsBackFromASpreadField() throws {
        func run(spread: Double, formation: Formation = .ribbons) throws -> (
            reach: Float, eye: Float
        ) {
            var tuning = TuningValues()
            tuning[.spread] = spread
            tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            let renderer = try renderer(particles: Self.fieldParticles, tuning)
            // The first step's count waits for its buffer's end; the next buffer's first step
            // counts the field as it is.
            try step(renderer, 600)
            try step(renderer, 1)
            let reach = try #require(try renderer.readCounts().reach)
            // The completion handler runs on a Metal thread, at most a little after the wait.
            for _ in 0..<100 where renderer.flockReach.map({ abs($0 - reach) > 0.05 }) ?? true {
                Thread.sleep(forTimeInterval: 0.01)
            }
            // Taken at once, as the first count is, not eased from the seed's.
            renderer.cameraFloor = CameraFloor()
            let u = renderer.makeUniforms(
                Self.quiet, dt: Self.step, headroom: 1, width: 96, height: 54)
            return (reach, u.view.z + FlockRenderer.sphereRadius)
        }
        let ribbons = try run(spread: 0)
        let field = try run(spread: 1)
        #expect(field.reach > ribbons.reach, "\(field.reach) against \(ribbons.reach)")
        #expect(field.reach > 0.8 && field.reach < FlockSpace.gridHalfWidth, "\(field.reach)")
        let fieldOfView = Float(Tune.fieldOfView.defaultValue)
        let least = CameraFloor.least(reach: field.reach, fieldOfView: fieldOfView)
        #expect(field.eye > Float(Tune.cameraDistance.defaultValue) * 1.2, "eye \(field.eye)")
        #expect(abs(field.eye - least) < 0.15, "eye \(field.eye), floor \(least)")
        let tunnel = try run(spread: 1, formation: .tunnel)
        #expect(tunnel.eye < Float(Tune.cameraDistance.defaultValue), "tunnel's eye \(tunnel.eye)")
    }

    /// The renderer steps the camera floor by the fog it last counted and the calm the
    /// ambience gates: the floor's give is what a floor heeding those two gives, and it gives
    /// way on a calm frame counted clear.
    @Test func theFloorHeedsTheCountedFogAndTheCalm() throws {
        let renderer = try renderer(particles: 2048)
        try step(renderer, 1)
        try step(renderer, 1)
        // The completion handler runs on a Metal thread, at most a little after the wait.
        for _ in 0..<100 where renderer.measuredFog == nil {
            Thread.sleep(forTimeInterval: 0.01)
        }
        let fog = try #require(renderer.measuredFog)
        for calm: Float in [1, 0.9] {
            renderer.ambience.calm = calm
            renderer.cameraFloor = CameraFloor()
            _ = renderer.makeUniforms(Self.quiet, dt: 0.5, headroom: 1, width: 96, height: 54)
            var heeding = CameraFloor()
            heeding.heed(fog: fog, calm: calm, dt: 0.5)
            #expect(heeding.engaged < 1, "fog \(fog), calm \(calm)")
            #expect(
                abs(renderer.cameraFloor.engaged - heeding.engaged) < 1e-6,
                "calm \(calm): \(renderer.cameraFloor.engaged) against \(heeding.engaged)")
        }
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

    /// The kick's wave (ADR 0286) reaches the draw and the steer pass through every stage
    /// that can hold it: the director's give-way and burst gate, the renderer's events and
    /// the uniforms both passes read. With Kick Wave at 1, a heard kick starts one, the
    /// uniforms carry it at its front, and the band at its front is lit over the same run at
    /// 0, where none ever starts. Fails if the renderer drops `startWave` or the uniforms'
    /// waves, or the kernel skips `waveAt`'s light.
    @Test func aHeardKicksWaveLightsTheBandAtItsFront() throws {
        let beat = 0.5
        // Quiet first, so the kicks that follow are loud on the track's own measure.
        let quietFrames = 180
        func features(_ frame: Int) -> LiveFeatures {
            guard frame >= quietFrames else {
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
            }
            let since = (Double(frame) * Double(Self.step)).truncatingRemainder(dividingBy: beat)
            let kick = Float(exp(-since / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
            var made = LiveFeatures(
                bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
            if since < Double(Self.step) {
                made.drums = DrumReading(
                    kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                    hatConfidence: 0)
            }
            return made
        }
        // After the first wave, long enough for its front to reach the flock's middle with
        // the bulk on both sides of it.
        let after = 16
        func run(_ strength: Double, until last: Int?) throws -> (
            first: Int?, wave: Shock?, positions: [SIMD3<Float>], lights: [Float]
        ) {
            let renderer = try renderer()
            renderer.tuning[.director] = 1
            renderer.tuning[.kickWave] = strength
            var first: Int?
            var commands: MTLCommandBuffer?
            for frame in 0..<(last ?? 1200) {
                let made = renderer.makeCommandBuffer()!
                renderer.encodeStep(features: features(frame), dt: Self.step, on: made)
                made.commit()
                commands = made
                if first == nil, let wave = renderer.direction?.kickWave, wave > 0.05 {
                    first = frame
                }
                if last == nil, let first, frame >= first + after { break }
            }
            commands?.waitUntilCompleted()
            // The first wave as the draw and the steer pass read it.
            let waves = try #require(renderer.lastStep).kickWaves
            let wave = waves.1.w > 0 ? Shock(center: waves.0, shape: waves.1) : nil
            let lights = try renderer.readLights().map { max($0.x, $0.y, $0.z) }
            return (first, wave, try positions(renderer), lights)
        }
        let waved = try run(1, until: nil)
        let first = try #require(waved.first, "no wave started")
        let still = try run(0, until: first + after + 1)
        #expect(still.first == nil)
        let wave = try #require(waved.wave, "the uniforms hold no wave")
        let center = SIMD3(wave.center.x, wave.center.y, wave.center.z)
        let (front, width) = (wave.center.w, wave.shape.y)
        // Each run's light in the band at the front over its light around it.
        func share(_ run: (first: Int?, wave: Shock?, positions: [SIMD3<Float>], lights: [Float]))
            -> (Float, Int)
        {
            var (band, around): ([Float], [Float]) = ([], [])
            for (position, light) in zip(run.positions, run.lights) {
                let across = abs(simd_length(position - center) - front) / width
                if across < 0.4 { band.append(light) } else if across < 2 { around.append(light) }
            }
            return (mean(band) / max(mean(around), 1e-6), band.count)
        }
        let (lit, count) = share(waved)
        let (dark, _) = share(still)
        #expect(
            count > 100 && lit > dark * (1 + 0.25 * wave.shape.z),
            "\(count) in the band lit \(lit) against \(dark), light \(wave.shape.z)")
    }

    /// A run of `settle` quiet frames, then a wave of size 1 started and `after` more, with
    /// `values` over the defaults: the stored positions and velocities, and the last step's
    /// uniforms. With `wave` false none starts.
    private func waved(
        _ values: [Tune: Double], wave: Bool = true, settle: Int = 30, after: Int = 18
    ) throws -> (positions: [SIMD3<Float>], speeds: [Float], step: FlockUniforms) {
        let made = try renderer()
        for (tune, value) in values { made.tuning[tune] = value }
        try step(made, settle)
        try step(made, after) { if wave { $0.events.startWave(size: 1) } }
        let speeds = try made.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
        return (try positions(made), speeds, try #require(made.lastStep))
    }

    /// The kick's wave is a force (ADR 0292, rule 17): it moves the stored positions, outward
    /// within its front, and at Kick Wave Push 0 the flock moves bit for bit as with no wave
    /// (rule 2). Fails if the steer pass skips `waveAt`, or if `waveAt` leaves out
    /// `u.kick.x`.
    @Test func aKicksWavePushesTheStoredFlockOutward() throws {
        let pushed = try waved([:])
        let unpushed = try waved([.kickWavePush: 0])
        let none = try waved([:], wave: false)
        #expect(unpushed.positions == none.positions)
        let wave = Shock(center: pushed.step.kickWaves.0, shape: pushed.step.kickWaves.1)
        #expect(wave.shape.w > 0, "no wave in the uniforms")
        let center = SIMD3(wave.center.x, wave.center.y, wave.center.z)
        // The mean distance from the wave's start, and how many lie inside its front.
        func reach(_ positions: [SIMD3<Float>]) -> (Float, Int) {
            let distances = positions.map { simd_length($0 - center) }
            return (mean(distances), distances.filter { $0 < wave.center.w }.count)
        }
        let (far, inside) = reach(pushed.positions)
        let (near, held) = reach(unpushed.positions)
        #expect(far > near * 1.03 && inside < held, "\(far) \(inside) against \(near) \(held)")
    }

    /// At Kick Speed Allowance 0 the hard clamp, soft limits off, holds the top speed through
    /// a wave; at 1 the speed the wave adds passes it. Fails if the steer pass raises the top
    /// speed by the push's speed without `u.kick.w`.
    @Test func theKickSpeedAllowanceAt0KeepsTheHardClamp() throws {
        let clamped = try waved([.kickSpeedAllowance: 0, .softLimits: 0])
        let top = clamped.step.motion.y
        #expect(
            clamped.speeds.max() ?? 0 <= top * (1 + 1e-4),
            "\(clamped.speeds.max() ?? 0) over \(top)")
        let allowed = try waved([.kickSpeedAllowance: 1, .softLimits: 0])
        #expect(allowed.speeds.max() ?? 0 > top * 1.05, "\(allowed.speeds.max() ?? 0) at \(top)")
    }

    /// A kick throws the body (ADR 0334): its centre goes out across the view, the bound
    /// squashed along the way, and springs back to rest within a few periods; at Body Throw 0
    /// it is the old bound exactly. Fails if the spring leaves out its pull back, or the squash
    /// its reach.
    @Test func aKickThrowsTheBodyAndItSpringsBack() {
        func run(lever: Float) -> [SIMD4<Float>] {
            var body = ThrownBody()
            return (0..<300).map { frame in
                body.uniforms(
                    dt: Self.step, onset: frame == 10 ? 0.34 : 0, hardness: 1, lever: lever,
                    reach: 2, right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0)
                ).thrown
            }
        }
        let thrown = run(lever: 1)
        func out(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3(v.x, v.y, v.z) }
        let farthest = thrown.max { simd_length(out($0)) < simd_length(out($1)) } ?? .zero
        #expect(simd_length(out(farthest)) > 0.5 * ThrownBody.throwReach * 2)
        #expect(simd_length(out(farthest)) <= ThrownBody.mostReach * 2 + 1e-4)
        #expect(farthest.w < 1 - 0.5 * ThrownBody.squashDepth, "squash \(farthest.w)")
        #expect(abs(farthest.z) < 1e-6, "thrown across the view")
        let rest = thrown[299]
        #expect(simd_length(out(rest)) < 0.01 * 2 && rest.w > 0.99, "\(rest)")
        #expect(run(lever: 0).allSatisfy { $0 == SIMD4(0, 0, 0, 1) })
    }

    /// Body Throw reaches the steer pass (ADR 0334): a kick moves the stored flock's centre
    /// along the throw, and at 0 the step's bound is the old one. Fails if the steer pass
    /// leaves out `u.thrown`.
    @Test func aThrownBodyMovesTheStoredFlock() throws {
        func run(_ lever: Double) throws -> (FlockRenderer, SIMD3<Float>) {
            let made = try renderer()
            made.tuning[.kickHardness] = 1
            made.tuning[.bodyThrow] = lever
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<44 {
                let kick = LiveFeatures(
                    bands: SIMD16(repeating: 0.8), level: 0.8,
                    onsets: SIMD3(frame == 30 ? 1 : 0, 0, 0), isTapped: true)
                made.encodeStep(features: kick, dt: Self.step, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            let all = try positions(made)
            return (made, all.reduce(.zero, +) / Float(all.count))
        }
        let (on, moved) = try run(1)
        let (off, still) = try run(0)
        let thrown = try #require(on.lastStep).thrown
        let out = SIMD3(thrown.x, thrown.y, thrown.z)
        #expect(thrown.w < 1)
        #expect(try #require(off.lastStep).thrown == SIMD4(0, 0, 0, 1))
        let way = simd_normalize(out)
        let shift = simd_dot(moved - still, way)
        #expect(shift > 0.01 * simd_length(out), "moved \(shift) along \(thrown)")
    }

    /// The kick's thump is a force: a kick moves the stored flock out from the center, and at
    /// Thump Push 0 it moves bit for bit as at Thump 0 (rule 2). Fails if the steer pass
    /// leaves out `u.kick.y`, or `KickPush` leaves out Thump Push.
    @Test func aKicksThumpPushesTheStoredFlockOut() throws {
        func run(_ values: [Tune: Double]) throws -> [SIMD3<Float>] {
            let made = try renderer()
            made.tuning[.kickHardness] = 2
            made.tuning[.thump] = 0.3
            for (tune, value) in values { made.tuning[tune] = value }
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<36 {
                let kick = LiveFeatures(
                    bands: SIMD16(repeating: 0.8), level: 0.8,
                    onsets: SIMD3(frame == 30 ? 1 : 0, 0, 0), isTapped: true)
                made.encodeStep(features: kick, dt: Self.step, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try positions(made)
        }
        func reach(_ positions: [SIMD3<Float>]) -> Float { mean(positions.map(simd_length)) }
        let pushed = try run([:])
        let unpushed = try run([.thumpPush: 0])
        #expect(unpushed == (try run([.thump: 0])))
        #expect(
            reach(pushed) > reach(unpushed) * 1.01, "\(reach(pushed)) against \(reach(unpushed))")
    }

    /// The snare's throw (ADR 0370) gives one push and rings not: every step's acceleration
    /// is along the throw's way, they add up to the speed it throws at, and the speed it lets
    /// past the top speed only falls once the push is over, to nothing by the throw's end.
    /// Fails if the throw swings back, as the shear's ring did (ADR 0356).
    @Test func theSnaresThrowPushesOnceAndRingsNot() {
        var tuning = TuningValues()
        tuning[.snareTwistPush] = 1
        var thrown = SnareThrow()
        thrown.start(size: -0.5)
        let camera = FlockCamera(azimuth: 0.3, elevation: 0.2, distance: 4)
        var given: Float = 0
        var allowances: [Float] = []
        for _ in 0..<Int(SnareThrow.seconds / Self.step) {
            let lanes = thrown.uniform(dt: Self.step, tuning: tuning, camera: camera)
            thrown.advance(dt: Self.step)
            #expect(lanes.snare.x >= 0, "a push back of \(lanes.snare.x)")
            #expect(simd_dot(SIMD3(lanes.way.x, lanes.way.y, lanes.way.z), camera.right) < -0.99)
            given += lanes.snare.x * Self.step
            allowances.append(lanes.snare.y)
        }
        let most = SnareThrow.speed * FlockSpace.sphereRadius * 0.5
        #expect(abs(given - most) < 0.01 * most, "\(given) given against \(most)")
        let peak = allowances.indices.max { allowances[$0] < allowances[$1] }!
        #expect(zip(allowances[peak...], allowances[peak...].dropFirst()).allSatisfy { $0 >= $1 })
        #expect(allowances.last! < 0.05 * most)
        thrown.advance(dt: Self.step)
        #expect(thrown.uniform(dt: Self.step, tuning: tuning, camera: camera).snare == .zero)
    }

    /// The snare's throw (ADR 0370) reaches the steer pass through every stage that can hold
    /// it, and moves particles each their own way, never the body as one sheet: a snare the
    /// director hears starts a throw that, after its push, has carried the stored flock along
    /// the camera's right the way the director's sign gave it, but unevenly, so the best
    /// affine map of where the particles were explains under half of their moves; and at
    /// Snare Twist 0 the flock moves bit for bit as with no snare heard (rule 2). Fails if the
    /// renderer drops `snareThrow.start`, if the kernel skips `snareThrow`, or if every
    /// particle is thrown alike (`snareStrength` 1, no turn aside and no fan), a shift of the
    /// whole body. Not at a Slow Body of 1, whose throw is a little under the bound.
    @Test(arguments: PianoFormWiringTests.slowBodies.dropLast())
    func aHeardSnaresThrowMovesParticlesEachTheirOwnWay(slow: Double) throws {
        let snare = DrumReading(
            kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5,
            hatConfidence: 0)
        // Quiet first, then a low pulse on each beat of 0.5 s, so the music is loud on the
        // track's own measure and the director's kick is up, with a snare heard on each
        // off-beat.
        let quietFrames = 180
        func features(_ frame: Int, snares: Bool) -> LiveFeatures {
            guard frame >= quietFrames else {
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
            }
            let beatFrames = 30
            let kick = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
            var made = LiveFeatures(
                bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
            if snares, frame % beatFrames == beatFrames / 2 { made.drums = snare }
            return made
        }
        // Past the push, which is over in `SnareThrow.push`.
        let after = Int((SnareThrow.push / Self.step).rounded(.up)) + 1
        func run(_ strength: Double, snares: Bool = true, frames: Int? = nil) throws -> (
            first: Int?, twist: Float, positions: [SIMD3<Float>], step: FlockUniforms
        ) {
            let made = try renderer()
            made.tuning[.director] = 1
            made.tuning[.snareTwist] = strength
            made.tuning[.slowBody] = slow
            // A bare drum loop with no hats can read as a swell (ADR 0550), which moves the body.
            (made.tuning[.swellStir], made.tuning[.wobbleRock]) = (0, 0)
            // A snare heard also raises the kick by the drums' floor, throw or none.
            made.tuning[.drumPresence] = 0
            var (first, twist): (Int?, Float) = (nil, 0)
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(frames ?? 1200) {
                made.encodeStep(
                    features: features(frame, snares: snares), dt: Self.step, on: commands)
                if first == nil, let started = made.direction?.snareTwist, abs(started) > 0.05 {
                    (first, twist) = (frame, started)
                }
                if frames == nil, let first, frame >= first + after { break }
            }
            commands.commit()
            commands.waitUntilCompleted()
            return (first, twist, try positions(made), try #require(made.lastStep))
        }
        let thrown = try run(1)
        let first = try #require(thrown.first, "no throw started")
        let frames = first + after + 1
        let still = try run(0, frames: frames)
        #expect(still.first == nil)
        #expect(still.positions == (try run(1, snares: false, frames: frames)).positions)
        let way = SIMD3(thrown.step.snareWay.x, thrown.step.snareWay.y, thrown.step.snareWay.z)
        #expect(simd_length(way) > 0.99, "the throw had ended")
        let moves = zip(thrown.positions, still.positions).map { $0 - $1 }
        let along = moves.map { simd_dot($0, way) }
        let moved = along.filter { abs($0) > 0.01 * FlockSpace.sphereRadius }
        let itsWay = Float(moved.filter { $0 > 0 }.count) / Float(max(moved.count, 1))
        #expect(
            mean(along) > 0.003 * FlockSpace.sphereRadius && itsWay > 0.75,
            "a mean move of \(mean(along)) its way, \(itsWay) of the moved its way")
        let affine = HitStills.rigidity(moves, at: still.positions).affine
        #expect(affine < 0.5, "an affine map explains \(affine) of the moves")
    }

    /// A map whose drop at `buildDrop` s, after a main section, the director prepares for
    /// with a build, beats of 0.5 s.
    static let buildDrop = 20.0
    static let buildMap: SongMap = {
        let duration = 30.0
        let frames = (0..<SongMap.frameCount(durationSeconds: duration)).map {
            let x: Float = Double($0) / SongMap.framesPerSecond < buildDrop ? 0.8 : 0.95
            return SongMap.Frame(intensity: x, level: 0.9, low: 0.75, onsetRate: 10)
        }
        let beat = 0.5
        return SongMap(
            durationSeconds: duration, frames: frames,
            beats: BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8),
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: buildDrop, kind: .main, intensity: 0.8,
                    rise: 0.5),
                SongSection(
                    startSeconds: buildDrop, endSeconds: duration, kind: .drop, intensity: 0.95,
                    rise: 0.5,
                    dropRank: 1),
            ],
            character: SongCharacter(calm: 0.1, hardness: 0.9, drops: 1, pace: 0.7))
    }()

    /// What a run over `buildMap` with a low pulse on each beat gives up to `seconds`: the last
    /// rise, the frames the first burst and the first release came on, the largest release,
    /// the stored flock's mean distance from the center and the last step's uniforms.
    struct BuildRun {
        var rise: Float
        var burstFrame: Int?
        var releaseFrame: Int?
        var release: Float
        var radius: Float
        var center: SIMD3<Float>
        var step: FlockUniforms
        var positions: [SIMD3<Float>]
    }

    func runBuild(rise strength: Double, release: Double = 1, until seconds: Double) throws
        -> BuildRun
    {
        let beatFrames = Int(0.5 / Double(Self.step))
        let made = try renderer()
        made.tuning[.director] = 1
        made.tuning[.buildRise] = strength
        made.tuning[.buildRelease] = release
        // The release and the lift here are the build's own: Drum Verbs gives a kick the verb of
        // a throw (ADR 0487), which sets the release lane on its own.
        made.tuning[.drumVerbs] = 0
        // The map is as loud all through, which would lift its parts (ADR 0555).
        made.tuning[.fierceParts] = 0
        // Flocks past the edge (ADR 0603) would hold some of what the drop throws.
        made.tuning[.smallFlocks] = 0
        made.useMap(Self.buildMap)
        var (rise, most): (Float, Float) = (0, 0)
        var (burstFrame, releaseFrame): (Int?, Int?) = (nil, nil)
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<Int(seconds / Double(Self.step)) {
            made.songPosition = SongPosition(seconds: Double(frame) * Double(Self.step), seeks: 0)
            let kick = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
            made.encodeStep(
                features: LiveFeatures(
                    bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true),
                dt: Self.step, on: commands)
            let direction = try #require(made.direction)
            rise = direction.rise
            if burstFrame == nil, direction.burst > 0 { burstFrame = frame }
            if releaseFrame == nil, direction.release > 0 { releaseFrame = frame }
            most = max(most, direction.release)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let stored = try positions(made)
        return BuildRun(
            rise: rise, burstFrame: burstFrame, releaseFrame: releaseFrame, release: most,
            radius: mean(stored.map { simd_length($0) }),
            center: stored.reduce(.zero, +) / Float(stored.count),
            step: try #require(made.lastStep), positions: stored)
    }

    /// A build's rise (ADR 0325) reaches the steer pass through the director, from a map whose
    /// drop at 20 s it prepares for: half a second before the drop, the stored flock is drawn
    /// in toward its center against the same run with Build Rise 0, whose lanes are 0 and which
    /// the kernel skips, and its mean has climbed along the camera's up. Fails if the renderer
    /// leaves `pulse` at 0 or the kernel skips `risePull` (mean radius), or leaves `lift` at 0
    /// (no climb).
    @Test func aBuildsRiseGathersTheStoredFlock() throws {
        let risen = try runBuild(rise: 1, until: Self.buildDrop - 0.5)
        let still = try runBuild(rise: 0, until: Self.buildDrop - 0.5)
        #expect(still.rise == 0 && still.step.pulse.x == 0 && still.step.pulse.y == 0)
        #expect(risen.rise > 0.3 && risen.step.pulse.y > 0, "rise \(risen.rise)")
        #expect(
            risen.radius < 0.9 * still.radius,
            "mean radius \(risen.radius) against \(still.radius) with Build Rise 0")
        #expect(still.step.lift == .zero && simd_length(risen.step.lift) > 0)
        let up = simd_normalize(SIMD3(risen.step.lift.x, risen.step.lift.y, risen.step.lift.z))
        let climbed = simd_dot(risen.center - still.center, up)
        #expect(
            climbed > 0.25 * BuildRise.lift * risen.rise,
            "climbed \(climbed) along the camera's up at a rise of \(risen.rise)")
    }

    /// The drop throws out what the build gathered, its particles each their own way (ADR 0325,
    /// 0387): the release starts on the drop's burst frame, as large as the rise was, and a
    /// tenth of a second after the drop the stored flock has moved out from the center the
    /// throw pushed from, against the same run with Build Release 0, whose lane is 0, but
    /// unevenly, so the best affine map of where the particles were explains under a quarter
    /// of their moves (0.09 here; 0.46 with every particle thrown alike). Fails if the
    /// renderer leaves `release` at 0 (no move), if the director starts the release on a frame
    /// of its own, or if every particle is thrown alike (`throwStrength` 1 and no turn aside
    /// in `releaseThrow`), a scale of the whole body.
    @Test func aDropsReleaseThrowsParticlesEachTheirOwnWay() throws {
        let after = Self.buildDrop + 0.1
        let thrown = try runBuild(rise: 1, until: after)
        let held = try runBuild(rise: 1, release: 0, until: after)
        let burst = try #require(thrown.burstFrame, "no burst at the drop")
        #expect(
            thrown.releaseFrame == burst, "released on \(String(describing: thrown.releaseFrame))")
        #expect(thrown.release > 0.3 && thrown.step.release.x > 0, "release \(thrown.release)")
        #expect(held.release == 0 && held.step.release == .zero)
        let center = SIMD3(thrown.step.lift.x, thrown.step.lift.y, thrown.step.lift.z)
        let moves = zip(thrown.positions, held.positions).map { $0 - $1 }
        let out = zip(moves, held.positions).map { simd_dot($0, simd_normalize($1 - center)) }
        #expect(
            mean(out) > 0.004 * FlockSpace.sphereRadius,
            "a mean move of \(mean(out)) out from the center")
        let affine = HitStills.rigidity(moves, at: held.positions).affine
        #expect(affine < 0.25, "an affine map explains \(affine) of the moves")
    }

    /// The release's throw (ADR 0387) gives one push and rings not: through a release every
    /// step's push is outward, the number that picks its particles' ways holds, and the speed
    /// it lets past the top speed falls from its peak to nothing at its end. Fails if the
    /// throw pulled back or picked new ways while it ran.
    @Test func theReleasePushesOnceAndRingsNot() {
        var release = BuildRelease()
        release.start(gathered: 0.8)
        let beat: Float = 0.5
        var lanes: [SIMD4<Float>] = []
        for _ in 0..<Int(BuildRelease.beats * beat / Self.step) + 2 {
            lanes.append(BuildRise.release(release.step(dt: Self.step, beat: beat), number: 7))
        }
        let running = lanes.filter { $0 != .zero }
        #expect(running.count > 10)
        #expect(running.allSatisfy { $0.x > 0 && $0.w == 7 })
        let allowances = running.map(\.y)
        let peak = allowances.indices.max { allowances[$0] < allowances[$1] }!
        #expect(zip(allowances[peak...], allowances[peak...].dropFirst()).allSatisfy { $0 >= $1 })
        #expect(allowances.last! < 0.05 * allowances[peak])
        #expect(lanes.last == .zero)
    }

    /// A burst's shock (ADR 0391) pushes each particle its own way: 50 frames after a burst,
    /// once its shell has crossed the flock, the stored flock has moved out from the shock's
    /// start against the same run with Burst Kick 0, whose scatter is the same, but unevenly,
    /// so the best affine map of where the particles were explains under a quarter of their
    /// moves (0.14 here; 0.34 with every particle pushed alike). Fails if `shockWay` returns
    /// every particle's way from the start alike for a burst too, a dilation of the body.
    @Test func aBurstThrowsParticlesEachTheirOwnWay() throws {
        func run(kick: Double) throws -> (positions: [SIMD3<Float>], start: SIMD3<Float>) {
            var tuning = TuningValues()
            tuning[.burstKick] = kick
            let made = try renderer(particles: 16384, tuning)
            try step(made, 300)
            var start = SIMD3<Float>.zero
            try step(made, 50) {
                $0.events.startBurst(size: 1)
                let shock = $0.events.shapes.shocks.first { $0.shape.z > 0 }
                start = SIMD3(shock?.center.x ?? 0, shock?.center.y ?? 0, shock?.center.z ?? 0)
            }
            return (try positions(made), start)
        }
        let thrown = try run(kick: TuningValues()[.burstKick])
        let still = try run(kick: 0)
        let moves = zip(thrown.positions, still.positions).map { $0 - $1 }
        let out = zip(moves, still.positions).map {
            simd_dot($0, simd_normalize($1 - thrown.start))
        }
        let affine = HitStills.rigidity(moves, at: still.positions).affine
        #expect(mean(out) > 0.05 * FlockSpace.sphereRadius, "a mean move of \(mean(out)) out")
        #expect(affine < 0.25, "an affine map explains \(affine) of the moves")
    }

    /// A crash's release (ADR 0471) throws the body's outer shell and leaves its core: 30 frames
    /// of it, set on the steer pass, move the outer third of the stored flock over four times as
    /// far as the inner third against the same run without it. A whole body's lane is the one a
    /// drop's has always had. Fails if the pass throws the core too, or nothing.
    @Test func aCrashThrowsTheOuterShellAndADropTheWholeBody() throws {
        func run(reach: Float?) throws -> [SIMD3<Float>] {
            let made = try renderer(particles: 16384)
            try step(made, 300)
            try step(made, 30) {
                guard let reach else { return }
                $0.steerUniforms = { u in
                    u.release = ReleaseShell.lane(0.5, number: 3, reach: reach, radius: u.reach.x)
                }
            }
            return try positions(made)
        }
        let still = try run(reach: nil)
        let order = still.indices.sorted { simd_length(still[$0]) < simd_length(still[$1]) }
        func moved(_ thrown: [SIMD3<Float>], _ part: ArraySlice<Int>) -> Float {
            mean(part.map { simd_length(thrown[$0] - still[$0]) })
        }
        let third = order.count / 3
        let (core, outer) = (order.prefix(third), order.suffix(third))
        let shell = try run(reach: CrashAnswer.reach)
        let whole = try run(reach: 1)
        let report =
            "shell \(moved(shell, outer)) out, \(moved(shell, core)) in; "
            + "whole \(moved(whole, outer)) out, \(moved(whole, core)) in"
        #expect(moved(shell, outer) > 4 * moved(shell, core), "\(report)")
        #expect(moved(shell, outer) > 0.01 * FlockSpace.sphereRadius, "\(report)")
        #expect(moved(whole, core) > 4 * moved(shell, core), "\(report)")
        let drop = SIMD4(BuildRise.throwing * 0.8, BuildRise.throwSpeed * 0.8, 0, 3)
        #expect(ReleaseShell.lane(0.8, number: 3, reach: 1, radius: 2) == drop)
    }

    /// A build's gather (ADR 0392) draws the body in by patches, each particle by a strength of
    /// its own: 50 frames of a rise's pull, set on the steer pass, move the stored flock in
    /// toward the center against the same run without it, but unevenly, so the best affine map
    /// of where the particles were explains under 0.7 of their moves (0.42 here; 0.84 with
    /// every particle pulled alike to the center), and neighbors go together, so the folds they
    /// draw stay: within a tenth of a unit their moves differ by under a quarter of what they do
    /// over the body (0.19 here; 0.31 with a point of each particle's own, an even cloud). Fails
    /// if `risePull` pulls every particle alike, or each to a point of its own.
    @Test func aBuildsGatherDrawsParticlesInEachByItsOwnStrength() throws {
        func run(pulled: Bool) throws -> [SIMD3<Float>] {
            let made = try renderer(particles: 16384)
            try step(made, 300)
            try step(made, 50) {
                guard pulled else { return }
                $0.steerUniforms = { u in u.pulse = SIMD4(BuildRise.gather * 0.8, 0, 0, 0) }
            }
            return try positions(made)
        }
        let gathered = try run(pulled: true)
        let still = try run(pulled: false)
        let moves = zip(gathered, still).map { $0 - $1 }
        let inward = zip(moves, still).map { -simd_dot($0, simd_normalize($1)) }
        let affine = HitStills.rigidity(moves, at: still).affine
        #expect(
            mean(inward) > 0.05 * FlockSpace.sphereRadius, "a mean move of \(mean(inward)) in")
        #expect(affine < 0.7, "an affine map explains \(affine) of the moves")
        let cells = Dictionary(grouping: moves.indices) { index in
            SIMD3<Int32>((still[index] * 10).rounded(.down))
        }.values.filter { $0.count >= 8 }
        func spread(_ of: [SIMD3<Float>]) -> Float {
            let middle = of.reduce(.zero, +) / Float(of.count)
            return mean(of.map { simd_length_squared($0 - middle) })
        }
        let apart = mean(cells.map { cell in spread(cell.map { moves[$0] }) }) / spread(moves)
        #expect(apart < 0.25, "neighbors' moves differ by \(apart) of the body's")
    }

    /// A director-heard hat's sparkle (ADR 0326) jolts a scattered share of the stored flock:
    /// at the middle of the jolt about `HatSparkle.share` of the particles have moved over a
    /// quarter of its most from the run with Hat Sparkle 0, which matches the run with no hat
    /// exactly. Fails if the renderer leaves `hat` at 0 or the kernel skips `hatJolt`.
    @Test func aHeardHatsSparkleJoltsAShareOfTheStoredFlock() throws {
        let hat = DrumReading(
            kick: 0, snare: 0, hat: 0.8, kickConfidence: 0, snareConfidence: 0,
            hatConfidence: 0.7)
        // Quiet first, then a low pulse on each beat of 0.5 s, so the director's kick is up,
        // as for the snare, with a hat on each off-beat.
        let quietFrames = 180
        let beatFrames = 30
        func features(_ frame: Int, hats: Bool) -> LiveFeatures {
            guard frame >= quietFrames else {
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
            }
            let kick = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
            var made = LiveFeatures(
                bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
            if hats, frame % beatFrames == beatFrames / 2 { made.drums = hat }
            return made
        }
        // Into the jolt to its farthest, half its length.
        let after = Int((HatSparkle.seconds / 2 / Self.step).rounded())
        func run(_ strength: Double, hats: Bool = true, frames: Int? = nil) throws -> (
            first: Int?, size: Float, positions: [SIMD3<Float>], step: FlockUniforms
        ) {
            let made = try renderer()
            made.tuning[.director] = 1
            made.tuning[.hatSparkle] = strength
            var (first, size): (Int?, Float) = (nil, 0)
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(frames ?? 1200) {
                made.encodeStep(features: features(frame, hats: hats), dt: Self.step, on: commands)
                if first == nil, let started = made.direction?.hatSparkle, started > 0.05 {
                    (first, size) = (frame, started)
                }
                if frames == nil, let first, frame >= first + after { break }
            }
            commands.commit()
            commands.waitUntilCompleted()
            return (first, size, try positions(made), try #require(made.lastStep))
        }
        let sparkled = try run(1)
        let first = try #require(sparkled.first, "no sparkle started")
        let frames = first + after + 1
        let still = try run(0, frames: frames)
        #expect(still.first == nil && still.step.hat == .zero)
        #expect(still.positions == (try run(1, hats: false, frames: frames)).positions)
        #expect(sparkled.step.hat.z > 0, "the sparkle had ended")
        let most = HatSparkle.shift * FlockSpace.sphereRadius * sparkled.size
        let moved = zip(sparkled.positions, still.positions).filter {
            simd_length($0 - $1) > 0.25 * most
        }
        let share = Float(moved.count) / Float(still.positions.count)
        #expect(
            share > 0.5 * HatSparkle.share && share < 1.5 * HatSparkle.share,
            "\(share) of the flock moved over a quarter of \(most)")
    }

    /// A sparkle's light rises and fades (ADR 0403): under half its brightest on its first
    /// step, at its brightest after `HatSparkle.rise`, still over a third of it a fifth of a
    /// second in, long after the jolt's force has stopped, and out, the sparkle ended, before
    /// `HeardHat.gapSeconds`, so the director's next sparkle always starts. It falls by no more
    /// than a tenth of its brightest a step at 60 a second.
    /// Mutation: the light following the jolt's move, as before, is out within a tenth of a
    /// second.
    @Test func aSparklesLightRisesAndFades() {
        var sparkle = HatSparkle()
        sparkle.start(size: 1, light: 0.5)
        let brightest = HatSparkle.light * 0.5
        var lights: [Float] = []
        var jolts: [Float] = []
        for _ in 0..<Int((HeardHat.gapSeconds / Self.step).rounded()) {
            sparkle.advance(dt: Self.step)
            let lane = sparkle.uniform(dt: Self.step)
            lights.append(lane.z)
            jolts.append(abs(lane.x) + lane.w)
        }
        let at = { (seconds: Float) in lights[Int((seconds / Self.step).rounded()) - 1] }
        #expect(lights[0] < 0.5 * brightest, "\(lights[0])")
        #expect(abs(at(HatSparkle.rise) - brightest) < 0.05 * brightest)
        #expect(at(0.2) > brightest / 3, "\(at(0.2))")
        #expect(jolts[Int((0.2 / Self.step).rounded())...].allSatisfy { $0 == 0 })
        #expect(lights.last == 0)
        #expect(zip(lights, lights.dropFirst()).allSatisfy { $0 - $1 < 0.1 * brightest })
        sparkle.start(size: 1, light: 1)
        #expect(sparkle.uniform(dt: Self.step).y == 2, "the next hat's sparkle did not start")
    }

    /// The pulse's breath (ADR 0357) reaches the steer pass through the director: on a low
    /// onset each beat of 0.5 s with no kick the tracker hears, the clock locks, and once the
    /// breath is whole and its swell at its most, the stored flock's mean distance from the
    /// center is more than the swell further out than in the run with Pulse Breath 0, whose
    /// lane is 0, and more than half the swell further out than where it settles at the end
    /// of the beat, at Breath on the Beat 0; at 1 the early swell's top is past the still
    /// run's by the swell too. Fails if the renderer leaves `breath` at 0, or the kernel skips
    /// the swell's push and keeps only the speed it lets past the top, which spreads the flock
    /// but swells and settles nothing.
    @Test func thePulsesBreathSwellsTheStoredFlock() throws {
        let beatFrames = 30
        func features(_ frame: Int) -> LiveFeatures {
            let onset = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
            var bands = SIMD16<Float>(repeating: 0.3)
            for band in 0..<5 { bands[band] = 0.35 + 0.15 * onset }
            return LiveFeatures(
                bands: bands, level: 0.4, onsets: SIMD3(onset, 0, 0), isTapped: true)
        }
        /// The run up to the first frame after `after` frames whose breath `stop` takes, or
        /// `frames` frames.
        func run(
            _ strength: Double, frames: Int? = nil, after: Int = 0, onBeat: Double = 0,
            stop: (SIMD4<Float>) -> Bool = { _ in false }
        ) throws -> (frames: Int, radius: Float, step: FlockUniforms, swell: Float) {
            let made = try renderer()
            made.tuning[.director] = 1
            made.tuning[.pulseBreath] = strength
            // The whole track's traits, which the breath was measured on (ADR 0461).
            made.tuning[.partShare] = 0
            // And the body's own pace: under Slow Body (plan item 29) the slower flock reaches
            // less of the even swell by its top.
            made.tuning[.slowBody] = 0
            // Nor strands, which carry particles out on their own way whatever the breath does.
            made.tuning[.escapeStrands] = 0
            // A breath a beat: the swell measured is one beat's. The period's own wiring is
            // `theRendererReadsThePulsesPeriod`'s (ADR 0429).
            made.tuning[.pulsePeriod] = 0
            // And the even swell, risen over half the beat and settled over the rest, whose
            // settle this measures; the early rise's shape is `aBreathOfABeatIsOutOnTheBeat`'s.
            made.tuning[.breathOnBeat] = onBeat
            var count = 0
            var swell: Float = 0
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(frames ?? 1800) {
                made.encodeStep(features: features(frame), dt: Self.step, on: commands)
                count = frame + 1
                let breath = made.direction?.breath ?? .zero
                swell = PulseBreath.swelled(breath)
                if frames == nil, count > after, stop(breath) { break }
            }
            commands.commit()
            commands.waitUntilCompleted()
            let radius = mean(try positions(made).map { simd_length($0) })
            return (count, radius, try #require(made.lastStep), swell)
        }
        let whole = { (breath: SIMD4<Float>) in breath.x > 0.95 }
        let breathing = try run(1) { whole($0) && PulseBreath.shape(phase: $0.y) > 0.95 }
        #expect(breathing.frames < 1800, "the breath never swelled whole")
        let settled = try run(1, after: breathing.frames) {
            whole($0) && PulseBreath.shape(phase: $0.y) < 0.05
        }
        let still = try run(0, frames: breathing.frames)
        #expect(still.step.breath == .zero)
        // The flock follows the swell it is given a little late: 0.97 of it on mbp2021 at first, just under 0.9 since.
        #expect(
            breathing.radius > (1 + 0.8 * breathing.swell) * still.radius,
            "mean radius \(breathing.radius) against \(still.radius) with Pulse Breath 0")
        #expect(
            breathing.radius > (1 + 0.5 * breathing.swell) * settled.radius,
            "mean radius \(breathing.radius) swelled against \(settled.radius) settled")
        // With Breath on the Beat whole, the early swell reaches the stored flock too.
        let early = try run(1, onBeat: 1) { whole($0) && PulseBreath.shape(phase: $0.y) > 0.95 }
        let earlyStill = try run(0, frames: early.frames, onBeat: 1)
        #expect(
            early.radius > (1 + early.swell) * earlyStill.radius,
            "mean radius \(early.radius) against \(earlyStill.radius) with Pulse Breath 0")
    }

    /// A quick pulse's lumps (ADR 0465) push a part of the flock out from the middle and leave the
    /// rest: over the first half of their swell under a 4 Hz pulse, against the same flock with none.
    /// A pulse as slow as a beat has none. Fails if the kernel leaves the lumps out, or pushes all alike.
    @Test func aQuickPulsePushesOutInLumps() throws {
        func run(_ lumps: Float) throws -> [SIMD3<Float>] {
            let made = try renderer()
            made.tuning[.director] = 1
            var frame = 0
            made.directing = { direction in
                direction.breath = SIMD4(0, 0, 0.25, 1)
                direction.pulseLumps = SIMD2(lumps, 2 * Float(frame) * Self.step)
            }
            let commands = try #require(made.makeCommandBuffer())
            while 2 * Float(frame) * Self.step <= 0.5 {
                made.encodeStep(features: Self.quiet, dt: Self.step, on: commands)
                frame += 1
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try positions(made)
        }
        let out = zip(try run(1), try run(0)).map { lump, none in
            (simd_length(lump) - simd_length(none)) / FlockSpace.sphereRadius
        }
        let far = Float(out.count { $0 > 0.02 }) / Float(out.count)
        let still = Float(out.count { abs($0) < 0.005 }) / Float(out.count)
        #expect((0.03...0.5).contains(far), "\(far) of the flock pushed out")
        #expect(still > 0.4, "\(still) of the flock left alone")
        #expect(PulseBreath.swelled(lumps: SIMD2(1, 0.5), seconds: PulseBreath.slowest) == 0)
    }

    /// The renderer reads the pulse's period (ADR 0429): the director's pump gate scales the
    /// beat's light pump in the particles' light, and the period's depth (`breath.w`) the
    /// breath's lane. Each run is the director's for 4 frames with the gate and the depth set,
    /// the low pulse held whole and a breath rising through its phase. Fails if the renderer
    /// leaves out the gate, or the breath's depth.
    @Test func theRendererReadsThePulsesPeriod() throws {
        func run(gate: Float, depth: Float) throws -> FlockUniforms {
            let made = try renderer()
            made.tuning[.director] = 1
            var frame = 0
            made.directing = { direction in
                direction.kick = 1
                direction.pumpGate = gate
                direction.lowOnset = 1
                direction.breath = SIMD4(1, Float(frame) / 30, 0.5, depth)
            }
            let commands = try #require(made.makeCommandBuffer())
            let tapped = LiveFeatures(
                bands: SIMD16(repeating: 0.4), level: 0.4, onsets: SIMD3(1, 0, 0),
                isTapped: true)
            for _ in 0..<4 {
                made.encodeStep(features: tapped, dt: Self.step, on: commands)
                frame += 1
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try #require(made.lastStep)
        }
        let whole = try run(gate: 1, depth: 1)
        let gated = try run(gate: 0, depth: 0.5)
        #expect(whole.look.x > gated.look.x * 1.01, "\(whole.look.x) against \(gated.look.x)")
        #expect(whole.breath.y > 0, "the breath's lane is 0")
        #expect(
            abs(gated.breath.y - 0.5 * whole.breath.y) < 1e-4 * abs(whole.breath.y),
            "\(gated.breath.y) against \(whole.breath.y)")
    }

    /// The breath's swell over 8 s of a clock following a grid at `bpm`, at Pulse Breath 1:
    /// the times a second it turns between swelling and settling, and its most, a share of
    /// each particle's distance.
    static func breathSwell(bpm: Float, period: Int = 1, seconds: Float = 8) -> (
        turns: Float, most: Float, travel: Float
    ) {
        var clock = BeatClock()
        let grid = 60 / bpm
        var swells: [Float] = []
        for frame in 0..<Int(seconds / step) {
            let beat = Double(Float(frame) * step / grid)
            _ = clock.follow(beat: beat, beatSeconds: grid, dt: step)
            swells.append(PulseBreath.swelled(Director.breath(1, clock, period: period)))
        }
        let rates = zip(swells.dropFirst(), swells).map { $0 - $1 }.filter { $0 != 0 }
        let turns = zip(rates.dropFirst(), rates).filter { ($0 > 0) != ($1 > 0) }.count
        let travel = rates.reduce(0) { $0 + abs($1) }
        return (Float(turns) / seconds, swells.max() ?? 0, travel / seconds)
    }

    /// The longer the pulse's period (ADR 0429), the shallower and slower the breath: over 32
    /// s at 120 BPM its deepest swell and its travel a second, out and back, fall from a beat
    /// to a bar to 4 bars, and a bar's breath turns a quarter as often as a beat's. Fails if
    /// the renderer leaves out the period's depth (`breath.w`), or the period is not read.
    @Test func theLongerThePeriodTheGentlerTheBreath() {
        let swells = [1, 4, 16].map { Self.breathSwell(bpm: 120, period: $0, seconds: 32) }
        for (shorter, longer) in zip(swells, swells.dropFirst()) {
            #expect(longer.most < shorter.most, "\(swells)")
            #expect(longer.travel < shorter.travel, "\(swells)")
        }
        #expect(abs(swells[1].turns - swells[0].turns / 4) <= 0.1, "\(swells)")
    }

    /// A breath of one beat with Breath on the Beat whole is at its most a fifth into each
    /// beat, not at its middle, and swells no faster than at 0; a breath over a bar is the same
    /// at both. Fails if the renderer's swell doesn't follow the depth the warp cuts
    /// (`breath.w`), or the warp is left out.
    @Test func aBreathOfABeatIsOutOnTheBeat() {
        func swell(onBeat: Float, period: Int) -> (tops: [Float], fastest: Float) {
            var clock = BeatClock()
            let grid: Float = 0.5
            var (tops, fastest, last, best, top): ([Float], Float, Float, Float, Float) =
                ([], 0, 0, 0, 0)
            var beats = clock.beats
            for frame in 0..<Int(8 / Self.step) {
                let beat = Double(Float(frame) * Self.step / grid)
                _ = clock.follow(beat: beat, beatSeconds: grid, dt: Self.step)
                let swelled = PulseBreath.swelled(
                    Director.breath(1, clock, period: period, onBeat: onBeat))
                if clock.beats != beats {
                    if frame > 60 { tops.append(top) }
                    (beats, best) = (clock.beats, 0)
                }
                if swelled > best { (best, top) = (swelled, clock.phase) }
                if frame > 0 { fastest = max(fastest, abs(swelled - last)) }
                last = swelled
            }
            return (tops, fastest)
        }
        let on = swell(onBeat: 1, period: 1)
        let old = swell(onBeat: 0, period: 1)
        #expect(!on.tops.isEmpty && on.tops.allSatisfy { abs($0 - 0.2) < 0.03 }, "\(on.tops)")
        #expect(old.tops.allSatisfy { abs($0 - 0.5) < 0.03 }, "\(old.tops)")
        #expect(on.fastest <= old.fastest * 1.01, "\(on.fastest) against \(old.fastest)")
        #expect(swell(onBeat: 1, period: 4).fastest == swell(onBeat: 0, period: 4).fastest)
    }

    /// On a clock locked at 180 BPM the breath turns between swelling and settling no more
    /// often than at 120 (ADR 0380), where a swell and settle on each beat, about 6 turns a
    /// second, flickered, and it swells no further than the clock's own beat lets it (ADR
    /// 0357). Fails if the breath isn't folded on a fast clock, or the fold's longer breath
    /// swells deeper.
    @Test func theBreathDoesntFlickerOnAFastClock() {
        let fast = Self.breathSwell(bpm: 180)
        let ordinary = Self.breathSwell(bpm: 120)
        #expect(fast.turns <= ordinary.turns, "\(fast.turns) turns a second against \(ordinary)")
        let deepest = PulseBreath.depth * (60 / 180) / PulseBreath.slowest
        #expect(fast.most <= deepest * 1.0001, "\(fast.most) against \(deepest)")
    }

    /// At 90 to 140 BPM the breath is one a beat, its phase the clock's, frame for frame, as
    /// before the fold (ADR 0380). Fails if the fold reaches a beat of 0.43 s or longer.
    @Test func theBreathAtAnOrdinaryTempoIsOneABeat() {
        for bpm: Float in [90, 120, 140] {
            var clock = BeatClock()
            let grid = 60 / bpm
            for frame in 0..<Int(8 / Self.step) {
                let beat = Double(Float(frame) * Self.step / grid)
                _ = clock.follow(beat: beat, beatSeconds: grid, dt: Self.step)
                let breath = Director.breath(0.7, clock)
                guard breath == SIMD4(0.7, clock.phase, clock.beatSeconds, 1) else {
                    Issue.record("\(breath) at \(bpm) BPM, the clock's phase \(clock.phase)")
                    break
                }
            }
        }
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
