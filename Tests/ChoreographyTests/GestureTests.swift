import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Quick pushes read as one gesture whose direction turns slowly, and slow ones each go their own
/// way (ADR 0542): the loud drums' gusts and the bass's notes.
@Suite(.largeStack) struct GestureTests {
    static let dt = Float(1.0 / 60)

    static func angle(_ one: SIMD3<Float>, _ other: SIMD3<Float>) -> Float {
        acos(min(max(simd_dot(one, other), -1), 1))
    }

    /// Each gust's frame as it starts, of hits `gap` seconds apart for 12 s, past the first four.
    static func gusts(_ gap: Float, drums: Float = 0.4, seed: UInt32) -> [DropActs.Frame] {
        var loud = LoudLead()
        var gusts: [DropActs.Frame] = []
        let every = Int((gap / dt).rounded())
        for index in 0..<720 {
            var moment = LoudLead.Moment(drums: drums, strain: 0)
            moment.hit = index % every == 0 ? (index % (3 * every) == 0 ? .snare : .other) : nil
            loud.step(moment, seed: seed, dt: dt)
            if gusts.last?.seed != loud.frame.seed, loud.frame.seed != 0 {
                gusts.append(loud.frame)
            }
        }
        return Array(gusts.dropFirst(4))
    }

    @Test func quickGustsKeepOneTurningWay() {
        for seed in UInt32(1)...4 {
            let quick = Self.gusts(0.33, seed: seed)
            #expect(quick.count > 20)
            let turns = zip(quick, quick.dropFirst()).map { Self.angle($0.way, $1.way) }
            #expect(turns.max()! < 0.5, "\(turns)")
            // It does turn, over seconds, and the same places go on moving.
            #expect(quick.contains { Self.angle($0.way, quick[0].way) > 1 })
            #expect(Set(quick.map(\.lobes)).count == 1 && quick.allSatisfy { $0.quick > 0.7 })
            let slow = Self.gusts(1.2, seed: seed)
            // Each takes a part of the flock even alone, less of one in a solo.
            #expect(slow.allSatisfy { $0.quick > 0.7 })
            #expect(Self.gusts(1.2, drums: 1, seed: seed).allSatisfy { $0.quick < 0.6 })
            #expect(Set(slow.map(\.lobes)).count == slow.count)
            #expect(zip(slow, slow.dropFirst()).contains { Self.angle($0.way, $1.way) > 1.2 })
        }
    }

    /// How fast the bass's push turns at most, in radians a second, and how quick it reads, on
    /// notes `gap` seconds apart that jump an octave.
    static func bass(_ gap: Double) -> (turns: Float, quick: Float, pushes: Float) {
        var notes = BassNotes()
        var (turns, before, most): (Float, BassNotes.Lump?, Float) = (0, nil, 0)
        for index in 0..<720 {
            let at = Double(index) / 60 / gap
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.4), level: 0.75, onsets: .zero, isTapped: true)
            if at - at.rounded(.down) < 0.75 {
                let low = Int(at) % 2 == 0
                features.bands[low ? 1 : 3] = 0.75
                features.sweep.bassHz = low ? 55 : 110
            }
            notes.step(features, BassNotesTests.moment(), dt: dt)
            guard index > 240 else { continue }
            let lump = notes.frame.lumps.max { $0.push < $1.push }!
            if let before, before.push > 0.2, lump.push > 0.2, lump.seed == before.seed {
                turns = max(turns, angle(lump.way, before.way) / dt)
            }
            (before, most) = (lump, max(most, lump.push))
        }
        return (turns, notes.gesture.quick, most)
    }

    @Test func aQuickBassLineIsOneGesture() {
        let (quick, slow) = (Self.bass(0.33), Self.bass(0.85))
        #expect(quick.quick > 0.8 && slow.quick == 0, "\(quick) \(slow)")
        #expect(quick.turns < 1.6, "\(quick)")
        #expect(quick.pushes > 0.6 && slow.pushes > 0.6, "\(quick) \(slow)")
    }
}
