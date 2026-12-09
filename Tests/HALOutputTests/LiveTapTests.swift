import Foundation
import HALRender
import Testing

@testable import Fixtures
@testable import HALOutput
@testable import Playback

/// The still device's latency, which the reader holds back on top of what the IO proc took.
private let latencyFrames = 441

/// Everything that has played since the last read, or nil for nothing tapped.
private func readAll(_ audio: any PlayedAudio) -> (samples: [Float], rateHz: Double)? {
    let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: 4096)
    defer { buffer.deallocate() }
    var samples: [Float] = []
    var rate = 0.0
    while true {
        guard let read = audio.readPlayed(into: buffer) else { return nil }
        samples += buffer[..<read.count]
        rate = read.sampleRateHz
        if read.count < buffer.count { return (samples, rate) }
    }
}

/// Everything stereo that has played since the last read, or nil for nothing tapped.
private func readAllStereo(
    _ audio: any PlayedAudio
) -> (left: [Float], right: [Float], rateHz: Double)? {
    let leftBuffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: 4096)
    let rightBuffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: 4096)
    defer {
        leftBuffer.deallocate()
        rightBuffer.deallocate()
    }
    var left: [Float] = []
    var right: [Float] = []
    var rate = 0.0
    while true {
        guard let read = audio.readPlayedStereo(intoLeft: leftBuffer, right: rightBuffer) else {
            return nil
        }
        left += leftBuffer[..<read.count]
        right += rightBuffer[..<read.count]
        rate = read.sampleRateHz
        if read.count < leftBuffer.count { return (left, right, rate) }
    }
}

private func fixtures() throws -> URL { try defaultPlaybackFixturesDirectory() }

/// Turned on before a track loads, the reader hands over what the IO proc has taken, less the
/// device's latency, and nothing written ahead of it.
@Test func theReaderFollowsWhatTheDeviceHasPlayed() throws {
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tap(true)
    stepped.output.load(
        OutputItem(id: 1, url: try burstTrack(in: fixtures()).url), startSeconds: 0, playing: true)
    stepped.step()
    #expect(readAll(audio) == nil)
    _ = stepped.device.pull(frames: 22_050)
    let first = try #require(readAll(audio))
    #expect(first.rateHz == 44_100)
    #expect(first.samples.count == 22_050 - latencyFrames)
    _ = stepped.device.pull(frames: 4_410)
    #expect(readAll(audio)?.samples.count == 4_410)
    // Paused, nothing more plays: silence, not nothing.
    stepped.output.pause()
    stepped.step()
    #expect(readAll(audio)?.samples.count == 0)
    // Stopped, nothing is loaded.
    stepped.output.stop()
    stepped.step()
    #expect(readAll(audio) == nil)
}

/// Nothing is copied while the tap is off, and no ring is made: turned on later, nothing
/// written before reads, and a ring comes only with the next write.
@Test func nothingIsCopiedWhileTheTapIsOff() throws {
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    stepped.output.load(
        OutputItem(id: 1, url: try burstTrack(in: fixtures()).url), startSeconds: 0, playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 22_050)
    #expect(readAll(audio) == nil)
    #expect(!stepped.output.tap.hasRing)
    audio.tap(true)
    #expect(!stepped.output.tap.hasRing)
    stepped.step()
    _ = stepped.device.pull(frames: 22_050)
    #expect(readAll(audio) == nil)
    audio.tap(false)
    #expect(readAll(audio) == nil)
    #expect(!stepped.output.tap.hasRing)
}

/// A seek drops what was tapped and never played: what reads after it is the new audio, the
/// burst at 10 s, and none of the silence queued before it.
@Test func aSeekDropsWhatWasTappedBeforeIt() throws {
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tap(true)
    stepped.output.load(
        OutputItem(id: 1, url: try burstTrack(in: fixtures()).url), startSeconds: 0, playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 22_050)
    let before = try #require(readAll(audio))
    #expect(before.samples.allSatisfy { $0 == 0 })
    stepped.output.seek(toSeconds: BurstTrack.burstSeconds.lowerBound)
    stepped.step()
    _ = stepped.device.pull(frames: 22_050)
    let after = try #require(readAll(audio))
    // The fade-out plays a few milliseconds of the old audio, which the reader drops with it.
    let fade = Int(HALRenderFadeFrames(44_100))
    #expect((22_050 - fade - latencyFrames...22_050).contains(after.samples.count))
    #expect(after.samples.filter { $0 == 0 }.count < after.samples.count / 100)
}

/// A next track replaced after it was queued is skipped by the IO proc, and by the reader:
/// every sample read is one the device played, once.
@Test func aReplacedNextTrackIsSkippedByTheReader() throws {
    let album = try rampAlbum(sampleRateHz: 44_100, bitsPerSample: 16, in: fixtures())
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tap(true)
    stepped.output.load(
        OutputItem(id: 1, url: album.tracks[0]), next: OutputItem(id: 2, url: album.tracks[1]),
        startSeconds: 0, playing: true)
    stepped.step()
    var pulled = stepped.device.pull(frames: 10_000).count / 2
    var read = try #require(readAll(audio)).samples.count
    stepped.output.setNext(OutputItem(id: 3, url: album.tracks[0]))
    stepped.step()
    pulled += stepped.device.pull(frames: 2 * album.trackFrames[0] - 10_000).count / 2
    read += try #require(readAll(audio)).samples.count
    #expect(read == pulled - latencyFrames)
}

/// A track at another rate gets a new stream: what was tapped of the old one is dropped, and
/// the new one's samples come at its rate, a quarter of 192 kHz.
@Test func aFormatChangeDropsWhatWasTappedBeforeIt() throws {
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tap(true)
    stepped.output.load(
        OutputItem(id: 1, url: try burstTrack(in: fixtures()).url), startSeconds: 0, playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 22_050)
    #expect(readAll(audio)?.rateHz == 44_100)
    let album = try sineAlbum(sampleRateHz: 192_000, bitsPerSample: 24, in: fixtures())
    stepped.output.load(OutputItem(id: 2, url: album.tracks[0]), startSeconds: 0, playing: true)
    stepped.step()
    #expect(readAll(audio) == nil)
    _ = stepped.device.pull(frames: 96_000)
    let after = try #require(readAll(audio))
    #expect(after.rateHz == 48_000)
    let delay = TapDecimator.lowPass(factor: 4).count / 2
    let played = 96_000 - Int(0.01 * 192_000)
    #expect(after.samples.count == (played - delay + 3) / 4)
    // The album's 997 Hz sine at half scale, a quarter turn apart on the channels.
    let level = sqrt(
        after.samples.dropFirst(100).map { $0 * $0 }.reduce(0, +) / Float(after.samples.count - 100)
    )
    #expect(abs(level - 0.25) < 0.01, "level \(level)")
}

/// DoP is never tapped: the reader says there's nothing, not silence.
@Test func aDSDStreamIsNeverTapped() throws {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("live-tap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("tone.dsf", isDirectory: false)
    let bytes = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
    try dsfFile(rateHz: 2_822_400, channels: [bytes, bytes]).write(to: url)
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tap(true)
    stepped.output.load(OutputItem(id: 1, url: url), startSeconds: 0, playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 20_000)
    #expect(readAll(audio) == nil)
}

/// Stereo tapping keeps left and right separate with exact channel ordering and hi-res decimation.
@Test func stereoTapPreservesLeftAndRightChannels() throws {
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tapStereo(true)
    stepped.output.load(
        OutputItem(id: 1, url: try levelTrack(channels: 2, in: fixtures())), startSeconds: 0,
        playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 10_000)
    let read = try #require(readAllStereo(audio))
    #expect(read.rateHz == 44_100)
    #expect(read.left.count == 10_000 - latencyFrames)
    #expect(read.right.count == read.left.count)
    #expect(read.left.allSatisfy { abs($0 - Float(levelOf(0))) < 1e-4 })
    #expect(read.right.allSatisfy { abs($0 - Float(levelOf(1))) < 1e-4 })

    // Hi-res 192 kHz sine album: 997 Hz at 0.5 peak on each channel, a quarter turn apart.
    let album = try sineAlbum(sampleRateHz: 192_000, bitsPerSample: 24, in: fixtures())
    stepped.output.load(OutputItem(id: 2, url: album.tracks[0]), startSeconds: 0, playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 96_000)
    let hiRes = try #require(readAllStereo(audio))
    #expect(hiRes.rateHz == 48_000)
    let leftRMS = sqrt(
        hiRes.left.dropFirst(100).map { $0 * $0 }.reduce(0, +) / Float(hiRes.left.count - 100))
    let rightRMS = sqrt(
        hiRes.right.dropFirst(100).map { $0 * $0 }.reduce(0, +) / Float(hiRes.right.count - 100))
    let expectedRMS: Float = 0.5 / Float(2.0).squareRoot()
    #expect(abs(leftRMS - expectedRMS) < 0.01, "leftRMS \(leftRMS)")
    #expect(abs(rightRMS - expectedRMS) < 0.01, "rightRMS \(rightRMS)")
    // Quarter-turn phase difference means inner product is near zero.
    let dot = zip(hiRes.left.dropFirst(100), hiRes.right.dropFirst(100)).reduce(Float(0)) {
        $0 + $1.0 * $1.1
    }
    let correlation = abs(dot) / Float(hiRes.left.count - 100) / (leftRMS * rightRMS)
    #expect(correlation < 0.05, "expected quadrature channels, got correlation \(correlation)")
}

/// A seek while stereo tapping drops skipped frames on both channels and delivers the new audio.
@Test func stereoTapSeekDropsSkippedFrames() throws {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("stereo-seek-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer {
        // Test scratch cleanup; leaving temp folder does not invalidate the test.
        try? FileManager.default.removeItem(at: folder)
    }
    let url = folder.appendingPathComponent("lr-switch.wav", isDirectory: false)
    // First 2 seconds: left-only +0.5; next 2 seconds: right-only -0.5.
    let rate = 44_100
    try writeWAV(at: url, sampleRateHz: rate, bitsPerSample: 16, channels: 2, frames: 4 * rate) {
        frame, channel in
        if frame < 2 * rate {
            return channel == 0 ? 16_384 : 0
        }
        return channel == 1 ? -16_384 : 0
    }
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    audio.tapStereo(true)
    stepped.output.load(OutputItem(id: 1, url: url), startSeconds: 0, playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 10_000)
    let before = try #require(readAllStereo(audio))
    #expect(before.left.allSatisfy { abs($0 - 0.5) < 1e-3 })
    #expect(before.right.allSatisfy { abs($0) < 1e-3 })

    stepped.output.seek(toSeconds: 2.5)
    stepped.step()
    _ = stepped.device.pull(frames: 15_000)
    let after = try #require(readAllStereo(audio))
    #expect(after.left.count > 10_000)
    #expect(after.left.suffix(5_000).allSatisfy { abs($0) < 1e-3 })
    #expect(after.right.suffix(5_000).allSatisfy { abs($0 + 0.5) < 1e-3 })
}

/// Mono tapping duplicates mono to both channels on stereo reads, and mono sources tapped in
/// stereo produce identical left and right samples.
@Test func stereoTapMonoFallbackAndMonoSource() throws {
    let stepped = try Stepped(countedByTheIOProc: true)
    let audio = try #require(stepped.output.playedAudio)
    // Mono tap mode read through readPlayedStereo duplicates mono to both L and R.
    audio.tap(true)
    stepped.output.load(
        OutputItem(id: 1, url: try levelTrack(channels: 2, in: fixtures())), startSeconds: 0,
        playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 5_000)
    let monoAsStereo = try #require(readAllStereo(audio))
    #expect(monoAsStereo.left == monoAsStereo.right)
    let mean = Float((levelOf(0) + levelOf(1)) / 2)
    #expect(monoAsStereo.left.allSatisfy { abs($0 - mean) < 1e-4 })

    // Stereo tap mode on a mono file delivers identical L and R.
    audio.tapStereo(true)
    stepped.output.load(
        OutputItem(id: 2, url: try levelTrack(channels: 1, in: fixtures())), startSeconds: 0,
        playing: true)
    stepped.step()
    _ = stepped.device.pull(frames: 5_000)
    let monoSource = try #require(readAllStereo(audio))
    #expect(!monoSource.left.isEmpty)
    #expect(monoSource.left == monoSource.right)
}
