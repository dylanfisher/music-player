import Testing
import simd

@testable import Choreography

/// What the room's lights are sent of the colors on screen, taken twice a second.
@Suite struct LightTurnTests {
    private static func color(_ red: Float, _ green: Float, _ blue: Float) -> LightColor {
        LightColor(SIMD3(red, green, blue))!
    }
    private static let red = color(1, 0.03, 0.03)
    private static let nearRed = color(1, 0.06, 0.03)
    private static let blue = color(0.03, 0.06, 1)
    private static let green = color(0.03, 1, 0.06)

    /// Each color sent, with when and its fade, of `colors` taken every half second.
    private static func sent(_ colors: [LightColor]) -> [(at: Double, send: LightTurn.Send)] {
        var turn = LightTurn()
        return colors.enumerated().compactMap { index, color in
            let now = Double(index) / 2
            return turn.take(color, at: now).map { (now, $0) }
        }
    }

    @Test func nearColorsGoAtOnceWithTheShortFade() {
        let sent = Self.sent([Self.red, Self.nearRed, Self.red])
        #expect(sent.map(\.send.color) == [Self.red, Self.nearRed, Self.red])
        #expect(sent.allSatisfy { $0.send.fadeSeconds == LightTurn.fadeSeconds })
    }

    /// Red to blue and back within a second, over and over, never sends blue.
    @Test func aQuickFlipBackSendsNothingOfTheOther() {
        let sent = Self.sent(
            (0..<8).flatMap { _ in [Self.red, Self.red, Self.blue, Self.blue] })
        #expect(sent.count == 16 && sent.allSatisfy { $0.send.color == Self.red })
    }

    /// A far color that stays goes once it has held, with a long fade that no post cuts short.
    @Test func aFarColorThatHoldsGoesWithALongFade() throws {
        let sent = Self.sent([Self.red] + Array(repeating: Self.blue, count: 12))
        try #require(sent.count > 2)
        // Seen first at 0.5 s.
        #expect(sent[1].at == 0.5 + LightTurn.holdSeconds)
        #expect(sent[1].send == .init(color: Self.blue, fadeSeconds: LightTurn.farFadeSeconds))
        #expect(sent[2].at == sent[1].at + LightTurn.farFadeSeconds)
        #expect(sent[2].send.fadeSeconds == LightTurn.fadeSeconds)
    }

    /// A picture that leaves red to flip between two others without end still moves the lights off
    /// it, slowly, and posts before Home Assistant would put them back.
    @Test func endlessTurnsStillReachTheLights() throws {
        let sent = Self.sent(
            [Self.red] + (0..<20).flatMap { _ in [Self.blue, Self.green] })
        try #require(sent.count > 3)
        #expect(sent[1].send.fadeSeconds == LightTurn.farFadeSeconds)
        #expect(zip(sent.dropFirst(), sent).allSatisfy { $0.at - $1.at < 8 })
        #expect(sent.dropFirst().allSatisfy { $0.send.color == sent[1].send.color })
    }

    /// A slow drift all the way from red to blue is never far from the last color sent.
    @Test func aDriftIsFollowed() {
        let colors = (0...20).map { step in
            let share = Float(step) / 20
            return Self.color(1 - share, 0.03, 0.03 + share)
        }
        #expect(Self.sent(colors).map(\.send.color) == colors)
    }
}
