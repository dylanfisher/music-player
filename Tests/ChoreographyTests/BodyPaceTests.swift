import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A slow body under fast accents (plan item 29): Slow Body gives music that isn't calm a
/// share of calm music's slow body, and leaves its accents at their own pace.
@Suite(.largeStack) struct BodyPaceTests {
    static let fps = 60.0

    /// Medium music at 122 BPM: a kick on every beat, a snare on two and four, hats on the
    /// eighths, about seven onsets a second, the level near 0.65 and the low bands near 0.5;
    /// busy, so not calm, and too quiet to be hard.
    static func medium(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 122
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        var bands = SIMD16<Float>(repeating: 0.55 + 0.05 * pulse(every: beat / 2))
        for band in Orbs.lowBands { bands[band] = 0.45 + 0.1 * kick }
        return LiveFeatures(
            bands: bands, level: 0.63 + 0.04 * kick,
            onsets: SIMD3(
                kick, pulse(every: 2 * beat, offset: beat), pulse(every: beat / 2, offset: beat / 4)
            ),
            isTapped: true)
    }

    struct Run {
        var directions: [Direction] = []
        var director: Director
        /// The length of each ordinary camera move started, outside a run of cuts.
        var moves: [Float] = []
    }

    /// The directions a director seeded `seed` gives over `seconds` of `source` at `base`.
    static func run(
        seconds: Double, seed: UInt32 = 1, base: TuningValues,
        source: (Double) -> LiveFeatures
    ) -> Run {
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        var shaping = AudioShaping()
        var run = Run(director: director)
        var last: CameraCuts.Tween?
        for index in 0..<Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) / fps), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            run.directions.append(
                director.step(features: features, occupancy: nil, dt: Float(1 / fps), base: base))
            let cuts = director.cuts
            if let tween = cuts.tween, tween != last, cuts.activeSequence == nil,
                tween.elapsed <= Float(1 / fps)
            {
                run.moves.append(tween.duration)
            }
            last = cuts.tween
        }
        run.director = director
        return run
    }

    static func tuned(_ lever: Float) -> TuningValues {
        var base = TuningValues()
        base[.slowBody] = Double(lever)
        return base
    }

    /// At Slow Body 0 the lever is the identity: on medium, hard and calm music as the
    /// director shows it after each run, and across the character's whole range, the share is
    /// exactly 0, every factor exactly 1, and the body's pace exactly the drift's, so each
    /// value it multiplies is the old one, bit for bit.
    @Test func atZeroTheLeverIsTheIdentity() {
        let base = Self.tuned(0)
        var shown = [Self.medium, DirectorTests.hard, DirectorTests.ambient].map {
            Self.run(seconds: 20, base: base, source: $0).director
        }.map { ($0.shown, $0.character, $0.ambience.frame) }
        #expect(shown.map(\.0.calm).max()! > 0.6 && shown.map(\.0.hardness).max()! > 0.6)
        for calm in stride(from: Float(0), through: 1, by: 0.05) {
            for hardness in stride(from: Float(0), through: 1, by: 0.05) {
                var traits = shown[0].0
                (traits.calm, traits.hardness) = (calm, hardness)
                shown.append((traits, shown[0].1, shown[0].2))
            }
        }
        for (traits, character, frame) in shown {
            let body = BodyPace(base, traits)
            #expect(body.share == 0 && body.motion == 1 && body.lengthens == 1, "\(traits)")
            let paces = body.paces(character, frame)
            #expect(paces.body.bitPattern == paces.drift.bitPattern, "\(traits)")
            #expect(paces.drift.bitPattern == (character.paceScale * frame.pace).bitPattern)
        }
    }

    /// What the tests below read of a run.
    struct Measured: Sendable {
        /// Each frame's flow, orbs' spin, orbit, path, force scale and top speed, and its
        /// kick, kick wave and shock.
        var body: [[Float]]
        var accents: [[Float]]
        var hueTurns: Float
        var moves: [Float]

        init(_ run: Run) {
            body = run.directions.map {
                [$0.flowSpeed, $0.orbSpin, $0.orbitSpeed, $0.pathSpeed, $0.forceScale, $0.topSpeed]
            }
            accents = run.directions.map { [$0.kick, $0.kickWave, $0.shock] }
            hueTurns = run.director.hueTurns
            moves = run.moves
        }
    }

    /// 40 s of medium music at Slow Body 0.75, the value for the owner to try: the body
    /// slower than at 0 (the flow, the orbs' spin, the orbit and the path at 0.55 of their
    /// pace, the force scale and the top speed lower), and the kick, its wave, the shocks and
    /// the hue's turning those at 0, frame by frame.
    @Test func theBodySlowsAndTheAccentsKeepTheirPace() {
        let still = Measured(Self.run(seconds: 40, base: Self.tuned(0), source: Self.medium))
        let slow = Measured(Self.run(seconds: 40, base: Self.tuned(0.75), source: Self.medium))
        let settled = Int(10 * Self.fps)..<still.body.count
        func mean(_ run: Measured, _ lane: Int) -> Float {
            settled.map { run.body[$0][lane] }.reduce(0, +) / Float(settled.count)
        }
        for (lane, name) in ["flow", "spin", "orbit", "path"].enumerated() {
            let ratio = mean(slow, lane) / mean(still, lane)
            #expect(ratio > 0.45 && ratio < 0.65, "\(name): \(ratio)")
        }
        #expect(mean(slow, 4) < 0.85 * mean(still, 4))
        #expect(mean(slow, 5) < mean(still, 5))
        #expect(still.accents == slow.accents)
        #expect(still.accents.contains { $0[1] > 0 } && still.accents.contains { $0[2] > 0 })
        #expect(still.hueTurns == slow.hueTurns)
    }
}
