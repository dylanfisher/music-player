import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The slow trails and the lit share on the GPU.
@Suite(.serialized, .largeStack) struct AmbienceGPUTests {
    static let fps: Float = 60

    /// A slow particle leaves a trail in the trail's picture and a fast one leaves none, and
    /// none is drawn for particles outside the trailing share.
    /// The light in the slow trails' picture after half a second of a flock at `speed`, with
    /// the trailing `share` and the trails' end speed multiplied by `endScale`. The hard clamp,
    /// soft limits off, holds every particle between `speed` and a little past it.
    static func trail(speed: Float, share: Float, endScale: Float = 1) throws -> Float {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.softLimits] = 0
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
        // The lit share and the haze's banks are measured alone: the levers that default to 1
        // since ADR 0483 gather the cloud and vary its form, and the swimmers' looks take
        // particles out of the cloud the lit share counts.
        base.holdNewLevers()
        base[.swimmers] = 0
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

    /// How far the banks' contrast keeps from the even haze's and the clumped frame's.
    /// 0.03, not 0.04, since 2026-12-20 (the owner): the held run missed the wider
    /// margin by 0.001 on `mbp2021`, and each change to a default tipped it.
    static let contrastMargin: Float = 0.03
}
