import Foundation
import Testing

@testable import Analysis
@testable import VisualizerCorpus

/// The trackers over the corpus (ADR 0261), opt-in by `VISUALIZER_TRACKERS`, its value the
/// ids, comma-separated, or `all`: each track read once through the trackers' offline run
/// and its beat grid from its map, the figures per track in
/// `.build/visualizer-corpus/trackers.txt` and each track's per-second readings in
/// `trackers/<id>.txt`; `VISUALIZER_TRACKERS_SECONDS` limits each to its first seconds.
/// Published accuracy on dance music doesn't exist, so these are ours.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_TRACKERS"] != nil))
struct TrackerCorpusTests {
    @Test func measureTheTrackers() throws {
        let asked = try #require(ProcessInfo.processInfo.environment["VISUALIZER_TRACKERS"])
        let manifest = try CorpusManifest.load()
        let tracks = try manifest.tracks(
            asked == "all" ? nil : asked.split(separator: ",").map(String.init))
        let folder = CorpusPaths.results.appendingPathComponent("trackers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // `VISUALIZER_TRACKERS_SECONDS` reads only each track's first seconds.
        let limit = ProcessInfo.processInfo.environment["VISUALIZER_TRACKERS_SECONDS"].flatMap(
            Double.init)
        var lines = [TrackerFigures.header]
        for track in tracks {
            let url = try CorpusManifest.file(of: track, in: CorpusPaths.folder)
            let started = Date()
            let source = try TrackFeatures(url: url)
            var run: TrackerRun?
            // The analyzer is the test's own, so each hop's level is kept beside the trackers'.
            let analyzer = LiveAnalyzer()
            var levels: [Float] = []
            var hop = [Float](repeating: 0, count: LiveAnalyzer.hopSamples)
            var fill = 0
            try source.readMono { mono, rateHz in
                if run == nil { run = TrackerRun(rateHz: rateHz) }
                for sample in mono {
                    if let limit, Double(levels.count * hop.count) / rateHz >= limit { return }
                    hop[fill] = sample
                    fill += 1
                    guard fill == hop.count else { continue }
                    fill = 0
                    hop.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rateHz) }
                    run!.record(analyzer.features)
                    levels.append(analyzer.features.level)
                }
            }
            let beats = try mapFile(at: url).beats
            let hops = try #require(run).finish(beats: beats)
            let seconds = Date().timeIntervalSince(started)
            let figures = TrackerFigures(id: track.id, hops: hops, beats: beats, levels: levels)
            lines.append(
                figures.line
                    + String(format: "  (%.0f s for %.0f s)", seconds, source.durationSeconds))
            try figures.timeline.write(
                to: folder.appendingPathComponent(track.id + ".txt"), atomically: true,
                encoding: .utf8)
            print(lines.last!)
        }
        try (lines.joined(separator: "\n") + "\n").write(
            to: CorpusPaths.results.appendingPathComponent("trackers.txt"), atomically: true,
            encoding: .utf8)
    }
}

/// A track's tracker figures, as the corpus run reports them.
struct TrackerFigures {
    static let header =
        "track                       mel%  key p10/50/p90 | riff% fig chg(%)  | sweep% runs"
        + " | bpm   kick hat snare /bar  snare on-beat/and  4otf% cycle"
        + " | lead: riff% sweep@cap% max  4otfC max surges"
    var id: String
    var hops: [TrackerHop]
    var beats: BeatGrid?
    /// Each hop's level, the live analysis's loudness on its 0-to-1 dB scale; none to leave
    /// the timeline's column at 0.
    var levels: [Float] = []

    /// The rate the hops were heard at, from their spacing; nan with fewer than two.
    var rateHz: Double {
        hops.count > 1
            ? Double(LiveAnalyzer.hopSamples) / (hops[1].seconds - hops[0].seconds) : .nan
    }

    /// A reading this confident counts.
    static let clear: Float = 0.5
    /// A drum hit this confident counts: the snare's whole is 0.5.
    static let hit: Float = 0.25

    static func share(_ count: Int, of total: Int) -> Double {
        total == 0 ? 0 : 100 * Double(count) / Double(total)
    }

    /// The most common of `values`, 0 for none.
    static func mode(_ values: [Float]) -> Float {
        Dictionary(grouping: values, by: { $0 }).max { $0.value.count < $1.value.count }?.key ?? 0
    }

    var line: String {
        let confident = hops.filter { $0.melody.confidence >= Self.clear }.map(\.melody.key)
            .sorted()
        func at(_ p: Double) -> Float {
            confident.isEmpty ? 0 : confident[Int(p * Double(confident.count - 1))]
        }
        let riffs = hops.filter { $0.riff.figureConfidence >= Self.clear }
        let changes = hops.filter { $0.riff.changeConfidence >= Self.clear }
        let sweeps = hops.map { $0.sweep.confidence >= Self.clear * SweepReading.trust }
        // Runs of a confident sweep a second or longer.
        var runs = 0
        var run = 0
        let second = Int(1 / (hops.count > 1 ? hops[1].seconds - hops[0].seconds : 1))
        for sweeping in sweeps + [false] {
            if sweeping {
                run += 1
            } else {
                if run >= second { runs += 1 }
                run = 0
            }
        }
        var text = id.padding(toLength: 27, withPad: " ", startingAt: 0)
        text += String(
            format: " %4.1f %4.1f/%4.1f/%4.1f | %4.1f %3.0f %3.0f(%4.1f) | %5.1f %4d",
            Self.share(confident.count, of: hops.count), at(0.1), at(0.5), at(0.9),
            Self.share(riffs.count, of: hops.count), Self.mode(riffs.map(\.riff.figureBeats)),
            Self.mode(changes.map(\.riff.changeBeats)), Self.share(changes.count, of: hops.count),
            Self.share(sweeps.filter { $0 }.count, of: hops.count), runs)
        return text + " | " + drums + " | " + leads
    }

    /// What the lead voice's riff, sweep and surge rows would read (ADR 0271): the share of
    /// hops the riff is at `TrackerRun.leading`, the share the sweep sits at its cap
    /// (`SweepReading.trust`) and its highest, the four on the floor's highest confidence,
    /// and how many surges came, each of which needs the riff to have led a second before.
    var leads: String {
        let riff = hops.filter { $0.riff.figureConfidence >= TrackerRun.leading }.count
        let capped = hops.filter { $0.sweep.confidence >= SweepReading.trust - 1e-4 }.count
        let sweep = hops.map(\.sweep.confidence).max() ?? 0
        let four = hops.map(\.pattern.fourOnTheFloorConfidence).max() ?? 0
        return String(
            format: "%5.1f %5.1f %4.2f %4.2f %3d", Self.share(riff, of: hops.count),
            Self.share(capped, of: hops.count), sweep, four, hops.filter(\.surge).count)
    }

    /// Hits a bar of four of the grid's beats, where the snares land in the beat, and how
    /// much is four on the floor.
    var drums: String {
        guard let beats, beats.count > 8 else { return "no grid" }
        let bars = Double(beats.count) / 4
        let kicks = hops.filter { $0.drums.kickConfidence >= Self.hit }.count
        let hats = hops.filter { $0.drums.hatConfidence >= Self.hit }.count
        let snares = hops.filter { $0.drums.snareConfidence >= Self.hit }
        // The snare's place in the grid's beat, read where it struck: `ringHops` before it is
        // reported, less the drums' lag.
        let lag =
            Double(LiveAnalyzer.points / 4 + DrumTracker.ringHops * LiveAnalyzer.hopSamples)
            / rateHz
        let phases = snares.map { hop -> Double in
            let beat = (hop.seconds - lag - beats.firstSeconds) / beats.beatSeconds
            return beat - beat.rounded(.down)
        }
        let onBeat = phases.filter { $0 < 0.125 || $0 > 0.875 }.count
        let onAnd = phases.filter { abs($0 - 0.5) < 0.125 }.count
        let four = hops.filter(\.pattern.fourOnTheFloor).count
        let cycles = hops.filter { $0.pattern.confidence >= Self.clear }.map {
            Float($0.pattern.cycleBeats)
        }
        return String(
            format: "%5.1f %4.1f %4.1f %4.1f        %3.0f%%/%3.0f%%  %5.1f %3.0f",
            beats.bpm, Double(kicks) / bars, Double(hats) / bars, Double(snares.count) / bars,
            Self.share(onBeat, of: phases.count), Self.share(onAnd, of: phases.count),
            Self.share(four, of: hops.count), Self.mode(cycles))
    }

    /// Where in the grid's beat the kicks and the snares struck, in eighths of a beat, each a
    /// share of its hits: a grid on the wrong phase moves both, a late snare only its own.
    var phases: String {
        guard let beats, beats.count > 8 else { return "no grid\n" }
        let kickLag = Double(LiveAnalyzer.points / 4) / rateHz
        let snareLag = kickLag + Double(DrumTracker.ringHops * LiveAnalyzer.hopSamples) / rateHz
        func histogram(_ confidence: KeyPath<DrumReading, Float>, lag: Double) -> String {
            var counts = [Int](repeating: 0, count: 8)
            for hop in hops where hop.drums[keyPath: confidence] >= Self.hit {
                let beat = (hop.seconds - lag - beats.firstSeconds) / beats.beatSeconds
                counts[min(Int((beat - beat.rounded(.down)) * 8), 7)] += 1
            }
            let total = counts.reduce(0, +)
            return counts.map { String(format: "%3.0f", Self.share($0, of: total)) }
                .joined(separator: " ")
        }
        return "kick phases %:  " + histogram(\.kickConfidence, lag: kickLag) + "\n"
            + "snare phases %: " + histogram(\.snareConfidence, lag: snareLag) + "\n"
    }

    /// Each second: the share of its hops with a confident melody and their median key; the
    /// riff's figure and change; the sweep's peak confidence, its resonance's median in Hz and
    /// its widest extent in octaves; the drums' hits; the level's mean on the analysis's 0-to-1
    /// dB scale; and whether a surge came (`!`) or four on the floor held (`4`).
    var timeline: String {
        var lines = ["second  mel  key   fig chg  sweep  resHz  ext  kick hat snare  level 4otf"]
        var second = 0
        var index = 0
        while index < hops.count {
            var keys: [Float] = []
            var resonances: [Float] = []
            var count = 0
            var last = hops[index]
            var (sweep, extent, level): (Float, Float, Float) = (0, 0, 0)
            var (kicks, hats, snares) = (0, 0, 0)
            var (four, surge) = (false, false)
            while index < hops.count, hops[index].seconds < Double(second + 1) {
                let hop = hops[index]
                if hop.melody.confidence >= Self.clear { keys.append(hop.melody.key) }
                sweep = max(sweep, hop.sweep.confidence)
                extent = max(extent, hop.sweep.extentOctaves)
                if hop.sweep.resonanceHz > 0 { resonances.append(hop.sweep.resonanceHz) }
                level += index < levels.count ? levels[index] : 0
                if hop.drums.kickConfidence >= Self.hit { kicks += 1 }
                if hop.drums.hatConfidence >= Self.hit { hats += 1 }
                if hop.drums.snareConfidence >= Self.hit { snares += 1 }
                four = four || hop.pattern.fourOnTheFloor
                surge = surge || hop.surge
                last = hop
                count += 1
                index += 1
            }
            keys.sort()
            resonances.sort()
            lines.append(
                String(
                    format: "%5d  %4.2f %5.1f  %3.0f %3.0f  %4.2f  %5.0f %4.2f   %3d %3d %3d"
                        + "   %4.2f  %@", second,
                    Double(keys.count) / Double(max(count, 1)),
                    keys.isEmpty ? 0 : keys[keys.count / 2],
                    last.riff.figureConfidence >= Self.clear ? last.riff.figureBeats : 0,
                    last.riff.changeConfidence >= Self.clear ? last.riff.changeBeats : 0, sweep,
                    resonances.isEmpty ? 0 : resonances[resonances.count / 2], extent,
                    kicks, hats, snares, level / Float(max(count, 1)),
                    surge ? "!" : four ? "4" : "."))
            second += 1
        }
        return phases + lines.joined(separator: "\n") + "\n"
    }
}
