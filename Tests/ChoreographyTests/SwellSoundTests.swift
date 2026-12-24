import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// What a swell sounds like (ADR 0550), read from made-up sound through the live analysis: its
/// slow wobble with its rate and how it settles, and how fast its noise changes pitch.
@Suite(.largeStack) struct SwellSoundTests {
    static let rate = 44_100.0

    /// The frames at 60 a second that `sound`, of the seconds and a noise of -1 to 1, gives.
    static func heard(
        seconds: Double, moment: SwellSound.Moment = SwellSound.Moment(),
        _ sound: (Double, Float) -> Float
    ) -> [SwellSoundFrame] {
        let analyzer = LiveAnalyzer(trackers: false, live: false)
        var read = SwellSound()
        read.startTrack(seed: 3)
        var random = SeededRandom(seed: 9)
        let count = Int(rate / 60)
        return (0..<Int(seconds * 60)).map { frame in
            let samples = (0..<count).map {
                sound(Double(frame * count + $0) / rate, 2 * random.next() - 1)
            }
            samples.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rate) }
            read.step(analyzer.features, moment, dt: 1 / 60)
            return read.frame
        }
    }

    /// A low buzz, `decibels` under full.
    static func buzz(_ at: Double, _ decibels: Double) -> Float {
        let tone = (1...8).reduce(0.0) { $0 + sin(2 * .pi * 82 * Double($1) * at) / Double($1) }
        return Float(0.3 * tone * pow(10, decibels / 20))
    }

    @Test(arguments: [0.9, 1.6, 2.7, 4.3]) func aWobbleRocksAtItsRateAndSettles(_ hz: Double) {
        // It wobbles by 8 dB from 2 to 9 s, and then holds.
        let frames = Self.heard(seconds: 16) { at, _ in
            let swing = at > 2 && at < 9 ? 4 * sin(2 * .pi * hz * at) : 0
            return Self.buzz(at, swing - 8)
        }
        let whole = frames[Int(60 * (4 + 1.5 / hz))..<530]
        print(
            "wobble \(hz): rock \(whole.map(\.rock).max()!), least \(whole.map(\.rock).min()!), "
                + "rate \(whole.last!.rate), after \(frames.last!.rock)")
        #expect(whole.map(\.rock).min()! > 0.3)
        #expect(abs(Double(whole.last!.rate) / hz - 1) < 0.15)
        #expect(frames.last!.rock < 0.1)
        // It turns at that rate, so it stays with the sound.
        let turns = zip(whole, whole.dropFirst()).reduce(0.0) {
            let step = Double($1.1.phase - $1.0.phase)
            return $0 + step - 2 * .pi * (step / (2 * .pi)).rounded()
        }
        #expect(abs(turns / (2 * .pi) / (Double(whole.count) / 60) / hz - 1) < 0.08)
    }

    /// A kick on each beat with hats between, under a held tone and with no beat known, rocks
    /// nothing and stirs little. Fails without the onsets' part in either.
    @Test func drumsAreNoSwell() {
        let late = Self.heard(seconds: 12) { at, noise in
            let kick = at.truncatingRemainder(dividingBy: 0.484)
            let hat = (at + 0.242).truncatingRemainder(dividingBy: 0.484)
            return Self.buzz(at, -16) + Float(0.5 * exp(-kick / 0.12) * sin(314 * kick))
                + Float(0.12 * exp(-hat / 0.03)) * noise
        }.dropFirst(300)
        #expect(late.map(\.rock).max()! < 0.05)
        #expect(late.map(\.stir).max()! < 0.3)
    }

    /// A wobble under an attack every 3.4 s, whose jump is four times its size, is still found.
    @Test func aWobbleUnderBarsOfAttacksRocks() {
        let frames = Self.heard(seconds: 20) { at, _ in
            let into = at.truncatingRemainder(dividingBy: 3.4)
            return Self.buzz(at, -4 - 3.5 * into + 3 * sin(2 * .pi * 1.2 * into))
        }
        let late = frames[600...]
        let mean = late.reduce(0) { $0 + $1.rock } / Float(late.count)
        print("wobble under bars: \(mean) at \(frames.last!.rate)")
        #expect(mean > 0.25)
        #expect(abs(frames.last!.rate - 1.2) < 0.25)
    }

    /// Sound with no wobble rocks nothing: a held tone, one struck every 3.4 s that dies away,
    /// noise, and a beat that is known.
    @Test func soundWithNoWobbleStands() {
        let held = Self.heard(seconds: 10) { at, _ in Self.buzz(at, -8) }
        let struck = Self.heard(seconds: 16) { at, _ in
            Self.buzz(at, -4 - 5 * at.truncatingRemainder(dividingBy: 3.4))
        }
        let noise = Self.heard(seconds: 10) { _, noise in 0.3 * noise }
        let beat = Self.heard(seconds: 10, moment: SwellSound.Moment(beat: 0.5)) { at, _ in
            Self.buzz(at, -2 - 60 * at.truncatingRemainder(dividingBy: 0.5))
        }
        for (name, frames) in [
            ("held", held), ("struck", struck), ("noise", noise), ("beat", beat),
        ] {
            let most = frames[180...].map(\.rock).max()!
            print("no wobble, \(name): \(most)")
            #expect(most < 0.2, "\(name)")
        }
    }

    /// A swell of noise stirs, finer where its pitch moves fast than where it holds, and steady
    /// loud noise stops.
    @Test func noiseStirsByHowFastItsPitchMoves() {
        func swell(_ hz: Double) -> [SwellSoundFrame] {
            var (low, band) = (Float(0), Float(0))
            return Self.heard(seconds: 24) { at, noise in
                // A band of noise that sweeps two octaves each way `hz` times a second.
                let center = 1500 * pow(2, 2 * sin(2 * .pi * hz * at))
                let f = Float(2 * sin(.pi * center / Self.rate))
                low += f * band
                band += f * (noise - low - 0.7 * band)
                let level = at < 3 ? -40 : at < 6 ? -40 + 12 * (at - 3) : -4
                return 0.8 * (band + 0.2 * noise) * Float(pow(10, level / 20))
            }
        }
        let (still, fast) = (swell(0), swell(0.8))
        let late = 300..<420
        func mean(_ frames: [SwellSoundFrame], _ value: (SwellSoundFrame) -> Float) -> Float {
            frames[late].reduce(0) { $0 + value($1) } / Float(late.count)
        }
        print(
            "stir still \(mean(still, \.stir)) fine \(mean(still, \.fine)), fast "
                + "\(mean(fast, \.stir)) fine \(mean(fast, \.fine)), after \(still.last!.stir)")
        #expect(mean(still, \.stir) > 0.1)
        #expect(mean(fast, \.stir) > 1.5 * mean(still, \.stir))
        #expect(mean(fast, \.fine) > mean(still, \.fine) + 0.25)
        #expect(still.last!.stir < 0.5 * mean(still, \.stir))
    }

    /// At both levers' 0 the director gives the flock none of it.
    @Test func atZeroNothingIsGiven() {
        var director = Director()
        director.startTrack(nil, seed: 5)
        var base = TuningValues()
        (base[.swellStir], base[.wobbleRock]) = (0, 0)
        for frame in 0..<600 {
            let level = Float(0.7 + 0.1 * sin(2 * .pi * 2.4 * Double(frame) / 60))
            let direction = director.step(
                features: LiveFeatures(
                    bands: SIMD16(repeating: level), level: level, onsets: .zero, isTapped: true),
                occupancy: nil, dt: 1 / 60, base: base)
            #expect(direction.swellSound == SwellSoundFrame())
        }
    }
}
