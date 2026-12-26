import Testing
import simd

@testable import Choreography

/// The one color a picture is seen to be, for the room's lights.
@Suite struct ScreenColorTests {
    private static let red = SIMD3<Float>(0.8, 0.05, 0.05)
    private static let blue = SIMD3<Float>(0.05, 0.1, 0.8)
    private static let white = SIMD3<Float>(repeating: 1)

    /// 100 blocks: `red` of them red, `blue` blue, `white` white and the rest black.
    private static func picture(red: Int = 0, blue: Int = 0, white: Int = 0) -> [SIMD3<Float>] {
        let lit =
            Array(repeating: Self.red, count: red) + Array(repeating: Self.blue, count: blue)
            + Array(repeating: Self.white, count: white)
        let blocks = lit + Array(repeating: .zero, count: 100 - lit.count)
        return (0..<1600).map { blocks[$0 / 160 * 10 + $0 % 40 / 4] }
    }

    private static func isNear(_ a: SIMD3<Float>?, _ b: SIMD3<Float>) -> Bool {
        a.map { simd_distance($0, b / b.max()) < 0.12 } ?? false
    }

    @Test func theMostSeenHueLeadsThroughBlackAndWhite() {
        var screen = ScreenColor()
        screen.take(Self.picture(red: 12, blue: 5, white: 15), columns: 40)
        #expect(Self.isNear(screen.color, Self.red), "\(screen.color as Any)")
    }

    @Test func theHueHoldsUntilAnotherClearlyPassesIt() {
        var screen = ScreenColor()
        screen.take(Self.picture(red: 20, blue: 10), columns: 40)
        for _ in 0..<6 { screen.take(Self.picture(red: 20, blue: 17), columns: 40) }
        #expect(Self.isNear(screen.color, Self.red), "\(screen.color as Any)")
        for _ in 0..<6 { screen.take(Self.picture(red: 4, blue: 30), columns: 40) }
        #expect(Self.isNear(screen.color, Self.blue), "\(screen.color as Any)")
    }

    @Test func aBlackPictureKeepsTheColorAndAWhiteOneIsWhite() {
        var screen = ScreenColor()
        screen.take(Self.picture(), columns: 40)
        #expect(screen.color == nil)
        screen.take(Self.picture(red: 10), columns: 40)
        for _ in 0..<12 { screen.take(Self.picture(), columns: 40) }
        #expect(Self.isNear(screen.color, Self.red), "\(screen.color as Any)")
        for _ in 0..<8 { screen.take(Self.picture(white: 20), columns: 40) }
        #expect(Self.isNear(screen.color, Self.white), "\(screen.color as Any)")
    }

    /// A grain of vivid specks is the gray the eye makes of it.
    @Test func aGrainOfEveryHueIsGray() {
        let specks: [SIMD3<Float>] = [SIMD3(0.5, 0, 0), SIMD3(0, 0.5, 0), SIMD3(0, 0, 0.5), .zero]
        var screen = ScreenColor()
        screen.take((0..<1600).map { specks[($0 + $0 / 40) % 4] }, columns: 40)
        #expect(Self.isNear(screen.color, Self.white), "\(screen.color as Any)")
    }

    /// While a scheme comes in, the color sent is nearer the one on screen a second later than
    /// the one on screen now is; with none coming in it's the one on screen.
    @Test func aSchemeComingInLeadsTheColor() {
        func full(_ color: SIMD3<Float>) -> SIMD3<Float> { color / color.max() }
        var show = ColorSchemeShow()
        func step(_ scheme: ColorScheme, _ frames: Int) {
            for _ in 0..<frames {
                show.step(scheme, hue: scheme.home, saturation: 0.832, dt: 1.0 / 60)
            }
        }
        step(ColorScheme(home: 0, draw: 0.25), 60)
        let still = full(show.colors.dominant)
        #expect(show.leading(still, by: 1, share: 1) == still)
        for frames in [30, 60, 60] {
            step(ColorScheme(home: 0.3, draw: 0.25), frames)
            let now = full(show.colors.dominant)
            let sent = show.leading(now, by: 1, share: 1)
            var later = show
            for _ in 0..<60 {
                later.step(
                    ColorScheme(home: 0.3, draw: 0.25), hue: 0.3, saturation: 0.832, dt: 1.0 / 60)
            }
            let then = full(later.colors.dominant)
            #expect(simd_distance(sent, then) < 0.3 * simd_distance(now, then), "\(sent) \(then)")
        }
    }
}
