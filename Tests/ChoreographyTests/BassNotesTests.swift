import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Each bass note moves one part of the body (ADR 0542), on a generated line at 75 BPM: two notes
/// of 0.5 s and 1.2 s, an octave apart, and a kick between them.
@Suite(.largeStack) struct BassNotesTests {
    static let fps = 60.0
    static let bar = 3.2

    /// `pitched`, whether the analysis reads the notes' pitch, as it can't a sine's.
    static func music(_ seconds: Double, pitched: Bool = true) -> LiveFeatures {
        let at = seconds.truncatingRemainder(dividingBy: bar)
        let note: Float? = at < 0.5 ? 50 : (1.6..<2.8).contains(at) ? 100 : nil
        let kick = at >= 1 ? Float(exp(-(at - 1) / 0.05)) : 0
        var bands = SIMD16<Float>(repeating: 0.4)
        for band in Orbs.lowBands { bands[band] = max(0.3 + 0.4 * kick, note == nil ? 0.3 : 0.6) }
        if let note { bands[note < 70 ? 1 : 3] = 0.75 }
        var features = LiveFeatures(
            bands: bands, level: 0.75, onsets: SIMD3(kick, 0, 0), isTapped: true)
        if pitched { features.sweep.bassHz = note ?? 0 }
        if at >= 1, at < 1 + 1 / fps - 1e-6 {
            (features.drums.kick, features.drums.kickConfidence) = (0.8, 0.4)
        }
        return features
    }

    static func moment(part: Int = 0, size: Float = 1) -> BassNotes.Moment {
        BassNotes.Moment(part: part, seed: 7, range: nil, size: size, calm: 0, isFree: true)
    }

    /// Each place a lump pushed over half its size in a frame of `bars` of the line, past the
    /// first two, which tell a line with no map its range.
    static func pushes(bars: Int = 6, part: Int = 0, pitched: Bool = true) -> [SIMD3<Float>] {
        var notes = BassNotes()
        var held: [SIMD3<Float>] = []
        for index in 0..<Int(Double(bars) * bar * fps) {
            notes.step(
                music(Double(index) / fps, pitched: pitched), moment(part: part),
                dt: Float(1 / fps))
            guard Double(index) / fps > 2 * bar else { continue }
            held += notes.frame.lumps.filter { $0.push > 0.5 * $0.size && $0.size > 0 }.map(\.place)
        }
        return held
    }

    /// The two notes move two places, the low one lower on the body, each the same every bar and
    /// the long note's longer; the kick moves neither. Another part of the track may lie on the
    /// other side.
    @Test(arguments: [true, false]) func aNoteMovesItsOwnPlace(pitched: Bool) throws {
        let held = Self.pushes(pitched: pitched)
        let (low, high) = (try #require(held.min { $0.y < $1.y }), held.max { $0.y < $1.y }!)
        #expect(high.y - low.y > 0.3, "\(low) \(high)")
        let lows = held.filter { simd_distance($0, low) < 0.1 }.count
        let highs = held.filter { simd_distance($0, high) < 0.1 }.count
        #expect(lows + highs == held.count, "\(Set(held))")
        #expect(Double(highs) > 1.7 * Double(lows), "\(lows) \(highs)")
        let sides = (0..<8).map { Self.pushes(bars: 3, part: $0).map(\.x).reduce(0, +) > 0 }
        #expect(Set(sides).count == 2, "\(sides)")
    }

    /// Under the director the notes push, and the kicks' way in keeps to the other side; at Bass
    /// Notes 0 there are none.
    @Test func theDirectorPushesTheNotes() {
        func direct(_ lever: Double) -> [Direction] {
            var director = Director()
            director.startTrack(nil, seed: 3)
            var base = TuningValues()
            base[.bassNotes] = lever
            return (0..<Int(20 * Self.fps)).map {
                director.step(
                    features: Self.music(Double($0) / Self.fps), occupancy: nil,
                    dt: Float(1 / Self.fps), base: base)
            }
        }
        let on = direct(1)
        #expect(on.map(\.bassNotes.amount).max()! > 0.4)
        #expect(direct(0).allSatisfy { $0.bassNotes == BassNotes.Frame() })
    }
}
