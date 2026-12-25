import Testing

@testable import Analysis
@testable import Choreography

/// The tuning panel's tone generator: the features are the live analysis's of one sine.
@Suite struct ToneSourceTests {
    private static let fps = 60.0

    private func frames(_ seconds: Double, _ tone: ToneSettings) -> [LiveFeatures] {
        var shaping = AudioShaping()
        shaping.tone = tone
        return (0..<Int(seconds * Self.fps)).map { _ in
            shaping.features(live: .untapped, mode: .tones, smoothingSeconds: 0, dt: 1 / Self.fps)
        }
    }

    private func loudest(_ features: LiveFeatures) -> Int {
        (0..<16).max { features.bands[$0] < features.bands[$1] }!
    }

    @Test(arguments: [(118.0, 3), (843, 8), (5998, 13)])
    func aHeldToneIsLoudestInItsBand(hz: Double, band: Int) throws {
        let last = try #require(frames(1, ToneSettings(hz: hz, rate: 0)).last)
        #expect(last.isTapped)
        #expect(loudest(last) == band)
        let quiet = try #require(frames(1, ToneSettings(hz: hz, levelDB: -40, rate: 0)).last)
        #expect(quiet.bands[band] < last.bands[band] - 0.2)
    }

    /// Two notes a second strike the low onset twice a second; a held tone, not after its start.
    @Test func theRateStrikesOnsets() {
        func strikes(_ rate: Double) -> Int {
            let lows = frames(4, ToneSettings(hz: 80, rate: rate)).dropFirst(30).map(\.onsets.x)
            return zip(lows, lows.dropFirst()).filter { $1 > $0 + 0.3 }.count
        }
        #expect((6...8).contains(strikes(2)))
        #expect(strikes(0) == 0)
    }

    @Test func theStepsVisitEveryBandInOrder() {
        let heard = frames(4, ToneSettings(tune: .bands, rate: 4))
        // Halfway through each quarter-second note's sounding part.
        let visited = (0..<16).map { loudest(heard[$0 * 15 + 7]) }
        #expect(visited == Array(0..<16))
    }

    @Test func theSweepTurnsAtTheTopAndTheMelodyStaysInRange() {
        func sweep(_ seconds: Double) -> Double {
            ToneTune.sweep.hz(at: seconds, note: 0, base: 440)
        }
        #expect(sweep(0) == 30)
        #expect(abs(sweep(16) - 16_000) < 0.01)
        #expect(abs(sweep(12) - sweep(20)) < 0.01)
        for note in 0..<32 {
            for base in [30.0, 16_000] {
                let hz = ToneTune.melody.hz(at: 0, note: note, base: base)
                #expect((30...16_000).contains(hz))
            }
        }
    }

    /// A low frequency typed in is kept to the hertz.
    @Test func theFrequencyIsKeptToTheHertz() {
        var values = TuningValues()
        values[.toneHz] = 55
        #expect(ToneSettings(values) == ToneSettings(hz: 55))
        #expect(ToneSettings(TuningValues()) == ToneSettings())
    }
}
