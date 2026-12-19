import Foundation

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The full depth of a corpus run (ADR 0273): the track's whole length at 2 million particles,
/// every frame drawn and its light grid read back, for the flicker test, the motion curve, the
/// picture following the music against another track's onsets, the descriptors every couple of
/// seconds, the GPU's time, and the picture's answer to each drum hit the trackers hear
/// (`HitResponse`, in `hits.txt`), and each drawn frame's lit share and GPU time in `grids.tsv`
/// (`from` frames in, the earlier ones stepped, not drawn). Results in `<id>/full/` under the results folder.
enum CorpusFull {
    static let particles = 2_000_000
    static let framesPerSecond = 60.0
    /// The descriptors are read from a frame this often.
    static let descriptorSeconds = 2.0
    /// The GPU's time is counted after this, once the pipelines and the flock have settled.
    static let settleSeconds = 1.0

    struct Result {
        var picture: PictureRun.Result
        var seconds: Double
        var renderSeconds: Double
    }

    /// The full run of `loaded`, with `null`'s features as the null, written under `folder`.
    static func run(
        _ loaded: CorpusRun.Loaded, null: FeatureCache?, folder: URL,
        particles: Int = particles, framesPerSecond: Double = framesPerSecond,
        last: Int? = nil, from: Int = 0, tuning: TuningValues = TuningValues()
    ) throws -> Result {
        let started = Date()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
            tuning: tuning,
            memoryLog: folder.appendingPathComponent("memory.tsv", isDirectory: false))
        var picture = PictureRun(framesPerSecond: framesPerSecond, map: loaded.cache.map)
        var grids = "seconds\tlit\tgpuMs\n"
        let every = Int(descriptorSeconds * framesPerSecond)
        let heard = CorpusRender.heard(loaded.cache, framesPerSecond: framesPerSecond)
        let result = try render.run(
            features: heard, framesPerSecond: framesPerSecond, last: last, draws: { $0 > from },
            imageEvery: every,
            onGrid: { grid in
                picture.add(grid.grid, seconds: grid.seconds)
                grids += String(
                    format: "%.3f\t%.4f\t%.3f\n", grid.seconds, grid.grid.lit,
                    grid.gpuMilliseconds)
                if grid.seconds > settleSeconds {
                    picture.add(gpuMilliseconds: grid.gpuMilliseconds)
                }
                if let image = grid.image {
                    picture.add(
                        pixels: image, width: PictureDescriptors.width,
                        height: PictureDescriptors.height)
                }
            })
        let onsets = PictureFollowsMusic.onsets(Array(heard.prefix(last ?? .max)))
        let nullOnsets = null.map {
            PictureFollowsMusic.onsets(CorpusRender.heard($0, framesPerSecond: framesPerSecond))
        }
        // A render lane's track is its identity file, with no music to hear the drums in.
        var hits: [HitResponse.Kind: [Double]] = [:]
        if loaded.file.pathExtension != "json" {
            let drums = try ReadingRun.drums(of: loaded.file, beats: loaded.cache.map.beats)
            hits = HitResponse.hits(drums.hops, lagSeconds: drums.lagSeconds)
        }
        let finished = picture.finish(
            causes: result.causes, onsets: onsets, null: nullOnsets, hits: hits)
        func write(_ name: String, _ text: String) throws {
            try text.write(
                to: folder.appendingPathComponent(name, isDirectory: false), atomically: true,
                encoding: .utf8)
        }
        try write("flashes.tsv", FlickerTest.text(finished.flicker))
        try write("motion.tsv", picture.motionText())
        try write("render-causes.tsv", CauseLog.text(result.causes))
        try write("timeline.tsv", result.recorder.rows.joined(separator: "\n") + "\n")
        try write("render-log.txt", result.log.joined(separator: "\n") + "\n")
        try write("grids.tsv", grids)
        try write("picture.txt", summary(finished, seconds: result.seconds))
        if !finished.hits.isEmpty { try write("hits.txt", HitResponse.text(finished.hits)) }
        return Result(
            picture: finished, seconds: result.seconds,
            renderSeconds: Date().timeIntervalSince(started))
    }

    /// What a reader of the run wants first: the flashes and their causes, the uncaused ones
    /// and the runs that fail, the jumps, and the picture against the music and the null.
    static func summary(_ result: PictureRun.Result, seconds: Double) -> String {
        let flicker = result.flicker
        var byCause: [String: Int] = [:]
        for match in flicker.matches {
            let kind =
                match.cause.map { cause -> String in
                    let words = cause.split(separator: " ")
                    return words.first == "strobe" ? "strobe on \(words[2])" : String(words[0])
                } ?? "none"
            byCause[kind, default: 0] += 1
        }
        var text = String(format: "%.1f s rendered\n\nflashes by cause:\n", seconds)
        for (kind, count) in byCause.sorted(by: { $0.value > $1.value }) {
            text += "  \(kind): \(count)\n"
        }
        let pumped = flicker.pumped
        if !pumped.isEmpty {
            let shares = pumped.map(\.share)
            text += String(
                format: "\npump flashes: %d, share of the frame mean %.3f, most %.3f\n",
                pumped.count, shares.reduce(0, +) / Double(shares.count), shares.max()!)
        }
        text += "\nuncaused flashes on a timer (\(flicker.timers.count)): "
        let timers = flicker.timers.prefix(40).map { ContactSheet.clock($0.peak) }
        text += timers.joined(separator: ", ") + "\n"
        text += "\nuncaused flashes (\(flicker.uncaused.count)):\n"
        for flash in flicker.uncaused.prefix(60) {
            text += String(
                format: "  %@  share %.3f swing %.2f %@  %@\n", ContactSheet.clock(flash.peak),
                flash.share, flash.swing, flash.bright ? "light" : "dark", flash.cells)
        }
        text += "\nruns of \(FlickerTest.failCount)+ uncaused in a second (each fails the run):\n"
        for failure in flicker.failures {
            text += String(
                format: "  %@ to %@: %d flashes, %@\n", ContactSheet.clock(failure.start),
                ContactSheet.clock(failure.end), failure.count, failure.cells)
        }
        text +=
            "\njumps with no cause: "
            + result.jumps.prefix(40).map { ContactSheet.clock($0) }.joined(separator: ", ") + "\n"
        let f = result.follows
        text += String(
            format:
                "\nfollows the music: r %.3f at %+.0f ms; onsets moved %.2f, motion peaks on an onset %.2f\n",
            f.peak, f.lag * 1000, f.onsetsMoved, f.movesOnset)
        if let null = result.null {
            text += String(
                format:
                    "the null (another track's onsets): r %.3f at %+.0f ms; onsets moved %.2f, peaks on an onset %.2f\n",
                null.peak, null.lag * 1000, null.onsetsMoved, null.movesOnset)
        }
        if !result.hits.isEmpty {
            text += "\nthe picture's answer to each drum hit (null: as many random times):\n"
            text += HitResponse.text(result.hits)
        }
        return text
    }
}
