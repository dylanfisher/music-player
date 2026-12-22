import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A crash and a cymbal swell read from the live bands and answered with light and a release
/// (`CymbalReading`, `CrashAnswer`, ADR 0471).
struct CrashAnswerTests {
    static let dt: Float = 1.0 / 60
    static let beat = 60.0 / 128

    /// Bands at 0.3 with the mids and highs raised to `mid` and `high` where higher.
    static func features(mid: Float = 0.3, high: Float = 0.3) -> LiveFeatures {
        var bands = SIMD16<Float>(repeating: 0.3)
        for band in CymbalReading.midBands { bands[band] = max(mid, 0.3) }
        for band in CymbalReading.highBands { bands[band] = max(high, 0.3) }
        return LiveFeatures(bands: bands, level: 0.6, onsets: .zero, isTapped: true)
    }

    /// A dry hit's rise of `rise` at `since` seconds after it, falling with the analyzer's
    /// release; 0 before it.
    static func dry(_ since: Double, _ rise: Float) -> Float {
        since < 0 ? 0 : rise * exp(-Float(since) / 0.3)
    }

    /// A crash at 1 s: the highs up to 0.85 and back down to 0.3 over 2 s, the mids a short
    /// broadband burst.
    static func crash(_ seconds: Double) -> LiveFeatures {
        let since = seconds - 1
        let high: Float = since < 0 || since > 2 ? 0.3 : 0.85 - 0.55 * Float(since) / 2
        return features(mid: 0.3 + dry(since, 0.3), high: high)
    }

    /// Closed hats on the 8ths at 128 BPM: only the highs rise, and fall back at once.
    static func hats(_ seconds: Double) -> LiveFeatures {
        features(high: 0.3 + dry(seconds.truncatingRemainder(dividingBy: beat / 2), 0.45))
    }

    /// A dry snare on beats 2 and 4: the mids and highs rise together and fall back.
    static func snare(_ seconds: Double) -> LiveFeatures {
        let since = (seconds - beat).truncatingRemainder(dividingBy: 2 * beat)
        let hit = seconds < beat ? 0 : dry(since, 0.4)
        return features(mid: 0.3 + hit, high: 0.3 + hit)
    }

    /// The highs climbing from 0.3 to 0.8 over 1 s to 4 s, then held.
    static func swell(_ seconds: Double) -> LiveFeatures {
        features(high: 0.3 + 0.5 * Float(min(max((seconds - 1) / 3, 0), 1)))
    }

    /// The reading stepped over `seconds` of `source`, with its crash level and swell each
    /// tenth of a second.
    static func read(
        _ source: (Double) -> LiveFeatures, seconds: Double, prior: Float? = nil
    ) -> (reading: CymbalReading, crash: [Float], swell: [Float]) {
        var reading = CymbalReading()
        var (crash, swell) = ([Float](), [Float]())
        for index in 0..<Int(seconds * 60) {
            reading.step(source(Double(index) / 60), prior: prior, dt: dt)
            if index % 6 == 5 {
                (crash, swell) = (crash + [reading.crash], swell + [reading.swell])
            }
        }
        return (reading, crash, swell)
    }

    /// A crash is read once, and its level falls with its highs over its 2 s; hats and a
    /// snare read none, nor any swell.
    @Test func aCrashIsReadAndAHatOrSnareIsNot() {
        let crash = Self.read(Self.crash, seconds: 5)
        #expect(crash.reading.crashes == 1)
        // Tenths: 1.5 s, 2 s, 2.6 s after the start, then past its end.
        #expect(crash.crash[14] > 0.6)
        #expect(crash.crash[14] > crash.crash[19] && crash.crash[19] > crash.crash[25])
        #expect(crash.crash[25] > 0 && crash.crash[34] == 0)
        // A crash with the hats playing on is still one crash.
        let over = Self.read(
            { seconds in
                let one = Self.crash(seconds).bands
                let other = Self.hats(seconds).bands
                return LiveFeatures(
                    bands: pointwiseMax(one, other), level: 0.6, onsets: .zero, isTapped: true)
            }, seconds: 5)
        #expect(over.reading.crashes == 1)
        for source in [Self.hats, Self.snare] {
            let read = Self.read(source, seconds: 10)
            #expect(read.reading.crashes == 0 && read.crash.allSatisfy { $0 == 0 })
            #expect(read.swell.allSatisfy { $0 < 0.2 })
        }
        // A map naming no cymbal asks more of the hold, one naming one less.
        #expect(Self.read(Self.crash, seconds: 5, prior: 1).reading.crashes == 1)
    }

    /// The highs climbing over 3 s read as a swell, which eases out once they hold.
    @Test func aClimbOfTheHighsIsASwell() {
        let read = Self.read(Self.swell, seconds: 8)
        #expect(read.swell[37] > 0.5)
        #expect(read.swell[79] < 0.05)
        #expect(read.reading.crashes == 0)
    }

    /// The answer lights the flock and lets it out as the crash rings, and winds the body up
    /// on a swell with its light and white little changed, unwound once the climb has stopped; at Crash Answer 0 nothing changes.
    @Test func theAnswerFollowsTheCrash() {
        let still = Direction(base: TuningValues())
        func answered(_ source: (Double) -> LiveFeatures, at seconds: Double, lever: Float)
            -> Direction
        {
            var answer = CrashAnswer()
            for index in 0..<Int(seconds * 60) {
                answer.step(source(Double(index) / 60), prior: nil, lever: lever, dt: Self.dt)
            }
            var direction = still
            answer.apply(to: &direction)
            return direction
        }
        let early = answered(Self.crash, at: 1.5, lever: 1)
        let late = answered(Self.crash, at: 2.6, lever: 1)
        #expect(early.light > late.light && late.light > still.light)
        #expect(early.release > late.release && late.release > 0)
        #expect(early.whiteness > still.whiteness)
        #expect(answered(Self.crash, at: 4, lever: 1) == still)
        let off = answered(Self.crash, at: 1.5, lever: 0)
        #expect(off == still)
        let swelling = answered(Self.swell, at: 3.9, lever: 1)
        #expect(swelling.hatSparkleLight > still.hatSparkleLight && swelling.crash > 0.5)
        #expect(swelling.orbSpin > still.orbSpin * 1.3)
        #expect(swelling.streakFrames > still.streakFrames * 1.2)
        #expect(swelling.light == still.light && swelling.whiteness <= still.whiteness + 0.05)
        let gone = answered(Self.swell, at: 12, lever: 1)
        #expect(gone.orbSpin == still.orbSpin && gone.streakFrames == still.streakFrames)
    }

    /// Through the director, the panel's marker follows the crash at Crash Answer's default, 1.
    @Test(.largeStack) func theDirectorAnswersTheCrash() {
        let frames = DirectorTests.run(seconds: 3, base: TuningValues(), source: Self.crash)
        let marks = frames.map { $0.direction.value(of: .crashAnswer)! }
        print("DBG marks", marks.max()!, frames.count, frames.prefix(3).map(\.time))
        #expect(marks.max()! > 0.5 && marks.first! == 0)
    }
}
