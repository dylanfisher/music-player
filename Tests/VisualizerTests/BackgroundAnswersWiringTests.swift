import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A leading kick's answers outside the body on the GPU (ADR 0601).
@Suite(.serialized, .largeStack) struct BackgroundAnswersWiringTests {
    /// The mean outward speed of those outside the body and the mean speed of the rest, after 15 s
    /// of calm music with `answers` given over its last 0.1 s.
    private static func run(_ answers: BackgroundAnswers.Frame, inParts: Bool) throws -> (
        outside: Float, body: Float
    ) {
        let made = try HalfSteerTests.flock(count: 65536, inParts: inParts)
        made.tuning[.escapeStrands] = 0
        made.follow(track: VisualizedTrack(title: "world", artist: nil, genre: nil), seed: 11)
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
        #expect(outside.count > 100)
        return (
            outside.reduce(0, +) / Float(max(outside.count, 1)),
            body.reduce(0, +) / Float(body.count)
        )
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
        #expect(whole.outside > none.outside + 0.2)
        #expect(abs(parts.outside / whole.outside - 1) < 0.25)
        #expect(abs(whole.body / none.body - 1) < 0.05)
    }

    /// No answer takes light from the body, and with none the uniforms are as they were.
    @Test func theBodyKeepsItsLight() throws {
        let made = try HalfSteerTests.flock(count: 4096, inParts: false)
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(features: FlockRendererTests.quiet, dt: 1 / 60, on: commands)
        commands.commit()
        let step = try #require(made.lastStep)
        var answers = BackgroundAnswers.Frame()
        answers.flash = 2
        var (flashed, none) = (step, step)
        BackgroundAnswerShaders.encode(&flashed, answers)
        BackgroundAnswerShaders.encode(&none, .init())
        #expect(flashed.look == step.look && flashed.roam.0.w == 3)
        #expect(none.look == step.look && none.roam.0 == .zero && none.roam.1 == .zero)
    }
}
