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
///   each run's per-hit figure (`HitResponse`) in `ablation.txt`, the mean m around a kick in
///   `kick-average.tsv`, and a strip of 12 consecutive frames around a kick, the levers on and
///   off, in `strip.png` and `strip/`.
/// - With `VISUALIZER_HIT_TRACK=<id>`: the same strip around the first kick the trackers hear
///   at or after `VISUALIZER_HIT_AT` seconds (default 30), the levers on, on with the kick's
///   pushes at 0 (ADR 0292) and off, in `<id>-strip.png` and `<id>-strip/`.
/// `VISUALIZER_HIT_PARTICLES` sets the flock's size, and `VISUALIZER_HIT_FORMATION` a
/// `Formation` the panel holds.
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
        Lever(name: "camera cuts", tunes: [.cameraCuts]),
        Lever(name: "kick wave alone", tunes: [.kickWave]),
    ]
    static var allTunes: [Tune] {
        var seen: [Tune] = []
        for tune in levers.flatMap(\.tunes) where !seen.contains(tune) { seen.append(tune) }
        return seen
    }

    /// Every beat lever off but `on`.
    static func configure(_ tuning: inout TuningValues, on: [Tune]) {
        for tune in allTunes where !on.contains(tune) { tuning[tune] = tune.range.lowerBound }
    }

    /// A drum track at 120 BPM with every hit's time known: a bar of sixteenths with the kick on
    /// 1, 3 and the and of 3 (off the grid's beat), the snare on 2 and 4, hats on the other
    /// eighths, so every eighth has one hit and no two kinds land together.
    enum Synthetic {
        static let sixteenth = 0.125
        static let bar: [Int: HitResponse.Kind] = [
            0: .kick, 2: .hat, 4: .snare, 6: .hat, 8: .kick, 10: .kick, 12: .snare, 14: .hat,
        ]
        static let seconds = 32
        /// Hits before this are left out of the figures: the beat clock locks after 10 onsets.
        static let settleSeconds = 4.0
        static let rateHz = 44_100

        static func hits(after: Double = settleSeconds) -> [HitResponse.Kind: [Double]] {
            var hits: [HitResponse.Kind: [Double]] = [:]
            for step in 0..<Int(Double(seconds) / sixteenth) {
                guard let kind = bar[step % 16] else { continue }
                let at = Double(step) * sixteenth
                if at >= after { hits[kind, default: []].append(at) }
            }
            return hits
        }

        /// The latest `kind` hit at or before sixteenth `step`, in sixteenths back.
        static func since(_ kind: HitResponse.Kind, step: Int) -> Int? {
            (0..<16).first { back in step - back >= 0 && bar[(step - back) % 16] == kind }
        }

        /// White noise from the frame alone, so both channels hear the same, -1 to 1.
        static func noise(_ frame: Int) -> Double {
            var hash = UInt64(bitPattern: Int64(frame)) &* 0x9E37_79B9_7F4A_7C15
            hash ^= hash >> 31
            hash &*= 0xBF58_476D_1CE4_E5B9
            hash ^= hash >> 29
            return Double(Int64(bitPattern: hash)) / Double(Int64.max)
        }

        /// The track as FLAC in `folder`.
        static func make(in folder: URL) throws -> URL {
            let url = folder.appendingPathComponent("hits-\(seconds)s.flac")
            try makeEncoded(
                at: url, sampleRateHz: rateHz, bitsPerSample: 24, frames: rateHz * seconds
            ) { frame, _ in
                let t = Double(frame) / Double(rateHz)
                let step = Int(t / sixteenth)
                func after(_ kind: HitResponse.Kind) -> Double? {
                    since(kind, step: step).map { t - Double(step - $0) * sixteenth }
                }
                let noise = Self.noise(frame)
                var value = 0.0
                if let k = after(.kick) {
                    let phase = 2 * .pi * (50 * k + 100 * (1 - exp(-30 * k)) / 30)
                    value += 0.7 * sin(phase) * exp(-12 * k)
                }
                if let s = after(.snare) {
                    value +=
                        0.35 * noise * exp(-20 * s) + 0.25 * sin(2 * .pi * 190 * s) * exp(-25 * s)
                }
                if let h = after(.hat) {
                    // The noise's first difference, its highs.
                    value += 0.2 * (noise - Self.noise(frame - 1)) * exp(-70 * h)
                }
                return Int32(max(-1, min(1, value)) * Double((1 << 23) - 1))
            }
            return url
        }
    }

    /// One run of `features` with every beat lever off but `on`, all frames drawn for m, and
    /// the frames `strip` names read back.
    static func run(
        _ features: [LiveFeatures], map: SongMap?, track: VisualizedTrack, seed: UInt32,
        on: [Tune], pushes: Bool = true, strip: ClosedRange<Int>? = nil, drawsAll: Bool = true
    ) throws -> (motion: MotionCurve, strip: [(Int, [Float])], fired: Fired) {
        let render = try CorpusRender(particles: particles, track: track, seed: seed, map: map)
        configure(&render.renderer.tuning, on: on)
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
        let last = strip.map { min($0.upperBound, features.count) }
        _ = try render.run(
            features: features, framesPerSecond: fps, last: drawsAll ? nil : last,
            draws: { frame in drawsAll || (strip?.contains(frame) ?? false) },
            holds: { strip?.contains($0) ?? false },
            onGrid: { curve.add($0.grid) },
            onHeld: { frame, _ in frames.append((frame, try render.pixels())) },
            onStep: { frame, _ in
                guard let direction = render.renderer.direction else { return }
                let seconds = Double(frame) / fps
                if direction.kickWave > 0 { fired.waves.append(seconds) }
                let pulse = direction.lowOnset ?? 0
                if pulse == 1, lastPulse < 1 { fired.pulses.append(seconds) }
                lastPulse = pulse
            })
        return (curve, frames, fired)
    }

    /// The times the kick's wave started and the director's low pulse fired (ADR 0286).
    struct Fired {
        var waves: [Double] = []
        var pulses: [Double] = []

        /// How many of `times`, after the settle, land from 10 ms before to 50 ms after a kick,
        /// the off-beat kick, a snare or a hat, and how many on none.
        static func landings(_ times: [Double], _ hits: [HitResponse.Kind: [Double]]) -> String {
            let times = times.filter { $0 >= Synthetic.settleSeconds - 0.05 }
            func on(_ at: [Double]) -> Int {
                times.filter { time in at.contains { (-0.01...0.05).contains(time - $0) } }.count
            }
            let offBeat = (hits[.kick] ?? []).filter {
                Int(($0 / Synthetic.sixteenth).rounded()) % 16 == 10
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
        let kickAt = try #require(hits[.kick]?.first { $0 >= 10 })
        let strip = Self.stripRange(kickAt)
        var runs: [(String, [Tune])] = [("all on (defaults)", Self.allTunes), ("all off", [])]
        runs += Self.levers.map { ($0.name, $0.tunes) }
        text +=
            "\nlever                     kick  off-beat kick  snare   hat   null  kick resp  kick lag  m median  seconds\n"
        var average =
            "lever\t"
            + (-6...18).map { String(format: "%+.0f", Double($0) / Self.fps * 1000) }
            .joined(separator: "\t") + "\n"
        var sheet: [[DropStills.Still]] = []
        var fired = ""
        for (name, on) in runs {
            let started = Date()
            let stripped = name == "all on (defaults)" || name == "all off"
            let result = try Self.run(
                features, map: cache.map, track: track, seed: 7, on: on,
                strip: stripped ? strip : nil)
            let motion = result.motion.motion
            let figures = Dictionary(
                uniqueKeysWithValues: HitResponse.Kind.allCases.map {
                    (
                        $0,
                        HitResponse.figure(
                            hits[$0] ?? [], motion: motion, framesPerSecond: Self.fps)
                    )
                })
            let kick = figures[.kick]!
            // The and of 3, which a pulse on the grid's beats misses.
            let offBeat = HitResponse.figure(
                (hits[.kick] ?? []).filter {
                    Int(($0 / Synthetic.sixteenth).rounded()) % 16 == 10
                }, motion: motion, framesPerSecond: Self.fps)
            let settled = Array(motion.dropFirst(Int(Synthetic.settleSeconds * Self.fps)))
            text += String(
                format: "%@ %5.2f  %13.2f  %5.2f  %5.2f  %5.2f  %9.2f  %@  %8.5f  %7.1f\n",
                name.padding(toLength: 24, withPad: " ", startingAt: 0), kick.reads, offBeat.reads,
                figures[.snare]!.reads, figures[.hat]!.reads, kick.nullReads, kick.medianResponse,
                (kick.medianLag.map { String(format: "%+.0f ms", $0 * 1000) } ?? "-")
                    .padding(toLength: 8, withPad: " ", startingAt: 0),
                MotionCurve.median(settled), Date().timeIntervalSince(started))
            // The mean m around a kick, over the quiet's median, a column a frame.
            let median = max(MotionCurve.median(settled), 1e-9)
            let columns = (-6...18).map { offset -> String in
                let values = (hits[.kick] ?? []).compactMap { at -> Float? in
                    let index = Int((at * Self.fps).rounded(.up)) - 1 + offset
                    return motion.indices.contains(index) ? motion[index] : nil
                }
                let mean = values.reduce(0, +) / Float(max(values.count, 1))
                return String(format: "%.2f", mean / median)
            }
            let line: String = name + "\t" + columns.joined(separator: "\t")
            average += line + "\n"
            if name == "all on (defaults)" {
                fired =
                    "\nall on, waves started: \(Fired.landings(result.fired.waves, hits))"
                    + "\nall on, low pulses (pump, punch, thump): \(Fired.landings(result.fired.pulses, hits))\n"
            }
            if stripped {
                sheet += try Self.rows(
                    result.strip, hit: kickAt, name: name == "all off" ? "off" : "on",
                    folder: out.appendingPathComponent("strip", isDirectory: true))
            }
        }
        text += fired
        text +=
            "\nreads: the share of hits whose m peaks −30 to +100 ms after them at 1.5× the quiet's median; "
            + "null: as many random times (kicks'); kick resp: the kicks' median peak over the quiet; "
            + "kick lag: the median peak's lag of the kicks that read.\n"
        try text.write(
            to: out.appendingPathComponent("ablation.txt"), atomically: true, encoding: .utf8)
        try average.write(
            to: out.appendingPathComponent("kick-average.tsv"), atomically: true, encoding: .utf8)
        try StillImage.writePNG(
            try DropStills().sheet(
                sheet,
                title: String(
                    format:
                        "Kick at %.3f s, 12 frames at 60 fps: every beat lever on (top two rows), all off (bottom two)",
                    kickAt)),
            to: out.appendingPathComponent("strip.png", isDirectory: false))
        print(text)
    }

    @Test func stripACorpusTrack() throws {
        guard let id = Self.environment["VISUALIZER_HIT_TRACK"] else { return }
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_HIT_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let track = try #require(try CorpusManifest.load().tracks([id]).first)
        let loaded = try CorpusRenderTests.load(track, hash: try FeatureCache.sourceHash())
        let from = Self.environment["VISUALIZER_HIT_AT"].flatMap(Double.init) ?? 30
        let drums = try ReadingRun.drums(of: loaded.file, beats: loaded.cache.map.beats)
        let kick = try #require(
            HitResponse.hits(drums.hops, lagSeconds: drums.lagSeconds)[.kick]?.first { $0 >= from },
            "no kick heard at or after \(from) s")
        let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let strip = Self.stripRange(kick)
        var sheet: [[DropStills.Still]] = []
        for (name, on, pushes) in [
            ("on", Self.allTunes, true), ("no push", Self.allTunes, false), ("off", [], true),
        ] {
            let result = try Self.run(
                features, map: loaded.cache.map, track: loaded.identity, seed: loaded.seed, on: on,
                pushes: pushes, strip: strip, drawsAll: false)
            sheet += try Self.rows(
                result.strip, hit: kick, name: name,
                folder: out.appendingPathComponent("\(id)-strip", isDirectory: true))
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                sheet,
                title: String(
                    format:
                        "%@ kick at %.3f s, 12 frames at 60 fps: beat levers on (top two rows), on with no kick push (middle two), off (bottom two)",
                    id, kick)),
            to: out.appendingPathComponent("\(id)-strip.png", isDirectory: false))
    }
}
