import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Fixtures
@testable import Visualizer
@testable import VisualizerCorpus

/// Whether the picture answers the drums (plan item 10, slice 0), opt-in:
/// `VISUALIZER_HIT_STILLS=<folder> ./scripts/test --filter HitStills`. Measures only; it changes
/// no lever's default.
/// - With no track named: a generated kick, snare and hat track at known times, through the
///   renderer as a corpus run draws a track, at 300k particles and 1920 by 1080, once with
///   every beat lever at its default, once with all of them off, and once for each lever alone;
///   each run's per-hit figure (`HitResponse`), in the measure's window and a wider one, in
///   `ablation.txt`, the mean m around a hit in `<kind>-average.tsv`, and a strip of 12
///   consecutive frames around a hit, the levers on, on with the hit's own answer at 0 (Snare
///   Twist, or Hat Sparkle for a hat, or `VISUALIZER_HIT_LEVER`) and off, in `strip.png` and
///   `strip/`; then the own read of each kind (ADR 0328).
/// - With `VISUALIZER_HIT_TRACK=<id>`: the same strip around the first hit the trackers hear
///   at or after `VISUALIZER_HIT_AT` seconds (default 30), the levers on, on with the kick's
///   pushes at 0 (ADR 0292) or for a snare or a hat its answer at 0, and off, in
///   `<id>-<kind>-strip.png` and `<id>-strip/`; with `VISUALIZER_HIT_SECONDS=<n>`, the first n
///   seconds drawn whole and the table of the trackers' hits in `<id>-table.txt`.
/// - With `VISUALIZER_HIT_SPAN=<id>`: 12 frames spread evenly from `VISUALIZER_HIT_AT` to
///   `VISUALIZER_HIT_TO` seconds, or with neither over the strongest build's rise (ADR 0325)
///   and a second past its peak, or for Pulse Breath two beats of a full breath (ADR 0327), and
///   the times in `VISUALIZER_HIT_EXTRA`, every lever at its default and then with the
///   `VISUALIZER_HIT_LEVER` value at 0, in `<id>-span.png`, `<id>-span/` and `<id>-span.txt`;
///   for Pulse Breath or Build Release with `VISUALIZER_HIT_AT`, every frame drawn and its own
///   read (ADR 0328), of the span's whole breaths or of the track's releases.
/// `VISUALIZER_HIT_KIND` (kick, snare or hat) sets the hit the strips are around,
/// `VISUALIZER_HIT_PARTICLES` the flock's size, `VISUALIZER_HIT_FORMATION` a `Formation` the
/// panel holds, and `VISUALIZER_HIT_LEVERS` the levers measured alone, by name.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_HIT_STILLS"] != nil),
    .serialized, .largeStack)
struct HitStills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static var particles: Int {
        environment["VISUALIZER_HIT_PARTICLES"].flatMap(Int.init) ?? 300_000
    }
    /// The strip: this many consecutive frames, from `stripBefore` frames before the hit.
    static let stripFrames = 12
    static let stripBefore = 2
    static let stripColumns = 6

    /// The beat levers, each the `Tune` values that make it; off is each at its least, which
    /// for the hit's top speed is 1.
    struct Lever {
        var name: String
        var tunes: [Tune]
    }

    static let levers = [
        Lever(name: "light pump", tunes: [.beatPulse]),
        Lever(name: "camera punch", tunes: [.cameraPunch]),
        Lever(name: "thump", tunes: [.thump]),
        Lever(name: "kick shell push", tunes: [.shockKick]),
        Lever(name: "kick shell light", tunes: [.hitLight, .hitWhite]),
        Lever(
            name: "all shells whole",
            tunes: [.shockKick, .hitLight, .hitWhite, .hitSpeed, .minorShocks]),
        Lever(name: "kick ripples", tunes: [.kickRipples]),
        Lever(name: "excitation waves", tunes: [.excitationWaves]),
        Lever(name: "chain lightning", tunes: [.chainLightning]),
        Lever(name: "flash travel", tunes: [.flashTravel]),
        Lever(name: "camera cuts", tunes: [.cameraCuts]),
        Lever(name: "kick wave alone", tunes: [.kickWave]),
        Lever(name: "snare twist alone", tunes: [.snareTwist]),
        Lever(name: "hat sparkle alone", tunes: [.hatSparkle]),
    ]
    /// Each kind's answers, off in its run for the own read (ADR 0328).
    static let answers: [(HitResponse.Kind, [Tune])] = [
        (.kick, [.kickWave, .thump, .beatPulse, .cameraPunch]), (.snare, [.snareTwist]),
        (.hat, [.hatSparkle]),
    ]
    /// The value at 0 in a strip's middle rows: `VISUALIZER_HIT_LEVER`, else the strip's
    /// kind's answer.
    static var middleLever: Tune {
        environment["VISUALIZER_HIT_LEVER"].flatMap(Tune.init)
            ?? (stripKind == .hat ? .hatSparkle : .snareTwist)
    }
    static var allTunes: [Tune] {
        var seen: [Tune] = []
        for tune in levers.flatMap(\.tunes) where !seen.contains(tune) { seen.append(tune) }
        return seen
    }

    /// Every beat lever off but `on`.
    static func configure(_ tuning: inout TuningValues, on: [Tune]) {
        for tune in allTunes where !on.contains(tune) { tuning[tune] = tune.range.lowerBound }
    }

    /// The generated drum track (`HitBar`), with its hits by `HitResponse.Kind`.
    enum Synthetic {
        static let sixteenth = HitBar.sixteenth
        static let seconds = 32
        /// Hits before this are left out of the figures: the beat clock locks after 10 onsets.
        static let settleSeconds = 4.0
        static let rateHz = 44_100
        static let drums: [(HitResponse.Kind, HitBar.Drum)] = [
            (.kick, .kick), (.snare, .snare), (.hat, .hat),
        ]

        static func hits(after: Double = settleSeconds) -> [HitResponse.Kind: [Double]] {
            Dictionary(
                uniqueKeysWithValues: drums.map {
                    ($0.0, HitBar.times(of: $0.1, after: after, seconds: Double(seconds)))
                })
        }

        /// The track as FLAC in `folder`.
        static func make(in folder: URL) throws -> URL {
            let url = folder.appendingPathComponent("hits-\(seconds)s.flac")
            try makeEncoded(
                at: url, sampleRateHz: rateHz, bitsPerSample: 24, frames: rateHz * seconds
            ) { frame, _ in
                Int32(HitBar.sample(frame, rateHz: rateHz) * Double((1 << 23) - 1))
            }
            return url
        }
    }

    /// One run of `features` with every beat lever off but `on`, all frames drawn for m, and
    /// the frames `strip` names read back.
    static func run(
        _ features: [LiveFeatures], map: SongMap?, track: VisualizedTrack, seed: UInt32,
        on: [Tune], pushes: Bool = true, zeroed: [Tune] = [], strip: [Int]? = nil,
        drawsAll: Bool = true
    ) throws -> (motion: MotionCurve, strip: [(Int, [Float])], fired: Fired) {
        let render = try CorpusRender(particles: particles, track: track, seed: seed, map: map)
        configure(&render.renderer.tuning, on: on)
        for tune in zeroed { render.renderer.tuning[tune] = 0 }
        if !pushes {
            (render.renderer.tuning[.kickWavePush], render.renderer.tuning[.thumpPush]) = (0, 0)
        }
        if let name = environment["VISUALIZER_HIT_FORMATION"] {
            let formation = try #require(Formation(rawValue: name), "no formation \(name)")
            render.renderer.tuning[.formation] = Double(
                Formation.allCases.firstIndex(of: formation)!)
        }
        var curve = MotionCurve(framesPerSecond: fps)
        var frames: [(Int, [Float])] = []
        var fired = Fired()
        var lastPulse: Float = 0
        var lastRelease: Float = 0
        let last = strip.map { min(($0.max() ?? 0) + 1, features.count) }
        _ = try render.run(
            features: features, framesPerSecond: fps, last: drawsAll ? nil : last,
            draws: { frame in drawsAll || (strip?.contains(frame) ?? false) },
            holds: { strip?.contains($0) ?? false },
            onGrid: { curve.add($0.grid) },
            onHeld: { frame, _ in frames.append((frame, try render.pixels())) },
            onStep: { frame, _ in
                fired.rises.append(render.renderer.direction?.rise ?? 0)
                fired.breaths.append(render.renderer.direction?.breath ?? .zero)
                guard let direction = render.renderer.direction else { return }
                let seconds = Double(frame) / fps
                if direction.kickWave > 0 { fired.waves.append(seconds) }
                if direction.kickWave > 0 { fired.waveSizes.append(direction.kickWave) }
                if direction.snareTwist != 0 { fired.twists.append(seconds) }
                if direction.snareTwist != 0 { fired.twistSizes.append(abs(direction.snareTwist)) }
                if direction.hatSparkle > 0 { fired.sparkles.append(seconds) }
                let pulse = direction.lowOnset ?? 0
                if pulse == 1, lastPulse < 1 { fired.pulses.append(seconds) }
                lastPulse = pulse
                if direction.release > 0, lastRelease == 0 { fired.releases.append(seconds) }
                lastRelease = direction.release
            })
        return (curve, frames, fired)
    }

    /// The times the kick's wave started, the director's low pulse fired (ADR 0286) and the
    /// snare's sweep started (ADR 0296).
    struct Fired {
        var waves: [Double] = []
        var pulses: [Double] = []
        var twists: [Double] = []
        /// The sizes the waves and the sweeps started at, the sweeps' unsigned.
        var waveSizes: [Float] = []
        var twistSizes: [Float] = []
        /// The times the hat's sparkle started (ADR 0326).
        var sparkles: [Double] = []
        /// Each frame's rise (ADR 0325), and its breath (ADR 0327): size, phase, beat.
        var rises: [Float] = []
        var breaths: [SIMD4<Float>] = []
        /// The times the build's release started (ADR 0325).
        var releases: [Double] = []

        /// How many of `times` from `after` land from 10 ms before to 50 ms after a kick, one
        /// of `offBeat`, a snare or a hat, and how many on none.
        static func landings(
            _ times: [Double], _ hits: [HitResponse.Kind: [Double]], offBeat: [Double],
            after: Double = Synthetic.settleSeconds
        ) -> String {
            let times = times.filter { $0 >= after - 0.05 }
            func on(_ at: [Double]) -> Int {
                times.filter { time in at.contains { (-0.01...0.05).contains(time - $0) } }.count
            }
            let landed = on(hits.values.flatMap { $0 })
            return String(
                format:
                    "%d in all: %d on kicks (%d off-beat), %d on snares, %d on hats, %d on none",
                times.count, on(hits[.kick] ?? []), on(offBeat), on(hits[.snare] ?? []),
                on(hits[.hat] ?? []), times.count - landed)
        }
    }

    /// The strip's frames as sheet rows of `stripColumns`, each labeled with its time from the
    /// hit, and each written full size into `folder`.
    static func rows(
        _ frames: [(Int, [Float])], hit: Double, name: String, folder: URL
    ) throws -> [[DropStills.Still]] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var stills: [DropStills.Still] = []
        for (frame, pixels) in frames {
            let ms = (Double(frame) / fps - hit) * 1000
            let label = String(format: "%@ %+.0f ms", name, ms)
            try FlockClipTests.writePNG(
                pixels,
                to: folder.appendingPathComponent(String(format: "%@-%03d.png", name, frame % 1000))
            )
            let image = try StillImage.image(
                pixels, width: CorpusRender.width, height: CorpusRender.height)
            stills.append(
                DropStills.Still(label: label, image: try StillImage.scaled(image, longEdge: 320)))
        }
        return stride(from: 0, to: stills.count, by: stripColumns).map {
            Array(stills[$0..<min($0 + stripColumns, stills.count)])
        }
    }

    /// The strip's frame range around a hit at `seconds`: from `stripBefore` before the first
    /// frame at or after it.
    static func stripRange(_ seconds: Double) -> ClosedRange<Int> {
        let first = Int((seconds * fps).rounded(.up)) - stripBefore
        return first...(first + stripFrames - 1)
    }

    /// The hit kind the strips are around: `VISUALIZER_HIT_KIND`, the kick by default.
    static var stripKind: HitResponse.Kind {
        environment["VISUALIZER_HIT_KIND"].flatMap(HitResponse.Kind.init) ?? .kick
    }

    /// A wider window than the measure's own, for answers that build over frames, as a force
    /// does (ADR 0296): the fronts of the kick's wave and the snare's sweep take 150 to 250 ms
    /// to cross the flock's bulk.
    static let wideOnTime = -0.03...0.25

    static let tableHeader =
        "lever                     kick  off-beat kick  snare   hat   null  kick resp  kick lag  m median  seconds\n"

    /// A line of the table for one run's `motion`: the share of each kind of `hits` that reads
    /// within `onTime`, with `offBeat` as its own column (none for "-"), from `settle` seconds.
    static func line(
        _ name: String, motion: [Float], hits: [HitResponse.Kind: [Double]], offBeat: [Double],
        settle: Double, onTime: ClosedRange<Double>, seconds: Double
    ) -> String {
        func figure(_ at: [Double]) -> HitResponse.Figure {
            HitResponse.figure(at, motion: motion, framesPerSecond: fps, onTime: onTime)
        }
        let kick = figure(hits[.kick] ?? [])
        let settled = Array(motion.dropFirst(Int(settle * fps)))
        return String(
            format: "%@ %5.2f  %@  %5.2f  %5.2f  %5.2f  %9.2f  %@  %8.5f  %7.1f\n",
            name.padding(toLength: 24, withPad: " ", startingAt: 0), kick.reads,
            (offBeat.isEmpty ? "-" : String(format: "%.2f", figure(offBeat).reads))
                .leftPadded(13),
            figure(hits[.snare] ?? []).reads, figure(hits[.hat] ?? []).reads, kick.nullReads,
            kick.medianResponse,
            (kick.medianLag.map { String(format: "%+.0f ms", $0 * 1000) } ?? "-")
                .padding(toLength: 8, withPad: " ", startingAt: 0),
            MotionCurve.median(settled), seconds)
    }

    /// The two tables, the measure's window and the wide one, from each run's lines.
    static func tables(_ lines: [(String, String)]) -> String {
        "\nreads within −30 to +100 ms (the measure's):\n" + tableHeader
            + lines.map(\.0).joined()
            + String(
                format: "\nreads within %+.0f to %+.0f ms (wide, for forces):\n",
                wideOnTime.lowerBound * 1000, wideOnTime.upperBound * 1000) + tableHeader
            + lines.map(\.1).joined()
    }

    static let readsNote =
        "\nreads: the share of hits whose m peaks in the window at 1.5× the quiet's median; "
        + "null: as many random times (kicks'); kick resp: the kicks' median peak over the quiet; "
        + "kick lag: the median peak's lag of the kicks that read.\n"

    @Test func measureTheLevers() throws {
        guard Self.environment["VISUALIZER_HIT_TRACK"] == nil else { return }
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_HIT_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-hits-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let file = try Synthetic.make(in: temporary)
        let cache = try FeatureCache.decode(file, framesPerSecond: Self.fps)
        let features = CorpusRender.heard(cache, framesPerSecond: Self.fps)
        let hits = Synthetic.hits()
        let track = VisualizedTrack(title: "Hits", artist: "Test", genre: "Techno")
        // What the trackers hear of the known hits, within 30 ms.
        let drums = try ReadingRun.drums(of: file, beats: cache.map.beats)
        let heard = HitResponse.hits(drums.hops, lagSeconds: drums.lagSeconds)
        var text = String(
            format:
                "%d particles, %d s at %.0f BPM, hits from %.0f s; map grid %@\n\ntrackers on the known hits (within 30 ms):\n",
            Self.particles, Synthetic.seconds, 60 / (4 * Synthetic.sixteenth),
            Synthetic.settleSeconds,
            cache.map.beats.map { String(format: "%.1f BPM", 60 / $0.beatSeconds) } ?? "none")
        for kind in HitResponse.Kind.allCases {
            let known = hits[kind] ?? []
            let found = (heard[kind] ?? []).filter { $0 >= Synthetic.settleSeconds - 0.05 }
            let matched = known.filter { k in found.contains { abs($0 - k) <= 0.03 } }.count
            let lags = known.compactMap { k in
                found.min { abs($0 - k) < abs($1 - k) }.map { $0 - k }
            }
            .filter { abs($0) <= 0.03 }.sorted()
            text += String(
                format: "  %@: %d of %d heard, %d readings in all, median offset %@\n",
                kind.rawValue, matched, known.count, found.count,
                lags.isEmpty ? "-" : String(format: "%+.1f ms", lags[lags.count / 2] * 1000))
        }
        let hitAt = try #require(hits[Self.stripKind]?.first { $0 >= 10 })
        let strip = Self.stripRange(hitAt)
        let middle = Self.middleLever
        var runs: [(String, [Tune])] = [
            ("all on (defaults)", Self.allTunes),
            ("all on, no \(middle.rawValue)", Self.allTunes.filter { $0 != middle }),
            ("all off", []),
        ]
        // `VISUALIZER_HIT_LEVERS`, names joined by commas, keeps only those levers alone.
        let kept = Self.environment["VISUALIZER_HIT_LEVERS"]?.split(separator: ",").map(String.init)
        runs += Self.levers.filter { kept?.contains($0.name) ?? true }.map { ($0.name, $0.tunes) }
        // The and of 3, which a pulse on the grid's beats misses.
        let offBeat = (hits[.kick] ?? []).filter {
            Int(($0 / Synthetic.sixteenth).rounded()) % 16 == 10
        }
        var lines: [(String, String)] = []
        var average =
            "lever\t"
            + (-6...18).map { String(format: "%+.0f", Double($0) / Self.fps * 1000) }
            .joined(separator: "\t") + "\n"
        var sheet: [[DropStills.Still]] = []
        var fired = ""
        var onMotion: [Float] = []
        for (name, on) in runs {
            let started = Date()
            let stripped = runs.prefix(3).contains { $0.0 == name }
            let result = try Self.run(
                features, map: cache.map, track: track, seed: 7, on: on,
                strip: stripped ? Array(strip) : nil)
            let motion = result.motion.motion
            let seconds = Date().timeIntervalSince(started)
            lines.append(
                (
                    Self.line(
                        name, motion: motion, hits: hits, offBeat: offBeat,
                        settle: Synthetic.settleSeconds, onTime: HitResponse.onTime,
                        seconds: seconds),
                    Self.line(
                        name, motion: motion, hits: hits, offBeat: offBeat,
                        settle: Synthetic.settleSeconds, onTime: Self.wideOnTime,
                        seconds: seconds)
                ))
            // The mean m around a strip's hit, over the quiet's median, a column a frame.
            let settled = Array(motion.dropFirst(Int(Synthetic.settleSeconds * Self.fps)))
            let median = max(MotionCurve.median(settled), 1e-9)
            let columns = (-6...18).map { offset -> String in
                let values = (hits[Self.stripKind] ?? []).compactMap { at -> Float? in
                    let index = Int((at * Self.fps).rounded(.up)) - 1 + offset
                    return motion.indices.contains(index) ? motion[index] : nil
                }
                let mean = values.reduce(0, +) / Float(max(values.count, 1))
                return String(format: "%.2f", mean / median)
            }
            let line: String = name + "\t" + columns.joined(separator: "\t")
            average += line + "\n"
            if name == "all on (defaults)" {
                fired = Self.firedText(result.fired, hits: hits, offBeat: offBeat)
                onMotion = motion
            }
            if stripped {
                sheet += try Self.rows(
                    result.strip, hit: hitAt,
                    name: name == runs[0].0
                        ? "on" : name == runs[1].0 ? "no \(middle.rawValue)" : "off",
                    folder: out.appendingPathComponent("strip", isDirectory: true))
            }
        }
        text += Self.tables(lines) + fired + Self.readsNote
        text += try Self.ownTable(
            features, map: cache.map, track: track, seed: 7, on: onMotion, hits: hits)
        try text.write(
            to: out.appendingPathComponent("ablation.txt"), atomically: true, encoding: .utf8)
        try average.write(
            to: out.appendingPathComponent("\(Self.stripKind.rawValue)-average.tsv"),
            atomically: true, encoding: .utf8)
        try StillImage.writePNG(
            try DropStills().sheet(
                sheet,
                title: String(
                    format:
                        "%@ at %.3f s, 12 frames at 60 fps: every beat lever on (top two rows), on with %@ 0 (middle two), all off (bottom two)",
                    Self.stripKind.rawValue.capitalized, hitAt, middle.rawValue)),
            to: out.appendingPathComponent("strip.png", isDirectory: false))
        print(text)
    }

    /// The own read (ADR 0328) of each kind of `hits`: the run with every lever on, `on`,
    /// against a run with that kind's answers off, read within `HitResponse.ownOnTime`.
    static func ownTable(
        _ features: [LiveFeatures], map: SongMap?, track: VisualizedTrack, seed: UInt32,
        on: [Float], hits: [HitResponse.Kind: [Double]]
    ) throws -> String {
        var text = String(
            format:
                "\nown reads within %+.0f to %+.0f ms, over the run with the kind's answers off (ADR 0328):\nkind    reads   null  median response  answers off\n",
            HitResponse.ownOnTime.lowerBound * 1000, HitResponse.ownOnTime.upperBound * 1000)
        for (kind, off) in answers {
            let without = try run(
                features, map: map, track: track, seed: seed,
                on: allTunes.filter { !off.contains($0) }
            ).motion.motion
            let settled = (hits[kind] ?? []).filter { $0 >= Synthetic.settleSeconds }
            let figure = HitResponse.ownFigure(
                settled, motion: on, without: without, framesPerSecond: fps)
            text += String(
                format: "%@ %5.2f  %5.2f  %15.2f  %@\n",
                kind.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0), figure.reads,
                figure.nullReads, figure.medianResponse,
                off.map(\.rawValue).joined(separator: ", "))
        }
        return text
    }

    /// The own read (ADR 0328) of `kind`'s hits after the settling seconds, the run `on`
    /// against the run `without` its answer, named `off`.
    static func ownLine(
        _ kind: HitResponse.Kind, hits: [HitResponse.Kind: [Double]], on: [Float],
        without: [Float], off: String
    ) -> String {
        let settled = (hits[kind] ?? []).filter { $0 >= Synthetic.settleSeconds }
        let figure = HitResponse.ownFigure(
            settled, motion: on, without: without, framesPerSecond: fps)
        return String(
            format:
                "\nown read of the %@s against %@ (ADR 0328): %d hits, reads %.2f, null %.2f, median response %.2f\n",
            kind.rawValue, off, figure.hits, figure.reads, figure.nullReads, figure.medianResponse)
    }

    /// Where the kick's waves, the low pulses and the snare's sweeps of a run with every lever
    /// on landed.
    static func firedText(
        _ fired: Fired, hits: [HitResponse.Kind: [Double]], offBeat: [Double]
    ) -> String {
        "\nall on, waves started: \(Fired.landings(fired.waves, hits, offBeat: offBeat))"
            + "\nall on, low pulses (pump, punch, thump): \(Fired.landings(fired.pulses, hits, offBeat: offBeat))"
            + "\nall on, snare sweeps started: \(Fired.landings(fired.twists, hits, offBeat: offBeat))"
            + "\nall on, hat sparkles started: \(Fired.landings(fired.sparkles, hits, offBeat: offBeat))"
            + String(
                format: "\nall on, median size: waves %.2f, sweeps %.2f\n",
                fired.waveSizes.sorted().dropFirst(fired.waveSizes.count / 2).first ?? 0,
                fired.twistSizes.sorted().dropFirst(fired.twistSizes.count / 2).first ?? 0)
    }

    /// A corpus track: the strip around the first hit of `VISUALIZER_HIT_KIND` the trackers
    /// hear at or after `VISUALIZER_HIT_AT` seconds; with `VISUALIZER_HIT_SECONDS`, the first
    /// that many seconds drawn whole, and the table of the trackers' hits in `<id>-table.txt`.
    @Test func stripACorpusTrack() throws {
        guard let id = Self.environment["VISUALIZER_HIT_TRACK"] else { return }
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_HIT_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let track = try #require(try CorpusManifest.load().tracks([id]).first)
        let loaded = try CorpusRenderTests.load(track, hash: try FeatureCache.sourceHash())
        let from = Self.environment["VISUALIZER_HIT_AT"].flatMap(Double.init) ?? 30
        let drums = try ReadingRun.drums(of: loaded.file, beats: loaded.cache.map.beats)
        let hits = HitResponse.hits(drums.hops, lagSeconds: drums.lagSeconds)
        let kind = Self.stripKind
        let hit = try #require(
            hits[kind]?.first { $0 >= from }, "no \(kind.rawValue) heard at or after \(from) s")
        var features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let tableSeconds = Self.environment["VISUALIZER_HIT_SECONDS"].flatMap(Double.init)
        if let tableSeconds { features = Array(features.prefix(Int(tableSeconds * Self.fps))) }
        let strip = Self.stripRange(hit)
        var sheet: [[DropStills.Still]] = []
        var lines: [(String, String)] = []
        var motions: [String: [Float]] = [:]
        var fired = ""
        let lever = Self.middleLever
        let (middle, middleOn, pushes) =
            kind == .kick
            ? ("no push", Self.allTunes, false)
            : ("no \(lever.rawValue)", Self.allTunes.filter { $0 != lever }, true)
        for (name, on, pushes) in [
            ("on", Self.allTunes, true), (middle, middleOn, pushes), ("off", [], true),
        ] {
            let started = Date()
            let result = try Self.run(
                features, map: loaded.cache.map, track: loaded.identity, seed: loaded.seed, on: on,
                pushes: pushes, strip: Array(strip), drawsAll: tableSeconds != nil)
            sheet += try Self.rows(
                result.strip, hit: hit, name: name,
                folder: out.appendingPathComponent("\(id)-strip", isDirectory: true))
            guard tableSeconds != nil else { continue }
            let motion = result.motion.motion
            motions[name] = motion
            let seconds = Date().timeIntervalSince(started)
            lines.append(
                (
                    Self.line(
                        name, motion: motion, hits: hits, offBeat: [],
                        settle: Synthetic.settleSeconds, onTime: HitResponse.onTime,
                        seconds: seconds),
                    Self.line(
                        name, motion: motion, hits: hits, offBeat: [],
                        settle: Synthetic.settleSeconds, onTime: Self.wideOnTime,
                        seconds: seconds)
                ))
            if name == "on" {
                fired =
                    Self.firedText(result.fired, hits: hits, offBeat: [])
                    + "all on, snare sweeps at (s): "
                    + result.fired.twists.map { String(format: "%.2f", $0) }.joined(
                        separator: " ") + "\n"
            }
        }
        if let tableSeconds {
            let counts = HitResponse.Kind.allCases.map {
                "\((hits[$0] ?? []).filter { $0 < tableSeconds }.count) \($0.rawValue)s"
            }
            let text =
                String(
                    format: "%@, %d particles, the first %.0f s; the trackers heard %@\n", id,
                    Self.particles, tableSeconds, counts.joined(separator: ", "))
                + Self.tables(lines) + fired + Self.readsNote
                + Self.ownLine(
                    kind, hits: hits, on: motions["on"] ?? [], without: motions[middle] ?? [],
                    off: middle)
            try text.write(
                to: out.appendingPathComponent("\(id)-table.txt"), atomically: true,
                encoding: .utf8)
            print(text)
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                sheet,
                title: String(
                    format:
                        "%@ %@ at %.3f s, 12 frames at 60 fps: beat levers on (top two rows), on with %@ (middle two), off (bottom two)",
                    id, kind.rawValue, hit, kind == .kick ? "no kick push" : "\(lever.rawValue) 0")),
            to: out.appendingPathComponent("\(id)-\(kind.rawValue)-strip.png", isDirectory: false))
    }
}

extension HitStills {
    /// A corpus track's span: 12 frames spread from `VISUALIZER_HIT_AT` to `VISUALIZER_HIT_TO`,
    /// or with neither from the start of the strongest build's rise to a second past its peak,
    /// or for Pulse Breath over two beats from the first full breath after `VISUALIZER_HIT_AT`
    /// (30 s by default) and within a minute of it, with every
    /// lever at its default and with `VISUALIZER_HIT_LEVER` at 0, and the rise or the breath at
    /// each frame.
    @Test func stripASpan() throws {
        guard let id = Self.environment["VISUALIZER_HIT_SPAN"] else { return }
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_HIT_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let track = try #require(try CorpusManifest.load().tracks([id]).first)
        let loaded = try CorpusRenderTests.load(track, hash: try FeatureCache.sourceHash())
        let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let lever = try #require(
            Tune(rawValue: Self.environment["VISUALIZER_HIT_LEVER"] ?? "buildRise"))
        // The breath's and the release's own reads need every frame drawn, for the motion.
        let measures =
            [.pulseBreath, .buildRelease].contains(lever)
            && Self.environment["VISUALIZER_HIT_AT"] != nil
        func run(zeroed: [Tune], strip: [Int]?, drawsAll: Bool = false) throws -> (
            strip: [(Int, [Float])], fired: Fired, motion: [Float]
        ) {
            let result = try Self.run(
                features, map: loaded.cache.map, track: loaded.identity, seed: loaded.seed,
                on: Self.allTunes, zeroed: zeroed, strip: strip, drawsAll: drawsAll)
            return (result.strip, result.fired, result.motion.motion)
        }
        let span: ClosedRange<Int>
        var curve = ""
        if let at = Self.environment["VISUALIZER_HIT_AT"].flatMap(Double.init),
            let to = Self.environment["VISUALIZER_HIT_TO"].flatMap(Double.init)
        {
            span = Int(at * Self.fps)...Int(to * Self.fps)
        } else if lever == .pulseBreath {
            let from = Self.environment["VISUALIZER_HIT_AT"].flatMap(Double.init) ?? 30
            let breaths = try run(
                zeroed: [], strip: [min(Int((from + 60) * Self.fps), features.count - 1)]
            ).fired.breaths
            let first = try #require(
                breaths.indices.first { $0 >= Int(from * Self.fps) && breaths[$0].x > 0.9 },
                "no full breath in \(id) within a minute of \(from) s")
            span =
                first...min(
                    first + Int(2 * breaths[first].z * Float(Self.fps)), features.count - 1)
        } else {
            // A first run, drawing nothing, finds the build: the frame its rise peaks, and the
            // last before it with no rise.
            let rises = try run(zeroed: [], strip: [features.count - 1]).fired.rises
            let peak = try #require(rises.indices.max { rises[$0] < rises[$1] })
            #expect(rises[peak] > 0, "no build rises in \(id)")
            let start = rises[..<peak].lastIndex { $0 <= 0.01 } ?? 0
            span = start...min(peak + Int(Self.fps), features.count - 1)
            curve = "\nthe rise, every quarter second it is over 0.01:\n"
            for frame in stride(from: 0, to: rises.count, by: Int(Self.fps / 4))
            where rises[frame] > 0.01 {
                curve += String(format: "  %.2f s  %.3f\n", Double(frame) / Self.fps, rises[frame])
            }
        }
        // `VISUALIZER_HIT_EXTRA`, seconds joined by commas, adds frames after the span's.
        let extra = (Self.environment["VISUALIZER_HIT_EXTRA"] ?? "").split(separator: ",")
            .compactMap { Double($0) }.map { min(Int($0 * Self.fps), features.count - 1) }
        let frames =
            (0..<Self.stripFrames).map {
                span.lowerBound + (span.upperBound - span.lowerBound) * $0 / (Self.stripFrames - 1)
            } + extra
        var sheet: [[DropStills.Still]] = []
        var text =
            "\(id), \(Self.particles) particles, frames \(span), \(lever.rawValue) at 0 below\n"
        var motions: [[Float]] = []
        var beats: [Double] = []
        for (name, zeroed) in [("on", [Tune]()), ("\(lever.rawValue) 0", [lever])] {
            let result = try run(zeroed: zeroed, strip: frames, drawsAll: measures)
            motions.append(result.motion)
            if beats.isEmpty {
                beats =
                    lever == .buildRelease
                    ? result.fired.releases : Self.wholeBeats(result.fired.breaths, in: span)
            }
            sheet += try Self.rows(
                result.strip, hit: Double(span.lowerBound) / Self.fps, name: name,
                folder: out.appendingPathComponent("\(id)-span", isDirectory: true))
            text += "\n\(name), the rise, and the breath's size and phase, at each frame:\n"
            for frame in frames where result.fired.rises.indices.contains(frame) {
                let breath = result.fired.breaths[frame]
                text += String(
                    format: "  %.2f s  %.3f  %.3f  %.2f\n", Double(frame) / Self.fps,
                    result.fired.rises[frame], breath.x, breath.y)
            }
        }
        text += curve
        if measures {
            let figure = HitResponse.ownFigure(
                beats, motion: motions[0], without: motions[1], framesPerSecond: Self.fps)
            text += String(
                format:
                    "\nown read of %@, against %@ 0 (ADR 0328): %d hits, reads %.2f, null %.2f, median response %.2f\n",
                lever == .buildRelease
                    ? "the track's releases" : "the beats in the span with a whole breath",
                lever.rawValue, figure.hits, figure.reads, figure.nullReads,
                figure.medianResponse)
        }
        try text.write(
            to: out.appendingPathComponent("\(id)-span.txt"), atomically: true, encoding: .utf8)
        print(text)
        try StillImage.writePNG(
            try DropStills().sheet(
                sheet,
                title: String(
                    format:
                        "%@ from %.2f to %.2f s, 12 frames spread evenly and %d after (ms from the first): every lever at its default (top half), %@ at 0 (bottom half)",
                    id, Double(span.lowerBound) / Self.fps, Double(span.upperBound) / Self.fps,
                    extra.count, lever.rawValue)),
            to: out.appendingPathComponent("\(id)-span.png", isDirectory: false))
    }
}

extension HitStills {
    /// The seconds of each beat in `span`'s frames where the breath (`Fired.breaths`: size,
    /// phase, beat) is whole: the frames its phase wraps on.
    static func wholeBeats(_ breaths: [SIMD4<Float>], in span: ClosedRange<Int>) -> [Double] {
        span.filter {
            $0 > 0 && $0 < breaths.count && breaths[$0].x > 0.9
                && breaths[$0].y < breaths[$0 - 1].y
        }.map { Double($0) / fps }
    }
}

extension String {
    /// The string right-aligned in `width` characters.
    fileprivate func leftPadded(_ width: Int) -> String {
        String(repeating: " ", count: max(0, width - count)) + self
    }
}
