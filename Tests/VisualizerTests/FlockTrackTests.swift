import Accelerate
import CoreGraphics
import CoreText
import Foundation
import HALOutput
import Metadata
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The director over a real track (ADR 0248): `VISUALIZER_TRACK` names an audio file, which
/// is decoded with the app's decoder, mixed to mono at the tap's rate and fed to the live
/// analysis and the director at 120 frames a second, as the view would, without drawing. It
/// writes a timeline, a summary and a chart of the intensity, the character, the tempo, the
/// directed values and every event against the track's time, under
/// `.build/visualizer-track/<file name>/`. `VISUALIZER_RENDER` steps the flock on the GPU too,
/// at 300k particles or `VISUALIZER_PARTICLES`, so the director hears the occupancy and the lit share as in the app, and
/// the lit share and the contrast go in the timeline and the chart. `VISUALIZER_STILLS`, which renders, draws
/// stills: `looks` for one a few seconds after each change of look, or seconds,
/// comma-separated. `VISUALIZER_DRAW`, which renders, draws every frame, as the app does, so
/// the trails build up, and reads the frame back twice a second for the share of it near white
/// (ADR 0252). The seed is the track's, as the app gives it, or `VISUALIZER_SEED`. The
/// file is mapped first, as the app maps it, and the director plans from the map with the
/// track's time as the played position (ADR 0249), from `VISUALIZER_MAP_AT` seconds in, or
/// never with `VISUALIZER_MAP_AT=none`. `VISUALIZER_FPS` runs it at another frame rate. The
/// files are the owner's, read only; nothing derived from their audio but these measures is
/// written.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_TRACK"] != nil), .serialized)
struct FlockTrackTests {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = environment["VISUALIZER_FPS"].flatMap(Double.init) ?? 120
    static let stillParticles = environment["VISUALIZER_PARTICLES"].flatMap(Int.init) ?? 300_000
    static let drawsAll = environment["VISUALIZER_DRAW"] != nil
    /// A still after a change of look waits this long, so the change has eased.
    static let stillDelay = 4.0
    /// When the map is handed over, nil for never.
    static let mapAt: Double? = {
        guard let text = environment["VISUALIZER_MAP_AT"] else { return 0 }
        return text == "none" ? nil : Double(text)
    }()

    /// The features of a decoded file, a frame at a time, as the tap and the live analysis
    /// give them: the channels' mean at the file's rate, which the tap keeps for 44.1 and
    /// 48 kHz.
    final class TrackFeatures {
        static let readFrames = 4096
        let rateHz: Double
        let durationSeconds: Double
        private let decoder: FileDecoder
        private let channels: Int
        let analyzer = LiveAnalyzer()
        private var interleaved: [Float]
        private var mono: [Float]
        private var fed = 0

        init(url: URL) throws {
            decoder = try FileDecoder(url: url)
            let format = decoder.fileFormat
            rateHz = format.mSampleRate
            channels = Int(format.mChannelsPerFrame)
            // The tap divides a rate from 88.2 kHz up, which this doesn't.
            try #require(rateHz < 2 * 44_100, "the tap would decimate \(rateHz) Hz")
            try decoder.setOutputFormat(
                clientFormat(rateHz: rateHz, channels: channels, integer: false))
            durationSeconds = Double(decoder.lengthFrames) / rateHz
            interleaved = [Float](repeating: 0, count: Self.readFrames * channels)
            mono = [Float](repeating: 0, count: Self.readFrames)
        }

        /// The features once the file up to `seconds` has played; nil past its end.
        func features(through seconds: Double) throws -> LiveFeatures? {
            var need = Int(seconds * rateHz) - fed
            while need > 0 {
                let frames = min(need, Self.readFrames)
                let got = try interleaved.withUnsafeMutableBytes {
                    try Int(decoder.read(into: $0.baseAddress!, frames: UInt32(frames)))
                }
                if got == 0 { return nil }
                // The channels' mean, with vDSP: a loop over samples in a debug build would
                // take most of the run.
                interleaved.withUnsafeBufferPointer { samples in
                    mono.withUnsafeMutableBufferPointer { mono in
                        let count = vDSP_Length(got)
                        let stride = vDSP_Stride(channels)
                        vDSP_mmov(
                            samples.baseAddress!, mono.baseAddress!, 1, count, vDSP_Length(stride),
                            1)
                        for channel in 1..<max(channels, 1) {
                            vDSP_vadd(
                                samples.baseAddress! + channel, stride, mono.baseAddress!, 1,
                                mono.baseAddress!, 1, count)
                        }
                        var share = 1 / Float(channels)
                        vDSP_vsmul(mono.baseAddress!, 1, &share, mono.baseAddress!, 1, count)
                    }
                }
                mono.withUnsafeBufferPointer {
                    analyzer.add(UnsafeBufferPointer(rebasing: $0[..<got]), sampleRateHz: rateHz)
                }
                fed += got
                need -= got
            }
            return analyzer.features
        }
    }

    /// One frame of the run.
    struct Sample {
        var time: Float
        var level: Float
        var low: Float
        /// The onsets a second of all three groups, as the intensity counts them.
        var onsetRate: Float
        var value: Float
        var swell: Float
        var fast: Float
        /// The fast intensity's rise over its trough, which an entrance needs.
        var rise: Float
        var drive: Float
        var traits: TrackCharacter.Traits
        var paceScale: Float
        var bpm: Float
        var isLocked: Bool
        var isBreakdown: Bool
        var topSpeed: Float
        var spread: Float
        var light: Float
        var kick: Float
        /// How far the flock is prepared for a planned event.
        var preparation: Float
        /// The share of the frame lit, and the contrast of its cells, from the GPU's last count,
        /// in a rendered run.
        var lit: Float?
        var contrast: Float?
        /// The share of the drawn frame near white, read back, in a run that draws every frame.
        var white: Float?
        /// The slow trails' light and the share of particles that leave one.
        var trail: Float
        var trailShare: Float
        /// The melody's note, its confidence, whether its palette is the look's, and whether
        /// the camera cut (ADR 0250).
        var note: Int?
        var confidence: Float
        var hue: Float
        var melody: Bool
        var cut: Bool
        /// A low onset from the analysis, and one in what the flock follows.
        var lowOnset: Bool
        var kicked: Bool
        var beatBegan: Bool
        /// The piano confidence and the glints' summed light (ADR 0253).
        var piano: Float = 0
        var glint: Float = 0
        /// The directed values of `watched`, in its order.
        var directed: [Float] = []
        /// The color (ADR 0258): the layers' presence (kick, hats, bass, synths), the kick the
        /// color follows, gated by the calm, the frame `Colorist` gave, the key's tonic, mode
        /// and confidence, the hats' rate, and whether chain lightning struck this frame.
        var layers = SIMD4<Float>.zero
        var colorKick: Float = 0
        var color = Colorist.Frame.neutral
        var tonic: Int?
        var isMinor = false
        var keyConfidence: Float = 0
        var hatRate: Float = 0
        var struck = false
    }

    struct Marker {
        enum Kind: String { case burst, comet, drop, entrance, surge, look, swell }
        var time: Float
        var kind: Kind
        var text: String
    }

    struct Run {
        var track: VisualizedTrack
        var rateHz: Double
        var samples: [Sample] = []
        var markers: [Marker] = []
        var log: [String] = []
        var looks: [(time: Float, look: Look)] = []
        var map: SongMap?
        /// The struck notes the analysis heard (ADR 0253).
        var notes: [(seconds: Double, key: Int, strength: Float)] = []
        /// A rendered run's particle speeds every 2 s: the spread from the 10th to the 90th
        /// percentile over the median (ADR 0266).
        var speedSpreads: [Float] = []
    }

    /// The tests' generated stand-ins, by the name `VISUALIZER_TRACK` gives instead of a file.
    static let standIns: [String: @Sendable (Double) -> LiveFeatures] = [
        "pattern": TestPattern.at, "ambient": DirectorTests.ambient, "hard": DirectorTests.hard,
    ]
    static let standInSeconds = 300.0

    static var url: URL { URL(fileURLWithPath: environment["VISUALIZER_TRACK"]!) }
    static var folder: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/visualizer-track")
            .appendingPathComponent(url.deletingPathExtension().lastPathComponent)
    }
    /// The seed the app would give `track` at the epoch, so each track picks its own looks.
    static func seed(_ track: VisualizedTrack) -> UInt32 {
        environment["VISUALIZER_SEED"].flatMap { UInt32($0) }
            ?? Director.seed(track, at: Date(timeIntervalSince1970: 0))
    }

    /// The track as the app would hand it to the visualizer, from the app's metadata reader.
    static func track(at url: URL) throws -> VisualizedTrack {
        let tags = try readMetadata(at: url).metadata.tags
        return VisualizedTrack(
            title: tags.title ?? url.lastPathComponent, artist: tags.artist, genre: tags.genre,
            styles: tags.mood)
    }

    @Test func runTheDirectorOverATrack() throws {
        let started = Date()
        // Before the run, which writes its stills there.
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let run = try Self.direct(Self.url)
        let elapsed = Date().timeIntervalSince(started)
        let summary = Self.summary(run) + String(format: "run took %.1f s\n", elapsed)
        print(summary)
        try summary.write(
            to: Self.folder.appendingPathComponent("summary.txt"), atomically: true,
            encoding: .utf8)
        try Self.timeline(run).write(
            to: Self.folder.appendingPathComponent("timeline.txt"), atomically: true,
            encoding: .utf8)
        try FlockClipTests.writePNG(
            Self.chart(run), to: Self.folder.appendingPathComponent("chart.png"))
        // The intensities at 20 a second, to tune the rules by.
        try run.samples.enumerated().filter { $0.offset % 6 == 0 }.map {
            String(
                format: "%.2f %.3f %.3f %.3f %d", $0.element.time, $0.element.fast,
                $0.element.swell, $0.element.value, $0.element.beatBegan ? 1 : 0)
        }.joined(separator: "\n").write(
            to: Self.folder.appendingPathComponent("intensity.txt"), atomically: true,
            encoding: .utf8)
        // The melody's note, confidence and hue at 10 a second, to judge the hue by the tune.
        try run.samples.enumerated().filter { $0.offset % 12 == 0 }.map {
            String(
                format: "%.1f %@ %.2f %.3f %@", $0.element.time,
                $0.element.note.map { Self.noteNames[$0] } ?? "- ", $0.element.confidence,
                $0.element.hue, $0.element.melody ? "M" : "-")
        }.joined(separator: "\n").write(
            to: Self.folder.appendingPathComponent("melody.txt"), atomically: true,
            encoding: .utf8)
        // The low onsets' times, to judge the tempo by.
        try run.samples.filter(\.lowOnset).map { String(format: "%.3f", $0.time) }
            .joined(separator: "\n").write(
                to: Self.folder.appendingPathComponent("low-onsets.txt"), atomically: true,
                encoding: .utf8)
    }

    /// The live analysis and the director over the file at `url`, frame by frame, through the
    /// renderer when the run renders.
    static func direct(_ url: URL, rendering: Bool = true) throws -> Run {
        // A stand-in's name runs it for `standInSeconds` instead, to set beside the tracks.
        let standIn = standIns[url.lastPathComponent]
        let source = try standIn == nil ? TrackFeatures(url: url) : nil
        source?.analyzer.struckNotes.heard = []
        let track =
            try standIn == nil
            ? track(at: url)
            : VisualizedTrack(title: url.lastPathComponent, artist: nil, genre: nil)
        var run = Run(track: track, rateHz: source?.rateHz ?? fps)
        let base = try settings()
        var director = Director(seed: seed(track))
        director.startTrack(track, seed: seed(track))
        run.map = try standIn == nil && mapAt != nil ? mapFile(at: url) : nil
        let stills =
            rendering ? try environment["VISUALIZER_STILLS"].map { try stillFrames($0) } : nil
        let renders =
            rendering && (stills != nil || drawsAll || environment["VISUALIZER_RENDER"] != nil)
        let renderer = renders ? try renderer(for: run) : nil
        let target = try renderer?.makeTarget(
            width: FlockClipTests.width, height: FlockClipTests.height)
        var commands = renderer?.makeCommandBuffer()
        var shaping = AudioShaping()
        var written = director.log.written
        run.log += director.log.lines
        var lastLow: Float = 0
        var lastKick: Float = 0
        var white: Float?
        var frame = 0
        run.looks.append((0, director.looks.look))
        while true {
            frame += 1
            let time = Double(frame) / fps
            let heard =
                try standIn.map { time < standInSeconds ? $0(time) : nil }
                ?? source?.features(through: time)
            guard let live = heard else { break }
            if let map = run.map, frame == Int((mapAt ?? 0) * fps) + 1 { director.useMap(map) }
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            let beats = director.clock.beats
            let look = director.looks.look
            let direction: Direction
            if let renderer, let target {
                if run.map != nil { renderer.songPosition = SongPosition(seconds: time, seeks: 0) }
                (direction, white) = try step(
                    renderer, features: features, frame: frame, still: stills?.contains(frame),
                    into: target, commands: &commands)
                director = renderer.director
                if frame % 240 == 0, stills?.contains(frame) != true, !drawsAll {
                    let speeds = try renderer.readVelocities().map {
                        ($0.x * $0.x + $0.y * $0.y + $0.z * $0.z).squareRoot()
                    }.sorted()
                    let median = speeds[speeds.count / 2]
                    run.speedSpreads.append(
                        (speeds[speeds.count * 9 / 10] - speeds[speeds.count / 10])
                            / max(median, 1e-5))
                }
            } else {
                direction = director.step(
                    features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                    position: run.map == nil ? nil : time)
            }
            var low: Float = 0
            for band in Orbs.lowBands { low += features.bands[band] }
            let lowOnset = FlockEvents.isOnset(features.onsets[0], after: lastLow)
            lastLow = features.onsets[0]
            // The low onset the flock follows: the director's on the beat when it gives one.
            let kick = direction.lowOnset ?? features.onsets[0]
            let kicked = FlockEvents.isOnset(kick, after: lastKick)
            lastKick = kick
            let t = Float(time)
            run.samples.append(
                Sample(
                    time: t, level: features.level, low: low / Float(Orbs.lowBands.count),
                    onsetRate: director.intensity.onsetRate,
                    value: director.intensity.value, swell: director.intensity.swell,
                    fast: director.intensity.fast, rise: director.intensity.rise,
                    drive: director.drive,
                    traits: director.character.traits, paceScale: director.character.paceScale,
                    bpm: director.clock.bpm, isLocked: director.clock.isLocked,
                    isBreakdown: director.cues.isBreakdown, topSpeed: direction.topSpeed,
                    spread: direction.spread, light: direction.light, kick: direction.kick,
                    preparation: director.preparation, lit: renderer?.litShare,
                    contrast: renderer?.contrast, white: white,
                    trail: direction.ambience.trail, trailShare: direction.ambience.trailShare,
                    note: director.melody.note, confidence: director.melody.confidence,
                    hue: director.melody.hue,
                    melody: director.looks.look.palette == .melody, cut: direction.camera.cut,
                    lowOnset: lowOnset, kicked: kicked,
                    beatBegan: director.clock.beats != beats, piano: features.piano,
                    glint: (0..<4).reduce(0) { $0 + direction.glints[4 * $1 + 2] },
                    directed: Self.watched.map { direction.value(of: $0) ?? .nan },
                    layers: director.colorist.layers.presence,
                    colorKick: director.colorist.kick, color: direction.color,
                    tonic: director.colorist.key.tonic, isMinor: director.colorist.key.isMinor,
                    keyConfidence: director.colorist.key.confidence,
                    hatRate: features.accents.hiHatRate,
                    struck: (renderer?.lightning.seedPulse ?? 0) > 0.5))
            if direction.burst > 0 {
                let reason =
                    if case .burst(let reason)? = direction.event { reason.rawValue } else { "" }
                run.markers.append(Marker(time: t, kind: .burst, text: reason))
            }
            if direction.comet > 0 { run.markers.append(Marker(time: t, kind: .comet, text: "")) }
            switch direction.event {
            case .cue(.drop)?: run.markers.append(Marker(time: t, kind: .drop, text: ""))
            case .cue(.surge)?: run.markers.append(Marker(time: t, kind: .surge, text: ""))
            case .entrance?: run.markers.append(Marker(time: t, kind: .entrance, text: ""))
            case .swell?: run.markers.append(Marker(time: t, kind: .swell, text: ""))
            default: break
            }
            if director.looks.look != look {
                let now = director.looks.look
                run.looks.append((t, now))
                run.markers.append(
                    Marker(
                        time: t, kind: .look,
                        text: "\(now.formation.rawValue)/\(now.palette.rawValue)"))
            }
            if director.log.written != written {
                run.log += director.log.lines(after: written) ?? ["(log lines lost)"]
                written = director.log.written
            }
        }
        commands?.commit()
        run.notes = source?.analyzer.struckNotes.heard ?? []
        return run
    }

    static func settings() throws -> TuningValues {
        try environment["VISUALIZER_SETTINGS"].map {
            try VisualizerSettings(contentsOf: URL(fileURLWithPath: $0)).values
        } ?? TuningValues()
    }

    // MARK: The summary

    /// The directed values the summary spreads, besides the ones it always has.
    static let watched: [Tune] = [
        .swarmJitter, .speedSpread, .burstIntensity, .cometIntensity, .macroEvents,
        .fieldTakeovers, .excitationWaves, .slimeTrails, .planetGravity,
    ]

    static func summary(_ run: Run) -> String {
        let samples = run.samples
        let end = samples.last?.time ?? 0
        var text = "track: \(run.track.description)\n"
        if let map = run.map {
            let plan = SongPlan(map: map, families: [], phraseBeats: 16)
            text += "map: \(plan.summary), from \(mapAt ?? 0) s\n"
            text += String(
                format: "map character: calm %.2f hard %.2f pace %.2f drops %.2f\n",
                map.character.calm, map.character.hardness, map.character.pace,
                map.character.drops)
            for (index, section) in map.sections.enumerated() {
                text += String(
                    format: "  %2d %@ %@ intensity %.2f%@\n", index,
                    clock(Float(section.startSeconds)),
                    section.kind.rawValue, section.intensity,
                    plan.events.first { $0.section == index }.map { ", " + $0.description } ?? "")
            }
        } else {
            text += "no map\n"
        }
        text += String(
            format: "length %.1f s at %.0f Hz, seed %u\n", end, run.rateHz, seed(run.track))
        if let lock = samples.first(where: \.isLocked) {
            let locked = samples.filter { $0.time >= lock.time }
            let share = Float(locked.filter(\.isLocked).count) / Float(max(locked.count, 1))
            let bpms = locked.filter(\.isLocked).map(\.bpm).sorted()
            text += String(
                format: "tempo locks at %.1f s at %.1f BPM; locked %.0f%% after; median %.1f BPM\n",
                lock.time, lock.bpm, share * 100, bpms[bpms.count / 2])
        } else {
            text += "tempo never locks\n"
        }
        for at: Float in [5, 10, 20, 30, 60, 120, end] {
            guard let sample = samples.last(where: { $0.time <= at }) else { continue }
            text += String(format: "character at %6.1f s: %@\n", at, sample.traits.description)
        }
        func first(_ what: String, _ test: (Sample) -> Bool) {
            let found = samples.first(where: test)
            text +=
                "\(what): " + (found.map { String(format: "%.1f s", $0.time) } ?? "never") + "\n"
        }
        // Hard halfway across the cuts' range.
        let hard = (LookDirector.hardCuts.lowerBound + LookDirector.hardCuts.upperBound) / 2
        first(String(format: "hard (over %.2f) from", hard)) { $0.traits.hardness > hard }
        first(String(format: "calm (over %.2f) from", LookDirector.calmLooks)) {
            $0.traits.calm > LookDirector.calmLooks
        }
        let settled = samples.filter { $0.time >= 20 }
        func spread(_ name: String, _ value: (Sample) -> Float) {
            let values = settled.map(value).sorted()
            guard !values.isEmpty else { return }
            func at(_ share: Double) -> Float { values[Int(Double(values.count - 1) * share)] }
            text += String(
                format: "%@: min %.2f p5 %.2f p50 %.2f p95 %.2f max %.2f mean %.2f\n", name,
                values[0], at(0.05), at(0.5), at(0.95), values.last!,
                values.reduce(0, +) / Float(values.count))
        }
        text += "from 20 s on:\n"
        spread("  intensity", \.value)
        spread("  swell", \.swell)
        spread("  fast", \.fast)
        spread("  rise", \.rise)
        spread("  drive", \.drive)
        spread("  level", \.level)
        spread("  low", \.low)
        spread("  onsets a second", \.onsetRate)
        spread("  top speed", \.topSpeed)
        spread("  pace scale", \.paceScale)
        spread("  light stops") { log2($0.light) }
        spread("  spread", \.spread)
        spread("  kick weight", \.kick)
        for (index, tune) in watched.enumerated() {
            spread("  \(tune)") { $0.directed[index] }
        }
        // The kick on the beat: the share of beats, while locked, with a low onset within
        // 0.15 of a beat of it, and the kick weight at those onsets.
        var beatsLocked = 0
        var beatsKicked = 0
        var kicks: [Float] = []
        for (index, sample) in samples.enumerated() where sample.isLocked && sample.beatBegan {
            beatsLocked += 1
            let reach = Int(Double(0.15 * 60 / sample.bpm) * fps)
            let window = samples[max(index - reach, 0)...min(index + reach, samples.count - 1)]
            if let hit = window.first(where: \.kicked) {
                beatsKicked += 1
                kicks.append(hit.kick)
            }
        }
        text += String(
            format:
                "beats while locked %d, with a kick the flock follows %.0f%%, kick weight there %.2f; kicks off the beat a beat %.2f\n",
            beatsLocked, Float(beatsKicked) / Float(max(beatsLocked, 1)) * 100,
            kicks.reduce(0, +) / Float(max(kicks.count, 1)),
            Float(samples.filter { $0.isLocked && $0.kicked }.count - beatsKicked)
                / Float(max(beatsLocked, 1)))
        for kind in [Marker.Kind.burst, .swell, .comet, .drop, .entrance, .surge] {
            let found = run.markers.filter { $0.kind == kind }
            text +=
                "\(kind.rawValue)s \(found.count): "
                + found.map {
                    Self.clock($0.time) + ($0.text.isEmpty ? "" : " \($0.text)")
                }.joined(separator: ", ") + "\n"
        }
        let lits = settled.compactMap(\.lit).sorted()
        if !lits.isEmpty {
            func under(_ line: Float) -> Float {
                Float(lits.filter { $0 < line }.count) / Float(lits.count)
            }
            text += String(
                format:
                    "lit share: p5 %.2f p50 %.2f p95 %.2f; under 0.4 %.0f%%, 0.5 %.0f%%, 0.6 %.0f%%\n",
                lits[lits.count / 20], lits[lits.count / 2], lits[lits.count * 19 / 20],
                under(0.4) * 100, under(0.5) * 100, under(0.6) * 100)
        }
        let whites = settled.compactMap(\.white).sorted()
        if !whites.isEmpty {
            func over(_ line: Float) -> Float {
                Float(whites.filter { $0 > line }.count) / Float(whites.count)
            }
            text += String(
                format:
                    "near-white share: p50 %.3f p95 %.3f max %.3f mean %.3f; over 0.1 %.0f%%, 0.25 %.0f%%, 0.5 %.0f%%\n",
                whites[whites.count / 2], whites[whites.count * 19 / 20], whites.last!,
                whites.reduce(0, +) / Float(whites.count), over(0.1) * 100, over(0.25) * 100,
                over(0.5) * 100)
        }
        let contrasts = settled.compactMap(\.contrast).sorted()
        if !contrasts.isEmpty {
            text += String(
                format: "contrast: p5 %.2f p50 %.2f p95 %.2f\n", contrasts[contrasts.count / 20],
                contrasts[contrasts.count / 2], contrasts[contrasts.count * 19 / 20])
        }
        let trailing = settled.filter { $0.trail > 0.05 }
        text += String(
            format:
                "slow trails on %.0f%% of the time, light p50 %.2f, share of particles p50 %.2f\n",
            Float(trailing.count) / Float(max(settled.count, 1)) * 100,
            trailing.map(\.trail).sorted().dropFirst(trailing.count / 2).first ?? 0,
            trailing.map { $0.trailShare }.sorted().dropFirst(trailing.count / 2).first ?? 0)
        let entries = zip(samples, samples.dropFirst()).filter { !$0.melody && $1.melody }.count
        text += String(
            format:
                "melody palette in use %.1f%% of the time, %d times; confidence p50 %.2f p95 %.2f, over %.1f for %.0f%%\n",
            Float(settled.filter(\.melody).count) / Float(max(settled.count, 1)) * 100, entries,
            settled.map(\.confidence).sorted().dropFirst(settled.count / 2).first ?? 0,
            settled.map(\.confidence).sorted().dropFirst(settled.count * 19 / 20).first ?? 0,
            Melody.clear,
            Float(settled.filter { $0.confidence >= Melody.clear }.count)
                / Float(max(settled.count, 1)) * 100)
        let pianos = settled.map(\.piano).sorted()
        text += String(
            format:
                "struck notes %d (%.2f a second); piano confidence p50 %.2f p90 %.2f, over %.1f %.0f%%; glints on %.0f%% of the time\n",
            run.notes.count, Double(run.notes.count) / Double(max(end, 1)),
            pianos.dropFirst(pianos.count / 2).first ?? 0,
            pianos.dropFirst(pianos.count * 9 / 10).first ?? 0, PianoKeys.sure,
            Float(settled.filter { $0.piano >= PianoKeys.sure }.count)
                / Float(max(settled.count, 1)) * 100,
            Float(settled.filter { $0.glint > 0 }.count) / Float(max(settled.count, 1)) * 100)
        text += Self.colorSummary(samples, settled: settled)
        let spreads = run.speedSpreads.sorted()
        if !spreads.isEmpty {
            text += String(
                format:
                    "speed spread (p10 to p90 over the median, every 2 s): p10 %.2f p50 %.2f p90 %.2f\n",
                spreads[spreads.count / 10], spreads[spreads.count / 2],
                spreads[spreads.count * 9 / 10])
        }
        let cuts = samples.filter(\.cut).map(\.time)
        text +=
            "camera cuts \(cuts.count): "
            + cuts.prefix(40).map { Self.clock($0) }.joined(
                separator: ", ") + (cuts.count > 40 ? ", ..." : "") + "\n"
        let changes = run.looks.map(\.time) + [end]
        let longest = zip(changes, changes.dropFirst()).map { $1 - $0 }.max() ?? end
        text += String(
            format: "look changes %d, longest stretch without one %@\n", run.looks.count - 1,
            Self.clock(longest))
        text += "looks:\n"
        for (time, look) in run.looks { text += "  \(Self.clock(time))  \(look.description)\n" }
        return text
    }

    /// The color's lines of the summary (ADR 0258): when each layer first came in and how
    /// long it was in, the hats' rate, the richness and accents, the key and how often its mode
    /// flipped, the warmth, and the lightning's strikes.
    static func colorSummary(_ samples: [Sample], settled: [Sample]) -> String {
        var text = ""
        let names = ["kick", "hats", "bass", "synths"]
        for (index, name) in names.enumerated() {
            let entry = samples.first { $0.layers[index] > 0.5 }
            let share = Float(settled.filter { $0.layers[index] > 0.5 }.count)
            text += String(
                format: "layer %@: in from %@, in %.0f%% of the time\n", name,
                entry.map { clock($0.time) } ?? "never", share / Float(max(settled.count, 1)) * 100)
        }
        text += String(
            format: "kick the color follows, gated by the calm: in %.0f%% of the time\n",
            Float(settled.filter { $0.colorKick > 0.5 }.count) / Float(max(settled.count, 1))
                * 100)
        let rates = settled.map(\.hatRate).filter { $0 > 0 }.sorted()
        text += String(
            format:
                "hats rate (hits a second) p10 %.2f p50 %.2f p90 %.2f; at %.1f or more %.0f%%\n",
            rates.dropFirst(rates.count / 10).first ?? 0,
            rates.dropFirst(rates.count / 2).first ?? 0,
            rates.dropFirst(rates.count * 9 / 10).first ?? 0, ElementLayers.hatRate,
            Float(settled.filter { $0.hatRate >= ElementLayers.hatRate }.count)
                / Float(max(settled.count, 1)) * 100)
        func spread(_ name: String, _ value: (Sample) -> Float) {
            let values = settled.map(value).sorted()
            guard !values.isEmpty else { return }
            func at(_ share: Double) -> Float { values[Int(Double(values.count - 1) * share)] }
            text += String(
                format: "%@: p5 %.2f p50 %.2f p95 %.2f\n", name, at(0.05), at(0.5), at(0.95))
        }
        spread("richness", \.color.richness)
        spread("accents (summed share)") { $0.color.accents.sum() }
        spread("warmth", \.color.warmth)
        spread("key confidence", \.keyConfidence)
        spread("key pull", \.color.keyPull)
        var keys: [String: Int] = [:]
        for sample in settled where sample.keyConfidence > 0.3 {
            guard let tonic = sample.tonic else { continue }
            let name = noteNames[tonic].trimmingCharacters(in: .whitespaces)
            keys[name + (sample.isMinor ? "m" : ""), default: 0] += 1
        }
        let top = keys.sorted { $0.value > $1.value }.prefix(4)
        text +=
            "keys (confidence over 0.3): "
            + top.map {
                String(
                    format: "%@ %.0f%%", $0.key,
                    Float($0.value) / Float(max(settled.count, 1)) * 100)
            }.joined(separator: ", ") + "\n"
        let flips = zip(settled, settled.dropFirst()).filter {
            $0.tonic != nil && $1.tonic != nil && $0.isMinor != $1.isMinor
        }.count
        let minutes = Float((settled.last?.time ?? 0) - (settled.first?.time ?? 0)) / 60
        text += String(
            format: "mode flips %d (%.1f a minute)\n", flips, Float(flips) / max(minutes, 1e-3))
        let strikes = samples.filter(\.struck).map(\.time)
        text +=
            "lightning strikes \(strikes.count): "
            + strikes.prefix(20).map { clock($0) }.joined(separator: ", ") + "\n"
        return text
    }

    static let noteNames = ["C ", "C#", "D ", "D#", "E ", "F ", "F#", "G ", "G#", "A ", "A#", "B "]

    static func clock(_ seconds: Float) -> String {
        String(format: "%d:%04.1f", Int(seconds / 60), seconds.truncatingRemainder(dividingBy: 60))
    }

    /// Every second's values, then the director's log.
    static func timeline(_ run: Run) -> String {
        var text =
            "time     int  swell fast drive level low   hard pace drops calm  slow  BPM    lk bd top    light spread kick  lit   cntr  white trail share note conf mel piano glint K H B S rich acc  key conf warm notes\n"
        for sample in run.samples where Int(sample.time * Float(fps)) % Int(fps) == 0 {
            text += String(
                format:
                    "%@  %.2f %.2f  %.2f %.2f  %.2f  %.2f  %.2f %.2f %.2f  %.2f  %.2f  %5.1f  %@  %@  %5.2f  %+.2f  %.2f   %.2f  %@  %@  %@  %.2f  %.2f  %@  %.2f %@  %.2f  %.2f  %@  %.2f %.2f  %@ %.2f %.2f  %@\n",
                clock(sample.time).padding(toLength: 7, withPad: " ", startingAt: 0),
                sample.value, sample.swell, sample.fast, sample.drive, sample.level, sample.low,
                sample.traits.hardness, sample.traits.pace, sample.traits.drops,
                sample.traits.calm, sample.paceScale, sample.bpm, sample.isLocked ? "L" : "-",
                sample.isBreakdown ? "B" : "-", sample.topSpeed, log2(sample.light),
                sample.spread, sample.kick, sample.lit.map { String(format: "%.2f", $0) } ?? "-",
                sample.contrast.map { String(format: "%.2f", $0) } ?? "-",
                sample.white.map { String(format: "%.3f", $0) } ?? "-  ", sample.trail,
                sample.trailShare,
                sample.note.map { Self.noteNames[$0] } ?? "-", sample.confidence,
                sample.melody ? "M" : "-", sample.piano, sample.glint,
                (0..<4).map { sample.layers[$0] > 0.5 ? "1" : "0" }.joined(separator: " "),
                sample.color.richness, sample.color.accents.sum(),
                sample.tonic.map {
                    noteNames[$0].trimmingCharacters(in: .whitespaces) + (sample.isMinor ? "m" : "")
                }?.padding(toLength: 3, withPad: " ", startingAt: 0) ?? "-  ",
                sample.keyConfidence, sample.color.warmth,
                run.notes.filter {
                    $0.seconds >= Double(sample.time) - 1 && $0.seconds < Double(sample.time)
                }
                .map {
                    Self.noteNames[$0.key % 12].trimmingCharacters(in: .whitespaces)
                        + "\($0.key / 12 - 1)"
                }
                .joined(separator: " "))
        }
        text += "\nlog:\n" + run.log.joined(separator: "\n") + "\n"
        return text
    }

    // MARK: The chart

    /// Lanes over the track's time: the intensity, the character, the tempo and level, and the
    /// directed values, with breakdowns shaded and every event marked.
    static func chart(_ run: Run) throws -> CGImage {
        let width = 3200
        let laneHeight = 300
        let lanes = 4
        let top = 70
        let left = 70
        let height = top + lanes * (laneHeight + 30) + 40
        let context = try FlockClipTests.srgbContext(width: width, height: height)
        let end = CGFloat(max(run.samples.last?.time ?? 1, 1))
        let plotWidth = CGFloat(width - left - 20)
        func x(_ time: Float) -> CGFloat { CGFloat(left) + CGFloat(time) / end * plotWidth }
        // Core Graphics counts y from the bottom; lane 0 is the top one.
        func laneBottom(_ lane: Int) -> CGFloat {
            CGFloat(height - top - (lane + 1) * laneHeight - lane * 30)
        }
        func y(_ lane: Int, _ value: Float) -> CGFloat {
            laneBottom(lane) + CGFloat(min(max(value, 0), 1)) * CGFloat(laneHeight)
        }
        context.setFillColor(CGColor(gray: 0.06, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        func label(
            _ text: String, _ px: CGFloat, _ py: CGFloat, _ color: CGColor, size: CGFloat = 16
        ) {
            let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
            let attributed = NSAttributedString(
                string: text,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ])
            let line = CTLineCreateWithAttributedString(attributed)
            context.textPosition = CGPoint(x: px, y: py)
            CTLineDraw(line, context)
        }
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
            CGColor(red: r, green: g, blue: b, alpha: 1)
        }
        let white = color(0.95, 0.95, 0.95)
        let gray = color(0.45, 0.45, 0.45)
        label(run.track.description, CGFloat(left), CGFloat(height - 30), white, size: 22)
        // Lanes, breakdowns and minute lines.
        for lane in 0..<lanes {
            context.setFillColor(CGColor(gray: 0.11, alpha: 1))
            context.fill(
                CGRect(
                    x: CGFloat(left), y: laneBottom(lane), width: plotWidth,
                    height: CGFloat(laneHeight)))
            context.setFillColor(CGColor(gray: 0.22, alpha: 1))
            var start: Float?
            for sample in run.samples {
                if sample.isBreakdown, start == nil { start = sample.time }
                if !sample.isBreakdown, let from = start {
                    context.fill(
                        CGRect(
                            x: x(from), y: laneBottom(lane),
                            width: max(x(sample.time) - x(from), 1),
                            height: CGFloat(laneHeight)))
                    start = nil
                }
            }
        }
        let minuteStep: Float = end > 1200 ? 300 : 60
        for minute in stride(from: Float(0), through: Float(end), by: minuteStep) {
            context.setStrokeColor(CGColor(gray: 0.3, alpha: 1))
            context.setLineWidth(1)
            context.move(to: CGPoint(x: x(minute), y: laneBottom(lanes - 1)))
            context.addLine(to: CGPoint(x: x(minute), y: y(0, 1)))
            context.strokePath()
            label("\(Int(minute / 60)) min", x(minute) + 3, laneBottom(lanes - 1) - 20, gray)
        }
        // Thin the samples to about two a pixel.
        let stride = max(run.samples.count / (2 * Int(plotWidth)), 1)
        func plot(
            _ lane: Int, _ color: CGColor, width lineWidth: CGFloat = 2, _ value: (Sample) -> Float?
        ) {
            context.setStrokeColor(color)
            context.setLineWidth(lineWidth)
            var drawing = false
            for index in Swift.stride(from: 0, to: run.samples.count, by: stride) {
                let sample = run.samples[index]
                guard let v = value(sample) else {
                    drawing = false
                    continue
                }
                let point = CGPoint(x: x(sample.time), y: y(lane, v))
                if drawing { context.addLine(to: point) } else { context.move(to: point) }
                drawing = true
            }
            context.strokePath()
        }
        func guide(_ lane: Int, _ value: Float) {
            context.setStrokeColor(CGColor(gray: 0.3, alpha: 1))
            context.setLineWidth(1)
            context.move(to: CGPoint(x: CGFloat(left), y: y(lane, value)))
            context.addLine(to: CGPoint(x: CGFloat(left) + plotWidth, y: y(lane, value)))
            context.strokePath()
        }
        func legend(_ lane: Int, _ items: [(String, CGColor)]) {
            var px = CGFloat(left) + 6
            for (name, color) in items {
                label(name, px, y(lane, 1) + 6, color)
                px += CGFloat(name.count) * 9 + 24
            }
        }
        let yellow = color(1, 0.85, 0.2)
        let blue = color(0.35, 0.6, 1)
        let red = color(1, 0.3, 0.25)
        let cyan = color(0.3, 0.9, 0.95)
        let green = color(0.4, 0.9, 0.4)
        let magenta = color(0.95, 0.4, 0.95)
        let orange = color(1, 0.6, 0.15)
        // 0: the intensity.
        guide(0, Director.quietIntensity)
        guide(0, Director.loudIntensity)
        plot(0, gray, width: 1) { $0.fast }
        plot(0, blue) { $0.swell }
        plot(0, white) { $0.value }
        plot(0, yellow, width: 1.5) { $0.drive }
        legend(0, [("intensity", white), ("swell", blue), ("fast", gray), ("drive", yellow)])
        // 1: the character and the pace.
        guide(1, 0.6)
        plot(1, red) { $0.traits.hardness }
        plot(1, cyan) { $0.traits.calm }
        plot(1, green) { $0.traits.pace }
        plot(1, magenta) { $0.traits.drops }
        plot(1, white, width: 1.5) { $0.paceScale }
        plot(1, orange, width: 1.5) { $0.piano }
        plot(1, yellow, width: 1) { min($0.glint, 1) }
        legend(
            1,
            [
                ("hardness", red), ("calm", cyan), ("pace", green), ("drops", magenta),
                ("pace scale", white), ("piano", orange), ("glints", yellow),
            ])
        // 2: the tempo, 60 to 190 BPM, where locked, and the level and low bands.
        plot(2, color(0.6, 0.45, 0.3), width: 1) { $0.low }
        plot(2, gray, width: 1) { $0.level }
        plot(2, white, width: 2.5) { $0.isLocked ? ($0.bpm - 60) / 130 : nil }
        legend(
            2, [("BPM locked (60-190)", white), ("level", gray), ("low", color(0.6, 0.45, 0.3))])
        // 3: the directed values: the top speed against the Tune's range, the light in
        // stops from -2 to 2, the spread and the kick weight.
        let speedRange = Tune.topSpeed.range
        plot(3, green) {
            Float(
                (Double($0.topSpeed) - speedRange.lowerBound)
                    / (speedRange.upperBound - speedRange.lowerBound))
        }
        plot(3, yellow) { (log2($0.light) + 2) / 4 }
        plot(3, blue) { $0.spread }
        plot(3, red, width: 1) { $0.kick }
        plot(3, magenta, width: 1.5) { $0.preparation }
        plot(3, cyan, width: 1.5) { $0.lit }
        plot(3, white, width: 1) { $0.contrast.map { $0 / 3 } }
        plot(3, red, width: 2.5) { $0.white }
        plot(3, orange, width: 1.5) {
            $0.trail * $0.trailShare / Float(Tune.slowTrails.range.upperBound)
        }
        legend(
            3,
            [
                ("top speed", green), ("light stops -2..2", yellow), ("spread", blue),
                ("kick weight", red), ("preparation", magenta), ("lit share", cyan),
                ("contrast / 3", white),
                ("trailing share", orange), ("near white", red),
            ])
        // The map's sections along the bottom of the intensity lane, and its planned events.
        if let map = run.map {
            let plan = SongPlan(map: map, families: [], phraseBeats: 16)
            for (index, section) in map.sections.enumerated() {
                let at = x(Float(section.startSeconds))
                context.setStrokeColor(green)
                context.setLineWidth(1.5)
                context.move(to: CGPoint(x: at, y: laneBottom(0)))
                context.addLine(to: CGPoint(x: at, y: laneBottom(0) + 40))
                context.strokePath()
                label(
                    "\(index) \(section.kind.rawValue)", at + 3, laneBottom(0) + 8, green, size: 12)
            }
            for event in plan.events {
                let at = x(Float(event.seconds))
                context.setFillColor(event.isDrop ? red : cyan)
                context.fill(CGRect(x: at - 5, y: laneBottom(0) + 44, width: 10, height: 10))
                label(
                    event.description, at + 7, laneBottom(0) + 44, event.isDrop ? red : cyan,
                    size: 12)
            }
        }
        // The events, over every lane.
        for marker in run.markers {
            let (color, lineWidth, reach): (CGColor, CGFloat, Int) =
                switch marker.kind {
                case .burst: (red, 4, lanes)
                case .comet: (orange, 3, lanes)
                case .drop: (magenta, 1.5, 1)
                case .entrance: (cyan, 1.5, 1)
                case .surge: (yellow, 1, 1)
                case .look: (white, 1, 0)
                case .swell: (cyan, 4, lanes)
                }
            context.setStrokeColor(color)
            context.setLineWidth(lineWidth)
            let bottom = reach == 0 ? y(0, 0.9) : laneBottom(reach - 1)
            context.move(to: CGPoint(x: x(marker.time), y: bottom))
            context.addLine(to: CGPoint(x: x(marker.time), y: y(0, 1)))
            context.strokePath()
            if marker.kind == .look || marker.kind == .burst {
                label(
                    marker.kind == .burst ? "burst " + marker.text : marker.text,
                    x(marker.time) + 2, y(0, 1) + (marker.kind == .burst ? 26 : 6), color,
                    size: 12)
            }
        }
        return try #require(context.makeImage())
    }

    // MARK: Stills

    /// The frames `spec` names: `looks`, a few seconds after each change of look a run without
    /// the renderer makes, or seconds, comma-separated.
    static func stillFrames(_ spec: String) throws -> Set<Int> {
        let times: [Double] =
            spec == "looks"
            ? try direct(url, rendering: false).looks.dropFirst().map {
                Double($0.time) + stillDelay
            }
            : try spec.split(separator: ",").map {
                try #require(Double($0), "not a time: \($0)")
            }
        return Set(times.map { Int(($0 * fps).rounded()) })
    }

    /// The renderer a rendered run steps, at `stillParticles`, following the track as the app
    /// would.
    static func renderer(for run: Run) throws -> FlockRenderer {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: stillParticles)
        renderer.tuning = try settings()
        renderer.follow(track: run.track, seed: seed(run.track))
        if let map = run.map { renderer.useMap(map) }
        return renderer
    }

    /// One frame of a rendered run: a step, or a still drawn and written when `still`; every
    /// frame drawn with `drawsAll`, the share near white read twice a second.
    static func step(
        _ renderer: FlockRenderer, features: LiveFeatures, frame: Int, still: Bool?,
        into target: MTLTexture, commands: inout MTLCommandBuffer?
    ) throws -> (Direction, Float?) {
        let buffer = try #require(commands)
        let dt = Float(1 / fps)
        if drawsAll && still != true && frame % Int(fps / 2) != 0 {
            renderer.encodeFrame(into: target, features: features, dt: dt, headroom: 1, on: buffer)
            if frame % 30 == 0 {
                buffer.commit()
                commands = renderer.makeCommandBuffer()
            }
            return (try #require(renderer.direction), nil)
        }
        guard still == true || drawsAll else {
            renderer.encodeStep(features: features, dt: dt, on: buffer)
            if frame % 30 == 0 {
                buffer.commit()
                // Waits now and then, so the GPU's counts the director hears stay recent.
                if frame % 240 == 0 { buffer.waitUntilCompleted() }
                commands = renderer.makeCommandBuffer()
            }
            return (try #require(renderer.direction), nil)
        }
        renderer.encodeFrame(into: target, features: features, dt: dt, headroom: 1, on: buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        let pixels = try renderer.pixels(of: target)
        let white = whiteShare(pixels)
        commands = renderer.makeCommandBuffer()
        guard still == true else { return (try #require(renderer.direction), white) }
        let look = renderer.director.looks.look
        let name = String(
            format: "still-%06.1fs-%@-%@", Double(frame) / fps, look.formation.rawValue,
            look.palette.rawValue)
        print("visualizer track still \(name): " + FlockClipTests.describe(pixels))
        try FlockClipTests.writePNG(pixels, to: folder.appendingPathComponent(name + ".png"))
        return (try #require(renderer.direction), white)
    }

    /// The share of RGBA `pixels` whose brightest channel is at least the ceiling's near white.
    static func whiteShare(_ pixels: [Float]) -> Float {
        var count = 0
        for index in Swift.stride(from: 0, to: pixels.count, by: 4)
        where max(pixels[index], pixels[index + 1], pixels[index + 2]) >= LightCeiling.nearWhite {
            count += 1
        }
        return Float(count) / Float(max(pixels.count / 4, 1))
    }
}
