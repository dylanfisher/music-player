import Testing
import simd

@testable import Choreography

/// The colors a picture is seen to be, for the room's lights.
@Suite struct ScreenColorsTests {
    private static let red = SIMD3<Float>(0.8, 0.05, 0.05)
    private static let blue = SIMD3<Float>(0.05, 0.1, 0.8)
    private static let white = SIMD3<Float>(repeating: 1)

    /// 1000 points: `red` of them red, `blue` blue, `white` white and the rest black.
    private static func picture(red: Int = 0, blue: Int = 0, white: Int = 0) -> [SIMD3<Float>] {
        let lit =
            Array(repeating: Self.red, count: red) + Array(repeating: Self.blue, count: blue)
            + Array(repeating: Self.white, count: white)
        return lit + Array(repeating: .zero, count: 1000 - lit.count)
    }

    private static func isNear(_ a: SIMD3<Float>?, _ b: SIMD3<Float>) -> Bool {
        a.map { simd_distance($0, b) < 0.1 } ?? false
    }

    @Test func theMostSeenHueLeadsThroughBlackAndWhite() {
        var screen = ScreenColors()
        screen.take(Self.picture(red: 60, blue: 20, white: 90))
        #expect(Self.isNear(screen.colors.first, Self.red), "\(screen.colors)")
        #expect(Self.isNear(screen.colors.last, Self.blue) && screen.colors.count == 2)
    }

    @Test func theMainHueHoldsUntilAnotherClearlyPassesIt() {
        var screen = ScreenColors()
        screen.take(Self.picture(red: 100, blue: 80))
        for _ in 0..<6 { screen.take(Self.picture(red: 90, blue: 95)) }
        #expect(Self.isNear(screen.colors.first, Self.red), "\(screen.colors)")
        for _ in 0..<6 { screen.take(Self.picture(red: 20, blue: 150)) }
        #expect(Self.isNear(screen.colors.first, Self.blue), "\(screen.colors)")
    }

    @Test func aBlackPictureKeepsTheColorsAndAWhiteOneIsWhite() {
        var screen = ScreenColors()
        screen.take(Self.picture())
        #expect(screen.colors.isEmpty)
        screen.take(Self.picture(red: 100))
        for _ in 0..<12 { screen.take(Self.picture()) }
        #expect(Self.isNear(screen.colors.first, Self.red), "\(screen.colors)")
        for _ in 0..<6 { screen.take(Self.picture(white: 200)) }
        #expect(Self.isNear(screen.colors.first, Self.white), "\(screen.colors)")
    }
}
