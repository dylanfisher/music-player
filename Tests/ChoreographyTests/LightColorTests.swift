import Testing
import simd

@testable import Choreography

/// The room's lights take a color's chromaticity alone, so its light doesn't change it.
@Test func aLightTakesTheHueAndNotTheBrightness() throws {
    let white = try #require(LightColor(SIMD3(repeating: 0.5)))
    #expect(abs(white.x - 0.3127) < 0.001 && abs(white.y - 0.3290) < 0.001)
    let red = try #require(LightColor(SIMD3(1, 0, 0)))
    let darkRed = try #require(LightColor(SIMD3(0.1, 0, 0)))
    #expect(abs(red.x - 0.680) < 0.001 && abs(red.y - 0.320) < 0.001)
    #expect(abs(red.x - darkRed.x) < 1e-5 && abs(red.y - darkRed.y) < 1e-5)
    #expect(LightColor(.zero) == nil)
}
