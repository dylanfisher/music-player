import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Fixtures
@testable import VisualizerCorpus

/// How evenly the glints answer a piano's notes (ADR 0432), opt-in by `VISUALIZER_PIANO`: over
/// a generated piano piece whose notes are known and over the corpus tracks it names
/// (comma-separated ids, `fixture` for the generated piece alone), each note heard and what
/// answered it: the glints as they were before ADR 0432 (`Before`), the director's glints now,
/// and a mid onset's shell at its orb (ADR 0246), to
/// `.build/visualizer-corpus/piano-glints.txt`. No GPU; the copies are read only.
/// `VISUALIZER_PIANO_WINDOW` (`from-to` seconds, comma-separated) leaves the generated pieces
/// out and adds, for each track, how the glints and the candidates for a passage's level
/// (intensity, fast intensity, the analysis's level, the traits) read over the whole track and
/// in each window (ADR 0432, amended 2026-12-17).
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PIANO"] != nil), .largeStack)
struct PianoGlintsMeasure {
    static let framesPerSecond = 120.0

    /// One frame's hearing and answers.
    struct Frame {
        var seconds: Double
        var notes: SIMD8<Float>
        var piano: Float
        var midOnset: Float
        /// The newest note's glint's light, `FlockRenderer.noteLight` times its lane, before
        /// ADR 0432 and now.
        var before: Float
        var glint: Float
        /// A mid shell's size started this frame, 0 for none.
        var shell: Float
        /// The director's intensity, the passage's level (ADR 0432, amended).
        var intensity: Float = 0
        /// The analysis's level and the fast intensity, the other candidates for the level.
        var level: Float = 0
        var fast: Float = 0
        var traits = SIMD4<Float>.zero
        var onsets: Float = 0
    }

    @Test func measure() throws {
        guard let asked = ProcessInfo.processInfo.environment["VISUALIZER_PIANO"] else { return }
        var report = ""
        let fixtures =
            ProcessInfo.processInfo.environment["VISUALIZER_PIANO_WINDOW"] == nil
        for (name, dense) in [("fixture", false), ("dense fixture", true)] where fixtures {
            let fixture = PianoFixture.piece(seconds: 60, dense: dense)
            let analyzer = LiveAnalyzer()
            var fed = 0
            let frames = Self.run(
                track: VisualizedTrack(title: name, artist: "Beethoven", genre: "classical"),
                seed: 7, map: nil
            ) { frame in
                let until = Int(Double(frame) / Self.framesPerSecond * PianoFixture.rate)
                guard until <= fixture.samples.count else { return nil }
                fixture.samples[fed..<until].withUnsafeBufferPointer {
                    analyzer.add($0, sampleRateHz: PianoFixture.rate)
                }
                fed = until
                return analyzer.features
            }
            report += "\(name), \(fixture.notes.count) notes struck:\n"
            report += Self.summary(frames, played: fixture.notes)
        }
        let ids = asked.split(separator: ",").map(String.init).filter { $0 != "fixture" }
        if !ids.isEmpty {
            let manifest = try CorpusManifest.load()
            let hash = try FeatureCache.sourceHash()
            for track in try manifest.tracks(ids) {
                let loaded = try CorpusRun.load(track, folder: CorpusPaths.folder, hash: hash)
                let features = loaded.cache.features
                let frames = Self.run(
                    track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
                    rate: loaded.cache.framesPerSecond
                ) { $0 <= features.count ? features[$0 - 1] : nil }
                report += "\(track.id):\n" + Self.summary(frames, played: nil)
                report += Self.windows(frames)
            }
        }
        print(report)
        try FileManager.default.createDirectory(
            at: CorpusPaths.results, withIntermediateDirectories: true)
        try report.write(
            to: CorpusPaths.results.appendingPathComponent("piano-glints.txt"), atomically: true,
            encoding: .utf8)
    }

    /// The director over `features`, with each frame's hearing and answers.
    static func run(
        track: VisualizedTrack, seed: UInt32, map: SongMap?, rate: Double = framesPerSecond,
        features: (Int) throws -> LiveFeatures?
    ) rethrows -> [Frame] {
        var frames: [Frame] = []
        var heard = LiveFeatures.untapped
        var lastMid: Float = 0
        var sinceShell = Float.infinity
        var before = Before()
        let dt = Float(1 / rate)
        _ = try DirectorTimeline.run(
            track: track, seed: seed, map: map, framesPerSecond: rate,
            observe: { seconds, direction, trace in
                // The mid shell as `FlockEvents.follow` starts it.
                sinceShell += dt
                var shell: Float = 0
                let rise = heard.onsets.y - lastMid
                if FlockEvents.isOnset(heard.onsets.y, after: lastMid),
                    sinceShell >= FlockEvents.minorGapSeconds
                {
                    shell = rise * direction.orchestrated.minorShocks * direction.shockScale
                    sinceShell = 0
                }
                lastMid = heard.onsets.y
                // The newest note's glint: the other lanes are notes still ringing.
                frames.append(
                    Frame(
                        seconds: seconds, notes: heard.notes, piano: heard.piano,
                        midOnset: heard.onsets.y, before: 24 * before.step(heard, dt: dt),
                        glint: 24 * direction.glints[2], shell: shell,
                        intensity: trace.intensity, level: heard.level, fast: trace.fast,
                        traits: SIMD4(
                            trace.traits.hardness, trace.traits.pace, trace.traits.drops,
                            trace.traits.calm),
                        onsets: heard.onsets.x + heard.onsets.y + heard.onsets.z))
            },
            features: { frame in
                let next = try features(frame)
                if let next { heard = next }
                return next
            })
        return frames
    }

    /// The newest note's glint as `PianoKeys` lit it before ADR 0432, at Piano Notes 1: on
    /// once the piano's confidence held over 0.5 for 2 s, off once it held under 0.3 for 2 s,
    /// eased over 1 s, lifted on loud or sparse solo passages, and the strength squared.
    struct Before {
        var weight: Float = 0
        var lift: Float = 1
        var on = false
        var sureFor: Float = 0
        var unsureFor: Float = 0

        mutating func step(_ features: LiveFeatures, dt: Float) -> Float {
            sureFor = features.piano >= 0.5 ? sureFor + dt : 0
            unsureFor = features.piano < 0.3 ? unsureFor + dt : 0
            if !on && sureFor >= 2 { on = true }
            if on && unsureFor >= 2 { on = false }
            weight += ((on ? 1 : 0) - weight) * SongCues.share(dt, 1)
            let loudLift = TrackCharacter.smooth(features.level, 0.5...0.9)
            let soloLift: Float =
                on && features.piano >= 0.7 && features.onsets.x < 0.25 ? 1 : 0
            lift += (1 + 0.8 * max(loudLift, soloLift) - lift) * SongCues.share(dt, 1.5)
            guard weight > 0.001, features.isTapped else { return 0 }
            let strength = features.notes[1]
            return weight * lift * strength * strength
        }
    }

    /// Each note the analysis heard, the newest lane's key changed or its strength risen,
    /// with what answered it within `window` seconds.
    struct Heard {
        var seconds: Double
        var key: Float
        var strength: Float
        var before: Float
        var glint: Float
        var shell: Float
    }

    static let window = 0.08

    static func heard(_ frames: [Frame]) -> [Heard] {
        var notes: [Heard] = []
        var last = SIMD2<Float>.zero
        for (index, frame) in frames.enumerated() {
            let now = SIMD2(frame.notes[0], frame.notes[1])
            defer { last = now }
            guard now.y > 0, now.x != last.x || now.y > last.y + 0.05 else { continue }
            var note = Heard(
                seconds: frame.seconds, key: now.x, strength: now.y, before: 0, glint: 0, shell: 0)
            for later in frames[index...] where later.seconds - frame.seconds <= window {
                note.before = max(note.before, later.before)
                note.glint = max(note.glint, later.glint)
                note.shell = max(note.shell, later.shell)
            }
            notes.append(note)
        }
        return notes
    }

    static func summary(_ frames: [Frame], played: [PianoFixture.Note]?) -> String {
        let notes = heard(frames).filter { $0.seconds > 10 }
        var text = ""
        if let played {
            let later = played.filter { $0.seconds > 10 }
            let found = later.filter { note in
                notes.contains { $0.seconds >= note.seconds && $0.seconds - note.seconds < 0.1 }
            }
            text += String(
                format: "  struck after 10 s %d, heard by the analysis %d (%.0f%%)\n",
                later.count, found.count, 100 * Double(found.count) / Double(max(later.count, 1)))
        }
        let clear = notes.filter { $0.strength >= 0.3 }
        let piano = frames.filter { $0.seconds > 10 }.map(\.piano)
        text += String(
            format:
                "  notes heard after 10 s %d, clear (strength 0.3 or more) %d; piano p50 %.2f, share over 0.5 %.0f%%\n",
            notes.count, clear.count, Self.at(piano, 0.5),
            100 * Double(piano.filter { $0 >= 0.5 }.count) / Double(max(piano.count, 1)))
        func line(_ name: String, _ size: (Heard) -> Float, visible: Float) -> String {
            let answered = clear.filter { size($0) >= visible }
            let band = clear.filter { (0.5...0.7).contains($0.strength) }.map(size)
            let shown = band.filter { $0 >= visible }
            return String(
                format:
                    "  %@: clear notes answered %.0f%% (%d of %d), size p10 %.3f p90 %.3f; of strength 0.5 to 0.7 (%d), answered %.0f%%, size p10 %.3f p50 %.3f p90 %.3f, cv %.2f\n",
                name, 100 * Double(answered.count) / Double(max(clear.count, 1)), answered.count,
                clear.count, at(clear.map(size), 0.1), at(clear.map(size), 0.9), band.count,
                100 * Double(shown.count) / Double(max(band.count, 1)), at(band, 0.1),
                at(band, 0.5), at(band, 0.9), cv(band))
        }
        text += line("glint before (light 2 or more)", \.before, visible: 2)
        text += line("glint now (light 2 or more)", \.glint, visible: 2)
        text += line("mid shell", \.shell, visible: 1e-6)
        return text
    }

    /// The glints in the windows `VISUALIZER_PIANO_WINDOW` names (`from-to` in seconds,
    /// comma-separated): the light of the notes struck at 0.4 or more in each, before ADR 0432
    /// and now, and the intensity there.
    static func windows(_ frames: [Frame]) -> String {
        let asked = ProcessInfo.processInfo.environment["VISUALIZER_PIANO_WINDOW"] ?? ""
        var text = ""
        if !asked.isEmpty {
            let later = frames.filter { $0.seconds > 10 }
            for (name, values) in [
                ("intensity", later.map(\.intensity)), ("fast intensity", later.map(\.fast)),
                ("level", later.map(\.level)),
            ] {
                text += String(
                    format:
                        "  whole track %@: p10 %.2f p25 %.2f p50 %.2f p75 %.2f p90 %.2f max %.2f\n",
                    name, at(values, 0.1), at(values, 0.25), at(values, 0.5), at(values, 0.75),
                    at(values, 0.9), at(values, 1))
            }
        }
        for window in asked.split(separator: ",") {
            let ends = window.split(separator: "-").compactMap { Double(String($0)) }
            guard ends.count == 2 else { continue }
            let inside = frames.filter { $0.seconds >= ends[0] && $0.seconds < ends[1] }
            let notes = heard(inside).filter { $0.strength >= 0.4 }
            let intensity = inside.map(\.intensity)
            let (level, fast) = (inside.map(\.level), inside.map(\.fast))
            let mean = { (values: [Float]) in values.reduce(0, +) / Float(max(values.count, 1)) }
            text += String(
                format: "  window %@ s: traits hardness %.2f pace %.2f drops %.2f calm %.2f; "
                    + "onsets mean %.2f\n",
                String(window), mean(inside.map { $0.traits[0] }),
                mean(inside.map { $0.traits[1] }),
                mean(inside.map { $0.traits[2] }), mean(inside.map { $0.traits[3] }),
                mean(inside.map(\.onsets)))
            text += String(
                format: "  window %@ s: level mean %.2f p10 %.2f p90 %.2f; fast intensity mean "
                    + "%.2f p10 %.2f p90 %.2f\n",
                String(window), level.reduce(0, +) / Float(max(inside.count, 1)),
                at(level, 0.1), at(level, 0.9), fast.reduce(0, +) / Float(max(inside.count, 1)),
                at(fast, 0.1), at(fast, 0.9))
            text += String(
                format:
                    "  window %@ s: %d notes of strength 0.4 or more, intensity mean %.2f p10 %.2f "
                    + "p90 %.2f; light before p50 %.1f p90 %.1f, now p50 %.1f p90 %.1f\n",
                String(window), notes.count, intensity.reduce(0, +) / Float(max(inside.count, 1)),
                at(intensity, 0.1), at(intensity, 0.9), at(notes.map(\.before), 0.5),
                at(notes.map(\.before), 0.9), at(notes.map(\.glint), 0.5),
                at(notes.map(\.glint), 0.9))
        }
        return text
    }

    static func at(_ values: [Float], _ share: Double) -> Float {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[Int(Double(sorted.count - 1) * share)]
    }

    static func cv(_ values: [Float]) -> Float {
        guard values.count > 1 else { return 0 }
        let mean = values.reduce(0, +) / Float(values.count)
        let variance = values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(values.count)
        return mean > 0 ? variance.squareRoot() / mean : 0
    }
}

/// A generated piano piece (ADR 0432): a right hand of eighth notes and a left hand of
/// chords on the beat at 120 BPM, each note six decaying partials, its loudness drawn from 0.3
/// to 1, about seven notes a second, as a classical sonata's quick movement plays; `dense`,
/// sixteenths and a three-note chord on each beat, about fourteen.
enum PianoFixture {
    static let rate = 44_100.0

    struct Note {
        var seconds: Double
        var key: Int
        var loudness: Float
    }

    static func piece(seconds: Double, dense: Bool = false) -> (samples: [Float], notes: [Note]) {
        var random = SplitMix64(seed: 0x0432)
        var notes: [Note] = []
        let scale = [0, 2, 4, 5, 7, 9, 11]
        var step = 3
        var beat = 0.0
        while beat * 0.5 < seconds - 2.5 {
            let at = 0.2 + beat * 0.5
            // The right hand: two eighths a beat, a walk over two octaves from C5.
            let steps = dense ? 4 : 2
            for half in 0..<steps {
                step = min(max(step + Int(random.next() % 5) - 2, 0), 13)
                let key = 72 + 12 * (step / 7) + scale[step % 7] - 12
                notes.append(
                    Note(
                        seconds: at + 0.5 / Double(steps) * Double(half), key: key,
                        loudness: 0.3 + 0.7 * Float(random.next() % 1000) / 1000))
            }
            // The left hand: a bass note on each beat, a chord's third on every other.
            let root = [48, 43, 45, 41][Int(beat) / 4 % 4]
            notes.append(
                Note(
                    seconds: at, key: root,
                    loudness: 0.3 + 0.7 * Float(random.next() % 1000) / 1000))
            if dense || Int(beat) % 2 == 0 {
                notes.append(
                    Note(
                        seconds: at + 0.01, key: root + 16,
                        loudness: 0.3 + 0.5 * Float(random.next() % 1000) / 1000))
            }
            if dense {
                notes.append(
                    Note(
                        seconds: at + 0.02, key: root + 19,
                        loudness: 0.3 + 0.5 * Float(random.next() % 1000) / 1000))
            }
            beat += 1
        }
        var samples = [Float](repeating: 0, count: Int(seconds * rate))
        for note in notes {
            let hz = 440 * pow(2, (Double(note.key) - 69) / 12)
            let first = Int(note.seconds * rate)
            for index in first..<min(first + Int(2.5 * rate), samples.count) {
                let t = Double(index - first) / rate
                let envelope = min(t / 0.003, 1) * exp(-t / 0.6)
                var sum = 0.0
                for partial in 1...6 where hz * Double(partial) < rate / 2 {
                    sum += sin(2 * .pi * hz * Double(partial) * t) / Double(partial)
                }
                samples[index] += note.loudness * Float(0.08 * envelope * sum)
            }
        }
        return (samples, notes)
    }
}
