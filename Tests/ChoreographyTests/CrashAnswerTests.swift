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

    /// Music that starts whole out of silence, its highs staying up, is answered for under 2 s,
    /// not for as long as a crash may ring; the same step up in music already playing rings on.
    @Test func musicStartingAtOnceIsNoLongCrash() {
        func start(from quiet: Float) -> [Float] {
            let before = LiveFeatures(
                bands: SIMD16(repeating: quiet), level: quiet, onsets: .zero, isTapped: true)
            let whole = Self.features(mid: 0.6, high: 0.8)
            return Self.read({ $0 < 1 ? before : whole }, seconds: 6).crash
        }
        #expect(start(from: 0)[30...].allSatisfy { $0 == 0 })
        #expect(start(from: 0.05)[30...].allSatisfy { $0 == 0 })
        #expect(start(from: 0.2)[40] > 0.5)
    }

    /// A crash at 1 s ringing for 6 s, and `over` played on top of it.
    static func ringing(_ seconds: Double, over: (Double) -> LiveFeatures) -> LiveFeatures {
        let since = seconds - 1
        let high: Float = since < 0 || since > 6 ? 0.3 : 0.85 - 0.55 * Float(since) / 6
        let first = features(mid: 0.3 + dry(since, 0.3), high: high).bands
        return LiveFeatures(
            bands: pointwiseMax(first, over(seconds).bands), level: 0.6, onsets: .zero,
            isTapped: true)
    }

    /// A crash struck two bars into a ringing one is read; hats, a snare on 2 and 4 and a ride
    /// on each beat over the ringing one are not, and lift its level at no step.
    @Test func aCrashOverARingingOneIsReadAndARideIsNot() {
        let second = 1 + 8 * Self.beat
        let both = Self.read(
            { at in Self.ringing(at) { Self.crash($0 - second + 1) } }, seconds: 9)
        #expect(both.reading.crashes == 2)
        #expect(both.reading.struckOver > 0.2)
        // A ride's ping: the highs ring on for most of a second, the mids barely rise.
        func ride(_ seconds: Double) -> LiveFeatures {
            let since = Float(seconds.truncatingRemainder(dividingBy: Self.beat))
            return Self.features(mid: 0.35, high: 0.3 + 0.35 * exp(-since / 0.8))
        }
        for over in [Self.hats, Self.snare, ride] {
            let read = Self.read({ Self.ringing($0, over: over) }, seconds: 7)
            #expect(read.reading.crashes == 1)
            let ring = read.crash.drop { $0 == 0 }
            #expect(zip(ring, ring.dropFirst()).allSatisfy { $1 <= $0 })
        }
    }

    /// A crash on a section's first beat, struck a bar after one that still rings, lets the body
    /// out as an arrival does, with less light than the first had.
    @Test(.largeStack) func aCrashOverARingingOneStillOpensTheSection() {
        let at = 32 * SongPlanTests.beat
        let map = SongPlanTests.map(
            duration: 60,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8),
                SongPlanTests.Part(start: at, kind: .main, intensity: 0.8),
            ])
        var director = Director(seed: 3)
        director.useMap(map)
        var base = TuningValues()
        base[.answerBudget] = 0
        let bar = 4 * SongPlanTests.beat
        var lights: [Float] = []
        for index in 0..<Int((at + 0.8) * 60) {
            let seconds = Double(index) / 60
            _ = director.step(
                features: Self.ringing(seconds - at + bar + 1) {
                    Self.ringing($0 - bar) { _ in Self.features() }
                },
                occupancy: nil, dt: Self.dt, base: base, position: seconds)
            var direction = Direction(base: TuningValues())
            let still = direction.light
            director.crashAnswer.apply(to: &direction)
            lights.append(direction.light / still - 1)
        }
        #expect(director.crashAnswer.reading.crashes == 2)
        #expect(director.crashAnswer.arrival > 0.95)
        let struck = Int(at * 60)
        let (first, second) = (lights[..<struck].max()!, lights[struck...].max()!)
        #expect(second > 0 && second < 0.8 * first, "\(second) after \(first)")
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

    /// A crash on the first beat of a section lets the body out further than one two beats on,
    /// through the director, with no more light or white; the fuller release eases in.
    /// Mutation: `isFirstBeat` always false fails.
    @Test(.largeStack) func aCrashOpeningASectionIsLetOutFurther() {
        let at = 32 * SongPlanTests.beat
        let map = SongPlanTests.map(
            duration: 60,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8),
                SongPlanTests.Part(start: at, kind: .main, intensity: 0.8),
            ])
        func answer(after beats: Double) -> CrashAnswer {
            var director = Director(seed: 3)
            director.useMap(map)
            let strikes = at + beats * SongPlanTests.beat
            for index in 0..<Int((strikes + 0.8) * 60) {
                let seconds = Double(index) / 60
                _ = director.step(
                    features: Self.crash(seconds - strikes + 1), occupancy: nil, dt: Self.dt,
                    base: TuningValues(), position: seconds)
            }
            return director.crashAnswer
        }
        let (opening, inside) = (answer(after: 0), answer(after: 2))
        #expect(opening.arrival > 0.95 && inside.arrival == 0)
        var (first, later, light) = (
            Direction(base: TuningValues()), Direction(base: TuningValues()), CrashAnswer()
        )
        opening.apply(to: &first)
        inside.apply(to: &later)
        #expect(first.release / opening.crash > 1.9 * later.release / inside.crash)
        // Stepped alone with and without the section: only the release differs.
        var plain = light
        var (steps, last) = ([Float](), Float(0))
        for index in 0..<120 {
            let features = Self.crash(Double(index) / 60)
            light.step(features, prior: nil, opens: true, lever: 1, dt: Self.dt)
            plain.step(features, prior: nil, lever: 1, dt: Self.dt)
            var (a, b) = (Direction(base: TuningValues()), Direction(base: TuningValues()))
            light.apply(to: &a)
            plain.apply(to: &b)
            #expect(a.light == b.light && a.whiteness == b.whiteness && a.release >= b.release)
            steps.append(a.release - b.release - last)
            last = a.release - b.release
        }
        #expect(steps.max()! < 0.05, "\(steps.max()!)")
    }

    /// A crash's release takes the outer shell alone, coming in over some frames. Beside a whole
    /// body's release that grows past it the reach deepens without a jump, and once that one is
    /// the larger it is as it is alone. Fails if the larger release takes the reach at once.
    @Test func aCrashLetsOutTheShellAndGivesWayToAWholeRelease() {
        var answer = CrashAnswer()
        var most: (step: Float, release: Float) = (0, 0)
        for index in 0..<120 {
            let last = answer.thrown
            answer.step(Self.crash(Double(index) / 60), prior: nil, lever: 1, dt: Self.dt)
            most = (max(most.step, answer.thrown - last), max(most.release, answer.thrown))
        }
        #expect(most.release > 0.15 && most.step < 0.4 * most.release, "\(most)")
        var alone = Direction(base: TuningValues())
        answer.apply(to: &alone)
        #expect(alone.release == answer.thrown && alone.releaseReach == CrashAnswer.reach)
        var last = CrashAnswer.reach
        for step in 0...400 {
            let whole = Float(step) / 200 * answer.thrown
            // Whichever comes first, as the director's own order has both.
            var (before, after) = (
                Direction(base: TuningValues()), Direction(base: TuningValues())
            )
            before.letOut(whole)
            answer.apply(to: &before)
            answer.apply(to: &after)
            after.letOut(whole)
            #expect(before.release == max(whole, answer.thrown))
            #expect(abs(before.releaseReach - after.releaseReach) < 1e-5)
            #expect(abs(before.releaseReach - last) < 0.01, "at \(whole)")
            if whole >= answer.thrown { #expect(before.releaseReach == 1) }
            last = before.releaseReach
        }
    }

    /// Through the director, the panel's marker follows the crash at Crash Answer's default, 1.
    @Test(.largeStack) func theDirectorAnswersTheCrash() {
        let frames = DirectorTests.run(seconds: 3, base: TuningValues(), source: Self.crash)
        let marks = frames.map { $0.direction.value(of: .crashAnswer)! }
        #expect(marks.max()! > 0.5 && marks.first! == 0)
    }
}
