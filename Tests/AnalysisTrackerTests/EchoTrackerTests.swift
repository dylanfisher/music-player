import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// A delay read live (`EchoTracker`, ADR 0506), on generated drums.
@Suite struct EchoTrackerTests {
    /// The features after each hop of `audio`, with the time.
    static func hops(_ audio: SongAudio) -> [(seconds: Double, features: LiveFeatures)] {
        var hops: [(Double, LiveFeatures)] = []
        TrackerAudio.analyze(audio.samples, hop: LiveAnalyzer.hopSamples) { hops.append(($0, $1)) }
        return hops
    }

    /// Whether any hop reads a delay sure enough to answer.
    static func readsAnEcho(_ audio: SongAudio) -> Bool {
        hops(audio).contains {
            $0.features.echo.heard != nil
                && $0.features.echo.confidence >= EchoTracker.knownDelay
        }
    }

    /// A snare every 2 s with three repeats a dotted 8th apart at 120 BPM, each 0.6 of the
    /// last, over a held pad and a kick on each beat: read with that gap and fall, and from the
    /// second snare on each repeat is told as it strikes, before the drums tracker hears it.
    @Test func aSnareRepeatingADotted8thApartIsAnEcho() throws {
        var audio = SongAudio(seconds: 8)
        audio.pad(from: 0, to: 8, gain: 0.03)
        for beat in 0..<16 { audio.kick(at: 0.5 * Double(beat), gain: 0.5) }
        for bar in 0..<4 {
            for count in 0...3 {
                audio.snare(
                    at: 0.2 + 2 * Double(bar) + 0.375 * Double(count),
                    gain: 0.6 * pow(0.6, Double(count)))
            }
        }
        let hops = Self.hops(audio)
        let echo = try #require(hops.last?.features.echo)
        #expect(abs(echo.gapSeconds - 0.375) < 0.01, "\(echo)")
        #expect(abs(echo.feedback - 0.6) < 0.08, "\(echo)")
        #expect(echo.confidence > 0.6, "\(echo)")
        for bar in 1..<4 {
            for count in 1...3 {
                let at = 0.2 + 2 * Double(bar) + 0.375 * Double(count)
                let near = hops.filter { $0.seconds >= at && $0.seconds < at + 0.1 }
                let hop = try #require(near.first { $0.features.echo.heard != nil }, "\(at)")
                let heard = hop.features.echo.heard!
                #expect(abs(heard.share - Float(pow(0.6, Double(count)))) < 0.12, "\(heard)")
                #expect(abs(heard.seconds - 0.375 * Float(count)) < 0.02, "\(heard)")
                let snare = near.first { $0.features.drums.snare > 0 }
                #expect(hop.seconds <= snare?.seconds ?? .infinity, "\(at)")
            }
        }
    }

    /// A kick on every beat with hats between and a backbeat is no echo, nor are sixteenth hats
    /// at one level.
    @Test func aSteadyPatternIsNoEcho() {
        var floor = SongAudio(seconds: 6)
        floor.groove(bars: 0..<3, bpm: 120, kick: 0.6, hat: 0.3)
        for beat in stride(from: 1, to: 12, by: 2) {
            floor.snare(at: 0.5 * Double(beat), gain: 0.4)
        }
        #expect(!Self.readsAnEcho(floor))
        var hats = SongAudio(seconds: 5)
        for step in 0..<40 { hats.hat(at: 0.125 * Double(step), gain: 0.4) }
        #expect(!Self.readsAnEcho(hats))
    }

    /// Hats accented 1, 0.7, 0.5, 0.7 fall as a delay's repeats do and then climb: read at most
    /// once, and never sure after the first climb.
    @Test func anAccentPatternThatClimbsBackEndsTheReading() {
        var audio = SongAudio(seconds: 6)
        for step in 0..<24 {
            audio.hat(at: 0.25 * Double(step), gain: 0.5 * [1, 0.7, 0.5, 0.7][step % 4])
        }
        let late = Self.hops(audio).filter { $0.seconds > 1.2 }
        #expect(late.allSatisfy { $0.features.echo.confidence < EchoTracker.knownDelay })
    }

    /// Hits that fall by a delay's share are one only where they share their colour: the same
    /// bands each time are, three kinds of sound in turn are not.
    @Test func hitsOfDifferentSoundsAreNoEcho() {
        func reading(_ bands: [Range<Int>]) -> EchoReading {
            let hopSeconds = 256.0 / 44_100
            var tracker = EchoTracker(hopSeconds: hopSeconds)
            var last = EchoReading.none
            for hop in 0..<220 {
                var power = SIMD16<Float>(repeating: 1e-8)
                let (count, since) = ((hop - 10) / 60, (hop - 10) % 60)
                if hop >= 10, count < 3 {
                    let level = pow(0.36, Float(count)) * exp(-Float(since) / 5)
                    for band in bands[count] { power[band] += 0.01 * level }
                }
                last = tracker.advance(power: power)
            }
            return last
        }
        let one = reading([5..<9, 5..<9, 5..<9])
        #expect(one.confidence > 0.3 && abs(one.feedback - 0.6) < 0.01, "\(one)")
        #expect(reading([5..<9, 8..<12, 12..<16]).confidence == 0)
    }
}
