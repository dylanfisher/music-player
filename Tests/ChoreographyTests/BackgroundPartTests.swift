import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// What roams outside the body follows one part of the music for bars, one the body shows little
/// (ADR 0602).
@Suite struct BackgroundPartTests {
    typealias Part = BackgroundPart.Part

    /// Steps `seconds` of music with `heard`'s parts clearly there, each hit on every other beat.
    @discardableResult
    static func run(
        _ background: inout BackgroundPart, _ heard: Set<Part>, seconds: Double,
        shown: Set<Part> = [], lever: Float = 1, room: Float = 1, calm: Float = 0
    ) -> [BackgroundPart.Frame] {
        (0..<Int(seconds * 60)).map { step in
            let hit = step % 60 == 0
            background.step(
                Part.allCases.map {
                    BackgroundPart.Hearing(
                        presence: heard.contains($0) ? 1 : 0,
                        hit: heard.contains($0) && hit ? 1 : 0, tone: 0.5)
                }, shares: Part.allCases.map { shown.contains($0) ? 1 : 0.2 }, lever: lever,
                room: room, calm: calm, hue: 0.5, seed: 9, beat: 0.5, dt: 1 / 60)
            return background.frame
        }
    }

    /// Of a voice the body shows and a pad it doesn't, it takes the pad, stays with it when others
    /// come in for less than its bars, and goes to another once the pad is gone, letting go between.
    @Test func itStaysWithAPartTheBodyLeaves() {
        var background = BackgroundPart()
        Self.run(&background, [.voice, .pad], seconds: 12, shown: [.voice])
        #expect(background.part == .pad && background.weight > 0.8)
        Self.run(&background, [.voice, .pad, .hats], seconds: 4, shown: [.voice, .pad])
        #expect(background.part == .pad)
        let after = Self.run(&background, [.line], seconds: 25)
        #expect(background.part == .line && background.weight > 0.8)
        #expect(after.contains { $0.isNone })
    }

    /// Over two minutes each way shows and rests, softly: no step jumps.
    @Test func itsWaysComeAndGo() {
        var background = BackgroundPart()
        let frames = Self.run(&background, [.hats], seconds: 120)
        for (value, top) in [
            (frames.map { abs($0.turn) }, BackgroundPart.turnRate),
            (frames.map(\.tint), BackgroundPart.tint),
            (frames.map { abs($0.gather) }, BackgroundPart.gather),
        ] {
            let late = value.dropFirst(900)
            let (most, least) = (late.max()!, late.min()!)
            #expect(most > 0.2 && least < 0.02, "\(most) \(least)")
            #expect(zip(value, value.dropFirst()).allSatisfy { abs($1 - $0) < 0.2 * top })
        }
    }

    /// Nothing at lever 0, in silence, or while a leading kick has the background.
    @Test func itRests() {
        for (heard, lever, room) in [([Part.hats], 0, 1), ([], 1, 1), ([.hats], 1, 0)]
            as [(Set<Part>, Float, Float)]
        {
            var background = BackgroundPart()
            let frames = Self.run(&background, heard, seconds: 10, lever: lever, room: room)
            #expect(frames.allSatisfy { $0.isNone })
        }
    }
}
