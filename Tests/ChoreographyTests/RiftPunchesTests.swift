import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Rift punches (ADR 0499): each note that would glint or punch opens a rift at a place of its
/// own, off the body's centre and away from the last one's, whose push rises and falls
/// smoothly; some drift apart over bars; Rift Punches 0 leaves the director as it was.
@Suite(.largeStack) struct RiftPunchesTests {
    static let dt: Float = 1.0 / 60

    /// Steps `rifts` for `seconds`, a note every `gap` seconds at light 1, and returns each
    /// frame's rifts.
    static func run(
        _ rifts: inout RiftPunches, seconds: Float, gap: Float, lever: Float = 1
    ) -> [RiftPunches.Frame] {
        var strikes = 0
        return (0..<Int(seconds / dt)).map { index in
            let time = Float(index) * dt
            let note = Int(time / gap)
            if note != strikes { strikes = note }
            rifts.step(strikes: strikes, light: 1, lever: lever, bar: 2, seed: 7, dt: dt)
            return rifts.frame
        }
    }

    /// Each new rift's place, in the order drawn.
    static func places(_ frames: [RiftPunches.Frame]) -> [SIMD3<Float>] {
        var seen: [SIMD3<Float>] = []
        for frame in frames {
            for rift in frame.rifts where rift.strength > 0 && !seen.contains(rift.place) {
                seen.append(rift.place)
            }
        }
        return seen
    }

    /// Notes in a row open rifts at places far apart round the frame's middle.
    @Test func consecutivePunchesDrawDifferentPlaces() {
        var rifts = RiftPunches()
        let places = Self.places(Self.run(&rifts, seconds: 20, gap: 0.3))
        #expect(places.count > 50)
        for (a, b) in zip(places, places.dropFirst()) {
            let turn = abs(remainder(atan2(b.y, b.x) - atan2(a.y, a.x), 2 * .pi))
            #expect(turn > 0.9 * RiftPunches.leastTurn, "\(a) then \(b)")
            #expect(simd_distance(a, b) > 0.25, "\(a) then \(b)")
        }
    }

    /// A run of notes longer than its rift stays open opens another once that one has closed. Fails
    /// if it strengthens the closed one, whose axis and bend are none, so their directions aren't
    /// numbers and the flock's particles are lost.
    @Test func aRunOutlastingItsRiftOpensAnother() {
        var rifts = RiftPunches()
        let frames = Self.run(&rifts, seconds: 10, gap: 0.1)
        #expect(Self.places(frames).count > 5)
        for frame in frames {
            for rift in frame.rifts where rift.strength > 0 {
                #expect(abs(simd_length(rift.axis) - 1) < 1e-4, "\(rift)")
            }
            if let edge = frame.edge { #expect(simd_length(edge).isFinite, "\(edge)") }
        }
    }

    /// Every rift lies off the body's centre, across the frame and in the body, and most lie
    /// toward the far end of the range.
    @Test func placesAreOffCentre() {
        var rifts = RiftPunches()
        let places = Self.places(Self.run(&rifts, seconds: 40, gap: 0.3))
        let across = places.map { simd_length(SIMD2($0.x, $0.y / RiftPunches.flat)) }
        #expect(across.allSatisfy { $0 >= RiftPunches.across.lowerBound - 1e-5 })
        #expect(places.allSatisfy { simd_length($0) >= RiftPunches.across.lowerBound * 0.79 })
        #expect(across.reduce(0, +) / Float(across.count) > 0.6)
    }

    /// A rift's push starts at 0 and climbs no faster than its eased rise, its width grows
    /// smoothly, and some rifts after slow notes still push bars after their punch.
    @Test func valuesEase() {
        var rifts = RiftPunches()
        let frames = Self.run(&rifts, seconds: 60, gap: 1.2)
        // The steepest a smoothstep over the rise climbs in a frame, with a drift's share on it.
        let steepest =
            1.5 * Self.dt / RiftPunches.riseSeconds * (1 + RiftPunches.driftShares.upperBound)
        var drifted = false
        for (before, after) in zip(frames, frames.dropFirst()) {
            for slot in 0..<RiftPunches.slots {
                let (a, b) = (before.rifts[slot], after.rifts[slot])
                if a.place != b.place {
                    #expect(a.strength < 0.05 && b.strength == 0)
                    continue
                }
                #expect(abs(b.strength - a.strength) < steepest + 1e-4)
                #expect(abs(b.width - a.width) < 0.01)
                if b.strength > 0 && b.punch < 0.01 { drifted = true }
            }
        }
        #expect(drifted)
    }

    /// A run of notes closer than `runSeconds` strengthens one rift rather than opening more.
    @Test func aRunOfNotesIsOneRift() {
        var rifts = RiftPunches()
        let frames = Self.run(&rifts, seconds: 0.5, gap: 1.0 / 30)
        #expect(Self.places(frames).count < 5)
    }

    /// A piano held sure, a note struck every 0.4 s.
    static func piano(_ seconds: Double) -> LiveFeatures {
        let note = Int(seconds / 0.4)
        let age = Float(seconds - Double(note) * 0.4)
        return LiveFeatures(
            bands: SIMD16(repeating: 0.2), level: 0.4, onsets: .zero, isTapped: true,
            notes: SIMD8(Float(55 + note % 12), 0.9 * exp(-age), 0, 0, 0, 0, 0, 0), piano: 0.9)
    }

    /// Through the director: at Rift Punches 0 the direction holds no rift and is the same,
    /// rifts aside, as at 1, whose notes open rifts.
    @Test func atZeroTheDirectorIsAsBefore() {
        func run(_ lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.riftPunch] = lever
            return DirectorTests.run(
                seconds: 12, base: base, director: Director(seed: 5), source: Self.piano)
        }
        let (off, on) = (run(0), run(1))
        #expect(off.allSatisfy { $0.direction.riftPunches == RiftPunches.Frame() })
        #expect(on.contains { $0.direction.riftPunches != RiftPunches.Frame() })
        for (a, b) in zip(off, on) {
            var b = b.direction
            b.riftPunches = RiftPunches.Frame()
            #expect(a.direction == b)
        }
    }
}
