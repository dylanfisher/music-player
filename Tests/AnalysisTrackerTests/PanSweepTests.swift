import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// An auto-pan and a widening read live from generated stereo (`PanSweep`, `Widening`, ADR
/// 0506).
@Suite struct PanSweepTests {
    /// The stereo features after each hop of `left` and `right`, with the time.
    static func hops(
        _ left: [Float], _ right: [Float]
    ) -> [(seconds: Double, stereo: StereoFeatures)] {
        let analyzer = LiveAnalyzer()
        let hop = LiveAnalyzer.hopSamples
        return left.withUnsafeBufferPointer { left in
            right.withUnsafeBufferPointer { right in
                stride(from: 0, to: left.count - hop, by: hop).map { offset in
                    analyzer.addStereo(
                        left: UnsafeBufferPointer(rebasing: left[offset..<(offset + hop)]),
                        right: UnsafeBufferPointer(rebasing: right[offset..<(offset + hop)]),
                        sampleRateHz: SongAudio.rateHz)
                    return (
                        Double(offset + hop) / SongAudio.rateHz, analyzer.features.stereo
                    )
                }
            }
        }
    }

    /// `samples` panned to `pan` of the time, -1 left to 1 right, at constant power.
    static func panned(
        _ samples: [Float], _ pan: (Double) -> Double
    ) -> (left: [Float], right: [Float]) {
        let angles = samples.indices.map {
            (pan(Double($0) / SongAudio.rateHz) + 1) * .pi / 4
        }
        return (
            zip(samples, angles).map { $0 * Float(cos($1)) },
            zip(samples, angles).map { $0 * Float(sin($1)) }
        )
    }

    static func sum(_ a: [Float], _ b: [Float]) -> [Float] { zip(a, b).map(+) }

    /// A chord swept half the way to each side once every 2 s, over a beat in the middle: read
    /// at half a turn a second, its place now on the side it sounds. A second later than it
    /// stops there is no sweep.
    @Test func aSweptChordIsReadAtItsPeriod() throws {
        var chord = SongAudio(seconds: 12)
        for hz in [440.0, 554, 659] { chord.tone(hz, from: 0, to: 12, gain: 0.15) }
        var beat = SongAudio(seconds: 12)
        for index in 0..<24 { beat.kick(at: 0.5 * Double(index), gain: 0.3) }
        let swept = Self.panned(chord.samples) { $0 < 9 ? 0.5 * sin(.pi * $0) : 0 }
        let hops = Self.hops(
            Self.sum(swept.left, beat.samples), Self.sum(swept.right, beat.samples))
        let at = try #require(hops.first { $0.seconds >= 8.5 }?.stereo.midSweep)
        #expect(abs(at.rateHz - 0.5) < 0.05 && at.confidence > 0.5, "\(at)")
        #expect(at.offset > 0.3, "\(at)")
        #expect(hops.last?.stereo.midSweep == PanMotion.none)
    }

    /// Nothing sweeps in a static mix: hats held to the right with a snare in the middle turn
    /// the high group's pan from side to side on the beat, a chord held to the left stays.
    @Test func aStaticMixSweepsNowhere() {
        var hats = SongAudio(seconds: 8)
        var snares = SongAudio(seconds: 8)
        for beat in 0..<16 {
            hats.hat(at: 0.5 * Double(beat), gain: 0.4)
            hats.hat(at: 0.5 * Double(beat) + 0.25, gain: 0.4)
            if beat % 2 == 1 { snares.snare(at: 0.5 * Double(beat), gain: 0.5) }
        }
        var chord = SongAudio(seconds: 8)
        chord.tone(440, from: 0, to: 8, gain: 0.05)
        let right = Self.panned(hats.samples) { _ in 0.7 }
        let left = Self.panned(chord.samples) { _ in -0.6 }
        let hops = Self.hops(
            Self.sum(Self.sum(right.left, left.left), snares.samples),
            Self.sum(Self.sum(right.right, left.right), snares.samples))
        #expect(
            hops.allSatisfy {
                $0.stereo.midSweep.confidence == 0 && $0.stereo.highSweep.confidence == 0
            })
        #expect(hops.filter { $0.seconds > 1 }.allSatisfy { $0.stereo.widening < 0.3 })
    }

    /// A mix that opens from the middle to two different sides after a rest is a widening a
    /// second later, and is the usual width in the end; one that stays wide from its start isn't.
    @Test func aMixOpeningIsAWidening() {
        func most(_ widthAt: (Double) -> Float, seconds: Double) -> [Float] {
            var widening = Widening(hopSeconds: 0.0058)
            return (0..<Int(seconds / 0.0058)).map { hop in
                let at = Double(hop) * 0.0058
                return widening.advance(width: widthAt(at), heard: at < 6 || at > 8)
            }
        }
        let opening = most({ $0 < 10 ? 0.1 : 0.35 }, seconds: 40)
        let hop = { (seconds: Double) in Int(seconds / 0.0058) }
        #expect(opening[..<hop(10)].allSatisfy { $0 == 0 })
        #expect(opening[hop(11.5)] > 0.8 && opening[hop(39)] < 0.1)
        #expect(most({ _ in 0.35 }, seconds: 12).allSatisfy { $0 == 0 })
    }
}
