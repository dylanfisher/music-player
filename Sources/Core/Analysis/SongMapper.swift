import Accelerate
import Foundation
import HALOutput
import Log
import Metadata

private let logger = moduleLogger()

/// Maps songs behind their cache (ADR 0249): the map of a file, from `SongMapStore` when it
/// holds one for the file as its size and modification time describe it, or else read from
/// the file once, which it only reads, on a task of its own at utility priority, cancelled with
/// the task that awaits it. The system frameworks read the file's sound layers (ADR 0279) on
/// a task of their own beside that read.
public final class SongMapper: Sendable {
    private let store: SongMapStore
    private let latency: FileLatency?
    private let readers: LayerReaders

    /// A mapper whose layers come from this Mac's frameworks.
    public convenience init(store: SongMapStore) {
        self.init(store: store, readers: .system)
    }

    /// `latency` makes every read wait as on a network volume, for benchmarks.
    package init(store: SongMapStore, latency: FileLatency? = nil, readers: LayerReaders) {
        self.store = store
        self.latency = latency
        self.readers = readers
    }

    /// The map of the file at `path`. `progress` hears the share read, and 1 for a map found
    /// in the store. `first` hears the map without its deep map as soon as it is made, before
    /// the deep map (ADR 0274), then the map with its deep map before its sound layers, which
    /// can take longer (ADR 0279), or a stored map whole once. Throws what reading the file
    /// throws; nothing is stored then. A reader of the layers that fails is logged and the map
    /// returned without its layers, not stored, so the next ask reads the file again.
    public func map(
        of path: String, progress: @escaping @Sendable (Double) -> Void = { _ in },
        first: @escaping @Sendable (SongMap) -> Void = { _ in }
    ) async throws -> SongMap {
        let stamp = try await offMain { try fileStamp(path) }
        if let kept = await offMain({ self.store.map(path: path, stamp: stamp) }) {
            progress(1)
            first(kept)
            return kept
        }
        let latency = latency
        let file = URL(fileURLWithPath: path, isDirectory: false)
        async let reading = readers.read(file)
        var map = try await offMain {
            try mapFile(at: file, latency: latency, progress: progress, first: first)
        }
        first(map)
        do {
            let layers = try await reading
            let durationSeconds = map.durationSeconds
            map.layers = try await offMain { try layers.layers(durationSeconds: durationSeconds) }
        } catch let cancelled as CancellationError {
            throw cancelled
        } catch {
            logger.error("couldn't read the sound layers of \(path): \(error)")
            return map
        }
        await offMain { [map] in self.store.store(map, path: path, stamp: stamp) }
        return map
    }
}

/// The share of its stated length a file must decode to be mapped: a decoder that stops early
/// would leave a map that ends before the song does.
private let shortestRead = 0.98

/// Decodes the file at `url` on the path the file analysis takes, mixes and decimates it as
/// the tap does, and maps it. Reads from the calling thread; `latency` makes every read wait
/// as on a network volume. Throws `CancellationError` at the next read once the task is
/// cancelled, `AnalysisError.dsd` for a DSD file, `.nonFiniteSample` for a float sample that
/// isn't a number, `.noAudio` for a file with none and `.shortRead` for one that decodes to
/// under 98% of its stated length. `progress` hears the share read, at
/// most every hundredth, and `first` the map before its deep map is made.
package func mapFile(
    at url: URL, latency: FileLatency? = nil, progress: (Double) -> Void = { _ in },
    first: (SongMap) -> Void = { _ in }
) throws -> SongMap {
    guard !dsdFileExtensions.contains(url.pathExtension.lowercased()) else {
        throw AnalysisError.dsd
    }
    let decoder = try FileDecoder(url: url, latency: latency)
    let channels = Int(decoder.fileFormat.mChannelsPerFrame)
    let rateHz = decoder.fileFormat.mSampleRate
    guard let decimator = TapDecimator(floatChannels: channels, sampleRateHz: rateHz) else {
        throw AnalysisError.noAudio
    }
    try decoder.setOutputFormat(clientFormat(rateHz: rateHz, channels: channels, integer: false))
    let builder = SongMapBuilder(
        rateHz: decimator.outputRateHz, startSeconds: Double(decimator.delayFrames) / rateHz)
    let samples = analysisReadFrames * channels
    let chunk = UnsafeMutablePointer<Float>.allocate(capacity: samples)
    defer { chunk.deallocate() }
    var framesRead: Int64 = 0
    var reported = -1
    while true {
        try Task.checkCancellation()
        let got = try readHop(decoder, into: chunk, frames: analysisReadFrames)
        guard got > 0 else { break }
        var sum: Float = 0
        vDSP_sve(chunk, 1, &sum, vDSP_Length(got * channels))
        guard sum.isFinite else { throw AnalysisError.nonFiniteSample }
        decimator.add(chunk, frames: got, at: UInt64(framesRead)) { mono, _ in builder.add(mono) }
        framesRead += Int64(got)
        if decoder.lengthFrames > 0 {
            let share = Int(100 * framesRead / decoder.lengthFrames)
            if share > reported {
                reported = share
                progress(min(1, Double(share) / 100))
            }
        }
    }
    guard framesRead > 0 else { throw AnalysisError.noAudio }
    if decoder.lengthFrames > 0, Double(framesRead) < shortestRead * Double(decoder.lengthFrames) {
        throw AnalysisError.shortRead(read: framesRead, stated: decoder.lengthFrames)
    }
    return builder.finish(durationSeconds: Double(framesRead) / rateHz, first: first)
}
