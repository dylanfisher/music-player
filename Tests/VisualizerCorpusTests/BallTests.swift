import Foundation
import Testing

@testable import VisualizerCorpus

/// The ball figure on frames made for it (ADR 0276's body amendment).
struct BallTests {
    static let width = 240
    static let height = 135

    /// A frame of light `at` each pixel's x and y, rows from the top, grey in every channel,
    /// with a pixel in every few left black as a particle render's grain is.
    static func frame(_ at: (Double, Double) -> Float) -> [Float] {
        var pixels = [Float](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width where (x * 7 + y * 13) % 5 != 0 {
                let light = at(Double(x) + 0.5, Double(y) + 0.5)
                for channel in 0..<3 { pixels[4 * (y * width + x) + channel] = light }
            }
        }
        return pixels
    }

    /// A ball of radius `radius` pixels at `center`, its light falling past `radius` by e every
    /// `soft` pixels, a glow (0 for a cut).
    static func ball(center: (Double, Double), radius: Double, soft: Double) -> [Float] {
        frame { x, y in
            let d = ((x - center.0) * (x - center.0) + (y - center.1) * (y - center.1)).squareRoot()
            if soft == 0 { return d <= radius ? 0.4 : 0 }
            return 0.4 * Float(exp(-max(d - radius, 0) / soft))
        }
    }

    @Test func aHardBallOnBlackIsACompactHardBallWhereItStands() throws {
        // A quarter of the frame's width right of center and a tenth of its height up.
        let ball = try #require(
            Ball.of(
                pixels: Self.ball(center: (150, 60.75), radius: 40, soft: 0), width: Self.width,
                height: Self.height))
        #expect(ball.isCompact)
        #expect(ball.isBall)
        #expect(ball.isHard)
        #expect(abs(ball.center.x - 0.25) < 0.03)
        #expect(abs(ball.center.y + 0.1) < 0.03)
        #expect(!ball.isCentered)
    }

    @Test func aSoftBallIsSoftAndAFullFieldIsNoBall() throws {
        let soft = try #require(
            Ball.of(
                pixels: Self.ball(center: (120, 67.5), radius: 25, soft: 12.5), width: Self.width,
                height: Self.height))
        #expect(soft.isBall)
        #expect(!soft.isHard, "edge \(soft.edgeWidth)")
        #expect(soft.isCentered)
        // Grain from edge to edge, brighter and darker in slow waves: lit all over.
        let field = Ball.of(
            pixels: Self.frame { x, y in Float(0.2 + 0.1 * sin(x / 18) * cos(y / 11)) },
            width: Self.width, height: Self.height)
        #expect(field?.isCompact == false)
        #expect(field?.isClippedBall == false)
    }

    /// A hard ball framed nearer than whole, its lower part past the frame's bottom, isn't round
    /// from its center of light, so isn't a ball, but still counts, as a ball the frame cuts.
    @Test func aBallTheFrameCutsCountsApart() throws {
        let cut = try #require(
            Ball.of(
                pixels: Self.ball(center: (120, 150), radius: 100, soft: 0), width: Self.width,
                height: Self.height))
        #expect(!cut.isBall)
        #expect(cut.isClippedBall, "inside \(cut.inside), round \(cut.arcRoundness)")
        #expect(cut.isHard, "edge \(cut.edgeWidth)")
    }

    /// An ellipse a third longer than it is wide is still a ball, but not a round one.
    @Test func anEllipseIsABallButNotARoundOne() throws {
        let ellipse = try #require(
            Ball.of(
                pixels: Self.frame { x, y in
                    let (dx, dy) = ((x - 120) / 48, (y - 67.5) / 36)
                    return dx * dx + dy * dy <= 1 ? 0.4 : 0
                }, width: Self.width, height: Self.height))
        #expect(ellipse.isBall && ellipse.isHard)
        #expect(!ellipse.isRound, "roundness \(ellipse.roundness)")
        let circle = try #require(
            Ball.of(
                pixels: Self.ball(center: (120, 67.5), radius: 40, soft: 0), width: Self.width,
                height: Self.height))
        #expect(circle.isRound, "roundness \(circle.roundness)")
    }

    /// The hard-edged disc (ADR 0346) on a frame the prevalence run's size: a flat disc cut
    /// off at its rim, the frame cutting it top and bottom as the owner's screenshot, is one;
    /// the same disc with a glow of 6 pixels past its rim isn't, nor is one whose light thins
    /// out from a bright center to the same cut.
    @Test func aFlatDiscWithARazorRimIsTheDisc() throws {
        let (width, height) = (480, 270)
        func disc(_ light: (Double) -> Float) -> [Float] {
            var pixels = [Float](repeating: 0, count: width * height * 4)
            for y in 0..<height {
                for x in 0..<width where (x * 7 + y * 13) % 5 != 0 {
                    let (dx, dy) = (Double(x) + 0.5 - 220, Double(y) + 0.5 - 135)
                    let value = light((dx * dx + dy * dy).squareRoot() / 160)
                    for channel in 0..<3 { pixels[4 * (y * width + x) + channel] = value }
                }
            }
            return pixels
        }
        let razor = try #require(
            Ball.of(pixels: disc { $0 <= 1 ? 0.4 : 0 }, width: width, height: height))
        #expect(razor.isDisc, "rim \(razor.rimPixels) inside \(razor.insideSlope)")
        let glow = try #require(
            Ball.of(
                pixels: disc { 0.4 * Float(exp(-max($0 - 1, 0) * 160 / 6)) }, width: width,
                height: height))
        #expect(!glow.isDisc, "rim \(glow.rimPixels)")
        let thinning = try #require(
            Ball.of(
                pixels: disc { $0 <= 1 ? 0.4 * Float(1 - 0.9 * $0) : 0 }, width: width,
                height: height))
        #expect(!thinning.isDisc, "inside \(thinning.insideSlope)")
    }

    @Test func theTallyCountsBallsBySourceAndTheirCenters() throws {
        let hard = try #require(
            Ball.of(
                pixels: Self.ball(center: (120, 67.5), radius: 40, soft: 0), width: Self.width,
                height: Self.height))
        var tally = BallTally()
        for second in 0..<4 {
            tally.add(
                BallTally.Sample(
                    seconds: Double(second), formation: "sphere", source: "sphere field form",
                    floored: second == 0, ball: second < 3 ? hard : nil))
        }
        let row = try #require(tally.rows { $0.source }.first?.1)
        #expect(
            row
                == BallTally.Row(
                    samples: 4, compact: 3, balls: 3, hard: 3, centered: 3, floored: 1,
                    roundHard: 3))
        #expect(
            tally.markdown(secondsApart: 1).contains(
                "| sphere field form | 4 | 75.0 | 75.0 | 75.0 |"))
    }
}
