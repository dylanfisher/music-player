import AppKit
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The director (ADR 0246), driven frame by frame on the CPU: over the test pattern, over
/// music with no steady kick, and over nothing.
@Suite struct DirectorTests {
    static let fps = 60.0

    static func pattern(_ seconds: Double) -> LiveFeatures { TestPattern.at(seconds) }

    /// Ambient music as the owner's ambient tracks read (ADR 0248): as loud, with as much
    /// bass, as anything else (the level 0.8 to 0.9, the low bands 0.5 to 0.75), swelling
    /// slowly over a minute, but sparse, about two onsets a second at random.
    static func ambient(_ seconds: Double) -> LiveFeatures {
        let swell = Float(0.5 + 0.5 * sin(seconds * 2 * .pi / 60))
        var bands = SIMD16<Float>(repeating: 0.55 + 0.1 * swell)
        for band in Orbs.lowBands { bands[band] = 0.55 + 0.15 * swell }
        return LiveFeatures(
            bands: bands, level: 0.8 + 0.08 * swell,
            onsets: SIMD3(
                randomPulse(seconds, group: 0, share: 0.04),
                randomPulse(seconds, group: 1, share: 0.08),
                randomPulse(seconds, group: 2, share: 0.08)),
            isTapped: true)
    }

    /// A pulse decaying from onsets where a seeded hash of each 0.1 s slot of `seconds` falls
    /// under `share`, for `group`: random gaps that repeat.
    static func randomPulse(_ seconds: Double, group: Int, share: Float) -> Float {
        let slot = Int(seconds * 10)
        for back in 0..<6 {
            let at = slot - back
            var x = UInt32(truncatingIfNeeded: at &* 31 &+ group &* 7 &+ 11) &* 0x9E37_79B9
            x ^= x >> 15
            x &*= 0x85EB_CA6B
            x ^= x >> 13
            if Float(x) / 4_294_967_296 < share {
                return Float(exp(-(seconds - Double(at) / 10) / 0.15))
            }
        }
        return 0
    }

    /// Hard techno at 138 BPM, shaped as the owner's hard reference track reads at its own 127 (ADR 0248): a kick on every beat and
    /// a rolling bass on the offbeats, both low onsets; claps on two and four, hats on the
    /// sixteenths, about 13 onsets a second; the level near 0.95 and the low bands near 0.85,
    /// steady under the analysis's smoothing.
    static func hard(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 138
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        let bass = pulse(every: beat, offset: beat / 2)
        var bands = SIMD16<Float>(repeating: 0.7 + 0.05 * pulse(every: beat / 4))
        for band in Orbs.lowBands { bands[band] = min(1, 0.8 + 0.08 * max(kick, bass)) }
        return LiveFeatures(
            bands: bands, level: min(1, 0.93 + 0.04 * kick),
            onsets: SIMD3(
                max(kick, bass), pulse(every: 2 * beat, offset: beat), pulse(every: beat / 4)),
            isTapped: true)
    }

    /// Switched on, the director starts over: a stale beat count and mood don't resume.
    @Test func switchingTheDirectorOnStartsItOver() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 4096)
        func step(_ seconds: Double, tuning: TuningValues) throws {
            renderer.tuning = tuning
            let commands = try #require(renderer.makeCommandBuffer())
            for index in 0..<Int(seconds * Self.fps) {
                renderer.encodeStep(
                    features: Self.pattern(Double(index) / Self.fps), dt: Float(1 / Self.fps),
                    on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
        }
        var on = TuningValues()
        on[.director] = 1
        var off = on
        off[.director] = 0
        try step(40, tuning: on)
        #expect(renderer.director.clock.beats > 40)
        try step(1, tuning: off)
        try step(0.1, tuning: on)
        #expect(renderer.director.clock.beats < 5, "\(renderer.director.clock.beats)")
    }

    /// Every line of the director's readout over a long run is no wider than the panel's
    /// widest other readout line, which sets the panel's width, so the longest event doesn't
    /// widen the panel.
    @MainActor @Test func theReadoutFitsThePanel() {
        let font = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        func width(_ line: String) -> CGFloat {
            (line as NSString).size(withAttributes: [.font: font]).width
        }
        let room = width(
            "GPU 12.34 ms  1,000,000 particles  step fixed 12.34 ms of 16.67 ms")
        var director = Director()
        var shaping = AudioShaping()
        var widest: CGFloat = 0
        var seen = Set<String>()
        for index in 0..<Int(1800 * Self.fps) {
            let time = Double(index) / Self.fps
            // Music, then silence, then music again, with a flock clumped for a while.
            let live: LiveFeatures =
                time < 300 || time > 900
                ? Self.pattern(time)
                : LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: time > 1200 ? 0.01 : 0.3,
                dt: Float(1 / Self.fps), base: TuningValues())
            if index % 6 == 0 {
                let lines = director.readout
                for (index, line) in lines.enumerated() {
                    seen.insert(line)
                    widest = max(widest, width((index == 0 ? "director " : "  ") + line))
                }
            }
        }
        // The longest label too, which a run may not reach.
        let longest = Director.Event.cue(.soundAfterSilence).description
        widest = max(widest, width("  last \(longest)"))
        widest = max(widest, width("  ribbons  intensity 0.99 fast 0.99  calm 0.99"))
        #expect(widest <= room, "\(widest) of \(room)")
        #expect(seen.count > 50)
    }
}
