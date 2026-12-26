import Metal
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The room's lights get the hue the frame is drawn in (`ScreenSample`).
@Suite(.serialized, .largeStack) struct ScreenSampleTests {
    @Test(arguments: [0.0, 0.62]) func theSampledColorIsTheOneDrawn(hue: Double) throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.tuning[.colorSchemes] = 1
        (made.tuning[.schemeDraw], made.tuning[.schemeHue]) = (0.08, hue)
        made.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .shadows)!)
        let sample = try ScreenSample(device: made.device, library: made.pipelines.library)
        for frame in 0..<120 {
            let commands = try #require(made.makeCommandBuffer())
            let tone = made.encodeScene(
                width: 640, height: 360, features: DirectorTests.hard(Double(frame) / 60),
                dt: 1.0 / 60, headroom: 1, on: commands)
            made.encodeSample(
                sample, of: try #require(tone), width: 640, height: 360, now: Double(frame) / 60,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        let main = try #require(sample.colors.first)
        // The scheme is still easing in, so it's the one shown and not the one asked for.
        let shown = ColorScheme.wheelHue(made.schemeShow.colors.dominant)
        let off = KeyHue.wrapped(ColorScheme.wheelHue(main) - shown)
        #expect(abs(off) < 0.15, "\(main), \(off) off")
    }
}
