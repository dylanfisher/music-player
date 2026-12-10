import Foundation
import Library
import Playback
import Testing

@testable import Analysis
@testable import Fixtures

/// A 16-bit 44.1 kHz stereo WAV in a folder of its own, its samples from -1 to 1.
private func wav(frames: Int, _ value: (Int, Int) -> Double) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("analysis-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent("test.wav")
    try writeWAV(at: url, sampleRateHz: 44_100, bitsPerSample: 16, frames: frames) {
        Int32(max(-32768, min(32767, (value($0, $1) * 32768).rounded())))
    }
    return url
}

@Test func theTruePeakFindsTheCrestBetweenSamples() throws {
    // A quarter of the rate, 45° out: every sample is at 0.707 of the crest.
    let url = try wav(frames: 44_100) { frame, _ in
        0.5 * sin(.pi / 2 * Double(frame) + .pi / 4)
    }
    let measures = try analyzeFile(at: url).measures
    let peak = try #require(measures.peakDBFS)
    let truePeak = try #require(measures.truePeakDBTP)
    #expect(abs(peak - 20 * log10(0.5 * 0.5.squareRoot())) < 0.01)
    #expect(abs(truePeak - 20 * log10(0.5)) < 0.2, "\(truePeak)")
}

@Test func hopsThatCantRaiseTheTruePeakLeaveItAsOneLongHopDoes() {
    // A crest of 0.6 between samples, quiet hops the meter can skip, and a pair at 0.8 that
    // ends a hop: their crest falls in the next hop's filter window, under quiet samples.
    let hop = 1024
    var samples = (0..<hop).map { Float(0.6 * sin(.pi / 2 * Double($0) + .pi / 4)) }
    samples += (hop..<8 * hop).map { Float(0.2 * sin(0.3 * Double($0))) }
    samples[7 * hop - 2] = 0.8
    samples[7 * hop - 1] = 0.8
    let whole = TruePeakMeter()
    samples.withUnsafeBufferPointer { whole.add($0) }
    let hops = TruePeakMeter()
    for start in stride(from: 0, to: samples.count, by: hop) {
        samples[start..<start + hop].withUnsafeBufferPointer { hops.add($0) }
    }
    #expect(whole.peak > 0.8)
    #expect(hops.peak == whole.peak)
}

@Test func theDynamicRangeIsTheSecondPeakOverTheLoudestBlocks() throws {
    // A sine at half scale, whose RMS the meters take as 0.5, with a full-scale sample in two
    // of its eight 3-second blocks: 20 log10(1 / 0.5).
    let block = 3 * 44_100
    let url = try wav(frames: 8 * block) { frame, _ in
        frame == block + 10 || frame == 5 * block + 10
            ? 1 : 0.5 * sin(2 * .pi * 1000 * Double(frame) / 44_100)
    }
    let measures = try analyzeFile(at: url).measures
    #expect(measures.dynamicRange == 6)
    #expect(measures.clippedRuns == 0)
}

@Test func runsUnderThreeSamplesAtFullScaleArentClipped() throws {
    // Runs of 2 and of 3 on the left, a run of 4 that ends the file on the right.
    let frames = 20_000
    let url = try wav(frames: frames) { frame, channel in
        switch (channel, frame) {
        case (0, 100...101), (0, 200...202): 1
        case (1, frames - 4..<frames): -1
        default: 0.1
        }
    }
    #expect(try analyzeFile(at: url).measures.clippedRuns == 2)
}

@Test func aFileShorterThanAWindowIsOneColumn() throws {
    let url = try wav(frames: 1000) { frame, _ in 0.25 * sin(Double(frame)) }
    let result = try analyzeFile(at: url)
    #expect(result.spectrogram.columns == 1)
    #expect(result.spectrogram.cells.count == Spectrogram.rows)
    #expect(abs(result.measures.durationSeconds - 1000 / 44_100) < 1e-9)
}

@Test func silenceHasNoLevelsAndNoVerdicts() throws {
    let url = try wav(frames: 20_000) { _, _ in 0 }
    let measures = try analyzeFile(at: url).measures
    #expect(measures.peakDBFS == nil && measures.truePeakDBTP == nil)
    #expect(measures.effectiveBits == nil && measures.dynamicRange == nil)
    #expect(measures.identicalChannels == true)
    #expect(verdicts(measures).isEmpty)
}

/// A 32-bit float stereo WAV at 44.1 kHz in a folder of its own.
private func floatWAV(_ samples: [Float]) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("analysis-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent("float.wav")
    var data = Data("RIFF".utf8)
    func append<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
    append(UInt32(36 + samples.count * 4))
    data.append(contentsOf: Array("WAVEfmt ".utf8))
    append(UInt32(16))
    append(UInt16(3))  // IEEE float
    append(UInt16(2))
    append(UInt32(44_100))
    append(UInt32(44_100 * 8))
    append(UInt16(8))
    append(UInt16(32))
    data.append(contentsOf: Array("data".utf8))
    append(UInt32(samples.count * 4))
    for sample in samples { append(sample.bitPattern) }
    try data.write(to: url)
    return url
}

@Test func aFloatFileWithNaNOrInfinityFailsAndSaysWhy() throws {
    var samples = (0..<40_000).map { Float(0.25 * sin(Double($0) / 7)) }
    let clean = try floatWAV(samples)
    #expect(try analyzeFile(at: clean).measures.peakDBFS != nil)
    samples[1001] = .nan
    samples[30_000] = .infinity
    #expect(throws: AnalysisError.nonFiniteSample) { try analyzeFile(at: try floatWAV(samples)) }
    samples[1001] = 0
    #expect(throws: AnalysisError.nonFiniteSample) { try analyzeFile(at: try floatWAV(samples)) }
}

@Test func onlyALosslessIntegerFormatWithAStatedDepthIsReadAsIntegers() {
    func format(_ id: String, bits: UInt32?, isFloat: Bool = false) -> SignalFormat {
        SignalFormat(
            formatID: id, sampleRateHz: 44_100, bitsPerChannel: bits, channels: 2,
            isFloat: isFloat)
    }
    #expect(readsIntegers(format("flac", bits: 24)))
    #expect(readsIntegers(format("lpcm", bits: 16)))
    // A FLAC whose flags name no source depth would have no full-scale code for clipping.
    #expect(!readsIntegers(format("flac", bits: nil)))
    #expect(!readsIntegers(format("lpcm", bits: 32, isFloat: true)))
    #expect(!readsIntegers(format("aac ", bits: nil)))
}

@Test(arguments: [0, 1, 300, 2500])
func theColumnsSpanTheWholeFileWhateverLengthItStated(_ stated: Int) {
    let windows = 2500
    let spectrum = SpectrumAccumulator(channels: 1, expectedWindows: stated)
    let silence = [Float](repeating: 0, count: SpectrumAccumulator.points)
    let tone = (0..<SpectrumAccumulator.points).map { Float(0.5 * sin(Double($0) / 3)) }
    // A tone in the first and last windows, silence between.
    for index in 0..<windows {
        spectrum.add([index == 0 || index == windows - 1 ? tone : silence])
    }
    let spectrogram = spectrum.spectrogram(nyquistHz: 22_050, durationSeconds: 60)
    #expect(spectrogram.columns <= Spectrogram.maximumColumns)
    #expect(spectrogram.columns >= Spectrogram.maximumColumns / 2)
    func loudest(_ column: Int) -> Double {
        (0..<Spectrogram.rows).map { spectrogram.level(column: column, row: $0) }.max()!
    }
    #expect(loudest(0) > -20)
    #expect(loudest(spectrogram.columns - 1) > -20)
    #expect(loudest(spectrogram.columns / 2) <= Spectrogram.floorDB)
}

@Test func aDSDFileIsSkippedAndSaysSo() throws {
    #expect(throws: AnalysisError.dsd) {
        try analyzeFile(at: URL(fileURLWithPath: "/x.dsf", isDirectory: false))
    }
    #expect("\(AnalysisError.dsd)" == "DSD files aren't analyzed yet")
}

@Test func cancellingStopsAtTheNextFFTFrame() async throws {
    let url = try analysisFixture(.fullBand, in: try defaultPlaybackFixturesDirectory())
    let reports = Reports()
    let task = Task {
        try analyzeFile(at: url) { share in
            reports.append(share)
            if share >= 0.25 { withUnsafeCurrentTask { $0?.cancel() } }
        }
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    // A frame is 1.5% of the file, and progress comes each hundredth.
    let last = try #require(reports.values.last)
    #expect(last >= 0.25 && last <= 0.27, "\(reports.values)")
}

private final class Reports: @unchecked Sendable {
    private let lock = NSLock()
    private var shares: [Double] = []

    func append(_ share: Double) { lock.withLock { shares.append(share) } }
    var values: [Double] { lock.withLock { shares } }
}

/// The runs of `clippedRunSamples` or more full-scale samples a channel has, counted one
/// sample at a time over the whole stream.
private func clippedRuns(_ stream: [Bool], channels: Int) -> Int {
    var total = 0
    for channel in 0..<channels {
        var run = 0
        for index in stride(from: channel, to: stream.count, by: channels) {
            if stream[index] {
                run += 1
            } else {
                if run >= AnalysisRules.clippedRunSamples { total += 1 }
                run = 0
            }
        }
        if run >= AnalysisRules.clippedRunSamples { total += 1 }
    }
    return total
}

@Test func clippedRunsCountTheSameInHopsAsOverTheWholeStream() throws {
    var generator = SystemRandomNumberGenerator()
    for trial in 0..<200 {
        let channels = trial % 2 + 1
        let hops = Int.random(in: 1...6, using: &generator)
        var stream: [Bool] = []
        let integers = SampleMeasures(channels: channels, sampleRateHz: 44_100, storedBits: 16)
        let floats = SampleMeasures(channels: channels, sampleRateHz: 44_100, storedBits: nil)
        let full = Int32(32767) << 16
        for _ in 0..<hops {
            let frames = Int.random(in: 0...12, using: &generator)
            // Mostly hops with no full-scale sample, so a run meets the fast path.
            let clipping = Bool.random(using: &generator) ? 0.0 : 0.5
            let clipped = (0..<frames * channels).map { _ in
                Double.random(in: 0..<1, using: &generator) < clipping
            }
            stream += clipped
            let ints = clipped.map { $0 ? full : Int32(1) << 16 }
            let reals = clipped.map { $0 ? Float(1) : 0.25 }
            ints.withUnsafeBufferPointer {
                if let base = $0.baseAddress { integers.addIntegers(base, frames: frames) }
            }
            try reals.withUnsafeBufferPointer {
                if let base = $0.baseAddress { try floats.addFloats(base, frames: frames) }
            }
        }
        integers.finish()
        floats.finish()
        let expected = clippedRuns(stream, channels: channels)
        #expect(integers.clippedRuns == expected, "integers, trial \(trial)")
        #expect(floats.clippedRuns == expected, "floats, trial \(trial)")
    }
}

@Test func aNonFiniteSampleInAHopWithoutClippingStillThrows() {
    let measures = SampleMeasures(channels: 1, sampleRateHz: 44_100, storedBits: nil)
    let samples: [Float] = [0.1, .nan, 0.2]
    #expect(throws: AnalysisError.self) {
        try samples.withUnsafeBufferPointer {
            try measures.addFloats($0.baseAddress!, frames: 3)
        }
    }
}

// AudioToolbox's AAC decoder can give samples a rounding apart between two decodes of the same
// file, so a lossy file's measures move between passes: on an M5 Max by up to 1.2e-6 dB
// in the peak, 5.4e-7 dB in the true peak and 4.4e-7 of the cutoff's steepness, over 240
// passes. Those are compared within 1e-4 dB and 1e-5 of the steepness, about 100 and 20 times
// that, which still catches a measure taken from different samples; a spectrogram cell may be
// one level apart, where a value sits on a rounding edge. Everything else, and every measure
// of a file with integer samples, which decodes the same each time, is compared exactly.

/// Whether `a` and `b` are within `tolerance` of each other, or both nil.
private func near(_ a: Double?, _ b: Double?, within tolerance: Double) -> Bool {
    guard let a, let b else { return a == nil && b == nil }
    return a == b || abs(a - b) <= tolerance
}

/// Whether `measures` are `full`'s, within a lossy decode's rounding when `lossy`.
private func same(_ measures: FileMeasures, _ full: FileMeasures, lossy: Bool) -> Bool {
    guard lossy else { return measures == full }
    var exact = measures
    exact.peakDBFS = full.peakDBFS
    exact.truePeakDBTP = full.truePeakDBTP
    exact.cutoffSteepnessDBPerKHz = full.cutoffSteepnessDBPerKHz
    return exact == full && near(measures.peakDBFS, full.peakDBFS, within: 1e-4)
        && near(measures.truePeakDBTP, full.truePeakDBTP, within: 1e-4)
        && near(
            measures.cutoffSteepnessDBPerKHz, full.cutoffSteepnessDBPerKHz,
            within: 1e-5 * abs(full.cutoffSteepnessDBPerKHz ?? 0))
}

/// Whether `spectrogram` is `full`, within a lossy decode's rounding when `lossy`.
private func same(_ spectrogram: Spectrogram, _ full: Spectrogram, lossy: Bool) -> Bool {
    guard lossy else { return spectrogram == full }
    return spectrogram.columns == full.columns && spectrogram.nyquistHz == full.nyquistHz
        && spectrogram.durationSeconds == full.durationSeconds
        && zip(spectrogram.cells, full.cells).allSatisfy { abs(Int($0) - Int($1)) <= 1 }
        && zip(spectrogram.averageDB, full.averageDB).allSatisfy {
            near(Double($0), Double($1), within: 1e-4)
        }
}

@Test(arguments: [AnalysisFixture.fullBand, .identicalChannels, .aac, .hiRes])
func measuresAloneAndEveryReadSizeGiveWhatTheFullPassGives(_ fixture: AnalysisFixture) throws {
    let url = try analysisFixture(fixture, in: try defaultPlaybackFixturesDirectory())
    let lossy = fixture == .aac
    let full = try analyzeFile(at: url)
    let alone = try measureFile(at: url)
    #expect(same(alone, full.measures, lossy: lossy), "\(alone) against \(full.measures)")
    let hopAtATime = try analysisPass(
        at: url, latency: nil, keepsSpectrogram: true, readFrames: SpectrumAccumulator.hopFrames,
        progress: { _ in })
    #expect(
        same(hopAtATime.measures, full.measures, lossy: lossy),
        "\(hopAtATime.measures) against \(full.measures)")
    let spectrogram = hopAtATime.spectrum.spectrogram(
        nyquistHz: full.measures.sampleRateHz / 2, durationSeconds: full.measures.durationSeconds)
    #expect(same(spectrogram, full.spectrogram, lossy: lossy))
}

@Test func theRowMaximaAreEachRowsLargestBin() {
    var generator = SystemRandomNumberGenerator()
    let bins = SpectrumAccumulator.points / 2
    let power = (0..<bins).map { _ in Float.random(in: 0..<1, using: &generator) }
    var rows = [Float](repeating: -1, count: Spectrogram.rows)
    power.withUnsafeBufferPointer { power in
        rows.withUnsafeMutableBufferPointer { rows in
            SpectrumAccumulator.rowMaxima(power.baseAddress!, into: rows.baseAddress!)
        }
    }
    let perRow = bins / Spectrogram.rows
    let expected = (0..<Spectrogram.rows).map {
        power[$0 * perRow..<($0 + 1) * perRow].max()!
    }
    #expect(rows == expected)
}

@Test func aChannelTheSameAsTheOneBeforeAddsTheSamePower() {
    let points = SpectrumAccumulator.points
    let tone = (0..<points).map { Float(0.5 * sin(Double($0) / 3)) }
    let other = (0..<points).map { Float(0.25 * sin(Double($0) / 7)) }
    func spectrum(_ channels: [[Float]]) -> SpectrumAccumulator {
        let spectrum = SpectrumAccumulator(channels: channels.count, expectedWindows: 1)
        spectrum.add(channels)
        return spectrum
    }
    // Twice a channel's power over twice the channels is its power, exactly.
    let mono = spectrum([tone])
    let twin = spectrum([tone, tone])
    #expect(twin.averageRowDB == mono.averageRowDB)
    #expect(
        twin.spectrogram(nyquistHz: 22_050, durationSeconds: 1)
            == mono.spectrogram(nyquistHz: 22_050, durationSeconds: 1))
    // A reused power is the one before it, not the first channel's: the third channel here is
    // reused, there computed, and a sum of two is the same in either order.
    let reused = spectrum([other, tone, tone])
    let computed = spectrum([tone, other, tone])
    #expect(reused.averageRowDB == computed.averageRowDB)
    #expect(reused.averageRowDB != spectrum([other, tone, other]).averageRowDB)
}
