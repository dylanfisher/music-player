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

/// After a long stall, one call analyzes only the newest backlog: the old audio's sine at one
/// band is skipped, and the features are those of the new sine at another.
@Test func aLongBacklogIsSkippedExceptItsNewestPart() {
    func sine(_ hz: Double, from start: Int, samples: Int) -> [Float] {
        (start..<start + samples).map { Float(0.5 * sin(2 * .pi * hz * Double($0) / 48_000)) }
    }
    let kept = Int(LiveAnalysis.maxBacklogSeconds * 48_000)
    let old = sine(500, from: 0, samples: 4 * 48_000)
    let new = sine(4_000, from: 0, samples: kept)
    let all = old + new
    let audio = QueuedAudio()
    let analysis = LiveAnalysis(audio)
    analysis.isTapping = true
    audio.reads = stride(from: 0, to: all.count, by: LiveAnalysis.readSamples).map {
        Array(all[$0..<min($0 + LiveAnalysis.readSamples, all.count)])
    }
    let stalled = analysis.features(now: 0)
    #expect(audio.reads.isEmpty)
    #expect(analysis.lastAnalyzedSamples == kept)

    let freshAudio = QueuedAudio()
    let fresh = LiveAnalysis(freshAudio)
    fresh.isTapping = true
    freshAudio.reads = stride(from: 0, to: kept, by: LiveAnalysis.readSamples).map {
        Array(new[$0..<min($0 + LiveAnalysis.readSamples, kept)])
    }
    #expect(stalled.bands == fresh.features(now: 0).bands)
}

/// Stereo stand-in `PlayedAudio` that hands out queued L/R pairs. One test's thread uses it.
private final class QueuedStereoAudio: PlayedAudio, @unchecked Sendable {
    var reads: [(left: [Float], right: [Float])?] = []
    var rateHz = 48_000.0
    private(set) var stereoTurns: [Bool] = []

    func tap(_ on: Bool) {}
    func tapStereo(_ on: Bool) { stereoTurns.append(on) }

    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples? { nil }

    func readPlayedStereo(
        intoLeft left: UnsafeMutableBufferPointer<Float>,
        right: UnsafeMutableBufferPointer<Float>
    ) -> PlayedSamples? {
        guard !reads.isEmpty else { return PlayedSamples(count: 0, sampleRateHz: rateHz) }
        guard let pair = reads.removeFirst() else { return nil }
        let count = min(pair.left.count, min(left.count, right.count))
        _ = left.update(fromContentsOf: pair.left[..<count])
        _ = right.update(fromContentsOf: pair.right[..<count])
        return PlayedSamples(count: count, sampleRateHz: rateHz)
    }
}

/// LiveAnalysis requests stereo tapping, computes stereo features from stereo outputs, and
/// produces centered zero-width features when falling back to a mono output.
@Test func liveAnalysisComputesStereoAndFallsBackCleanlyToMono() {
    let stereoAudio = QueuedStereoAudio()
    let stereoAnalysis = LiveAnalysis(stereoAudio)
    stereoAnalysis.isTapping = true
    let silent = [Float](repeating: 0, count: 4_096)
    let sig = tone(samples: 4_096)
    stereoAudio.reads = [(left: silent, right: sig), (left: silent, right: sig)]
    let stereoFeatures = stereoAnalysis.features(now: 0)
    #expect(stereoAudio.stereoTurns == [true])
    #expect(stereoFeatures.isTapped)
    #expect(stereoFeatures.stereo.pan[1] > 0.85)
    #expect(stereoFeatures.stereo.width > 0.3)

    // Mono-only PlayedAudio falls back cleanly with pan 0 and width 0.
    let monoAudio = QueuedAudio()
    let monoAnalysis = LiveAnalysis(monoAudio)
    monoAnalysis.isTapping = true
    monoAudio.reads = [sig, sig]
    let monoFeatures = monoAnalysis.features(now: 0)
    #expect(monoFeatures.isTapped)
    #expect(monoFeatures.stereo.pan == .zero)
    #expect(monoFeatures.stereo.width == 0)
}
