import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The corpus renders (ADR 0273), opt-in by `VISUALIZER_CORPUS_RENDER`, through
/// `./scripts/visualizer-corpus`, one track after another on the GPU:
/// - `sheets`: each track's contact sheet, full and critics' stills, and strips, at the looks
///   its own director starts and the other moments its timeline flags, in `<id>/sheets/`; the
///   sheets' figures against the baseline in `picture-sheets.txt`.
/// - `full`: each track's whole length at 2 million, in `<id>/full/`: the flashes and their
///   causes, the motion curve, the summary; the picture's figures in `picture-full.txt`.
/// - `clips`: the clips `VISUALIZER_CORPUS_CLIPS` lists (`CorpusClips.parse`), SDR and HDR,
///   into `VISUALIZER_CORPUS_CLIP_FOLDER` (default `clips/` in the results).
/// - `baseline`: the depth `VISUALIZER_CORPUS_DEPTH` names (`sheets`, the default, or `full`)
///   twice and with a second seed; records its figures and noise floor in the baseline, and for
///   the sheets, the judge's controls (`CorpusControls`).
/// - `controls`: the judge's controls again from the last sheets baseline's stills.
/// - `prevalence`: the ball's prevalence over each track (`CorpusPrevalence`), the tables in
///   `prevalence.md`.
/// - `snapshot`: each of the owner's snapshots `VISUALIZER_CORPUS_SNAPSHOTS` names, a folder a
///   line, as the owner saw it (`SnapshotRender`), in `snapshots/<folder name>/`, the figures
///   of all of them in `snapshots/snapshots.tsv`; `VISUALIZER_CORPUS_PARTICLES` another count
///   than the snapshot's or this Mac's tier; `VISUALIZER_CORPUS_POSE` `free` leaves the camera
///   to the director instead of holding it at the snapshot's pose (ADR 0408). To find what
///   makes the owner's flock differ from the render's (ADR 0410): `VISUALIZER_CORPUS_FORCE`
///   directed values to hold at the snapshot's, comma-separated (`SnapshotForce`), over the
///   `VISUALIZER_CORPUS_FORCE_SECONDS` before the still (10); `VISUALIZER_CORPUS_LEAD`, a
///   track id and seconds, a track run before the snapshot's; `VISUALIZER_CORPUS_FPS`, the
///   frames a second the flock steps at (120); `VISUALIZER_CORPUS_HEADROOM`, the screen's
///   headroom the frame is drawn at; `VISUALIZER_CORPUS_PAUSE`, the second the song pauses
///   at and for how long, the flock stepping on silence, as while a note is written;
///   `VISUALIZER_CORPUS_THINNING`, the density field's thinning (`FeatureScale`);
///   `VISUALIZER_CORPUS_BURST`, a second into the track a whole burst is fired at;
///   `VISUALIZER_CORPUS_SET`, `name=value` pairs of directed values (`SnapshotForce`'s names)
///   set from `VISUALIZER_CORPUS_SET_AT` seconds into the run (0) to the still, and
///   `VISUALIZER_CORPUS_AT`, another second of the track to draw the still at;
///   `VISUALIZER_SWIMMERS`, a swimmers draw the director is held to, its share, drums' scale,
///   shoot-off chance, size and share of places, comma-separated, and
///   `VISUALIZER_SWIMMERS_SHOOT_AT`, a second into the track a whole shoot-off starts at
///   (ADR 0433);
///   `VISUALIZER_CORPUS_TUNE`, `name=value` pairs split by commas, sets those settings over
///   each snapshot's own, so a before and after of a lever render the same moments; over the
///   panel's for a `full` or `sheets` run too.
///
/// The results go under `.build/visualizer-corpus/`, or `VISUALIZER_CORPUS_OUT`.
/// `VISUALIZER_CORPUS_TRACKS` names ids, comma-separated; `VISUALIZER_CORPUS_FOLDER` another
/// corpus folder; `VISUALIZER_CORPUS_SEED=second` the second seed; `VISUALIZER_CORPUS_SECONDS`
/// cuts a full run short, `VISUALIZER_CORPUS_FROM` draws it only from that second on, and
/// `VISUALIZER_CORPUS_PARTICLES` sets its count; `VISUALIZER_CORPUS_MOMENTS` a results folder whose sheets' moments
/// to draw instead of a fresh timeline's, so a before and after show the same moments
/// (`VISUALIZER_CORPUS_LOOKS=own` keeps only its bursts, stretches and windows);
/// `VISUALIZER_CORPUS_LANE` a render lane's folder (`RenderLane`) to read the tracks from
/// instead of the corpus, on a Mac without the music.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CORPUS_RENDER"] != nil),
    .largeStack)
struct CorpusRenderTests {
    static let environment = ProcessInfo.processInfo.environment
    static var folder: URL {
        environment["VISUALIZER_CORPUS_FOLDER"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? CorpusPaths.folder
    }
    static var results: URL {
        environment["VISUALIZER_CORPUS_OUT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? CorpusPaths.results
    }

    /// `track` from the render lane, or else from the corpus.
    static func load(_ track: CorpusManifest.Track, hash: String, secondSeed: Bool = false) throws
        -> CorpusRun.Loaded
    {
        guard let lane = environment["VISUALIZER_CORPUS_LANE"], !lane.isEmpty else {
            return try CorpusRun.load(track, folder: folder, hash: hash, secondSeed: secondSeed)
        }
        let url =
            lane.hasPrefix("/")
            ? URL(fileURLWithPath: lane, isDirectory: true)
            : CorpusPaths.repository.appendingPathComponent(lane, isDirectory: true)
        return try RenderLane.load(track, lane: url, hash: hash, secondSeed: secondSeed)
    }

    /// `loaded` with what the app's mapper adds to a map (`SongMapper`), by this Mac's readers: the
    /// voice, drums and bass, the names and the beats. The cached map has none of them, so a
    /// director that plays it never hears anyone sing.
    static func asPlayed(_ loaded: CorpusRun.Loaded) async throws -> CorpusRun.Loaded {
        var loaded = loaded
        let map = loaded.cache.map
        let reading = try await LayerReaders.system.read(loaded.file)
        loaded.cache.map.layers = try reading.layers(durationSeconds: map.durationSeconds)
        loaded.cache.map.sounds = try reading.names(durationSeconds: map.durationSeconds)
        loaded.cache.map.beatSpans = BeatSpans.preferring(
            try reading.beatSpans(on: map), over: map.beatSpans)
        return loaded
    }

    @Test func renderTheCorpus() async throws {
        let mode = try #require(Self.environment["VISUALIZER_CORPUS_RENDER"])
        let manifest = try CorpusManifest.load()
        let tracks = try manifest.tracks(
            Self.environment["VISUALIZER_CORPUS_TRACKS"].flatMap {
                $0.isEmpty ? nil : $0.split(separator: ",").map(String.init)
            })
        try FileManager.default.createDirectory(at: Self.results, withIntermediateDirectories: true)
        let second = Self.environment["VISUALIZER_CORPUS_SEED"] == "second"
        switch mode {
        case "sheets":
            try report(sheets(tracks, secondSeed: second), depth: "sheets", manifest: manifest)
        case "full":
            try report(
                full(tracks, manifest, secondSeed: second), depth: "full", manifest: manifest)
        case "clips":
            // The HDR clips draw the accents from their first frame.
            try await FlockPipelines.accentsBuilt()
            try await clips(manifest)
        case "prevalence": try prevalence(tracks)
        case "snapshot": try await snapshots(manifest)
        case "baseline": try baseline(tracks, manifest)
        case "controls":
            let pairs = try CorpusControls.write(results: Self.results, ids: tracks.map(\.id))
            print("visualizer corpus: \(pairs) control pairs")
        default:
            let modes = "sheets, full, clips, baseline, controls, prevalence or snapshot"
            Issue.record("VISUALIZER_CORPUS_RENDER is \(modes), not \(mode)")
        }
    }

    /// The ball's prevalence over each track (`CorpusPrevalence`), each track's samples in
    /// `<id>/prevalence/` and the tables over all of them in `prevalence.md`.
    func prevalence(_ tracks: [CorpusManifest.Track]) throws {
        let hash = try FeatureCache.sourceHash()
        var all = BallTally()
        var times = ""
        for track in tracks {
            let loaded = try Self.load(track, hash: hash)
            let out = Self.results.appendingPathComponent(
                "\(track.id)/prevalence", isDirectory: true)
            let (tally, seconds) = try CorpusPrevalence.run(loaded, folder: out)
            all.add(tally)
            let line = String(
                format: "%@: %d samples, %.1f%% balls, in %.1f s", track.id, tally.samples.count,
                100 * Double(tally.total.balls) / Double(max(tally.total.samples, 1)), seconds)
            print("visualizer corpus prevalence " + line)
            times += "- " + line + "\n"
        }
        let text =
            "# The ball's prevalence\n\nCommit \(Self.environment["VISUALIZER_CORPUS_COMMIT"] ?? "?"), "
            + "\(CorpusPrevalence.particles) particles, a frame every "
            + "\(CorpusPrevalence.secondsApart) s at \(CorpusPrevalence.width) by "
            + "\(CorpusPrevalence.height).\n\n"
            + all.markdown(secondsApart: CorpusPrevalence.secondsApart) + "\n" + times
        try text.write(
            to: Self.results.appendingPathComponent("prevalence.md", isDirectory: false),
            atomically: true, encoding: .utf8)
        print(text)
    }

    /// The snapshots `VISUALIZER_CORPUS_SNAPSHOTS` names, each rendered as the owner saw it; a
    /// snapshot of a track the corpus doesn't hold is skipped with a line saying so.
    func snapshots(_ manifest: CorpusManifest) async throws {
        let folders = try #require(
            Self.environment["VISUALIZER_CORPUS_SNAPSHOTS"],
            "VISUALIZER_CORPUS_SNAPSHOTS names folders"
        ).split(separator: "\n").map { URL(fileURLWithPath: String($0), isDirectory: true) }
        let hash = try FeatureCache.sourceHash()
        let tier = FlockRenderer.particleCount(for: try FlockRenderer.systemDevice())
        let given = Self.environment["VISUALIZER_CORPUS_PARTICLES"].flatMap(Int.init)
        let posed: Bool
        switch Self.environment["VISUALIZER_CORPUS_POSE"] {
        case nil, "", "pinned": posed = true
        case "free": posed = false
        case let other?:
            Issue.record("VISUALIZER_CORPUS_POSE is pinned or free, not \(other)")
            return
        }
        var held = SnapshotRender.Held()
        let environment = Self.environment
        held.force = (environment["VISUALIZER_CORPUS_FORCE"] ?? "").split(separator: ",").map(
            String.init)
        held.forceSeconds =
            environment["VISUALIZER_CORPUS_FORCE_SECONDS"].flatMap(Double.init)
            ?? held.forceSeconds
        held.framesPerSecond =
            environment["VISUALIZER_CORPUS_FPS"].flatMap(Double.init)
            ?? held.framesPerSecond
        held.headroom = environment["VISUALIZER_CORPUS_HEADROOM"].flatMap(Float.init)
        held.splatThinning = environment["VISUALIZER_CORPUS_THINNING"].flatMap(Int.init)
        held.burstAt = environment["VISUALIZER_CORPUS_BURST"].flatMap(Double.init)
        if let pause = environment["VISUALIZER_CORPUS_PAUSE"], !pause.isEmpty {
            let parts = pause.split(separator: " ").compactMap { Double($0) }
            try #require(parts.count == 2, "VISUALIZER_CORPUS_PAUSE is a second and seconds")
            (held.pauseAt, held.pauseSeconds) = (parts[0], parts[1])
        }
        if let set = environment["VISUALIZER_CORPUS_SET"], !set.isEmpty {
            held.set = try set.split(separator: ",").map { pair in
                let parts = pair.split(separator: "=")
                let value = try #require(
                    parts.count == 2 ? Float(parts[1]) : nil,
                    "VISUALIZER_CORPUS_SET is name=value pairs")
                return (String(parts[0]), value)
            }
            held.setAt = environment["VISUALIZER_CORPUS_SET_AT"].flatMap(Double.init) ?? 0
        }
        if let swim = environment["VISUALIZER_SWIMMERS"], !swim.isEmpty {
            let values = swim.split(separator: ",").compactMap { Float($0) }
            try #require(
                values.count == 5, "VISUALIZER_SWIMMERS is share,drums,chance,size,shot share")
            held.swimmers = Swimmers.Draw(
                share: values[0], drums: values[1], shootChance: values[2], shootSize: values[3],
                shootShare: values[4])
            held.shootAt = environment["VISUALIZER_SWIMMERS_SHOOT_AT"].flatMap(Double.init)
        }
        if let lead = environment["VISUALIZER_CORPUS_LEAD"], !lead.isEmpty {
            let parts = lead.split(separator: " ").map(String.init)
            let seconds = try #require(
                parts.count == 2 ? Double(parts[1]) : nil,
                "VISUALIZER_CORPUS_LEAD is a track id and seconds")
            held.lead = try Self.load(try manifest.tracks([parts[0]])[0], hash: hash)
            held.leadSeconds = seconds
        }
        let out = Self.results.appendingPathComponent("snapshots", isDirectory: true)
        var table = SnapshotRender.header + "\n"
        for folder in folders {
            guard
                var moment = try SnapshotMoment.read(folder, manifest: manifest)?.tuned(
                    Self.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
            else {
                print(
                    "visualizer corpus snapshot \(folder.lastPathComponent): skipped, its track "
                        + "isn't in the corpus")
                continue
            }
            if let at = environment["VISUALIZER_CORPUS_AT"].flatMap(Double.init) {
                moment.seconds = at
            }
            let track = try manifest.tracks([moment.trackID])[0]
            let loaded = try await Self.asPlayed(Self.load(track, hash: hash))
            let result = try SnapshotRender.run(
                moment, loaded: loaded, particles: moment.particles(given: given, tier: tier),
                posed: posed, held: held,
                title: "\(track.id): \(loaded.identity.description)",
                folder: out.appendingPathComponent(folder.lastPathComponent, isDirectory: true))
            let line = SnapshotRender.line(moment, result)
            print("visualizer corpus snapshot " + line)
            table += line + "\n"
        }
        try table.write(
            to: out.appendingPathComponent("snapshots.tsv", isDirectory: false), atomically: true,
            encoding: .utf8)
        print(table)
    }

    /// One track's rendered figures and what it cost.
    struct Rendered {
        var id: String
        var row: Scorecard.Row
        var descriptors: PictureDescriptors?
        var seconds: Double
        var renderSeconds: Double
    }

    func sheets(
        _ tracks: [CorpusManifest.Track], secondSeed: Bool = false, results: URL = Self.results
    ) throws -> [Rendered] {
        let hash = try FeatureCache.sourceHash()
        let tuning = try SnapshotMoment.tuned(
            TuningValues(), Self.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
        return try tracks.map { track in
            let loaded = try Self.load(track, hash: hash, secondSeed: secondSeed)
            let out = results.appendingPathComponent("\(track.id)/sheets", isDirectory: true)
            let (moments, looks) = try moments(track, loaded: loaded)
            let result = try CorpusSheets.run(
                loaded, moments: moments, looks: looks,
                title: "\(track.id): \(loaded.identity.description)", folder: out,
                tuning: tuning)
            try FlaggedMoments.text(result.moments).write(
                to: out.appendingPathComponent("moments.tsv", isDirectory: false),
                atomically: true, encoding: .utf8)
            print(
                String(
                    format: "visualizer corpus sheets %@: %d stills, %.0f s of track in %.1f s",
                    track.id, result.stills, result.seconds, result.renderSeconds))
            return Rendered(
                id: track.id, row: result.row, descriptors: result.descriptors,
                seconds: result.seconds, renderSeconds: result.renderSeconds)
        }
    }

    /// The moments to draw: those of the results folder `VISUALIZER_CORPUS_MOMENTS` names, as
    /// they are (or with `VISUALIZER_CORPUS_LOOKS=own` only their bursts, stretches and windows),
    /// or a fresh timeline's of the track with the loaded seed; the looks and shapes not given
    /// are the render's own director's.
    func moments(_ track: CorpusManifest.Track, loaded: CorpusRun.Loaded) throws -> (
        [FlaggedMoment], CorpusSheets.Looks
    ) {
        if let from = Self.environment["VISUALIZER_CORPUS_MOMENTS"] {
            let url = URL(fileURLWithPath: from, isDirectory: true)
                .appendingPathComponent("\(track.id)/sheets/moments.tsv", isDirectory: false)
            return (
                try FlaggedMoments.parse(String(contentsOf: url, encoding: .utf8)),
                Self.environment["VISUALIZER_CORPUS_LOOKS"] == "own" ? .own : .given
            )
        }
        let cache = loaded.cache
        let timeline = DirectorTimeline.run(
            track: loaded.identity, seed: loaded.seed, map: cache.map,
            framesPerSecond: cache.framesPerSecond, windows: track.windows
        ) { frame in frame <= cache.features.count ? cache.features[frame - 1] : nil }
        return (timeline.moments, .own)
    }

    func full(
        _ tracks: [CorpusManifest.Track], _ manifest: CorpusManifest, secondSeed: Bool = false,
        results: URL = Self.results
    ) throws -> [Rendered] {
        let hash = try FeatureCache.sourceHash()
        let last = Self.environment["VISUALIZER_CORPUS_SECONDS"].flatMap(Double.init).map {
            Int($0 * CorpusFull.framesPerSecond)
        }
        let from = Self.environment["VISUALIZER_CORPUS_FROM"].flatMap(Double.init).map {
            Int($0 * CorpusFull.framesPerSecond)
        }
        let particles =
            Self.environment["VISUALIZER_CORPUS_PARTICLES"].flatMap(Int.init)
            ?? CorpusFull.particles
        let tuning = try SnapshotMoment.tuned(
            TuningValues(), Self.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
        return try tracks.map { track in
            let loaded = try Self.load(track, hash: hash, secondSeed: secondSeed)
            // The null: the next track in the manifest's onsets.
            let index = manifest.tracks.firstIndex(of: track)!
            let other = manifest.tracks[(index + 1) % manifest.tracks.count]
            let null = try Self.load(other, hash: hash).cache
            let out = results.appendingPathComponent("\(track.id)/full", isDirectory: true)
            let result = try CorpusFull.run(
                loaded, null: null, folder: out, particles: particles, last: last, from: from ?? 0,
                tuning: tuning)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(result.picture.row).write(
                to: out.appendingPathComponent("scorecard.json", isDirectory: false),
                options: .atomic)
            print(
                String(
                    format: "visualizer corpus full %@: %.0f s of track in %.1f s",
                    track.id, result.seconds, result.renderSeconds))
            return Rendered(
                id: track.id, row: result.picture.row, descriptors: result.picture.descriptors,
                seconds: result.seconds, renderSeconds: result.renderSeconds)
        }
    }

    func clips(_ manifest: CorpusManifest) async throws {
        let list = try #require(
            Self.environment["VISUALIZER_CORPUS_CLIPS"], "VISUALIZER_CORPUS_CLIPS names a clip list"
        )
        let requests = try CorpusClips.parse(
            String(contentsOf: URL(fileURLWithPath: list, isDirectory: false), encoding: .utf8))
        let out =
            Self.environment["VISUALIZER_CORPUS_CLIP_FOLDER"].flatMap {
                $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true)
            } ?? Self.results.appendingPathComponent("clips", isDirectory: true)
        let hash = try FeatureCache.sourceHash()
        let ids = requests.map(\.id).reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }
        for track in try manifest.tracks(ids) {
            let started = Date()
            let loaded = try await Self.asPlayed(
                CorpusRun.load(track, folder: Self.folder, hash: hash))
            let mine = requests.filter { $0.id == track.id }
            try CorpusClips.run(loaded, requests: mine, folder: out)
            print(
                String(
                    format: "visualizer corpus clips %@: %d clips in %.1f s", track.id, mine.count,
                    Date().timeIntervalSince(started)))
        }
        try
            (requests.map {
                "\($0.name)-sdr.mov, \($0.name)-hdr.mov: \($0.id) at "
                    + ContactSheet.clock($0.start) + ", \(Int($0.seconds)) s. \($0.note)"
            }
            .joined(separator: "\n") + "\n").write(
                to: out.appendingPathComponent("index.txt", isDirectory: false), atomically: true,
                encoding: .utf8)
    }

    /// The depth twice and with a second seed, its figures and noise floor recorded.
    func baseline(_ tracks: [CorpusManifest.Track], _ manifest: CorpusManifest) throws {
        let depth = Self.environment["VISUALIZER_CORPUS_DEPTH"] ?? "sheets"
        let scratch = Self.results.appendingPathComponent("noise-\(depth)", isDirectory: true)
        func render(_ second: Bool, _ into: URL) throws -> [Rendered] {
            depth == "full"
                ? try full(tracks, manifest, secondSeed: second, results: into)
                : try sheets(tracks, secondSeed: second, results: into)
        }
        let first = try render(false, Self.results)
        let again = try render(false, scratch.appendingPathComponent("again", isDirectory: true))
        let seeded = try render(true, scratch.appendingPathComponent("seed", isDirectory: true))
        let prefix = depth == "full" ? "" : Scorecard.sheetsPrefix
        let names = Set(
            Scorecard.picture.filter { $0.prefix == prefix && $0.gap == nil }.map(\.name))
        var stored =
            try ScorecardBaseline.load()
            ?? ScorecardBaseline(recorded: "", commit: "", tracks: [:])
        stored.recorded = ISO8601DateFormatter.string(
            from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        stored.commit = Self.environment["VISUALIZER_CORPUS_COMMIT"] ?? "unknown"
        for (index, result) in first.enumerated() {
            stored.record(
                result.id, figures: result.row,
                rerun: ScorecardBaseline.spread(result.row, again[index].row),
                seeds: ScorecardBaseline.spread(result.row, seeded[index].row), replacing: names)
        }
        try stored.write()
        var text = "figure                          rerun max   seeds max   seeds median\n"
        for name in names.sorted() {
            let reruns = first.compactMap { stored.tracks[$0.id]?.rerun[name] }
            let seeds = first.compactMap { stored.tracks[$0.id]?.seeds[name] }.sorted()
            text += String(
                format: "%@ %9.4f   %9.4f   %9.4f\n",
                name.padding(toLength: 31, withPad: " ", startingAt: 0), reruns.max() ?? 0,
                seeds.last ?? 0, seeds.isEmpty ? 0 : seeds[seeds.count / 2])
        }
        try text.write(
            to: Self.results.appendingPathComponent("noise-floor-\(depth).txt", isDirectory: false),
            atomically: true, encoding: .utf8)
        print(text)
        try report(first, depth: depth, manifest: manifest, baseline: stored)
        if depth != "full" {
            _ = try CorpusControls.write(results: Self.results, ids: first.map(\.id))
        }
    }

    /// The picture's figures of each track, what left its band or moved, the least distance
    /// between two tracks, and the times, in `picture-<depth>.txt`.
    func report(
        _ rendered: [Rendered], depth: String, manifest: CorpusManifest,
        baseline: ScorecardBaseline? = nil
    ) throws {
        let prefix = depth == "full" ? "" : Scorecard.sheetsPrefix
        let definitions = Scorecard.picture.filter { $0.prefix == prefix }
        var rows = Dictionary(uniqueKeysWithValues: rendered.map { ($0.id, $0.row) })
        let nearest = Scorecard.nearest(
            Dictionary(
                uniqueKeysWithValues: rendered.compactMap { r in r.descriptors.map { (r.id, $0) } }),
            prefix: prefix)
        for (id, row) in nearest.rows { rows[id]?.merge(row) { $1 } }
        let characters = Dictionary(
            uniqueKeysWithValues: manifest.tracks.map { ($0.id, $0.character) })
        let stored = try baseline ?? ScorecardBaseline.load()
        let findings = ScorecardReport.findings(
            rows, characters: characters, definitions: definitions, baseline: stored)
        var text = ""
        for result in rendered {
            text += result.id + "\n"
            for definition in definitions where definition.gap == nil {
                guard let value = rows[result.id]?[definition.name] else { continue }
                text += String(format: "  %@ %.4f\n", definition.name, value)
            }
        }
        if let least = nearest.least {
            text += String(
                format: "\nleast distance between two tracks: %.3f, %@ and %@ (of %d tracks)\n",
                least.2, least.0, least.1, rendered.count)
        }
        text += "\n" + ScorecardReport.text(findings)
        text += "\ntrack                  length    render\n"
        for result in rendered {
            text += String(
                format: "%@ %7.1f s %8.1f s\n",
                result.id.padding(toLength: 22, withPad: " ", startingAt: 0), result.seconds,
                result.renderSeconds)
        }
        try text.write(
            to: Self.results.appendingPathComponent("picture-\(depth).txt", isDirectory: false),
            atomically: true, encoding: .utf8)
        print(text)
    }
}
