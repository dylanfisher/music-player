import Playback
import Testing

@testable import Analysis
@testable import Visualizer

/// An output's played audio that records its taps and has nothing to read.
final class StandInAudio: PlayedAudio, @unchecked Sendable {
    var taps: [Bool] = []
    func tap(_ on: Bool) { taps.append(on) }
    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples? { nil }
}

@MainActor @Suite struct FlockAudioTests {
    @Test func itTapsTheOutputInUseAndMovesWithIt() {
        let first = StandInAudio()
        let second = StandInAudio()
        var current: StandInAudio? = first
        let audio = FlockAudio { current }
        audio.isTapping = true
        #expect(first.taps == [true])
        current = second
        _ = audio.features(now: 1)
        #expect(first.taps == [true, false])
        #expect(second.taps == [true])
        audio.isTapping = false
        #expect(second.taps == [true, false])
        current = nil
        #expect(!audio.features(now: 2).isTapped)
    }

    @Test func nothingIsTappedUntilAsked() {
        let output = StandInAudio()
        let audio = FlockAudio { output }
        _ = audio.features(now: 1)
        #expect(output.taps.isEmpty)
    }
}

@Suite struct AudioDriveTests {
    @Test func untappedRests() {
        #expect(
            AudioDrive(LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false))
                == .resting)
    }

    @Test func louderIsFasterAndBrighter() {
        let quiet = AudioDrive(
            LiveFeatures(bands: SIMD16(repeating: 0.1), level: 0.1, onsets: .zero, isTapped: true))
        let loud = AudioDrive(
            LiveFeatures(bands: SIMD16(repeating: 0.9), level: 0.9, onsets: .zero, isTapped: true))
        #expect(loud.speed > quiet.speed)
        #expect(loud.brightness > quiet.brightness)
        #expect(quiet.speed >= 1)
        #expect(loud.speed <= 1 + AudioDrive.maxSpeedGain)
        #expect(loud.brightness <= 1 + AudioDrive.maxBrightnessGain)
    }
}
