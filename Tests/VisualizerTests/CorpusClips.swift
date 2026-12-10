import Foundation
import Metal

@testable import Analysis
@testable import Choreography
@testable import HALOutput
@testable import Visualizer
@testable import VisualizerCorpus

/// Clips of corpus tracks for the owner's eye (ADR 0273): each window at 2 million particles,
/// the flock stepped from the track's start and drawn from `StripPlan.leadSeconds` before the
/// window, written twice from the same frames, SDR as H.264 and HDR as HEVC HLG, each with the
/// window's audio. A clip holds a window of the track's audio, so clips stay on this Mac,
/// outside git and every watched folder.
enum CorpusClips {
    /// One clip asked for: a window of a track, its file name, and what to look at.
    struct Request: Equatable {
        var id: String
        var start: Double
        var seconds: Double
        var name: String
        var note: String
    }

    /// A clip list: `id start seconds name note` a line, tab-separated, `#` for a comment.
    static func parse(_ text: String) throws -> [Request] {
        try text.split(separator: "\n").filter { !$0.hasPrefix("#") && !$0.isEmpty }.map { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(
                String.init)
            guard fields.count == 5, let start = Double(fields[1]), let seconds = Double(fields[2])
            else { throw CorpusError.badManifest("a clip line: \(line)") }
            return Request(
                id: fields[0], start: start, seconds: seconds, name: fields[3], note: fields[4])
        }
    }

    /// The clips of one track, `requests` all its own, written into `folder`.
    static func run(
        _ loaded: CorpusRun.Loaded, requests: [Request], folder: URL,
        particles: Int = CorpusFull.particles, framesPerSecond: Double = CorpusFull.framesPerSecond
    ) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
            memoryLog: folder.appendingPathComponent("memory.tsv", isDirectory: false))
        guard let hdrTarget = render.hdrTarget else { throw CorpusError.badRender("no HDR target") }
        let windows = requests.map { request in
            (
                request,
                StripPlan.frame(
                    request.start, framesPerSecond: framesPerSecond)...StripPlan.frame(
                        request.start + request.seconds, framesPerSecond: framesPerSecond)
            )
        }
        let last = windows.map(\.1.upperBound).max() ?? 0
        let lead = Int(StripPlan.leadSeconds * framesPerSecond)
        var open: [String: (sdr: ClipWriter, hdr: ClipWriter)] = [:]
        let fps = Int32(framesPerSecond)
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: framesPerSecond),
            framesPerSecond: framesPerSecond, last: last,
            draws: { frame in
                windows.contains { ($0.1.lowerBound - lead)...$0.1.upperBound ~= frame }
            },
            holds: { frame in windows.contains { $0.1 ~= frame } },
            hdr: { frame in windows.contains { $0.1 ~= frame } },
            onHeld: { frame, _ in
                for (request, range) in windows where range ~= frame {
                    if open[request.name] == nil {
                        let audio = try ClipAudio(
                            file: loaded.file, start: request.start, seconds: request.seconds)
                        func writer(_ format: ClipWriter.Format, _ suffix: String) throws
                            -> ClipWriter
                        {
                            try ClipWriter(
                                url: folder.appendingPathComponent(
                                    "\(request.name)-\(suffix).mov", isDirectory: false),
                                format: format, width: render.target.width,
                                height: render.target.height, framesPerSecond: fps,
                                device: render.renderer.device,
                                audio: (audio.samples, audio.rateHz, audio.channels))
                        }
                        open[request.name] = (try writer(.sdr, "sdr"), try writer(.hdr, "hdr"))
                    }
                    guard let clip = open[request.name],
                        let commands = render.renderer.makeCommandBuffer()
                    else { throw CorpusError.badRender("no clip writer or command buffer") }
                    let index = frame - range.lowerBound
                    let sdr = try clip.sdr.encode(render.target, index: index, on: commands)
                    let hdr = try clip.hdr.encode(hdrTarget, index: index, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                    try clip.sdr.append(sdr)
                    try clip.hdr.append(hdr)
                    if frame == range.upperBound {
                        try clip.sdr.finish()
                        try clip.hdr.finish()
                        open[request.name] = nil
                    }
                }
            })
        guard open.isEmpty else {
            throw CorpusError.badRender("clips past the track's end: \(open.keys.sorted())")
        }
    }
}

/// A window of a track's audio, decoded with the app's decoder as float at the file's rate,
/// in its own channels, for a clip.
struct ClipAudio {
    let rateHz: Double
    let channels: Int
    let samples: [Float]

    init(file: URL, start: Double, seconds: Double) throws {
        let decoder = try FileDecoder(url: file)
        rateHz = decoder.fileFormat.mSampleRate
        channels = Int(decoder.fileFormat.mChannelsPerFrame)
        guard (1...2).contains(channels) else {
            throw CorpusError.badRender("a clip takes one or two channels, not \(channels)")
        }
        try decoder.setOutputFormat(
            clientFormat(rateHz: rateHz, channels: channels, integer: false))
        try decoder.seek(toFrame: Int64(start * rateHz))
        let frames = Int(seconds * rateHz)
        let width = channels
        var decoded = [Float](repeating: 0, count: frames * width)
        var got = 0
        while got < frames {
            let read = try decoded.withUnsafeMutableBytes {
                try Int(
                    decoder.read(
                        into: $0.baseAddress! + got * width * MemoryLayout<Float>.size,
                        frames: UInt32(min(frames - got, 8192))))
            }
            if read == 0 { break }
            got += read
        }
        samples = Array(decoded.prefix(got * width))
    }
}
