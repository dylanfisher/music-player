import Foundation
import Testing

@testable import Analysis
@testable import Playback

/// Hands out the reads a test queues, one per call, and records the tap's turns. One test's
/// thread uses it, so nothing here needs a lock.
private final class QueuedAudio: PlayedAudio, @unchecked Sendable {
    /// Each read's samples, or nil for nothing tapped; an empty queue reads as nothing played.
    var reads: [[Float]?] = []
    var rateHz = 48_000.0
    private(set) var turns: [Bool] = []

    func tap(_ on: Bool) { turns.append(on) }

    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples? {
        guard !reads.isEmpty else { return PlayedSamples(count: 0, sampleRateHz: rateHz) }
        guard let read = reads.removeFirst() else { return nil }
        precondition(read.count <= samples.count, "a queued read larger than the buffer")
        _ = samples.update(fromContentsOf: read)
        return PlayedSamples(count: read.count, sampleRateHz: rateHz)
    }
}

private func tone(samples: Int) -> [Float] {
    (0..<samples).map { Float(0.5 * sin(2 * .pi * 1_000 * Double($0) / 48_000)) }
}

/// An output with nothing to tap shows nothing, tapping or not.
@Test func anOutputWithNoTapShowsNothing() {
    let analysis = LiveAnalysis(nil)
    analysis.isTapping = true
    #expect(analysis.features(now: 0) == .untapped)
}

/// The tap is on only while tapping, and off once the analysis goes.
@Test func theTapIsOnOnlyWhileTapping() {
    let audio = QueuedAudio()
    var analysis: LiveAnalysis? = LiveAnalysis(audio)
    #expect(analysis?.features(now: 0) == .untapped)
    analysis?.isTapping = true
    analysis?.isTapping = true
    analysis?.isTapping = false
    analysis?.isTapping = true
    analysis = nil
    #expect(audio.turns == [true, false, true, false])
}

/// Played samples become features; a read of nothing tapped shows nothing, not silence.
@Test func whatPlayedBecomesFeaturesAndNothingTappedShowsNothing() {
    let audio = QueuedAudio()
    let analysis = LiveAnalysis(audio)
    analysis.isTapping = true
    audio.reads = [tone(samples: 4_096), tone(samples: 4_096), tone(samples: 800)]
    let playing = analysis.features(now: 0)
    #expect(playing.isTapped)
    #expect(playing.bands.max() > 0.8)
    #expect(audio.reads.isEmpty)
    audio.reads = [nil]
    #expect(analysis.features(now: 0.01) == .untapped)
}

/// Once nothing has played for a while, as in a pause, silence fills the time, so the picture
/// falls quiet rather than freezing; a gap shorter than that holds it.
@Test func aPauseFallsQuiet() {
    let audio = QueuedAudio()
    let analysis = LiveAnalysis(audio)
    analysis.isTapping = true
    audio.reads = [tone(samples: 4_096), tone(samples: 4_096), tone(samples: 800)]
    let held = analysis.features(now: 0).bands.max()
    #expect(analysis.features(now: LiveAnalysis.quietSeconds / 2).bands.max() == held)
    var now = LiveAnalysis.quietSeconds
    while now < 1.5 {
        now += 1 / 60
        _ = analysis.features(now: now)
    }
    let quiet = analysis.features(now: now)
    #expect(quiet.isTapped)
    #expect(quiet.bands.max() < 0.05)
}
