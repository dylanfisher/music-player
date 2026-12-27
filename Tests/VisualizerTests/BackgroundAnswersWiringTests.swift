import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A leading kick's answers outside the body on the GPU (ADR 0601).
@Suite(.serialized, .largeStack) struct BackgroundAnswersWiringTests {
    /// The mean outward speed of those outside the body and the mean speed of the rest, after 15 s
    /// of calm music with `answers` given over its last 0.1 s, over two tracks' seeds: one's
    /// 2,000 outside, most thrown little and a few far, read 0.8 to 1.3 times as fast in parts
    /// as whole, by seed, whatever the body's shape.
    private static func run(_ answers: BackgroundAnswers.Frame, inParts: Bool) throws -> (
        outside: Float, body: Float
    ) {
        var (outside, body): ([Float], [Float]) = ([], [])
        for seed: UInt32 in [11, 5] {
            let speeds = try speeds(answers, inParts: inParts, seed: seed)
            outside += speeds.outside
            body += speeds.body
        }
        #expect(outside.count > 100)
        return (
            outside.reduce(0, +) / Float(max(outside.count, 1)),
            body.reduce(0, +) / Float(body.count)
        )
    }

    private static func speeds(
        _ answers: BackgroundAnswers.Frame, inParts: Bool, seed: UInt32
    ) throws -> (outside: [Float], body: [Float]) {
        let made = try HalfSteerTests.flock(count: 65536, inParts: inParts)
        made.tuning[.escapeStrands] = 0
        // What the flocks out there hold keeps to them (ADR 0603), and so do the tempers' (ADR 0629).
        (made.tuning[.smallFlocks], made.tuning[.manyFlocks]) = (0, 0)
        made.follow(track: VisualizedTrack(title: "world", artist: nil, genre: nil), seed: seed)
        var frame = 0
        made.directing = { direction in
            if frame >= 900, frame < 906 { direction.largerWorld.answers = answers }
        }
        var shaping = AudioShaping()
        while frame < 908 {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                let features = shaping.features(
                    live: DirectorTests.ambient(Double(frame) / 60), mode: .live,
                    smoothingSeconds: 0, dt: 1 / 60)
                made.encodeStep(features: features, dt: 1 / 60, on: commands)
                commands.commit()
                if frame % 30 == 0 || frame > 898 { commands.waitUntilCompleted() }
            }
            frame += 1
        }
        let border = LargerWorldGrid.border * FlockSpace.gridHalfWidth
        var (outside, body): ([Float], [Float]) = ([], [])
        for (place, velocity) in zip(try made.readPositions(), try made.readVelocities()) {
            let p = SIMD3(place.x, place.y, place.z)
            let v = SIMD3(velocity.x, velocity.y, velocity.z)
            if simd_length(p) > border {
                outside.append(simd_dot(v, simd_normalize(p)))
            } else {
                body.append(simd_length(v))
            }
        }
        return (outside, body)
    }

    /// A burst throws those outside outward and leaves the body alone, as far whether the flock
    /// steps whole or in parts.
    @Test func aBurstThrowsWhatIsOutside() throws {
        var burst = BackgroundAnswers.Frame()
        (burst.burst, burst.number) = (BackgroundAnswers.speed / 0.1, 7)
        let none = try Self.run(.init(), inParts: false)
        let whole = try Self.run(burst, inParts: false)
        let parts = try Self.run(burst, inParts: true)
        print("background burst: none \(none) whole \(whole) parts \(parts)")
        #expect(whole.outside > none.outside + 0.15)
        #expect(abs(parts.outside / whole.outside - 1) < 0.25)
        #expect(abs(whole.body / none.body - 1) < 0.05)
    }

    /// What outside follows by its part turns, takes its hue and gathers, and the body doesn't.
    @Test func thePartTurnsAndTintsWhatIsOutside() throws {
        func lights(_ part: BackgroundPart.Frame) throws -> (
            outside: SIMD3<Float>, body: SIMD3<Float>, turned: Float
        ) {
            let made = try HalfSteerTests.flock(count: 65536, inParts: false)
            made.follow(track: VisualizedTrack(title: "world", artist: nil, genre: nil), seed: 11)
            made.tuning[.escapeStrands] = 0
            made.tuning[.backgroundPart] = 0
            var frame = 0
            made.directing = { if frame >= 880 { $0.largerWorld.part = part } }
            var shaping = AudioShaping()
            while frame < 908 {
                try autoreleasepool {
                    let commands = try #require(made.makeCommandBuffer())
                    let features = shaping.features(
                        live: DirectorTests.ambient(Double(frame) / 60), mode: .live,
                        smoothingSeconds: 0, dt: 1 / 60)
                    made.encodeStep(features: features, dt: 1 / 60, on: commands)
                    commands.commit()
                    if frame % 30 == 0 || frame > 870 { commands.waitUntilCompleted() }
                }
                frame += 1
            }
            let border = LargerWorldGrid.border * FlockSpace.gridHalfWidth
            var (outside, body, turned, count) = (SIMD3<Float>.zero, SIMD3<Float>.zero, Float(0), 0)
            let (places, speeds) = (try made.readPositions(), try made.readVelocities())
            for (index, light) in try made.readLights().enumerated() {
                let p = SIMD3(places[index].x, places[index].y, places[index].z)
                let v = SIMD3(speeds[index].x, speeds[index].y, speeds[index].z)
                let color = SIMD3(Float(light.x), Float(light.y), Float(light.z))
                if simd_length(p) > border {
                    outside += color
                    turned += simd_dot(simd_cross(part.axis, simd_normalize(p)), v)
                    count += 1
                } else {
                    body += color
                }
            }
            #expect(count > 100)
            return (
                outside / max(outside.sum(), 1e-6), body / max(body.sum(), 1e-6),
                turned / Float(max(count, 1))
            )
        }
        var part = BackgroundPart.Frame()
        let none = try lights(part)
        (part.turn, part.front, part.tint, part.hue) = (5, 1.3, 1, 1.0 / 3)
        let green = try lights(part)
        print("background part: none \(none) green \(green)")
        #expect(green.outside.y > none.outside.y + 0.1)
        #expect(simd_distance(green.body, none.body) < 0.02)
        #expect(green.turned > none.turned + 0.03)
    }

    /// No answer takes light from the body, and with none the uniforms are as they were.
    @Test func theBodyKeepsItsLight() throws {
        let made = try HalfSteerTests.flock(count: 4096, inParts: false)
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(features: FlockRendererTests.quiet, dt: 1 / 60, on: commands)
        commands.commit()
        let step = try #require(made.lastStep)
        var answers = BackgroundAnswers.Frame()
        (answers.flash, answers.lead) = (2, 0.5)
        var world = LargerWorld.Frame()
        world.answers = answers
        var (flashed, none) = (step, step)
        BackgroundAnswerShaders.encode(&flashed, world)
        BackgroundAnswerShaders.encode(&none, .init())
        #expect(flashed.look == step.look && flashed.roam.0.w == 3 && flashed.roam.1.z == 0.5)
        // The world's own lane is the far flocks' (ADR 0603).
        #expect(flashed.world == step.world)
        #expect(none.look == step.look && none.roam.0 == .zero && none.roam.1 == .zero)
    }
}
