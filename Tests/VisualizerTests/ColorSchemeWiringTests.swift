import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The track's scheme in the picture (ADR 0567).
@Suite(.serialized, .largeStack) struct ColorSchemeWiringTests {
    /// The particles' lights after two seconds of hard music, the scheme's lever at `lever` and the
    /// scheme of one hue held at `hue`.
    private static func lights(_ lever: Double, hue: Double) throws -> [SIMD4<Float>] {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning[.colorSchemes] = lever
        (made.tuning[.schemeDraw], made.tuning[.schemeHue]) = (0.08, hue)
        made.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .shadows)!)
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<240 {
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
        return try made.readLights()
    }

    /// Two schemes a third of the wheel apart light the same flock in hues as far apart, and at 0
    /// neither shows: the lights are the same to the bit.
    @Test func theSchemeColorsTheFlockAndAtZeroDoesNothing() throws {
        func hue(_ lights: [SIMD4<Float>]) -> Float {
            let sum = lights.reduce(SIMD4<Float>.zero, +)
            return ColorScheme.wheelHue(SIMD3(sum.x, sum.y, sum.z))
        }
        let (red, blue) = (hue(try Self.lights(1, hue: 0)), hue(try Self.lights(1, hue: 0.62)))
        #expect(abs(KeyHue.wrapped(red)) < 0.15, "\(red)")
        #expect(abs(KeyHue.wrapped(blue - 0.62)) < 0.15, "\(blue)")
        #expect(try Self.lights(0, hue: 0) == Self.lights(0, hue: 0.62))
    }

    /// Mono mixed with a palette of colors passes through no gray, and alone it stays gray.
    @Test func aMixWithMonoKeepsItsColor() throws {
        func gray(_ share: Float) throws -> Float {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning[.schemeDraw] = 0.5
            made.directing = {
                ($0.look.fromPalette, $0.look.palette) = (.duotone, .mono)
                ($0.look.paletteShare, $0.whiteness, $0.schemeShare) = (share, 0, 1)
                $0.whiteHot = 0
            }
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<60 {
                made.encodeStep(
                    features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            return ColorShaderTests.whiteness(try made.readLights()).white
        }
        let (colors, half, mono) = (try gray(0), try gray(0.6), try gray(1))
        #expect(half < colors + 0.1, "\(colors) \(half) \(mono)")
        #expect(mono > colors + 0.3, "\(colors) \(half) \(mono)")
    }
}
