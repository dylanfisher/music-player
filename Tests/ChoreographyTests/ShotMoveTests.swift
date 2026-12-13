import Foundation
import Testing

@testable import Choreography

/// Moves (99v2b, ADR 0315): each a row of curve, length and trails, scheduled on the beat.
@Suite struct ShotMoveTests {
    /// A move cut in on by another keeps its speed: the second starts at the speed the first
    /// had, and a minimum-jerk move lands where it was sent, still. Mutation: `moved` drops
    /// `speed` from its minimum-jerk curve.
    @Test func aChainOfMovesCarriesItsSpeed() {
        let h: Float = 1e-3
        func first(_ t: Float) -> Float {
            ShotMove.moved(1, along: .minimumJerk, at: t, speed: 0)
        }
        let cutIn: Float = 0.4
        let speed = (first(cutIn) - first(cutIn - h)) / h
        // The second move, 1.5 s from where the first was to 3, its speed over its length.
        let from = first(cutIn)
        func second(_ t: Float) -> Float {
            from
                + ShotMove.moved(3 - from, along: .minimumJerk, at: t / 1.5, speed: speed * 1.5)
        }
        let after = (second(h) - second(0)) / h
        #expect(abs(after - speed) < 0.02 * speed, "\(speed) then \(after)")
        #expect(abs(second(1.5) - 3) < 1e-4)
        #expect(abs(second(1.5) - second(1.5 - h)) / h < 0.01)
    }

    /// A whip does most of its turn in its first eighth, then settles where it was sent.
    /// Mutation: `whipRate` 3.
    @Test func aWhipTurnsMostInItsFirstEighth() {
        #expect(ShotMove.moved(1, along: .whip, at: 0.125, speed: 0) > 0.75)
        #expect(abs(ShotMove.moved(1, along: .whip, at: 1, speed: 0) - 1) < 1e-5)
    }

    /// A jump starts the trails over; an ease and a stutter don't, so the stutter's zoom
    /// smears. A calm signal gets no jump, whip or stutter (rule 6). Mutation: the stutter's
    /// row clears the trails.
    @Test func onlyAJumpClearsTheTrailsAndCalmGetsNoneOfTheHardMoves() {
        for kind in ShotMove.Kind.allCases {
            let row = ShotMove.row(kind)
            #expect(row.clearsTrails == (kind == .jump), "\(kind)")
            if [.jump, .whip, .stutter].contains(kind) { #expect(!row.calm, "\(kind)") }
        }
        #expect(ShotMove.moved(1, along: .steps(3), at: 0.5, speed: 0) == Float(1) / 3)
    }

    /// At 60 and 120 frames a second, on a 128 BPM grid whose beats fall mid-frame, a jump
    /// fires once a beat in the frame that contains it, never after; an arrival that leads its
    /// beat by its length has arrived by the end of that frame and not before its start.
    /// Mutation: `fires` on the frame after the beat (`-dt < timeToBeat <= 0`).
    @Test(arguments: [60.0, 120.0])
    func movesLandOnTheirBeat(_ fps: Double) {
        let dt = Float(1 / fps)
        let beat: Float = 60 / 128
        let beats = (0..<16).map { 0.0137 + Float($0) * beat }
        let arrival: Float = 2 * beat
        for frame in 0..<Int(8 * fps) {
            let t = Float(frame) * dt
            guard let next = beats.first(where: { $0 >= t }) else { break }
            let fired = ShotMove.fires(timeToBeat: next - t, dt: dt)
            #expect(fired == (next < t + dt), "frame at \(t), beat at \(next)")
        }
        let target = beats[6]
        let start = target - ShotMove.lead(.minimumJerk, seconds: arrival)
        let frame = (target / dt).rounded(.down)
        let s = (frame * dt + dt - start) / arrival
        #expect(ShotMove.moved(1, along: .minimumJerk, at: s, speed: 0) == 1)
        #expect(
            ShotMove.moved(
                1, along: .minimumJerk, at: (frame * dt - dt - start) / arrival, speed: 0) < 1)
    }
}
