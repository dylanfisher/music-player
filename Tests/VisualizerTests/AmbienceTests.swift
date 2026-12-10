import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// What the director adds over minutes for calm music (ADR 0248, 99i3): the slow haze that
/// keeps the frame lit, slow trails that fast particles never leave, the calm hold and the
/// values that wander.
@Suite struct AmbienceTests {
    static let fps = DirectorTests.fps

    /// The director over `source` for `seconds`, with the looks after each frame.
    static func direct(
        _ seconds: Double, base: TuningValues = TuningValues(), seed: UInt32 = 3,
        source: (Double) -> LiveFeatures
    ) -> (frames: [DirectorTests.Frame], looks: [Look]) {
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        var shaping = AudioShaping()
        var frames: [DirectorTests.Frame] = []
        var looks: [Look] = []
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base)
            frames.append(
                DirectorTests.Frame(
                    time: time, direction: direction, beats: director.clock.beats,
                    beatBegan: false, phraseBeats: director.phraseBeats))
            looks.append(director.looks.look)
        }
        return (frames, looks)
    }

    /// A calm track changes part of its look before its hold runs out, all through, with no
    /// burst or comet; a hold the panel shortens changes it more often.
    @Test func aCalmLookChangesWithinItsHold() {
        var base = TuningValues()
        base[.ambientHold] = 60
        let run = Self.direct(900, base: base, source: DirectorTests.ambient)
        var changes: [Double] = []
        for index in run.looks.indices.dropFirst() where run.looks[index] != run.looks[index - 1] {
            changes.append(run.frames[index].time)
        }
        // The wandering hold is at most √2 of the panel's; past it the change is on its way.
        let longest = 60 * 2.0.squareRoot() + 1
        let bounds = [30.0] + changes + [900]
        for (from, to) in zip(bounds, bounds.dropFirst()) {
            #expect(to - from <= longest, "no change from \(from) to \(to) s")
        }
        #expect(changes.count >= 9, "\(changes)")
        #expect(!run.frames.contains { $0.direction.burst > 0 || $0.direction.comet > 0 })
    }

    /// A calm frame that never reaches its lit share is brightened no further than the
    /// ceiling, its calm lift and the ambience's together.
    @Test func aCalmFrameShortOfItsShareIsBrightenedUpToTheCeiling() {
        var base = TuningValues()
        base[.intensityLight] = 0
        base[.barAccent] = 0
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        var brightest: Float = 0
        for index in 0..<Int(300 * Self.fps) {
            let features = DirectorTests.ambient(Double(index) / Self.fps)
            let direction = director.step(
                features: features, occupancy: nil, lit: 0.1, dt: Float(1 / Self.fps),
                base: base)
            brightest = max(brightest, log2(direction.light))
        }
        #expect(brightest <= base.float(.calmLightCeiling) + 1e-3, "\(brightest) stops")
        #expect(brightest > base.float(.calmLightCeiling) - 0.1, "\(brightest) stops")
    }

    /// A calm look's drift never starts inside the last change's crossfade, however short the
    /// hold wanders, nor where the map's next section starts within its own fade.
    @Test func aCalmDriftWaitsForTheFadeAndTheNextSection() {
        var base = TuningValues()
        base[.ambientHold] = 20
        base[.ambientFade] = 40
        let starts = [0.0, 130, 260, 390, 520]
        let map = SongPlanTests.map(
            duration: 600,
            starts.map { SongPlanTests.Part(start: $0, kind: .main, intensity: 0.2) },
            grid: false, calm: 0.9)
        let run = SongPlanTests.run(
            seconds: 600, map: map, base: base, source: DirectorTests.ambient)
        // Each change of look the log notes, with its time and whether it was a drift.
        let changes = run.director.log.lines.filter { $0.contains("look:") }.map { line in
            let clock = line.prefix { $0 != " " }.split(separator: ":")
            return (
                seconds: Double(clock[0])! * 60 + Double(clock[1])!,
                drift: line.hasSuffix(", drift")
            )
        }
        #expect(changes.filter(\.drift).count >= 4, "\(changes)")
        for (last, change) in zip(changes, changes.dropFirst()) where change.drift {
            let wait = change.seconds - last.seconds
            #expect(wait >= 50 - 0.1, "a drift \(wait) s after the last change")
            let soon = starts.contains { $0 > change.seconds && $0 - change.seconds <= 40 }
            #expect(!soon, "a drift at \(change.seconds) s, within the next section's fade")
        }
    }

    /// Each slow value moves over half an hour and stays in its range; the same seed repeats
    /// the run, another seed doesn't.
    @Test func eachSlowValueWandersInItsRange() {
        // The old split of trails and the same look for every calm track: the gradation and the
        // variety have their own tests.
        var base = TuningValues()
        base[.trailVariety] = 0
        base[.ambientVariety] = 0
        func run(seed: UInt32) -> [Ambience.Frame] {
            var ambience = Ambience(seed: seed)
            return (0..<3600).map { _ in
                ambience.step(dt: 0.5, calm: 0.9, topSpeed: 0.08, lit: 0.4, base: base)
            }
        }
        let frames = run(seed: 11)
        func check(
            _ name: String, _ value: (Ambience.Frame) -> Float, in range: ClosedRange<Float>,
            moves: Float
        ) {
            let values = frames.map(value)
            let low = values.min()!
            let high = values.max()!
            #expect(range.contains(low) && range.contains(high), "\(name): \(low) to \(high)")
            #expect(high - low >= moves, "\(name) moved only \(high - low)")
        }
        let hold = base.float(.ambientHold)
        let trails = base.float(.slowTrailSeconds)
        check("wind's way", { atan2($0.windAxis.z, $0.windAxis.x) }, in: -.pi ... .pi, moves: 2)
        check("wind's tilt", { asin($0.windAxis.y) }, in: -0.41...0.41, moves: 0.3)
        check("layers", \.layers, in: 1...8, moves: 1.5)
        check("steer", \.steer, in: 0...(4 * 1.4), moves: 0.3)
        check("cloud", \.cloud, in: 0.1...0.9, moves: 0.3)
        check("formation pull", \.formationPull, in: 0.1...1.3, moves: 0.1)
        check("trail share", \.trailShare, in: 0...base.float(.slowTrails), moves: 0.15)
        // The wanderer's length, before a faster orbit shortens it.
        check(
            "trail length", { $0.trailSeconds * max($0.orbitSpeed, 1) },
            in: (trails / 1.7)...(trails * 1.7), moves: 2)
        check("trail spread", \.trailSpread, in: 0.5...3.5, moves: 1)
        check("trail start", \.trailStart, in: 0...1, moves: 0.5)
        check("tracer share", \.tracerShare, in: 0.4...2.4, moves: 0.8)
        check("tracer length", \.tracerLength, in: 0...base.float(.tracerLength), moves: 0.4)
        check("tracer reach", \.tracerReach, in: 0...0.6, moves: 0.2)
        check("hold", \.hold, in: (hold / 1.5)...(hold * 1.5), moves: 20)
        for frame in frames {
            #expect(abs(simd_dot(frame.windAxis, frame.layerAxis)) < 1e-4)
        }
        #expect(run(seed: 11) == frames)
        #expect(run(seed: 12) != frames)
        // At no depth, nothing wanders.
        var still = base
        still[.slowDrift] = 0
        var ambience = Ambience(seed: 11)
        let held = (0..<600).map { _ in
            ambience.step(dt: 0.5, calm: 0.9, topSpeed: 0.08, lit: 0.4, base: still).hold
        }
        #expect(Set(held) == [hold])
    }

    /// Under its lit share a calm frame is pushed wider and brightened slowly, never at once;
    /// over it the push eases off; music that isn't calm gets none.
    @Test func aSparseCalmFrameIsSpreadAndBrightenedSlowly() {
        let base = TuningValues()
        var ambience = Ambience(seed: 5)
        var last = ambience.frame
        for _ in 0..<(60 * 120) {
            let frame = ambience.step(
                dt: 1.0 / 120, calm: 0.9, topSpeed: 0.08, lit: 0.2, base: base)
            #expect(abs(frame.fill - last.fill) < 0.001 && abs(frame.light - last.light) < 0.01)
            last = frame
        }
        #expect(last.fill > 0.9 && last.reach > 1.4 && last.light > 2.5)
        #expect(last.mirror < 0.01, "a frame far short of its share lets the mirror go")
        #expect(last.formationPull < 0.4)
        for _ in 0..<(300 * 2) {
            last = ambience.step(dt: 0.5, calm: 0.9, topSpeed: 0.08, lit: 0.98, base: base)
        }
        #expect(last.fill < 0.05 && last.light < 1.05)
        #expect(last.steer > 0)
        var hard = Ambience(seed: 5)
        let loud = hard.step(dt: 0.5, calm: 0, topSpeed: 0.9, lit: 0.1, base: base)
        #expect(loud.steer == 0 && loud.fill == 0 && loud.light == 1 && loud.reach == 1)
        #expect(loud.mirror == 1)
    }

    /// A frame a little short of its lit share keeps a third of its banks; one far short, as
    /// a gathering look leaves it, lets them all go; one at its share keeps them whole.
    @Test func aFarSparseFrameLetsItsBanksGo() {
        #expect(Ambience.loosened(sparse: 0) == 1)
        #expect(abs(Ambience.loosened(sparse: Ambience.bankSparse) - 0.35) < 1e-4)
        #expect(Ambience.loosened(sparse: Ambience.bankEmpty) == 0)
    }

    /// Hard music leaves no trail and gets no haze; calm music's trails come in slowly.
    @Test func aHardSignalGetsNoTrailAndACalmOneDoes() {
        var old = TuningValues()
        old[.trailVariety] = 0
        old[.fieldTakeovers] = 0
        let hard = Self.direct(90, base: old, source: DirectorTests.hard).frames
        #expect(!hard.contains { $0.direction.ambience.trail > 0 })
        #expect(!hard.dropFirst(Int(10 * Self.fps)).contains { $0.direction.ambience.steer > 0 })
        let calm = Self.direct(120, base: old, source: DirectorTests.ambient).frames
        let trail = calm.map(\.direction.ambience.trail)
        #expect(trail.last! > 0.3, "\(trail.last!)")
        #expect(zip(trail, trail.dropFirst()).allSatisfy { abs($1 - $0) < 0.01 })
        #expect(calm.last!.direction.ambience.steer > 0)
    }

    /// On calm tracks, camera orbit speed and gentle elevation drift wander smoothly across a
    /// wide range without abrupt frame-to-frame jumps, while non-calm tracks keep multiplier 1.
    @Test func calmOrbitSpeedVariesSmoothlyAcrossARange() {
        let base = TuningValues()
        var calm = Ambience(seed: 7)
        let dt: Float = 1 / 30
        var speeds: [Float] = []
        var elevations: [Float] = []
        for _ in 0..<(600 * 30) {
            let frame = calm.step(dt: dt, calm: 0.9, topSpeed: 0.08, lit: 0.4, base: base)
            speeds.append(frame.orbitSpeed)
            elevations.append(frame.elevationSpeed)
        }
        let slowest = speeds.min()!
        let fastest = speeds.max()!
        #expect(fastest / max(slowest, 1e-4) > 2.5, "range \(slowest)...\(fastest)")
        #expect(fastest > 1.8, "calm orbit never sped up: \(fastest)")
        #expect(slowest < 0.9, "calm orbit never slowed down: \(slowest)")
        for (a, b) in zip(speeds, speeds.dropFirst()) {
            #expect(abs(b - a) < 0.02, "abrupt orbit speed jump \(a) -> \(b)")
        }
        for (a, b) in zip(elevations, elevations.dropFirst()) {
            #expect(abs(b - a) < 0.005, "abrupt elevation drift jump \(a) -> \(b)")
        }
        #expect(elevations.max()! > 0.01 && elevations.min()! < -0.01)

        var hard = Ambience(seed: 7)
        let hardFrame = hard.step(dt: dt, calm: 0.1, topSpeed: 0.6, lit: 0.4, base: base)
        #expect(hardFrame.orbitSpeed == 1)
    }

    /// While the calm orbit speeds up, the slow trails shorten by as much, so a trail spans no
    /// more of the orbit than it would at the orbit's own speed and stays crisp.
    @Test func aFasterCalmOrbitShortensTheSlowTrails() {
        var base = TuningValues()
        // The gradation's length at 1, so the trail's seconds move only by their wanderer.
        base[.trailVariety] = 0
        let longest = base.float(.slowTrailSeconds) * exp2(0.7 * base.float(.slowDrift))
        var calm = Ambience(seed: 7)
        var fastest: Float = 0
        var reach: Float = 0
        for _ in 0..<(600 * 30) {
            let frame = calm.step(dt: 1 / 30, calm: 0.9, topSpeed: 0.08, lit: 0.4, base: base)
            fastest = max(fastest, frame.orbitSpeed)
            reach = max(reach, frame.trailSeconds * max(frame.orbitSpeed, 1))
        }
        #expect(reach <= longest * 1.0001, "a trail spanned \(reach) s of orbit, over \(longest)")
        #expect(fastest > 1.8, "the calm orbit never sped up: \(fastest)")
    }
}

/// The slow trails and the lit share on the GPU.
@Suite(.serialized) struct AmbienceGPUTests {
    static let fps: Float = 60

    /// A slow particle leaves a trail in the trail's picture and a fast one leaves none, and
    /// none is drawn for particles outside the trailing share.
    /// The light in the slow trails' picture after half a second of a flock at `speed`, with
    /// the trailing `share` and the trails' end speed multiplied by `endScale`.
    static func trail(speed: Float, share: Float, endScale: Float = 1) throws -> Float {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.topSpeed] = Double(speed * 1.2)
        renderer.tuning[.lowestSpeed] = Double(speed)
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = share
        ambience.trailSpread = 0
        ambience.trailEndScale = endScale
        renderer.ambience = ambience
        let target = try renderer.makeTarget(width: 320, height: 180)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<30 {
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / Self.fps,
                headroom: 1, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return try renderer.readSlowTrails().reduce(0, +)
    }

    @Test func onlySlowChosenParticlesLeaveATrail() throws {
        let slow = try Self.trail(speed: 0.04, share: 1)
        #expect(slow > 1, "a slow flock's trails hold \(slow)")
        #expect(try Self.trail(speed: 0.6, share: 1) == 0)
        #expect(try Self.trail(speed: 0.04, share: 0) == 0)
    }

    /// A trail end speed the director lifts (ADR 0257) lets a fast flock leave trails too.
    @Test func aLiftedEndSpeedLetsAFastFlockLeaveATrail() throws {
        #expect(try Self.trail(speed: 0.6, share: 1, endScale: 1) == 0)
        #expect(try Self.trail(speed: 0.6, share: 1, endScale: 8) > 1)
    }

    /// A change of the particle count leaves none of the old particles' trails in the picture.
    @Test func aRebuildLeavesNoOldTrail() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.topSpeed] = 0.05
        renderer.tuning[.lowestSpeed] = 0.04
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = 1
        renderer.ambience = ambience
        let target = try renderer.makeTarget(width: 320, height: 180)
        func frames(_ count: Int) throws -> Float {
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<count {
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.quiet, dt: 1 / Self.fps,
                    headroom: 1, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.readSlowTrails().reduce(0, +)
        }
        let held = try frames(30)
        try renderer.rebuild(capacity: 4096)
        let after = try frames(1)
        #expect(after < 0.2 * held, "\(after) after the rebuild, \(held) before")
    }

    /// A second of trails at `fps` frames a second, the flock between `speed` and 0.9 of it,
    /// summed over the trails' picture, at 1280 by 720 with `rasterizes` as asked.
    static func trailLight(fps: Float, speed: Float = 0.4, rasterizes: Bool = true) throws
        -> Float
    {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.rasterizes = renderer.rasterizes && rasterizes
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.trailSpeed] = 1
        renderer.tuning[.topSpeed] = Double(speed)
        renderer.tuning[.lowestSpeed] = Double(speed * 0.9)
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = 1
        ambience.trailSpread = 0
        ambience.trailSeconds = 100
        renderer.ambience = ambience
        let target = try renderer.makeTarget(width: 1280, height: 720)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<Int(fps) {
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / fps, headroom: 1,
                on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return try renderer.readSlowTrails().reduce(0, +)
    }

    /// A faster trail lies thinner, not brighter in all: a second of trails holds the same
    /// light at twice the speed, spread over twice the length, drawn in compute or as lines.
    @Test(arguments: [true, false]) func aFasterTrailHoldsNoMoreLight(rasterizes: Bool) throws {
        let slow = try Self.trailLight(fps: 60, speed: 0.25, rasterizes: rasterizes)
        let fast = try Self.trailLight(fps: 60, speed: 0.5, rasterizes: rasterizes)
        #expect(slow > 1, "the trails hold \(slow)")
        #expect(abs(fast / slow - 1) < 0.15, "\(fast) at twice the speed, \(slow)")
    }

    /// A trail's light doesn't follow the frame rate: a second of trails at 120 frames a second
    /// holds what a second at 60 does, for lines longer than a pixel a frame.
    @Test func aTrailsLightDoesNotFollowTheFrameRate() throws {
        let sixty = try Self.trailLight(fps: 60)
        let double = try Self.trailLight(fps: 120)
        #expect(sixty > 1, "the trails hold \(sixty)")
        #expect(abs(double / sixty - 1) < 0.15, "\(double) at 120 fps, \(sixty) at 60")
    }

    /// On a calm signal over minutes, held to rings, which left half of "Powder Fog"'s frame
    /// black for a quarter of an hour, the director keeps the frame lit, and the push is what
    /// keeps it: with no haze and no lit share asked for it falls short. Lit, the frame isn't
    /// even, like static: its contrast sits between that of a haze with no banks and that of
    /// the clumped frame with no haze.
    @Test(.soak) func theLitShareHoldsOnACalmSignal() throws {
        func run(_ base: TuningValues) throws -> (lit: [Float], contrast: [Float]) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 150_000)
            renderer.tuning = base
            renderer.follow(
                track: VisualizedTrack(title: "Haze", artist: nil, genre: "Ambient"), seed: 3)
            var shaping = AudioShaping()
            var shares: [Float] = []
            var contrasts: [Float] = []
            var commands = try #require(renderer.makeCommandBuffer())
            for frame in 1...Int(240 * Self.fps) {
                let time = Double(frame) / Double(Self.fps)
                let features = shaping.features(
                    live: DirectorTests.ambient(time), mode: .live, smoothingSeconds: 0,
                    dt: 1 / Double(Self.fps))
                renderer.encodeStep(features: features, dt: 1 / Self.fps, on: commands)
                if frame % 30 == 0 {
                    commands.commit()
                    commands.waitUntilCompleted()
                    commands = try #require(renderer.makeCommandBuffer())
                    if time >= 90, let lit = renderer.litShare, let contrast = renderer.contrast {
                        shares.append(lit)
                        contrasts.append(contrast)
                    }
                }
            }
            commands.commit()
            return (shares.sorted(), contrasts.sorted())
        }
        func median(_ values: [Float]) -> Float { values[values.count / 2] }
        var base = TuningValues()
        base[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
        base[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .orbit)!)
        let target = base.float(.litShare)
        let held = try run(base)
        let under = Float(held.lit.filter { $0 < target - 0.1 }.count) / Float(held.lit.count)
        #expect(median(held.lit) >= target - 0.05, "median lit \(median(held.lit))")
        #expect(under < 0.1, "under the line \(under * 100)% of the time")
        var even = base
        even[.hazeBanks] = 0
        let flat = try run(even)
        var off = base
        off[.ambientWind] = 0
        off[.litShare] = 0
        let loose = try run(off)
        #expect(
            median(loose.lit) < target - 0.1, "\(median(loose.lit)) against \(median(held.lit))")
        #expect(
            median(held.contrast) >= median(flat.contrast) + Self.contrastMargin
                && median(held.contrast) <= median(loose.contrast) - Self.contrastMargin,
            "contrast \(median(held.contrast)), even \(median(flat.contrast)), clumped \(median(loose.contrast))"
        )
    }

    /// A second track within the first's crossfade fades from what the wanderers show, so
    /// none steps when the user skips twice.
    @Test func aSecondReseedInTheCrossfadeStepsNoWanderer() {
        var ambience = Ambience(seed: 1)
        let base = TuningValues()
        func run(_ seconds: Double) {
            for _ in 0..<Int(seconds * DirectorTests.fps) {
                _ = ambience.step(
                    dt: Float(1 / DirectorTests.fps), calm: 1, topSpeed: 0.1, lit: nil, base: base)
            }
        }
        run(10)
        ambience.reseed(2)
        run(5)
        let before = Ambience.Wander.allCases.map(ambience.wander)
        ambience.reseed(3)
        let after = Ambience.Wander.allCases.map(ambience.wander)
        for (was, now) in zip(before, after) { #expect(abs(now - was) < 1e-5, "\(was) to \(now)") }
    }

    /// The banks gather a calm flock on purpose, so a low occupancy under them is no clump
    /// to loosen.
    @Test func theBanksAreNoClump() {
        var director = Director(seed: 3)
        var shaping = AudioShaping()
        let base = TuningValues()
        var unclumps = 0
        for index in 0..<Int(180 * DirectorTests.fps) {
            let features = shaping.features(
                live: DirectorTests.ambient(Double(index) / DirectorTests.fps), mode: .live,
                smoothingSeconds: 0.3, dt: 1 / DirectorTests.fps)
            let direction = director.step(
                features: features, occupancy: base.float(.clumpOccupancy) / 2, lit: 0.9,
                dt: Float(1 / DirectorTests.fps), base: base)
            if case .unclump? = direction.event, index > Int(60 * DirectorTests.fps) {
                unclumps += 1
            }
        }
        #expect(director.ambience.frame.settle > 1.5)
        #expect(unclumps == 0)
    }

    /// How far the banks' contrast keeps from the even haze's and the clumped frame's.
    static let contrastMargin: Float = 0.04
}
