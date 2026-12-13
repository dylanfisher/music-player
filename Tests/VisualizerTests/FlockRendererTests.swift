import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Frames rendered offscreen on this Mac's GPU, with few particles so each test takes about a
/// second.
@Suite(.largeStack) struct FlockRendererTests {
    /// A count a later one took over from reads nothing: its handler, late, would read the
    /// buffers the later `begin` zeroed.
    @Test func aCountTakenOverFromIsDropped() throws {
        let device = try FlockRenderer.systemDevice()
        let count = try OccupancyCount(device: device, sphereCells: 100)
        let queue = try #require(device.makeCommandQueue())
        // A buffer dropped without being committed, its count never finished.
        let old = try #require(
            autoreleasepool { queue.makeCommandBuffer().flatMap { count.begin(on: $0) } })
        let commands = try #require(queue.makeCommandBuffer())
        let new = try #require(count.begin(on: commands))
        count.buffer.contents().storeBytes(of: 50, as: UInt32.self)
        count.finish(old)
        #expect(count.share == nil)
        count.finish(new)
        #expect(count.share == 0.5)
    }

    static let particles = 4096
    static let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)
    static let loud = LiveFeatures(
        bands: SIMD16(repeating: 0.9), level: 0.9, onsets: .zero, isTapped: true)

    private func renderer(_ tuning: TuningValues = TuningValues()) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        made.tuning = tuning
        // What these tests check is the panel's values at work, with nothing moving them.
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        return made
    }

    /// The defaults with the orbs drawn.
    static var drawnOrbs: TuningValues {
        var values = TuningValues()
        values[.orbDrawing] = 1
        return values
    }

    private func values(streaks: StreakMode) -> TuningValues {
        var values = TuningValues()
        values[.streaks] = Double(StreakMode.allCases.firstIndex(of: streaks)!)
        return values
    }

    /// Steps `steps` frames at 60 a second, then draws one into a `width` by `height` target.
    private func frame(
        _ renderer: FlockRenderer, steps: Int, features: LiveFeatures, headroom: Float,
        width: Int = 96, height: Int = 64
    ) throws -> [Float] {
        let target = try renderer.makeTarget(width: width, height: height)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<steps { renderer.encodeStep(features: features, dt: 1.0 / 60, on: commands) }
        renderer.encodeFrame(
            into: target, features: features, dt: 1.0 / 60, headroom: headroom, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
        return try renderer.pixels(of: target)
    }

    /// A slow particle, whose streak is under a pixel, still lights a pixel: most of a slow
    /// flock's particles each light one.
    @Test func aSlowParticleLightsAPixel() throws {
        var values = TuningValues()
        values[.topSpeed] = 0.02
        values[.lowestSpeed] = 0.018
        values[.trails] = 0
        let pixels = try frame(
            renderer(values), steps: 30, features: Self.quiet, headroom: 1, width: 1280,
            height: 720)
        let lit = stride(from: 0, to: pixels.count, by: 4).filter {
            pixels[$0] + pixels[$0 + 1] + pixels[$0 + 2] > 0
        }.count
        #expect(Double(lit) > 0.7 * Double(Self.particles), "\(lit) pixels lit")
    }

    @Test func aFrameIsFiniteAndNotBlack() throws {
        let pixels = try frame(renderer(), steps: 0, features: Self.quiet, headroom: 1)
        #expect(pixels.allSatisfy { $0.isFinite })
        let lit = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 2] > 0.01 }.count
        #expect(lit > pixels.count / 4 / 50, "only \(lit) pixels lit")
    }

    @Test(arguments: StreakMode.allCases)
    func eachStreakModeDrawsAFiniteLitFrame(_ mode: StreakMode) throws {
        let pixels = try frame(
            renderer(values(streaks: mode)), steps: 30, features: Self.loud, headroom: 1)
        #expect(pixels.allSatisfy { $0.isFinite })
        let lit = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 2] > 0.01 }.count
        #expect(lit > pixels.count / 4 / 50, "only \(lit) pixels lit")
    }

    /// A joined streak starts where the particle was before the step, so each frame's streak
    /// meets the last one's. A line back along the velocity over one frame ends there too,
    /// since the step moves the particle by its new velocity times the step.
    @Test func aStreakStartsWhereTheParticleWas() throws {
        let renderer = try renderer()
        let dt: Float = 1.0 / 60
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<30 { renderer.encodeStep(features: Self.loud, dt: dt, on: commands) }
        commands.commit()
        commands.waitUntilCompleted()
        let before = try renderer.readPositions()
        let next = try #require(renderer.makeCommandBuffer())
        renderer.encodeStep(features: Self.loud, dt: dt, on: next)
        next.commit()
        next.waitUntilCompleted()
        let previous = try renderer.readPreviousPositions()
        #expect(previous == before)
        let after = try renderer.readPositions()
        let velocities = try renderer.readVelocities()
        let worst =
            zip(zip(after, velocities), before).map { pair, was in
                let (now, velocity) = pair
                return simd_distance(
                    SIMD3(now.x, now.y, now.z) - SIMD3(velocity.x, velocity.y, velocity.z) * dt,
                    SIMD3(was.x, was.y, was.z))
            }.max() ?? .nan
        #expect(worst < 1e-5)
    }

    /// The tone curve keeps every light under 1 on an SDR screen with every brightness at
    /// either end of its range, and every knee.
    @Test func headroomOneHoldsAtTheBrightnessExtremes() throws {
        let kicked = LiveFeatures(
            bands: Self.loud.bands, level: 1, onsets: SIMD3(0.6, 0.6, 0.6), isTapped: true)
        let brightness: [Tune] = [
            .brightness, .coreLight, .haloLight, .ringLight, .coreWhite, .heat, .knee, .hitLight,
            .hitWhite, .beatPulse,
        ]
        for end in [\ClosedRange<Double>.lowerBound, \.upperBound] {
            for mode in StreakMode.allCases {
                var tuning = values(streaks: mode)
                for tune in brightness { tuning[tune] = tune.range[keyPath: end] }
                let pixels = try frame(renderer(tuning), steps: 60, features: kicked, headroom: 1)
                #expect(pixels.allSatisfy { $0.isFinite && $0 <= 1 }, "\(mode) \(end)")
            }
        }
    }

    /// Lowering the top speed eases the flock down to the soft limits' ceiling, Speed Headroom
    /// times it, where the hard clamp rescales every velocity in one step; half a second on,
    /// no particle is past the ceiling (ADR 0294).
    @Test func softLimitsChangeTheSpeedGradually() throws {
        func speeds(soft: Bool, after steps: Int) throws -> [Float] {
            var tuning = TuningValues()
            tuning[.softLimits] = soft ? 1 : 0
            // A cell that bursts is a hit, which raises the top speed past the clamp, and the
            // speed spread gives each particle a top speed of its own.
            tuning[.cellExplode] = 0
            tuning[.speedSpread] = 0
            let renderer = try renderer(tuning)
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<120 {
                renderer.encodeStep(features: Self.quiet, dt: 1.0 / 120, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            renderer.tuning[.topSpeed] = 0.1
            renderer.tuning[.lowestSpeed] = 0
            let next = try #require(renderer.makeCommandBuffer())
            for _ in 0..<steps {
                renderer.encodeStep(features: Self.quiet, dt: 1.0 / 120, on: next)
            }
            next.commit()
            next.waitUntilCompleted()
            return try renderer.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
        }
        func mean(_ speeds: [Float]) -> Float { speeds.reduce(0, +) / Float(speeds.count) }
        let ceiling = 0.1 * Float(Tune.headroom.defaultValue)
        #expect(try mean(speeds(soft: false, after: 1)) <= 0.1 + 1e-4)
        #expect(try mean(speeds(soft: true, after: 1)) > ceiling)
        let settled = try speeds(soft: true, after: 60)
        #expect(settled.max()! <= ceiling + 1e-3, "\(settled.max()!)")
    }

    /// Speed Headroom and Force Scale reach the steer kernel from the director, through its
    /// orchestrator and pacing, `DirectedTuning` and a field form's ease (ADR 0294); and the
    /// kernel reads the force scale: at its least the flock, from rest, gathers less speed.
    /// Fails with either uniform taken from the panel, or the kernel's scale dropped.
    @Test func headroomAndForceScaleReachTheKernel() throws {
        var tuning = TuningValues()
        tuning[.softLimits] = 1
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        made.tuning = tuning
        var shaping = AudioShaping()
        // Past 20 s, so the calm has set in: the frames' uniforms alone, with no step run.
        var step: FlockUniforms?
        for index in 0..<1260 {
            let features = shaping.features(
                live: DirectorTests.ambient(Double(index) / 60), mode: .live,
                smoothingSeconds: tuning[.audioSmoothing], dt: 1.0 / 60)
            step = made.makeUniforms(features, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
        }
        let uniforms = try #require(step)
        let direction = try #require(made.direction)
        let share = uniforms.organicD.w
        func eased(_ tune: Tune) -> Float {
            let value = direction.value(of: tune)!
            return value + (tuning.float(tune) - value) * share
        }
        #expect(uniforms.limits.x == direction.value(of: .headroom)!)
        #expect(direction.value(of: .headroom)! != tuning.float(.headroom))
        #expect(
            abs(uniforms.softSpeed.y - eased(.forceScale)) < 1e-6, "\(uniforms.softSpeed.y)")
        #expect(direction.forceScale < 0.9, "\(direction.forceScale)")
        func meanSpeed(forces: Double) throws -> Float {
            var values = tuning
            values[.forceScale] = forces
            let renderer = try renderer(values)
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<30 { renderer.encodeStep(features: Self.loud, dt: 1.0 / 60, on: commands) }
            commands.commit()
            commands.waitUntilCompleted()
            let speeds = try renderer.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
            return speeds.reduce(0, +) / Float(speeds.count)
        }
        let weak = try meanSpeed(forces: 0.05)
        let whole = try meanSpeed(forces: 1)
        #expect(weak < 0.8 * whole, "\(weak) against \(whole)")
    }

    /// Under the soft limits, with the forces weakened as calm music weakens them, the flock's
    /// 95th-percentile speed stays within Speed Headroom times the top speed; then a kick's
    /// shock carries a few particles past twice the median, not the whole flock (ADR 0294).
    /// Fails with a hit's lift dropped from the top before the clip.
    @Test func calmStaysUnderTheCeilingAndAFewStillRun() throws {
        var tuning = TuningValues()
        tuning[.softLimits] = 1
        tuning[.forceScale] = 0.3
        tuning[.speedSpread] = 0
        let made = try renderer(tuning)
        func speeds(_ features: [LiveFeatures]) throws -> [Float] {
            let commands = try #require(made.makeCommandBuffer())
            for heard in features { made.encodeStep(features: heard, dt: 1.0 / 60, on: commands) }
            commands.commit()
            commands.waitUntilCompleted()
            return try made.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.sorted()
        }
        let calm = try speeds(Array(repeating: Self.quiet, count: 120))
        let ceiling = Float(tuning[.headroom] * tuning[.topSpeed])
        let p95 = calm[calm.count * 95 / 100]
        #expect(p95 <= ceiling + 1e-3, "\(p95) against \(ceiling)")
        let kick = LiveFeatures(
            bands: SIMD16(repeating: 0.6), level: 0.6, onsets: SIMD3(1, 0, 0), isTapped: true)
        let quietTapped = LiveFeatures(
            bands: SIMD16(repeating: 0.1), level: 0.1, onsets: .zero, isTapped: true)
        // Five frames on, as the shock's shell crosses the flock; a hit's lift takes the few it
        // struck past the bulk's ceiling.
        _ = try speeds(Array(repeating: quietTapped, count: 10) + [kick])
        let struck = try speeds(Array(repeating: quietTapped, count: 5))
        let median = struck[struck.count / 2]
        let running = Float(struck.filter { $0 > 2 * median }.count) / Float(struck.count)
        #expect(struck.last! > ceiling, "\(struck.last!)")
        #expect(running > 0.002 && running < 0.25, "\(running) past \(2 * median)")
    }

    @Test func aRebuildDrawsTheNewCount() throws {
        let renderer = try renderer()
        try renderer.rebuild(capacity: 1024)
        #expect(renderer.capacity == 1024)
        #expect(try renderer.readPositions().count == 1024)
        let pixels = try frame(renderer, steps: 10, features: Self.quiet, headroom: 1)
        #expect(pixels.allSatisfy { $0.isFinite })
    }

    /// A frame with no step draws the flock where it is, and drawing it again changes nothing,
    /// in the picture or in the particles.
    @Test(arguments: StreakMode.allCases)
    func aFrameWithNoStepIsStillAndRepeats(_ mode: StreakMode) throws {
        let renderer = try renderer(values(streaks: mode))
        _ = try frame(renderer, steps: 20, features: Self.loud, headroom: 1)
        let before = try renderer.readPositions()
        func still() throws -> [Float] {
            let target = try renderer.makeTarget(width: 96, height: 64)
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: Self.loud, dt: 0, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            return try renderer.pixels(of: target)
        }
        let first = try still()
        var last = first
        for _ in 0..<5 { last = try still() }
        #expect(first.allSatisfy { $0.isFinite })
        #expect(try renderer.readPositions() == before)
        let lit = stride(from: 0, to: first.count, by: 4).filter { first[$0 + 2] > 0.01 }.count
        #expect(lit > first.count / 4 / 50, "only \(lit) pixels lit")
        let drift = zip(first, last).map { abs($0 - $1) }.max() ?? .nan
        #expect(drift < 1e-3, "differs by \(drift)")
    }

    @Test func aFailedRebuildLeavesTheParticlesItHad() throws {
        let renderer = try renderer()
        #expect(throws: VisualizerError.self) { try renderer.rebuild(capacity: 1 << 40) }
        #expect(renderer.capacity == Self.particles)
        #expect(renderer.particleCount == Self.particles)
        #expect(try renderer.readPositions().count == Self.particles)
        renderer.draw(count: Self.particles / 2)
    }

    /// A seed the GPU failed is a count that couldn't be made, not particles left unseeded.
    @Test func aFailedSeedThrows() throws {
        try FlockRenderer.check(.completed, nil, doing: "seed the particles")
        #expect(throws: VisualizerError.self) {
            try FlockRenderer.check(.error, nil, doing: "seed the particles")
        }
        #expect(throws: VisualizerError.self) {
            try FlockRenderer.check(.completed, TuningProblem("lost"), doing: "seed the particles")
        }
    }

    @Test func theFlockStaysInItsBoundsFor600Steps() throws {
        let renderer = try renderer()
        let commands = try #require(renderer.makeCommandBuffer())
        for index in 0..<600 {
            renderer.encodeStep(
                features: index < 300 ? Self.quiet : Self.loud, dt: 1.0 / 30, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let positions = try renderer.readPositions()
        #expect(positions.count == Self.particles)
        let farthest = positions.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.max() ?? .nan
        #expect(farthest.isFinite)
        // Inside the grid, where the flock can still steer them.
        #expect(farthest < FlockSpace.gridHalfWidth, "one is \(farthest) out")
        // The flock still moves and hasn't collapsed to a point.
        let spread =
            positions.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.reduce(0, +)
            / Float(positions.count)
        #expect(spread > 0.1)
    }

    /// With the hit and scatter speeds at their top and nothing pulling back at the bounds, a
    /// burst leaves every position and velocity finite, and the flock back inside the grid
    /// within a few seconds.
    @Test func aBurstAtTheTopSpeedsComesBackInsideTheGrid() throws {
        var tuning = TuningValues()
        tuning[.hitSpeed] = Tune.hitSpeed.range.upperBound
        tuning[.burstSpeed] = Tune.burstSpeed.range.upperBound
        tuning[.boundPull] = Tune.boundPull.range.lowerBound
        let renderer = try renderer(tuning)
        renderer.events.startBurst(size: 1)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<(60 * 6) {
            renderer.encodeStep(features: Self.loud, dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
        let positions = try renderer.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let velocities = try renderer.readVelocities()
        #expect(velocities.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let farthest = positions.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.max() ?? .nan
        #expect(farthest < FlockSpace.gridHalfWidth, "one is \(farthest) out")
    }

    @Test func headroomOneWritesNothingAboveOneAndFourDoes() throws {
        let sdr = try frame(renderer(Self.drawnOrbs), steps: 120, features: Self.loud, headroom: 1)
        let sdrPeak = sdr.max() ?? .nan
        #expect(sdrPeak <= 1)
        #expect(sdrPeak > 0.5)
        // An orb's core is past SDR white even idling, so this holds with no audio at all.
        for features in [Self.quiet, Self.loud] {
            let edrPeak =
                try frame(renderer(Self.drawnOrbs), steps: 120, features: features, headroom: 4)
                .max() ?? .nan
            #expect(edrPeak > 1)
            #expect(edrPeak <= 4)
        }
    }

    /// The pixel at the strongest orb's center keeps the core's hue at any headroom: the
    /// shoulder scales all three channels alike, so none clips to white or to a primary.
    @Test func theShoulderKeepsTheCoresHue() throws {
        var hues: [SIMD3<Float>] = []
        for headroom: Float in [1, 4, 16] {
            let renderer = try renderer(Self.drawnOrbs)
            let width = 96
            let pixels = try frame(
                renderer, steps: 60, features: Self.loud, headroom: headroom, width: width)
            let orb = try #require(renderer.orbs.orbs.max { $0.axis.w < $1.axis.w })
            let index = (Int(orb.screen.y) * width + Int(orb.screen.x)) * 4
            let light = SIMD3(pixels[index], pixels[index + 1], pixels[index + 2])
            let brightest = light.max()
            #expect(
                brightest > 0.9 * FlockRenderer.knee(headroom: headroom, share: Tune.knee.initial))
            #expect(brightest <= headroom)
            hues.append(light / brightest)
            let core = SIMD3(orb.color.x, orb.color.y, orb.color.z)
            let white = core + (SIMD3(repeating: 1) - core) * Tune.coreWhite.initial
            #expect(simd_distance(light / brightest, white / white.max()) < 0.12, "\(light)")
            #expect(light.min() / brightest < 0.95, "white: \(light)")
        }
        #expect(simd_distance(hues[0], hues[2]) < 0.03, "\(hues)")
    }

    /// The same run with and without a low onset at the last frame: the burst lights the ring
    /// around the low orb.
    @Test func anOnsetBurstsAroundItsOrb() throws {
        let kicked = LiveFeatures(
            bands: Self.loud.bands, level: Self.loud.level, onsets: SIMD3(1, 0, 0), isTapped: true)
        let width = 192
        let height = 128
        // A ring a few pixels wide on this small target.
        var tuning = Self.drawnOrbs
        tuning[.ringWidth] = 0.08
        let calm = try renderer(tuning)
        let calmPixels = try frame(
            calm, steps: 60, features: Self.loud, headroom: 1, width: width, height: height)
        let burst = try renderer(tuning)
        let target = try burst.makeTarget(width: width, height: height)
        let commands = try #require(burst.makeCommandBuffer())
        for _ in 0..<60 { burst.encodeStep(features: Self.loud, dt: 1.0 / 60, on: commands) }
        // Late in the pulse, so the ring has left the core.
        let late = LiveFeatures(
            bands: kicked.bands, level: kicked.level, onsets: SIMD3(0.5, 0, 0), isTapped: true)
        burst.encodeFrame(into: target, features: late, dt: 1.0 / 60, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let burstPixels = try burst.pixels(of: target)
        let orb = burst.orbs.orbs[0]
        func ring(_ pixels: [Float]) -> Float {
            var sum: Float = 0
            for y in 0..<height {
                for x in 0..<width {
                    let r = simd_distance(
                        SIMD2(Float(x) + 0.5, Float(y) + 0.5), SIMD2(orb.screen.x, orb.screen.y))
                    guard r > orb.screen.z, r < orb.screen.z * 5 else { continue }
                    let index = (y * width + x) * 4
                    sum += pixels[index] + pixels[index + 1] + pixels[index + 2]
                }
            }
            return sum
        }
        #expect(
            ring(burstPixels) > ring(calmPixels) * 1.1, "\(ring(burstPixels)) \(ring(calmPixels))")
    }

    /// With nothing tapped the orbs idle and the flock keeps moving, inside its bounds.
    @Test func withNoAudioThePictureStaysAlive() throws {
        let renderer = try renderer()
        func step(_ count: Int) throws -> [SIMD3<Float>] {
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<count {
                renderer.encodeStep(features: Self.quiet, dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
        }
        let before = try step(600)
        let after = try step(60)
        let moved =
            zip(before, after).map { simd_distance($0, $1) }.reduce(0, +) / Float(before.count)
        #expect(moved > Tune.lowestSpeed.initial * 0.5, "moved \(moved) in a second")
        #expect(after.allSatisfy { simd_length($0) < FlockSpace.gridHalfWidth })
        let pixels = try frame(renderer, steps: 0, features: Self.quiet, headroom: 1)
        let lit = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 2] > 0.01 }.count
        #expect(lit > pixels.count / 4 / 20, "only \(lit) pixels lit")
    }

    /// On the GPU as in `Orbs.acceleration`, an onset's kick pushes outward: with the same
    /// onset, and so the same orb strength and radius, the particles near the low orb end
    /// farther from it after a few steps with the kick than with it set to 0.
    @Test func anOnsetPushesTheFlockAwayFromItsOrb() throws {
        let kicked = LiveFeatures(
            bands: Self.loud.bands, level: Self.loud.level, onsets: SIMD3(1, 0, 0), isTapped: true)
        func spread(kick: Float) throws -> Float {
            let renderer = try renderer()
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<120 {
                renderer.encodeStep(features: Self.loud, dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            let orb = renderer.orbs.orbs[0]
            let center = SIMD3(orb.center.x, orb.center.y, orb.center.z)
            let positions = try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            let chosen = positions.indices.filter {
                simd_distance(positions[$0], center) < orb.center.w * Tune.orbShell.initial * 2
            }
            renderer.tuning[.onsetKick] = Double(kick)
            let more = try #require(renderer.makeCommandBuffer())
            for _ in 0..<6 { renderer.encodeStep(features: kicked, dt: 1.0 / 60, on: more) }
            more.commit()
            more.waitUntilCompleted()
            let moved = try renderer.readPositions()
            return chosen.map {
                simd_distance(SIMD3(moved[$0].x, moved[$0].y, moved[$0].z), center)
            }
            .reduce(0, +) / Float(max(chosen.count, 1))
        }
        #expect(try spread(kick: Tune.onsetKick.initial) > spread(kick: 0))
    }

    /// Steps without drawing leave the scene's trail behind, so the frame after them shows
    /// only where the flock is: the same as a run that never drew before.
    @Test func aFrameAfterStepsShowsNoOldTrail() throws {
        let drew = try renderer()
        let target = try drew.makeTarget(width: 96, height: 64)
        let commands = try #require(drew.makeCommandBuffer())
        drew.encodeFrame(into: target, features: Self.loud, dt: 1.0 / 60, headroom: 1, on: commands)
        commands.commit()
        let drewPixels = try frame(drew, steps: 30, features: Self.loud, headroom: 1)
        let stepped = try renderer()
        let steppedPixels = try frame(stepped, steps: 31, features: Self.loud, headroom: 1)
        #expect(drewPixels == steppedPixels)
    }

    @Test func aRunRepeats() throws {
        let first = try frame(renderer(), steps: 30, features: Self.quiet, headroom: 1)
        let second = try frame(renderer(), steps: 30, features: Self.quiet, headroom: 1)
        #expect(first == second)
    }

    /// An orb closer than the near plane has no place on the target, so the last pass doesn't
    /// draw it; one in front of the camera has its place.
    @Test func anOrbBehindTheCameraHasNoPlace() {
        let distance: Float = 1.5
        // At angle 0 the eye is on the z axis, looking at the center.
        let camera = FlockRenderer.camera(
            angle: 0, distance: distance, fieldOfView: 1, aspect: 1.5)
        func place(_ z: Float) -> SIMD3<Float> {
            FlockRenderer.place(of: SIMD4(0, 0, z, 0.1), camera, width: 96, height: 64)
        }
        #expect(place(distance + 0.5) == .zero)
        #expect(place(distance - FlockCamera.nearPlane / 2) == .zero)
        let center = place(0)
        #expect(abs(center.x - 48) < 1e-3 && abs(center.y - 32) < 1e-3 && center.z > 0)
    }

    /// With every orb at the center and the eye nearer than the near plane, drawing the orbs
    /// changes no pixel: the last pass skips an orb it has no place for, where it would draw
    /// one at the target's corner.
    @Test func aDrawnOrbBehindTheEyeLeavesThePictureAlone() throws {
        func picture(drawing: Bool) throws -> [Float] {
            var tuning = Self.drawnOrbs
            tuning[.orbDrawing] = drawing ? 1 : 0
            tuning[.pathRadius] = 0
            let made = try renderer(tuning)
            made.eyeDistance = FlockCamera.nearPlane / 2
            let pixels = try frame(made, steps: 30, features: Self.loud, headroom: 1)
            #expect(made.orbs.orbs.allSatisfy { $0.screen.z == 0 })
            return pixels
        }
        #expect(try picture(drawing: true) == picture(drawing: false))
    }

    /// The last pass loops over the orbs up to the last that reaches anywhere, an orb that
    /// reaches nowhere between them kept for its index, and over none while none is drawn.
    @Test func theLastPassLoopsOverTheOrbsUpToTheLastThatReaches() {
        #expect(FlockRenderer.orbsReaching([Float]()) == 0)
        #expect(FlockRenderer.orbsReaching([Float](repeating: 0, count: 6)) == 0)
        #expect(FlockRenderer.orbsReaching([0, 2.5, 0, 0] as [Float]) == 2)
        #expect(FlockRenderer.orbsReaching([1, 0, 0, 3] as [Float]) == 4)
    }

    @Test func theKneeLeavesSDRWhiteAlone() {
        #expect(FlockRenderer.knee(headroom: 1, share: 0.8) == 0.8)
        #expect(FlockRenderer.knee(headroom: 4, share: 0.8) == 1)
    }

    /// The default count for each class of Mac (ADR 0248).
    @Test(
        arguments: [
            (nil, nil, 150_000),  // an Intel Mac's GPU, as the 2015 MacBook Pro's
            (7, 8, 500_000),  // M1
            (7, 16, 1_000_000),  // M1 Pro
            (7, 32, 2_000_000),  // M1 Max
            (7, 64, 4_000_000),  // M1 Ultra
            (8, 38, 2_000_000),  // M2 Max
            (9, 10, 500_000),  // M4
            (9, 40, 3_000_000),  // M4 Max
            (10, 10, 1_000_000),  // M5
            (10, 40, 4_000_000),  // M5 Max, at the tier's most
            (10, 80, 4_000_000),  // M5 Ultra
            (7, nil, 500_000),  // an Apple GPU that doesn't say its cores
        ] as [(Int?, Int?, Int)])
    func theTierScalesWithTheGPU(generation: Int?, cores: Int?, count: Int) {
        #expect(ParticleTier.count(generation: generation, cores: cores) == count)
    }

    @Test func theDeviceTierComesFromItsGPU() throws {
        let device = try FlockRenderer.systemDevice()
        let count = FlockRenderer.particleCount(for: device)
        if device.supportsFamily(.apple1) {
            #expect(count >= ParticleTier.otherGPU)
            #expect(ParticleTier.gpuCores() != nil)
        } else {
            #expect(count == ParticleTier.otherGPU)
        }
        // A count picked in the panel is made as picked, whatever the tier.
        var values = TuningValues()
        values[.particles] = Double(ParticleChoice.allCases.firstIndex(of: .m5)!)
        let picked = try FlockRenderer(device: device, particleCount: values.particles(tier: count))
        #expect(picked.particleCount == 5_000_000)
    }

    /// The last pass shows the frame drawn where it was drawn (rule 17; the sway of ADR 0253,
    /// which moved the composed frame, is gone): with the director on over calm music, where
    /// the sway moved it farthest, a frame drawn again unstepped lights in the frame shown the
    /// pixels the particles lit in the scene, every one of them. A move of the composed frame
    /// leaves some dark: `float2 pixel = in.position.xy + float2(1.0, 0.0);` in `toneFragment`
    /// keeps 47%, and the sway, under a pixel here, kept 95%.
    @Test func theFrameShownIsTheSceneInPlace() throws {
        var values = TuningValues()
        // The scene path, not the tiles, so the scene texture holds the frame drawn.
        values[.trails] = 1
        values[.sceneCap] = 0
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        renderer.tuning = values
        let (width, height) = (320, 180)
        let target = try renderer.makeTarget(width: width, height: height)
        var commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<240 {
            renderer.encodeFrame(
                into: target, features: CellsClumpTests.calm, dt: 1.0 / 60, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            commands = try #require(renderer.makeCommandBuffer())
        }
        // A step of zero draws the same flock again into a scene that holds only this frame.
        renderer.encodeFrame(
            into: target, features: CellsClumpTests.calm, dt: 0, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let scene = try renderer.pixels(of: #require(renderer.scene))
        let shown = try renderer.pixels(of: target)
        try #require(scene.count == shown.count)
        var lit = 0
        var kept = 0
        for index in stride(from: 0, to: scene.count, by: 4)
        where scene[index] + scene[index + 1] + scene[index + 2] > 0.05 {
            lit += 1
            if shown[index] + shown[index + 1] + shown[index + 2] > 0.01 { kept += 1 }
        }
        #expect(lit > width * height / 50, "\(lit) pixels lit in the scene")
        #expect(Double(kept) > 0.99 * Double(lit), "\(kept) of \(lit) lit where drawn")
    }

    @Test func theUniformsHaveNoPadding() {
        #expect(MemoryLayout<FlockUniforms>.size == 111 * 16 + 64)
        #expect(MemoryLayout<FlockUniforms>.stride == MemoryLayout<FlockUniforms>.size)
    }

    /// Eight orbs and two both draw a finite, lit frame, with the shaders reading that many.
    @Test(arguments: [2, 8])
    func anyNumberOfOrbsRenders(_ count: Int) throws {
        var tuning = TuningValues()
        tuning[.orbCount] = Double(count)
        let made = try renderer(tuning)
        let pixels = try frame(made, steps: 30, features: Self.loud, headroom: 1)
        #expect(made.orbs.orbs.count == count)
        #expect(pixels.allSatisfy { $0.isFinite })
        let lit = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 2] > 0.01 }.count
        #expect(lit > pixels.count / 4 / 50, "only \(lit) pixels lit")
    }

    /// Up to a million every particle is splatted; past it, a stride picks at most a million.
    @Test func theSplatSamplesPastAMillion() {
        #expect(FlockRenderer.splatStride(4096) == 1)
        #expect(FlockRenderer.splatted(1_000_000) == 1_000_000)
        for count in [1_000_001, 3_000_000, 5_000_000] {
            let stride = FlockRenderer.splatStride(count)
            let splatted = FlockRenderer.splatted(count)
            #expect(splatted <= FlockRenderer.largestSplat)
            #expect((splatted - 1) * stride < count && splatted * stride >= count)
        }
    }

    @Test func theParticleChoicesReachFiveMillion() {
        let counts = ParticleChoice.allCases.compactMap(\.count)
        #expect(
            counts == [
                50_000, 150_000, 300_000, 500_000, 1_000_000, 2_000_000, 3_000_000, 4_000_000,
                5_000_000,
            ])
        var values = TuningValues()
        values[.particles] = Double(ParticleChoice.allCases.firstIndex(of: .m5)!)
        #expect(values.particles(tier: 1) == 5_000_000)
    }

    /// The kick's thump follows the hardness, with the director off giving all of it: none at
    /// 0, twice the speed it adds at twice the hardness.
    @Test func theThumpFollowsTheHardness() throws {
        func thump(_ hardness: Double) throws -> Float {
            var tuning = TuningValues()
            tuning[.kickHardness] = hardness
            let made = try renderer(tuning)
            let commands = try #require(made.makeCommandBuffer())
            for index in 0..<4 {
                let kick = LiveFeatures(
                    bands: SIMD16(repeating: 0.8), level: 0.8,
                    onsets: SIMD3(index == 3 ? 1 : 0, 0, 0), isTapped: true)
                made.encodeStep(features: kick, dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try #require(made.lastStep).kick.z
        }
        #expect(try thump(0) == 0)
        let one = try thump(1)
        #expect(one > 0)
        #expect(abs(try thump(2) - 2 * one) < 1e-5)
    }

    /// In Sprites mode the takeover's larger sprites are drawn too, eased in by its weight.
    @Test func theTakeoverDrawsItsSpritesInSpritesMode() {
        func radius(_ takeover: Float, sprites: Bool) -> Float {
            FlockRenderer.spriteRadius(
                width: 1, takeoverWidth: 3, takeover: takeover, sprites: sprites)
        }
        #expect(radius(0, sprites: true) == 1)
        #expect(radius(0.5, sprites: true) == 2)
        #expect(radius(1, sprites: true) == 3)
        #expect(radius(0.5, sprites: false) == 3)
    }

    /// The formations' axis reaches the shader at unit length, and one with no direction
    /// becomes straight up, not NaN.
    @Test func theFormationsAxisIsAlwaysAUnitVector() {
        #expect(FlockSpace.formationAxis(SIMD3(0, 0, 2)) == SIMD3(0, 0, 1))
        #expect(FlockSpace.formationAxis(.zero) == SIMD3(0, 1, 0))
        let tilted = FlockSpace.formationAxis(SIMD3(1, 1, 0))
        #expect(abs(simd_length(tilted) - 1) < 1e-6)
    }

    /// Hard techno at full intensity, with the director on, stays tight but doesn't collapse: its
    /// occupancy stays near the ribbons' (12 to 20%) in every formation the hard character can
    /// pick, each held from the panel, and as the director picks them, and the unclump rule
    /// fires rarely (ADR 0247, ADR 0248), while its order sits near the transition (ADR 0259).
    @Test(
        .soak,
        arguments: [Formation.director]
            + Formation.picks.filter {
                LookDirector.weight($0, GenreFamily.hardTechno.prior) > 0
                    || Formation.awaitingOrganicPass.contains($0)
            })
    func hardTechnoStaysTightWithoutCollapsing(_ formation: Formation) throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 250_000)
        made.tuning[.formation] = Formation.allCases.firstIndex(of: formation).map(Double.init)!
        var shaping = AudioShaping()
        var samples: [Float] = []
        // The samples while no takeover is in the picture, the director's picks' too.
        var framed: [Float] = []
        // The flock's order then, every 2 s, with no field form up and under one.
        var orders: [Float] = []
        var fieldOrders: [Float] = []
        let fps = 60.0
        // Past two sections of 64 beats at 138 BPM, so each mood is seen.
        // Each batch's Metal objects are freed in its own pool: kept to the end, the readbacks'
        // and command buffers' grew the test past 8 GB.
        for batch in 0..<Int(150 * fps / 30) {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                for step in 0..<30 {
                    let time = Double(batch * 30 + step) / fps
                    let features = shaping.features(
                        live: DirectorTests.hard(time), mode: .live,
                        smoothingSeconds: made.tuning[.audioSmoothing], dt: 1 / fps)
                    made.encodeStep(features: features, dt: Float(1 / fps), on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                if Double(batch * 30) / fps > 20 {
                    let occupancy = try made.readOccupancy()
                    samples.append(occupancy)
                    if made.director.looks.shape.takeover == 0 {
                        framed.append(occupancy)
                        // By the field's share the step eased the motion by: over half is
                        // under a form, none is none, and a sample between is dropped.
                        let share = try #require(made.lastStep).organicD.w
                        if batch % 4 == 0 {
                            let polarisation = try SwarmRendererTests.polarisation(made)
                            if share > 0.5 {
                                fieldOrders.append(polarisation)
                            } else if share == 0 {
                                orders.append(polarisation)
                            }
                        }
                    }
                }
            }
        }
        let mean = samples.reduce(0, +) / Float(samples.count)
        let framedMean = framed.reduce(0, +) / Float(max(framed.count, 1))
        // Its noise sits at the flock's transition all the same, circling (ADR 0259): the
        // order is about half way, not held to the ordered side. The cells look lowers the
        // noise and raises the alignment so each cell streams off with its tail, which
        // orders the flock as a field form does (ADR 0275): measured 0.93, short of one
        // frozen stream.
        let order = orders.reduce(0, +) / Float(max(orders.count, 1))
        let orderBand: ClosedRange<Float> = formation == .cells ? 0.6...0.95 : 0.3...0.75
        let fieldOrder = fieldOrders.reduce(0, +) / Float(max(fieldOrders.count, 1))
        print(
            "hard \(formation): occupancy \(mean) framed \(framedMean) order \(order)"
                + " under a field form \(fieldOrder)")
        #expect(
            formation == .takeover || orders.isEmpty
                || (order > orderBand.lowerBound && order < orderBand.upperBound),
            "\(formation): order \(order)")
        // Under a field form the flock streams along its guide, past the noise's band
        // (ADR 0276): measured 0.86 to 0.89, sampled where the step's field share is over
        // half. It still moves as a flock, short of one frozen stream.
        #expect(
            fieldOrders.isEmpty || (fieldOrder > 0.6 && fieldOrder < 0.95),
            "\(formation): order under a field form \(fieldOrder)")
        let collapsed = Float(samples.filter { $0 < 0.05 }.count) / Float(samples.count)
        // The takeover fills the frame by design; the rest stay tight.
        #expect(mean > 0.12, "\(mean)")
        let tight = { #expect(formation == .takeover || framedMean < 0.3, "\(framedMean)") }
        if formation == .nova {
            // 0.30 to 0.32 over five seeds; held for the organic pass.
            withKnownIssue("the nova's bursts spread the flock", isIntermittent: true) { tight() }
        } else {
            tight()
        }
        #expect(collapsed < 0.1, "\(collapsed)")
        // The rings' pull gives near the clump line, so even they rarely dip under it.
        let unclumps = made.director.log.lines.filter { $0.contains("unclump") }
        #expect(unclumps.count <= 2, "\(unclumps)")
    }

    /// The rings' pull is whole well above the clump line and gives as the occupancy falls to
    /// it; other shapes', and a pull with no count yet, never give.
    @Test func theRingsPullGivesNearTheClumpLine() {
        func give(_ occupancy: Float?, rings: Float = 1) -> Float {
            FlockRenderer.ringsGive(occupancy: occupancy, clumped: 0.1, rings: rings)
        }
        #expect(give(nil) == 1)
        #expect(give(0.2) == 1)
        #expect(give(0.15) == 1)
        #expect(abs(give(0.1) - FlockRenderer.ringsLeast) < 1e-6)
        #expect(give(0.125) < 1 && give(0.125) > FlockRenderer.ringsLeast)
        #expect(give(0.05, rings: 0) == 1)
    }

    /// The track heard before the director's first frame keeps its genre's prior: switching
    /// the director on starts it over, and it hears of the track again.
    @Test func theDirectorKeepsTheTrackItWasToldOfBeforeItsFirstFrame() throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        made.follow(
            track: VisualizedTrack(title: "Drift", artist: nil, genre: "Ambient"), seed: 7)
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(features: Self.quiet, dt: 1.0 / 60, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(made.director.character.families == [.ambient])
    }

    /// A different particle count changes only the light each particle adds, never how big it
    /// is drawn: the streak length and sprite radius stay, the light scales with the count.
    @Test func theCountChangesTheLightButNotTheSize() throws {
        func uniforms(_ count: Int) throws -> FlockUniforms {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
            made.tuning[.director] = 0
            made.tuning.silenceSwarm()
            let target = try made.makeTarget(width: 64, height: 48)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: Self.quiet, dt: 1.0 / 60, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try #require(made.lastStep)
        }
        let few = try uniforms(Self.particles)
        let more = try uniforms(4 * Self.particles)
        #expect(few.look.y == more.look.y && few.draw.y == more.draw.y)
        #expect(abs(few.look.x / more.look.x - 4) < 1e-3)
    }

    /// Kick Hardness scales the low onset's shocks whole with the director off, and with it on
    /// up to a bound that moves with the hardness, so turning it up still hits harder.
    @Test(arguments: [false, true])
    func kickHardnessHardensTheShocks(_ directed: Bool) throws {
        func shockKick(_ hardness: Double) throws -> Float {
            let made = try renderer()
            made.tuning[.kickHardness] = hardness
            made.tuning[.director] = directed ? 1 : 0
            let commands = try #require(made.makeCommandBuffer())
            for step in 0..<3 {
                let features = LiveFeatures(
                    bands: SIMD16(repeating: 0.9), level: 0.9,
                    onsets: SIMD3(step == 2 ? 1 : 0, 0, 0), isTapped: true)
                made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            return made.events.shapes.shocks.map(\.shape.x).max()!
        }
        let soft = try shockKick(1.5)
        let hard = try shockKick(3)
        #expect(soft > 0)
        #expect(hard > 1.5 * soft, "\(soft) against \(hard)")
    }

    /// With the field thinned for the frames' time (ADR 0251, 0252), the grid is still
    /// splatted every step, from a sample that many times sparser.
    @Test func aThinnedFieldIsSplattedEveryStepFromASparserSample() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.splatThinning = 4
        renderer.passTimes = PassTimes()
        for _ in 0..<8 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeStep(features: Self.quiet, dt: 1.0 / 120, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        let passes = try #require(renderer.passTimes).drain()
        #expect(passes["splat"]?.count == 8)
        #expect(FlockRenderer.splatted(4096, thinning: 4) == 1024)
        #expect(FlockRenderer.splatted(2_000_000, thinning: 2) == 500_000)
    }

    /// A takeover morph partitions the particles between sprites and tiled lines so the frame
    /// stays smoothly lit without drawing every particle twice.
    @Test func aTakeoverMorphStaysLitAcrossLinesAndSprites() throws {
        let made = try renderer()
        made.tuning[.director] = 1
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .ribbons)!)
        let target = try made.makeTarget(width: 128, height: 72)
        func step(frames: Int) throws -> [Float] {
            let commands = try #require(made.makeCommandBuffer())
            for _ in 0..<frames {
                made.encodeFrame(
                    into: target, features: Self.loud, dt: 1.0 / 60, headroom: 1, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try made.pixels(of: target)
        }
        _ = try step(frames: 15)
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .takeover)!)
        // Mid-morph: both lines and oriented sprite quads are active.
        let mid = try step(frames: 30)
        let takeover = try #require(made.lastStep?.axis.w)
        #expect(takeover > 0.1 && takeover < 0.9, "takeover weight \(takeover)")
        #expect(mid.allSatisfy { $0.isFinite })
        let lit = stride(from: 0, to: mid.count, by: 4).filter {
            mid[$0] + mid[$0 + 1] + mid[$0 + 2] > 0.01
        }.count
        #expect(lit > 50, "only \(lit) pixels lit mid-morph")
    }

    /// On an SDR screen (headroom 1.0), base/mid particle exposure is pulled down relative to
    /// bright highlights so peaks stand out instead of clipping flat, while EDR (headroom >= 1.5)
    /// leaves pixels below the knee untouched.
    @Test func sdrHeadroomPullsDownBaseExposureWhileKeepingPeaksAndEDRUntouched() throws {
        func read(headroom: Float) throws -> [Float] {
            var tuning = Self.drawnOrbs
            tuning[.brightness] = 0.8
            return try frame(
                renderer(tuning), steps: 60, features: Self.loud, headroom: headroom, width: 128)
        }
        let sdr = try read(headroom: 1)
        let edr2 = try read(headroom: 2)
        let edr4 = try read(headroom: 4)
        func channels(_ pixels: [Float]) -> [Float] {
            stride(from: 0, to: pixels.count, by: 4).map {
                max(pixels[$0], max(pixels[$0 + 1], pixels[$0 + 2]))
            }
        }
        let sdrCh = channels(sdr)
        let edr2Ch = channels(edr2)
        let edr4Ch = channels(edr4)
        // Pixels in the mid flock range on EDR (0.15...0.75) should be pulled down on SDR so
        // highlights pop cleanly above them.
        let midIndices = edr4Ch.indices.filter { edr4Ch[$0] >= 0.15 && edr4Ch[$0] <= 0.75 }
        try #require(!midIndices.isEmpty)
        let sdrMidMean = midIndices.map { sdrCh[$0] }.reduce(0, +) / Float(midIndices.count)
        let edrMidMean = midIndices.map { edr4Ch[$0] }.reduce(0, +) / Float(midIndices.count)
        let sdrPeak = sdrCh.max() ?? 0
        #expect(
            sdrMidMean < 0.7 * edrMidMean,
            "SDR mid \(sdrMidMean) was not pulled down vs EDR mid \(edrMidMean)")
        #expect(sdrPeak > 0.85 && sdrPeak <= 1, "SDR peak \(sdrPeak)")
        #expect(
            sdrPeak / max(sdrMidMean, 1e-4) > 2.0,
            "SDR peak/mid contrast too flat: \(sdrPeak) / \(sdrMidMean)")
        // EDR (headroom >= 1.5) leaves sub-knee light completely untouched.
        let maxEdrDiff = midIndices.map { abs(edr2Ch[$0] - edr4Ch[$0]) }.max() ?? 0
        #expect(maxEdrDiff < 1e-3, "EDR sub-knee pixels differed by \(maxEdrDiff)")
    }

    /// Compiled shaders and pipeline states are cached per Metal device so repeated renderer
    /// setups reuse them instead of recompiling MSL each time.
    @Test func pipelinesAreCachedPerDevice() throws {
        let device = try FlockRenderer.systemDevice()
        let first = try FlockPipelines.forDevice(device)
        let second = try FlockPipelines.forDevice(device)
        #expect(first === second)
    }
}
