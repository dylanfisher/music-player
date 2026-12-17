import AudioToolbox
import Foundation
import Testing

@testable import Fixtures
@testable import HALOutput
@testable import Playback

/// A local copy fetched as a test says: `copied` bytes are in until it grows or fails.
/// Guarded by `lock`.
final class StubFetch: FetchedBytes, @unchecked Sendable {
    let sizeBytes: Int64
    private let lock = NSLock()
    private var copied: Int64
    private var failed = false
    private var looks = 0

    init(sizeBytes: Int64, copied: Int64) {
        self.sizeBytes = sizeBytes
        self.copied = copied
    }

    var copiedBytes: Int64 {
        lock.withLock {
            looks += 1
            return copied
        }
    }
    /// How many times a reader asked how much is in.
    var lookCount: Int { lock.withLock { looks } }
    var hasFailed: Bool { lock.withLock { failed } }
    func grow(by bytes: Int64) { lock.withLock { copied = min(sizeBytes, copied + bytes) } }
    func fail() { lock.withLock { failed = true } }
}

/// A minute of 16-bit 44.1 kHz FLAC with noise in it, about 5 MB, so a read of it spans many
/// of `FileLatency`'s blocks; and a copy of it in a folder of its own, listed in `copies`.
private struct CopiedTrack {
    let file: URL
    let copy: URL
    let copies = LocalCopies()
    let sizeBytes: Int64

    init() throws {
        file = try sineNoiseTrack(
            sampleRateHz: 44_100, bitsPerSample: 16, channels: 2, seconds: 60,
            in: try defaultPlaybackFixturesDirectory())
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("copy-first-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        copy = folder.appendingPathComponent(".copy.flac", isDirectory: false)
        try FileManager.default.copyItem(at: file, to: copy)
        sizeBytes = try #require(
            FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64)
    }

    /// Lists a copy holding `share` of the file, listed `secondsAgo`.
    func list(holding share: Double, secondsAgo: Double = 0) -> StubFetch {
        let fetch = StubFetch(sizeBytes: sizeBytes, copied: Int64(Double(sizeBytes) * share))
        copies.add(
            copy, of: file, fetch,
            listedSeconds: ProcessInfo.processInfo.systemUptime - secondsAgo)
        return fetch
    }

    /// A decoder of the file that counts each block it reads from it.
    func decoder(_ blocks: BlockTally) throws -> CopyFirstDecoder {
        var latency = FileLatency(openSeconds: 0, readSeconds: 0)
        latency.blockRead = { blocks.add() }
        let decoder = try FileDecoder(url: file, latency: latency)
        let copyFirst = try #require(CopyFirstDecoder(decoder, url: file, copies: copies))
        try copyFirst.setOutputFormat(stereo16)
        return copyFirst
    }
}

final class BlockTally: @unchecked Sendable {
    private let lock = NSLock()
    private var blocks = 0
    func add() { lock.withLock { blocks += 1 } }
    var count: Int { lock.withLock { blocks } }
}

private let stereo16 = AudioStreamBasicDescription(
    mSampleRate: 44_100, mFormatID: kAudioFormatLinearPCM,
    mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
    mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2,
    mBitsPerChannel: 16, mReserved: 0)

/// Every frame from `decoder`'s place on, in reads of a ring-buffer chunk, as 16-bit samples.
/// `waited` runs each time the decoder says to wait for its copy, and then the read is tried
/// again; a wait with none fails the test.
private func samples(_ decoder: any TrackDecoder, waited: (() -> Void)? = nil) throws
    -> [Int16]
{
    var samples: [Int16] = []
    var chunk = [Int16](repeating: 0, count: 32_768 * 2)
    while true {
        let read: UInt32
        do {
            read = try chunk.withUnsafeMutableBytes {
                try decoder.read(into: $0.baseAddress!, frames: 32_768)
            }
        } catch is CopyFirstWaiting {
            let waited = try #require(waited, "waited for the copy")
            waited()
            continue
        }
        if read == 0 { return samples }
        samples += chunk.prefix(Int(read) * 2)
    }
}

private func plain(_ url: URL, from frame: Int64 = 0) throws -> [Int16] {
    let decoder = try FileDecoder(url: url)
    try decoder.setOutputFormat(stereo16)
    if frame > 0 { try decoder.seek(toFrame: frame) }
    return try samples(decoder)
}

/// One at a time: each decodes a minute of FLAC a few times, and all at once they held every
/// core of a 10-core Mac long enough for the output's tests beside them, which play in real
/// time, to miss their marks.
@Suite(.serialized) struct CopyFirstDecoderTests {
    /// With a copy that holds the whole file, playback reads the copy, and the share only for the
    /// blocks opening it took. Fails if the decoder never takes the copy.
    @Test(.timeLimit(.minutes(1))) func aTrackIsReadFromItsCopyOnceTheCopyHoldsIt() throws {
        let track = try CopiedTrack()
        _ = track.list(holding: 1)
        let blocks = BlockTally()
        let decoder = try track.decoder(blocks)
        let opened = blocks.count
        #expect(try samples(decoder) == (try plain(track.file)))
        #expect(blocks.count == opened, "read \(blocks.count - opened) blocks of the file")
        #expect(decoder.readsCopy)
    }

    /// A decode that reaches the end of what the copy holds waits for more, rather than read the
    /// file ahead of the fetch, which would then read the same bytes again behind it (ADR 0431).
    /// Fails if the decoder reads the file while its copy is still coming.
    @Test(.timeLimit(.minutes(1))) func aDecodeAtTheCopysEndWaitsForMore() throws {
        let track = try CopiedTrack()
        let fetch = track.list(holding: 0.25)
        let blocks = BlockTally()
        let decoder = try track.decoder(blocks)
        let opened = blocks.count
        var waits = 0
        let decoded = try samples(decoder) {
            waits += 1
            fetch.grow(by: 1 << 20)
        }
        #expect(decoded == (try plain(track.file)))
        #expect(waits >= 3)
        #expect(blocks.count == opened, "read \(blocks.count - opened) blocks of the file")
    }

    /// With under a second queued, a fetch whose first bytes haven't come isn't waited for: the
    /// read takes the file, so a track that starts just before its copy is listed doesn't go
    /// silent. Fails if the decoder waits for an unproven fetch with the queue nearly empty.
    @Test(.timeLimit(.minutes(1)))
    func aNearlyEmptyQueueReadsTheFileBeforeTheFetchHasBytes() throws {
        let track = try CopiedTrack()
        _ = track.list(holding: 0)
        let blocks = BlockTally()
        let decoder = try track.decoder(blocks)
        decoder.queuedSeconds = 0.5
        var chunk = [Int16](repeating: 0, count: 32_768 * 2)
        let read = try chunk.withUnsafeMutableBytes {
            try decoder.read(into: $0.baseAddress!, frames: 32_768)
        }
        #expect(read == 32_768)
        #expect(Array(chunk) == Array(try plain(track.file).prefix(chunk.count)))
        #expect(!decoder.readsCopy)
    }

    /// A fetch slower than twice the file's rate is waited for even with the queue nearly empty:
    /// reading the file beside it would keep it behind for the whole track. Fails if the decoder
    /// reads the file while a slow fetch is still coming.
    @Test(.timeLimit(.minutes(1))) func aSlowFetchIsWaitedForWithLittleQueued() throws {
        let track = try CopiedTrack()
        // A quarter of the file in 1000 s is far slower than the file plays.
        let fetch = track.list(holding: 0.25, secondsAgo: 1000)
        let blocks = BlockTally()
        let decoder = try track.decoder(blocks)
        let opened = blocks.count
        decoder.queuedSeconds = 0.5
        var waits = 0
        let decoded = try samples(decoder) {
            waits += 1
            fetch.grow(by: 1 << 20)
        }
        #expect(decoded == (try plain(track.file)))
        #expect(waits >= 3)
        #expect(blocks.count == opened, "read \(blocks.count - opened) blocks of the file")
    }

    /// A fetch that fails partway: playback reads the rest from the file, from the frame the copy
    /// stopped at, without a sample lost or repeated (ADR 0431). Fails if the decoder throws the
    /// copy's failure on, ends the track where the copy stopped, or waits for a failed fetch.
    @Test(.timeLimit(.minutes(1))) func aFetchThatFailsMidTrackLeavesTheRestToTheFile() throws {
        let track = try CopiedTrack()
        let fetch = track.list(holding: 0.5)
        let blocks = BlockTally()
        let decoder = try track.decoder(blocks)
        let opened = blocks.count
        var waits = 0
        let decoded = try samples(decoder) {
            waits += 1
            fetch.fail()
        }
        #expect(decoded == (try plain(track.file)))
        #expect(waits == 1)
        #expect(blocks.count > opened)
        #expect(!decoder.readsCopy)
    }

    /// A seek far past what the copy holds reads the file at once, rather than wait for the fetch
    /// to get there, and a seek back into the copy reads the copy again. Fails if the decoder
    /// waits for the copy past its end, or never goes back to it.
    @Test(.timeLimit(.minutes(1))) func aSeekPastTheFetchedPartReadsTheFile() throws {
        let track = try CopiedTrack()
        _ = track.list(holding: 0.1)
        let blocks = BlockTally()
        let decoder = try track.decoder(blocks)
        var chunk = [Int16](repeating: 0, count: 32_768 * 2)
        _ = try chunk.withUnsafeMutableBytes {
            try decoder.read(into: $0.baseAddress!, frames: 4096)
        }
        #expect(decoder.readsCopy)

        let late = decoder.lengthFrames * 9 / 10
        try decoder.seek(toFrame: late)
        #expect(try samples(decoder) == (try plain(track.file, from: late)))
        #expect(!decoder.readsCopy)

        try decoder.seek(toFrame: 1000)
        _ = try chunk.withUnsafeMutableBytes {
            try decoder.read(into: $0.baseAddress!, frames: 4096)
        }
        #expect(decoder.readsCopy)
        #expect(Array(chunk.prefix(8192)) == Array(try plain(track.file, from: 1000).prefix(8192)))
    }

    /// Frames of interleaved stereo samples without the silent ones an underrun leaves.
    private func sounding(_ samples: [Int32]) -> [Int32] {
        stride(from: 0, to: samples.count - 1, by: 2)
            .filter { samples[$0] != 0 || samples[$0 + 1] != 0 }
            .flatMap { [samples[$0], samples[$0 + 1]] }
    }

    /// Playback reads the copy the output was given, waits for it where it hasn't come, and when
    /// the fetch fails partway plays on from the file, with no sample lost, repeated or failed
    /// (ADR 0431). Fails if the output never reads the copies it is given, or takes a wait for the
    /// copy as the track's failure.
    @Test(.timeLimit(.minutes(1))) func playbackReadsTheListedCopyAndPlaysThroughItsFailure()
        async throws
    {
        let track = try CopiedTrack()
        let fetch = track.list(holding: 0.3)
        let rig = try await Rig(speed: 30, copies: track.copies)
        await rig.engine.setQueue([track.file])
        await rig.engine.play()
        // Playback has the copy's first third at once, then its second as the fetch brings it,
        // then the file once the fetch fails.
        try await Task.sleep(nanoseconds: 600_000_000)
        fetch.grow(by: track.sizeBytes / 3)
        try await Task.sleep(nanoseconds: 600_000_000)
        fetch.fail()
        try await rig.wait(for: .finished)

        #expect(fetch.lookCount > 0)
        #expect(!rig.events.contains { if case .trackFailed = $0 { true } else { false } })
        let expected = sounding(try plain(track.file).map { Int32($0) << 16 })
        #expect(sounding(rig.device.captured.flatMap(\.samples)) == expected)
    }

    /// Lists `contents` as a whole or partial copy of `track`'s file, as a fetch holding `share`.
    private func list(_ contents: Data, as track: CopiedTrack, holding share: Double) throws
        -> StubFetch
    {
        try contents.write(to: track.copy)
        let size = Int64(contents.count)
        let fetch = StubFetch(sizeBytes: size, copied: Int64(Double(size) * share))
        track.copies.add(track.copy, of: track.file, fetch)
        return fetch
    }

    /// A copy that holds a fetch's read or more and still can't be opened isn't waited for, and
    /// once whole is given up: playback reads the file at once, not silence (ADR 0431). Fails if
    /// the decoder waits for a copy refused at the bytes it holds.
    @Test(.timeLimit(.minutes(1))) func aCopyThatCantBeOpenedIsntWaitedFor() throws {
        let track = try CopiedTrack()
        let garbage = Data(repeating: 0x5A, count: Int(track.sizeBytes))
        let fetch = try list(garbage, as: track, holding: 0.5)
        let decoder = try track.decoder(BlockTally())
        let half = decoder.lengthFrames / 2
        var chunk = [Int16](repeating: 0, count: 32_768 * 2)
        for _ in 0..<Int(half / 32_768) {
            _ = try chunk.withUnsafeMutableBytes {
                try decoder.read(into: $0.baseAddress!, frames: 32_768)
            }
        }
        fetch.grow(by: track.sizeBytes)
        let from = decoder.nextFrame
        #expect(try samples(decoder) == (try plain(track.file, from: from)))
        #expect(!decoder.readsCopy)
    }

    /// An ALAC file in an MP4 with its index after the audio, as `afconvert` writes none but
    /// some rippers do: its copy can't be opened until it is whole.
    private func moovLastTrack() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("copy-first-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("moov-last.m4a")
        var noise = SplitMix64(seed: 7)
        try makeEncoded(
            at: url, sampleRateHz: 44_100, bitsPerSample: 16, frames: 44_100 * 30,
            afconvert: ["-f", "m4af", "-d", "alac"]
        ) { frame, channel in
            Int32(3000 * sin(2 * .pi * 997 * Double(frame) / 44_100 + Double(channel)))
                + Int32(truncatingIfNeeded: noise.next() >> 56) - 128
        }
        // Top-level boxes: the index goes to the end, a `free` box of its size in its place, so
        // the audio's offsets stay right.
        var bytes = try Data(contentsOf: url)
        var at = 0
        while at < bytes.count {
            let size = bytes[at..<at + 4].reduce(0) { $0 << 8 | Int($1) }
            if bytes[at + 4..<at + 8] == Data("moov".utf8) {
                let moov = bytes[at..<at + size]
                bytes.replaceSubrange(at + 4..<at + 8, with: Data("free".utf8))
                bytes.append(moov)
                try bytes.write(to: url)
                return url
            }
            at += size
        }
        throw CocoaError(.fileReadCorruptFile)
    }

    /// A copy of an MP4 with its index at the end can't be opened until the fetch is done: the
    /// track plays from the file meanwhile, without a wait, so without a gap (ADR 0431). Fails if
    /// the decoder waits for a copy it can't open at the bytes the copy holds.
    @Test(.timeLimit(.minutes(1))) func anIndexAtTheEndPlaysFromTheFileWithoutAWait() throws {
        let file = try moovLastTrack()
        let copy = file.deletingLastPathComponent().appendingPathComponent(".copy.m4a")
        try FileManager.default.copyItem(at: file, to: copy)
        let size = try #require(
            FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64)
        let copies = LocalCopies()
        let fetch = StubFetch(sizeBytes: size, copied: CopyFirstDecoder.openBytes)
        copies.add(copy, of: file, fetch)
        let decoder = try #require(
            CopyFirstDecoder(try FileDecoder(url: file), url: file, copies: copies))
        try decoder.setOutputFormat(stereo16)
        var decoded: [Int16] = []
        var chunk = [Int16](repeating: 0, count: 32_768 * 2)
        while true {
            // The fetch brings a read's worth for each read of the decode, so it stays behind.
            fetch.grow(by: 1 << 16)
            let read = try chunk.withUnsafeMutableBytes {
                try decoder.read(into: $0.baseAddress!, frames: 32_768)
            }
            if read == 0 { break }
            decoded += chunk.prefix(Int(read) * 2)
        }
        #expect(decoded == (try plain(file)))
    }

    /// A copy waited for with nothing decoded since the track opened is given up after
    /// `startLimitSeconds`, and the track read from the file to its end, though the copy then
    /// comes whole (ADR 0431). Fails if a track can wait for its copy in silence without a bound.
    @Test(.timeLimit(.minutes(1))) func aTrackSilentForItsCopyReadsTheFileForGood() throws {
        let track = try CopiedTrack()
        let fetch = track.list(holding: 0)
        let decoder = try track.decoder(BlockTally())
        decoder.startLimitSeconds = 0.2
        var waits = 0
        let started = ProcessInfo.processInfo.systemUptime
        let decoded = try samples(decoder) {
            waits += 1
            if waits == 1000 { fetch.fail() }
            Thread.sleep(forTimeInterval: 0.01)
        }
        let seconds = ProcessInfo.processInfo.systemUptime - started
        #expect(waits > 0 && waits < 1000, "waited \(waits) times")
        #expect(seconds < 1)
        #expect(decoded == (try plain(track.file)))
        fetch.grow(by: track.sizeBytes)
        try decoder.seek(toFrame: 0)
        _ = try samples(decoder)
        #expect(!decoder.readsCopy)
    }

    /// A seek that fails leaves the decode where it was. Fails if the decoder takes the new place
    /// before the seek succeeds, which would read the rest from a place it never reached.
    @Test(.timeLimit(.minutes(1))) func aSeekThatFailsLeavesTheDecodeWhereItWas() throws {
        let track = try CopiedTrack()
        let decoder = try track.decoder(BlockTally())
        var chunk = [Int16](repeating: 0, count: 4096 * 2)
        _ = try chunk.withUnsafeMutableBytes {
            try decoder.read(into: $0.baseAddress!, frames: 4096)
        }
        #expect(throws: (any Error).self) { try decoder.seek(toFrame: -1) }
        #expect(decoder.nextFrame == 4096)
    }

    /// A copy that isn't the file playback opened, as when the file was replaced on the share
    /// between the two opens, is never read. Fails if the copy is taken without comparing it.
    @Test(.timeLimit(.minutes(1))) func aCopyOfAnotherFileIsntRead() throws {
        let track = try CopiedTrack()
        let other = try sineNoiseTrack(
            sampleRateHz: 48_000, bitsPerSample: 16, channels: 2, seconds: 60,
            in: try defaultPlaybackFixturesDirectory())
        _ = try list(try Data(contentsOf: other), as: track, holding: 1)
        let decoder = try track.decoder(BlockTally())
        #expect(try samples(decoder) == (try plain(track.file)))
        #expect(!decoder.readsCopy)
    }

    /// Decoding the next track ahead of a switch reads the file rather than wait for a copy that
    /// hasn't come, so the switch only copies the audio in, and after the switch the track waits
    /// for its copy again (ADR 0431). Fails if the decode ahead waits for the copy, which abandons
    /// it and decodes again at the switch, or the track reads the file past the copy's end.
    @Test(.timeLimit(.minutes(1))) func decodingAheadOfASwitchDoesntWaitForACopy() async throws {
        let high = try album(96_000, 24)
        let track = try CopiedTrack()
        // A slow fetch, waited for however little is queued, with less than the decode ahead needs.
        let fetch = track.list(holding: 0.002, secondsAgo: 1000)
        let rig = try await Rig(speed: 30, copies: track.copies)
        await rig.engine.setQueue([high.tracks[0], track.file])
        await rig.engine.play()
        try await rig.wait(for: .trackStarted(index: 1))
        fetch.grow(by: track.sizeBytes / 4)
        // 45 s of the track's 60 at the rig's speed: what the copy holds and the 8 s queued are
        // played, and no more.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let played = sounding(rig.device.captured.last?.samples ?? []).count / 2
        #expect(played < 30 * 44_100, "played \(played) frames")
        fetch.fail()
        try await rig.wait(for: .finished)

        let changes = rig.events.compactMap { event -> FormatChange? in
            if case .formatChanged(let change) = event { change } else { nil }
        }
        #expect(changes.last?.steps?.map(\.name) == ["stop", "write", "start", "other"])
    }
}
