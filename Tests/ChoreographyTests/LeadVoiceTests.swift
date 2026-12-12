import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The lead voice (99u2): one lead a channel by the drivers' order and floors, chosen at a
/// section's start or when the lead falls under its keep, its shares eased; and the director
/// stepping it, reading and logging only.
@Suite struct LeadVoiceTests {
    static let dt: Float = 1.0 / 60

    /// Steps `voice` for `seconds` with the drivers at `values`, the rest at 0, a section
    /// starting at the first step if `section`; returns the largest change of any share in
    /// one step.
    @discardableResult
    static func run(
        _ voice: inout LeadVoice, seconds: Float, _ values: [LeadVoice.Driver: Float],
        section: Bool = false
    ) -> Float {
        var reports = LeadVoice.Reports()
        for (driver, value) in values { reports[driver] = value }
        var largest: Float = 0
        for step in 0..<Int((seconds / dt).rounded()) {
            let before = voice.shares
            _ = voice.step(reports, sectionStart: section && step == 0, dt: dt)
            for (old, new) in zip(before, voice.shares) {
                largest = max(largest, (new - old).max(), (old - new).max())
            }
        }
        return largest
    }

    /// With the melody and the key both confident, the melody, first in the order, leads the
    /// hue: its share comes to 1 and the key's stays 0. Fails if every confident driver gets
    /// a share of 1 (`target[driver.rawValue] = 1` for each over its floor).
    @Test func twoConfidentDriversGiveOneLead() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 10, [.melody: 0.9, .key: 0.9], section: true)
        #expect(voice.lead(of: .hue) == .melody)
        #expect(voice.share(of: .melody, in: .hue) > 0.99)
        #expect(voice.share(of: .key, in: .hue) == 0)
        #expect(voice.lead(of: .orbs) == nil, "neither may lead the orbs")
        #expect(
            voice.line
                == "lead  hue: melody 0.90 · shape: melody 0.90 · orbs: none · place: melody 0.90")
    }

    /// At a section's start the piano takes the hue from the melody, and the shares cross over
    /// `easeSeconds` with no step larger than one frame's ease. Fails if the shares jump to
    /// the target (`shares[index] = target`).
    @Test func aHandoverIsEased() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 10, [.melody: 0.9], section: true)
        let largest = Self.run(
            &voice, seconds: 3 * LeadVoice.easeSeconds, [.melody: 0.9, .piano: 0.9], section: true)
        #expect(voice.lead(of: .hue) == .piano)
        #expect(largest <= Self.dt / LeadVoice.easeSeconds * 1.01, "\(largest)")
        #expect(voice.share(of: .piano, in: .hue) > 0.9)
        #expect(voice.share(of: .melody, in: .hue) < 0.1)
    }

    /// A lead between its keep and its floor holds; under its keep the channel is the
    /// director's own and every share eases to 0; and a section with no driver over its floor
    /// starts as the director's. Fails if a lead must stay over its floor
    /// (`reports[$0] >= $0.floor` in `holds`).
    @Test func underTheKeepTheChannelReturnsToTheDirector() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 5, [.melody: 0.9], section: true)
        Self.run(&voice, seconds: 5, [.melody: 0.4])
        #expect(voice.lead(of: .hue) == .melody, "held between its keep and its floor")
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.2
        let line = voice.step(reports, sectionStart: false, dt: Self.dt)
        #expect(
            line == "lead hue: melody → none (melody under 0.30), shape: melody → none"
                + " (melody under 0.30), place: melody → none (melody under 0.30)")
        let largest = Self.run(&voice, seconds: 10 * LeadVoice.easeSeconds, [.melody: 0.2])
        #expect(LeadVoice.Channel.allCases.allSatisfy { voice.lead(of: $0) == nil })
        #expect(voice.shares.allSatisfy { $0.max() < 0.01 })
        #expect(largest <= Self.dt / LeadVoice.easeSeconds * 1.01)
        var quiet = LeadVoice()
        Self.run(&quiet, seconds: 1, [.key: 0.45, .timbre: 0.2], section: true)
        #expect(quiet.lead(of: .hue) == nil)
    }

    /// Mid-section the melody keeps the hue though the piano, before it in the order, grows
    /// confident; the next section's start hands it to the piano. Fails if every step chooses
    /// again (`if true` for `if sectionStart || !holds`).
    @Test func aSectionStartMayChangeTheLeadAndMidSectionItHolds() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 5, [.melody: 0.9], section: true)
        Self.run(&voice, seconds: 20, [.melody: 0.9, .piano: 0.9])
        #expect(voice.lead(of: .hue) == .melody)
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.9
        reports[.piano] = 0.9
        let line = voice.step(reports, sectionStart: true, dt: Self.dt)
        #expect(voice.lead(of: .hue) == .piano)
        #expect(line?.hasSuffix(", section start") == true, "\(line ?? "nil")")
    }

    /// Tapped features with the synth's motif at `motif` and the piano at `piano`.
    static func heard(motif: Float, piano: Float) -> LiveFeatures {
        var features = LiveFeatures(
            bands: SIMD16(repeating: 0.5), level: 0.5, onsets: .zero, isTapped: true,
            notes: SIMD8(64, 0.8, 0, 0, 0, 0, 0, 0), piano: piano)
        features.synth.motifConfidence = motif
        return features
    }

    /// A new track lets every channel choose again: the motif holds the shape though the
    /// piano, before it in the order, came in mid-section, and after `startTrack` the piano
    /// leads it, logged as a restart. Fails without `leadVoice.restart()` in
    /// `restartMelody`.
    @Test func aNewTrackRestartsTheLeads() throws {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        let base = TuningValues()
        func run(_ seconds: Float, piano: Float) {
            for _ in 0..<Int(seconds / Self.dt) {
                _ = director.step(
                    features: Self.heard(motif: 0.9, piano: piano), occupancy: nil, dt: Self.dt,
                    base: base)
            }
        }
        run(1, piano: 0)
        run(5, piano: 0.9)
        try #require(director.piano.weight > PianoKeys.sure)
        try #require(director.leadVoice.lead(of: .shape) == .motif)
        director.startTrack(nil, seed: 4)
        run(Self.dt, piano: 0.9)
        #expect(director.leadVoice.lead(of: .shape) == .piano)
        #expect(director.log.lines.last { $0.contains("lead ") }?.hasSuffix(", restart") == true)
    }

    /// Music where every driver of the hue, the shape and the place has something to say:
    /// a hard kick, a held melody, a piano, a synth motif and a C major chord.
    static func voiced(_ seconds: Double) -> LiveFeatures {
        var features = DirectorTests.hard(seconds)
        features.melody = MelodyReading(key: 64, confidence: seconds < 3 ? 0.9 : 0.1)
        features.piano = seconds > 1 ? 0.9 : 0
        features.notes = SIMD8(64, 0.8, 0, 0, 0, 0, 0, 0)
        features.synth.motifConfidence = 0.8
        for pitch in [0, 4, 7] { features.pitchClasses[pitch] = 1 }
        return features
    }

    /// The same seed and signal give the same leads and the same log lines at every step.
    /// Fails if the choice draws from the system's randomness
    /// (`Driver.allCases.shuffled().first`).
    @Test func theSameSeedAndSignalGiveTheSameLeads() {
        var first = Director(seed: 5)
        var second = Director(seed: 5)
        first.startTrack(nil, seed: 5)
        second.startTrack(nil, seed: 5)
        let base = TuningValues()
        for index in 0..<480 {
            let features = Self.voiced(Double(index) * Double(Self.dt))
            _ = first.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            _ = second.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            #expect(first.leadVoice == second.leadVoice)
        }
        #expect(first.log.lines == second.log.lines)
        #expect(first.log.lines.contains { $0.contains("lead hue:") })
    }

    /// The picture is the one without a lead voice: the director's `Direction` at every step
    /// is the same whatever the lead voice holds, here every channel led with full shares
    /// against the leads it would have chosen. Its step changes only the lead voice and the
    /// log. Fails if a value reads a share (`direction.baseHue += 0.01 *
    /// leadVoice.share(of: .melody, in: .hue)` in `Director.step`).
    @Test func thePictureIsTheSameWhateverTheLeadVoiceHolds() {
        var scrambled = LeadVoice()
        var all = LeadVoice.Reports()
        all.confidences = SIMD16(repeating: 1)
        for _ in 0..<600 { _ = scrambled.step(all, sectionStart: true, dt: Self.dt) }
        var plain = Director(seed: 3)
        var other = Director(seed: 3)
        plain.startTrack(nil, seed: 3)
        other.startTrack(nil, seed: 3)
        let base = TuningValues()
        var differing = 0
        for index in 0..<400 {
            let features = Self.voiced(Double(index) * Double(Self.dt))
            other.leadVoice = scrambled
            let direction = plain.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            if direction != other.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            {
                differing += 1
            }
        }
        #expect(differing == 0)
        #expect(plain.leadVoice.lead(of: .hue) != nil, "a driver led the hue")
        #expect(plain.leadVoice != scrambled)
    }
}
