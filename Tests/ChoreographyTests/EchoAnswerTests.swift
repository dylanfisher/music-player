import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A delay's repeats answered with their hit's own answer, smaller and elsewhere
/// (`EchoAnswer`, ADR 0506), in the director on written features.
@Suite(.largeStack) struct EchoAnswerTests {
    static let gap = 0.375
    /// The frame each snare's repeat is read at, and how much later its drum hit is reported.
    static let lateFrames = 2

    /// The director's directions over 24 s: a backbeat's snare every 2 s from 12 s, with
    /// `repeats` at `gap`, each 0.6 of the last, heard by the drums tracker too.
    static func directions(lever: Double, repeats: Int = 3, echo: Bool = true) -> [Direction] {
        var base = TuningValues()
        base[.echoAnswer] = lever
        var director = Director(seed: 5)
        return (0..<(24 * 60)).map { frame in
            var heard = DirectorTests.hard(Double(frame) / 60)
            for bar in 6..<12 {
                for count in 0...repeats {
                    let at = Int((2 * Double(bar) + gap * Double(count)) * 60)
                    if frame == at + lateFrames {
                        (heard.drums.snare, heard.drums.snareConfidence) = (0.8, 0.5)
                    }
                    guard echo else { continue }
                    heard.echo = EchoReading(
                        gapSeconds: Float(gap), feedback: 0.6, confidence: 0.8,
                        heard: heard.echo.heard)
                    if frame == at, count > 0 {
                        heard.echo.heard = .init(
                            share: pow(0.6, Float(count)), seconds: Float(gap) * Float(count))
                    }
                }
            }
            return director.step(features: heard, occupancy: nil, dt: 1 / 60, base: base)
        }
    }

    /// Each repeat throws once, smaller than the one before and another way, over pieces of the
    /// body or its hit's own part, and starts no flash; the drum hit that is the repeat throws
    /// nothing. No camera cut comes of it.
    @Test func eachRepeatIsItsHitsThrowSmallerAndElsewhere() throws {
        let on = Self.directions(lever: 1)
        var answered = 0
        for bar in 6..<12 {
            let start = 120 * bar
            let hit = on[start + Self.lateFrames]
            guard hit.snareTwist != 0 else { continue }
            var last = hit
            for count in 1...3 {
                let at = start + Int(Self.gap * Double(count) * 60)
                let thrown = on[at]
                guard thrown.snareTwist != 0 else { continue }
                answered += 1
                let share = abs(thrown.snareTwist / hit.snareTwist)
                #expect(abs(share - pow(0.6, Float(count))) < 0.01, "\(share)")
                #expect(abs(thrown.snareTwist) < abs(last.snareTwist))
                #expect(thrown.snareWay != last.snareWay)
                #expect(thrown.snarePart.share < 0.5 && !thrown.flash.fromSnare)
                #expect(on[(at + 1)..<(at + 8)].allSatisfy { $0.snareTwist == 0 })
                last = thrown
            }
        }
        #expect(answered >= 9, "\(answered)")
    }

    /// At Echo Answer 0 a delay changes nothing: the direction is the one with none read.
    @Test func atEchoAnswerZeroADelayChangesNothing() {
        #expect(Self.directions(lever: 0) == Self.directions(lever: 0, echo: false))
        #expect(Self.directions(lever: 1, echo: false) == Self.directions(lever: 0, echo: false))
    }
}
