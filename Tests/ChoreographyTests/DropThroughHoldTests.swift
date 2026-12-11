import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A live drop's burst against a look's hold (ADR 0260's Time on shape).
extension DirectorTests {
    /// Hard techno whose breakdowns of 8 beats end `cycle` beats apart, from 20 s on.
    static func hardWithDrops(_ seconds: Double, cycle: Double) -> LiveFeatures {
        let beat = 60.0 / 138
        let inCycle = (seconds / beat).truncatingRemainder(dividingBy: cycle)
        guard seconds > 20, inCycle >= cycle - 8 else { return hard(seconds) }
        var bands = SIMD16<Float>(repeating: 0.6)
        for band in Orbs.lowBands { bands[band] = 0.2 }
        return LiveFeatures(bands: bands, level: 0.7, onsets: .zero, isTapped: true)
    }

    /// A live drop's burst comes through a look's hold (rule 3: the director's drops win):
    /// with no map, drops that land under 8 beats into a look still burst. The showing the
    /// burst breaks doesn't count; a burst a bar or more into the look starts a new look over
    /// the scatter, and that showing holds its 8 beats.
    @Test func aLiveDropBurstsThroughALooksHold() {
        var director = Director()
        var shaping = AudioShaping()
        let base = TuningValues()
        var throughHold: [String] = []
        var newLooks = 0
        var watching: Float?
        for index in 0..<Int(240 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: Self.hardWithDrops(time, cycle: 37), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            let beat = director.clock.beatSeconds
            let since = director.sinceLook
            let holding = director.holdsLook
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            if let into = watching {
                let broke =
                    direction.burst > 0 || direction.comet > 0 || direction.camera.cut
                    || direction.macro.weight > 0.5 || direction.field.weight > 0.5
                    || director.sinceLook < since
                #expect(
                    !broke || since >= 8 * beat,
                    "the look after a burst \(into) beats in broke \(since) s on, at \(time) s")
                if broke || since >= 8 * beat { watching = nil }
            }
            guard direction.event == .burst(.drop), holding else { continue }
            let into = since / beat
            throughHold.append(String(format: "%.1f s, %.1f beats in", time, into))
            if into >= Float(Director.barBeats) {
                #expect(
                    director.sinceLook < since,
                    "no new look at the burst \(into) beats in, at \(time) s")
                newLooks += 1
                watching = into
            }
        }
        #expect(newLooks > 0, "no drop burst through a hold a bar in: \(throughHold)")
    }
}
