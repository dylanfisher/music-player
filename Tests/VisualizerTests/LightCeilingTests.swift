import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Visualizer

/// Light that holds (ADR 0252): the ceiling on white, trails that leave after a change of track
/// or once they stop being drawn, and dark trails.
@Suite(.serialized) struct LightCeilingTests {
    static let fps: Float = 60

    /// A renderer of `count` slow particles, every one trailing, with the director off.
    static func trailing(count: Int = 4096, speed: Float = 0.05) throws -> FlockRenderer {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.topSpeed] = Double(speed)
        renderer.tuning[.lowestSpeed] = Double(speed * 0.8)
        // Spread over the frame, so the trails can fill it.
        renderer.tuning[.spread] = 1
        renderer.tuning[.cameraDistance] = Tune.cameraDistance.range.lowerBound
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = 1
        ambience.trailSpread = 0
        ambience.trailSeconds = 4
        renderer.ambience = ambience
        return renderer
    }

    /// Draws `seconds` of frames at `fps`, then the sum of what the slow trails hold.
    static func run(
        _ renderer: FlockRenderer, into target: MTLTexture, seconds: Float,
        each: (Int) -> Void = { _ in }
    ) throws -> Float {
        var commands = try #require(renderer.makeCommandBuffer())
        for frame in 0..<Int(seconds * fps) {
            each(frame)
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / fps, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            commands = try #require(renderer.makeCommandBuffer())
        }
        var sum: Float = 0
        for (index, value) in try renderer.readSlowTrails().enumerated() where index % 4 != 3 {
            sum += value
        }
        return sum
    }

    /// The trails a calm track left go within a short fade once the next track starts, though
    /// its particles are too fast to draw any; and they go as quickly, with no change of
    /// track, once the trails stop being drawn: neither stays, dim and still, behind the
    /// picture.
    @Test func oldTrailsLeaveAfterAChangeOfTrackOrOnceTheyStop() throws {
        for changesTrack in [true, false] {
            let renderer = try Self.trailing()
            let target = try renderer.makeTarget(width: 320, height: 180)
            renderer.follow(
                track: VisualizedTrack(title: "calm", artist: nil, genre: nil), seed: 1)
            let held = try Self.run(renderer, into: target, seconds: 4)
            #expect(held > 1, "the calm trails hold \(held)")
            renderer.tuning[.topSpeed] = 0.8
            renderer.tuning[.lowestSpeed] = 0.6
            if changesTrack {
                renderer.follow(
                    track: VisualizedTrack(title: "hard", artist: nil, genre: nil), seed: 2)
            } else {
                renderer.ambience.trail = 0
            }
            let left = try Self.run(renderer, into: target, seconds: 1.5)
            #expect(
                left < 0.05 * held,
                "\(left) of \(held) left 1.5 s on, \(changesTrack ? "a new track" : "trails off")")
        }
    }

    /// A frame driven to clip, its trails lit past white over most of it, comes back under
    /// White Ceiling by the trails' and the picture's light coming down; then, the picture
    /// steady, its exposure holds where it is instead of pumping.
    @Test func aClippedFrameComesBackUnderTheCeilingAndHolds() throws {
        let renderer = try Self.trailing(count: 300_000)
        renderer.ambience.trail = 10
        let ceiling = Float(Tune.whiteCeiling.defaultValue)
        let target = try renderer.makeTarget(width: 320, height: 180)
        renderer.tuning[.whiteCeiling] = 1
        _ = try Self.run(renderer, into: target, seconds: 6)
        renderer.tuning[.whiteCeiling] = Double(ceiling)
        var whites: [Float] = []
        var stops: [Float] = []
        _ = try Self.run(renderer, into: target, seconds: 10) { _ in
            whites.append(renderer.whiteCount.white ?? 0)
            stops.append(renderer.lightCeiling.stops)
        }
        let first = whites.prefix(Int(Self.fps / 2)).max() ?? 0
        #expect(first > 1.5 * ceiling, "the frame starts \(first) near white")
        let last = whites.suffix(Int(2 * Self.fps))
        #expect(
            last.allSatisfy { $0 <= ceiling + 0.02 }, "\(last.max() ?? 0) near white at the end")
        let held = stops.suffix(Int(3 * Self.fps))
        let swing = (held.max() ?? 0) - (held.min() ?? 0)
        #expect(swing < 0.1, "the exposure swung \(swing) stops over the last 3 s")
    }

    /// With the frame full of trails a share of the trailing particles draws dark, and where
    /// their darkness is whole the picture is black; a share of 0 lays none.
    @Test func darkTrailsCutBlackLinesIntoAFullFrame() throws {
        for share in [0.0, 1.0] {
            let renderer = try Self.trailing(count: 300_000)
            renderer.ambience.trail = 10
            renderer.ambience.darkShare = Float(share) * 0.3
            let target = try renderer.makeTarget(width: 320, height: 180)
            _ = try Self.run(renderer, into: target, seconds: 10)
            let trails = try renderer.readSlowTrails()
            let picture = try renderer.pixels(of: target)
            var dark = 0
            var black = 0
            for pixel in 0..<(trails.count / 4) where trails[4 * pixel + 3] >= 1 {
                dark += 1
                if max(picture[4 * pixel], picture[4 * pixel + 1], picture[4 * pixel + 2]) < 1e-3 {
                    black += 1
                }
            }
            if share == 0 {
                #expect(dark == 0, "\(dark) dark pixels with Dark Trails at 0")
            } else {
                #expect(
                    renderer.ceilingFrame.fullness > 0.5,
                    "fullness \(renderer.ceilingFrame.fullness)")
                #expect(dark > 50, "\(dark) dark pixels")
                #expect(black == dark, "\(black) of \(dark) fully dark pixels black")
            }
        }
    }

    /// Even with Dark Trails at 0, overlapping slow trails compress smoothly rather than blowing
    /// out to clipping white slabs in HDR while highlights still reach above 1.
    @Test func heavyTrailsWithoutDarkTrailsStayControlledInHDR() throws {
        for headroom: Float in [4, 16] {
            let renderer = try Self.trailing(count: 300_000)
            renderer.ambience.trail = 10
            renderer.ambience.darkShare = 0
            renderer.tuning[.whiteCeiling] = 1
            let target = try renderer.makeTarget(width: 320, height: 180)
            var commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<Int(4 * Self.fps) {
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.quiet, dt: 1 / Self.fps,
                    headroom: headroom, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                commands = try #require(renderer.makeCommandBuffer())
            }
            let pixels = try renderer.pixels(of: target)
            let peak =
                stride(from: 0, to: pixels.count, by: 4).map {
                    max(pixels[$0], pixels[$0 + 1], pixels[$0 + 2])
                }.max() ?? 0
            #expect(peak > 1.0 && peak <= 3.05, "headroom \(headroom) peak \(peak)")
        }
    }
}
