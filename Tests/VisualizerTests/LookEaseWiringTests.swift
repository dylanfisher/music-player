import Foundation
import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// A change of look on this Mac's GPU (ADR 0439): 16k particles, the panel's sheets seen from
/// the push, then the nova, a field form, fixed in their place, to music with a kick each half
/// second. The nova's field lit its held particles and faded the flock near the lens whole
/// from the frame its weight passed 0, so the picture's light halved in one frame.
@Suite(.largeStack) struct LookEaseWiringTests {
    static let settled = 600

    static func index(_ formation: Formation) -> Double {
        Double(Formation.allCases.firstIndex(of: formation)!)
    }

    /// The picture's mean light over the frames around the change, from `settled - 10`.
    static func lights() throws -> [Float] {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: SwimmersWiringTests.particles)
        made.tuning[.director] = 1
        made.tuning[.formation] = index(.sheets)
        // A kick at the drums' floor lights the flock by itself, in the frames measured.
        made.tuning[.drumPresence] = 0
        made.tuning[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .push)!)
        try SwimmersWiringTests.steps(made, 0..<(settled - 10))
        let target = try made.makeTarget(width: 160, height: 90)
        var lights: [Float] = []
        for frame in (settled - 10)..<(settled + 20) {
            if frame == settled { made.tuning[.formation] = index(.nova) }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: SwimmersWiringTests.features(frame),
                dt: SwimmersWiringTests.step, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            let pixels = try made.pixels(of: target)
            var sum: Float = 0
            for index in stride(from: 0, to: pixels.count, by: 4) {
                sum += pixels[index] + pixels[index + 1] + pixels[index + 2]
            }
            lights.append(sum / Float(pixels.count / 4 * 3))
        }
        return lights
    }

    /// The largest change of the mean light from one frame to the next, as a share of it.
    static func largestStep(_ lights: ArraySlice<Float>) -> Float {
        zip(lights.dropFirst(), lights).map { abs($0 - $1) / max($1, 1e-6) }.max() ?? 0
    }

    /// The first 20 frames of the change move the light no more than 5% a frame, or twice the
    /// most it moved a frame over the 10 before. Mutation: the field's light and the near
    /// fade whole at any weight (`FlockFormationShaders`' `present`, `organicLight`'s fade)
    /// fails.
    @Test func aFormComingInDoesntDarkenItsFirstFrames() throws {
        let lights = try Self.lights()
        let before = Self.largestStep(lights[0..<10])
        let after = Self.largestStep(lights[9...])
        #expect(after < max(2 * before, 0.05), "before \(before), after \(after), \(lights)")
    }
}
