import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The piano's answers on the form (ADR 0441) in motion, as blind pairs, opt-in:
/// `VISUALIZER_PIANO_FORM=<folder> VISUALIZER_PIANO_FORM_SNAPSHOTS=<snapshot folders, by
/// commas> ./scripts/test --filter PianoFormStrips`. For each of the owner's snapshots, its
/// track from the corpus from the snapshot's seed with its look pinned (`SnapshotMoment`), the
/// first note the analysis reports at or after a second before the snapshot's moment, drawn
/// twice, with Piano Answers at 0 and at 1: a strip of every second frame from the note to a
/// little after the second note on, at 120 frames a second. In the folder, `pair-N/A-strip.png`
/// and `B-strip.png`, the sides by a random draw, `pair-N/what.txt` (the track, the second, the
/// formation and the kinds drawn, not the sides), `key.txt` (the sides), and `measures.txt`:
/// the lit edge p99 (ADR 0400) and fog (ADR 0273) over the 2 s from the note, a frame in 6,
/// and the GPU's time for each frame drawn from a second before the note to 2 s after it.
/// Each strip shows a 480 by 270 window of the 960 by 540 frame around the first note's place.
/// `VISUALIZER_PIANO_FORM_NOISE` adds a third run's figures, the glints with Piano Notes 2%
/// lower, the noise between two runs that part. `VISUALIZER_PIANO_FORM_KINDS`, `swell,run,1`
/// say, holds every look to that draw; `VISUALIZER_PIANO_FORM_TUNE`, `name=value` pairs by
/// commas, sets those levers in every run, a formation in place of the owner's say.
/// `VISUALIZER_PIANO_FORM_AT`, `<track id>@<second>` by commas, draws those moments in place of
/// the snapshots', each from its track's own seed at the panel's defaults and the map given,
/// those levers set over them. Measures only; it changes nothing.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PIANO_FORM"] != nil),
    .serialized, .largeStack)
struct PianoFormStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 120.0
    static let measured = Set(stride(from: 1, through: 240, by: 6))
    /// The window of the 960 by 540 frame each strip shows, at its full size, around the
    /// first note's place, so a note's answer reads; and the strip's columns.
    static let window = (width: 480, height: 270)
    static let columns = 5

    /// The draw `VISUALIZER_PIANO_FORM_KINDS` holds the director to, `<first>,<second>,<every>`
    /// by the kinds' names, nil for the director's own.
    static var pinned: PianoForm.Draw? {
        get throws {
            guard let text = environment["VISUALIZER_PIANO_FORM_KINDS"] else { return nil }
            let parts = text.split(separator: ",").map(String.init)
            let kinds = parts.prefix(2).compactMap { name in
                PianoForm.Kind.allCases.first { "\($0)" == name }
            }
            let every = try #require(parts.count == 3 ? Int(parts[2]) : nil, "\(text)")
            try #require(kinds.count == 2, "\(text)")
            return PianoForm.Draw(first: kinds[0], second: kinds[1], every: every)
        }
    }

    struct Side {
        var thumbs: [(frame: Int, image: CGImage)] = []
        var sharpness = 0.0
        var fog = 0.0
        var count = 0
        var gpu: [Double] = []
        var drawn = "-"
    }

    @Test func drawThePairs() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_PIANO_FORM"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let particles =
            Self.environment["VISUALIZER_PIANO_FORM_PARTICLES"].flatMap(Int.init) ?? 2_000_000
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let tune = Self.environment["VISUALIZER_PIANO_FORM_TUNE"] ?? ""
        // Each moment: its track, second, seed (nil for the track's own), whether the map is
        // given, its levers and its name.
        let moments:
            [(
                trackID: String, seconds: Double, seed: UInt32?, mapGiven: Bool,
                tuning: TuningValues, name: String
            )]
        if let at = Self.environment["VISUALIZER_PIANO_FORM_AT"] {
            let tuning = try SnapshotMoment.tuned(TuningValues(), tune)
            moments = try at.split(separator: ",").map { item in
                let parts = item.split(separator: "@").map(String.init)
                let seconds = try #require(parts.count == 2 ? Double(parts[1]) : nil, "\(item)")
                return (parts[0], seconds, nil, true, tuning, String(item))
            }
        } else {
            moments = try #require(Self.environment["VISUALIZER_PIANO_FORM_SNAPSHOTS"])
                .split(separator: ",").map { URL(fileURLWithPath: String($0), isDirectory: true) }
                .map { folder in
                    let moment = try #require(
                        try SnapshotMoment.read(folder, manifest: manifest)?.tuned(tune),
                        "\(folder.path)")
                    return (
                        moment.trackID, moment.seconds, moment.seed, moment.mapGiven,
                        moment.tuning, "the owner's snapshot \(folder.lastPathComponent)"
                    )
                }
        }
        var key = ""
        var measures = ""
        let pinned = try Self.pinned
        for (index, moment) in moments.enumerated() {
            let loaded = try CorpusRenderTests.load(
                try manifest.tracks([moment.trackID])[0], hash: hash)
            let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
            func struck(_ frame: Int) -> Bool {
                let (now, last) = (features[frame].notes, features[frame - 1].notes)
                return now[1] >= 0.1 && (now[0] != last[0] || now[1] > last[1] + 0.05)
            }
            let from = max(Int((moment.seconds - 1) * Self.fps), 1)
            let note = try #require(
                (from..<features.count).first(where: struck), "no note after \(moment.seconds)")
            let notes = (note..<min(note + 240, features.count)).filter(struck)
            // To a little after the second note after the first, at least half a second and at
            // most 1.25 s.
            let third = notes.count > 2 ? notes[2] : note + 120
            let end = min(max(third + 12, note + 60), note + 150)
            let strip = Set(stride(from: note, through: end, by: 2))
            let place = PitchMap.place(of: features[note].notes[0])
            let crop = CGRect(
                x: min(max(Int((place.x + 1) / 2 * 960) - Self.window.width / 2, 0), 480),
                y: min(max(Int((1 - place.y) / 2 * 540) - Self.window.height / 2, 0), 270),
                width: Self.window.width, height: Self.window.height)
            func run(answers: Double, notes amount: Double = 1) throws -> Side {
                var tuning = moment.tuning
                tuning[.pianoAnswers] = answers
                tuning[.pianoNotes] = amount * tuning[.pianoNotes]
                let render = try CorpusRender(
                    particles: particles, track: loaded.identity, seed: moment.seed ?? loaded.seed,
                    map: moment.mapGiven ? loaded.cache.map : nil, width: 960, height: 540,
                    tuning: tuning)
                var side = Side()
                _ = try render.run(
                    features: features, framesPerSecond: Self.fps, last: note + 241,
                    draws: { $0 >= note - Int(Self.fps) },
                    holds: { strip.contains($0) || Self.measured.contains($0 - note) },
                    onGrid: { side.gpu.append($0.gpuMilliseconds) },
                    onHeld: { frame, _ in
                        if strip.contains(frame) {
                            let image = try StillImage.image(
                                try render.pixels(), width: 960, height: 540)
                            side.thumbs.append((frame, try #require(image.cropping(to: crop))))
                        }
                        if Self.measured.contains(frame - note) {
                            let image = try render.reducedImage()
                            let (w, h) = (PictureDescriptors.width, PictureDescriptors.height)
                            side.sharpness +=
                                PictureDescriptors(pixels: image, width: w, height: h).sharpness
                            side.fog += Fog.of(pixels: image, width: w, height: h)
                            side.count += 1
                        }
                    },
                    onStep: { frame, _ in
                        // The renderer makes its director at its first directed frame.
                        if frame == 1, let pinned {
                            render.renderer.director.piano.form.pinned = pinned
                        }
                        guard frame == note + 1, let direction = render.renderer.direction
                        else { return }
                        let director = render.renderer.director
                        let form = director.piano.form
                        side.drawn =
                            "\(director.looks.look.formation.rawValue); kinds drawn "
                            + "\(form.draw.first), \(form.draw.second), every "
                            + "\(form.draw.every); lanes \(direction.pianoLanes.kinds)"
                    })
                return side
            }
            let before = try run(answers: 0)
            let after = try run(answers: 1)
            // The glints again with Piano Notes 2% lower: a flock that parts from the first run
            // as any change parts it, so its figures' distance from the first's is the noise.
            let noise =
                Self.environment["VISUALIZER_PIANO_FORM_NOISE"] != nil
                ? try run(answers: 0, notes: 0.98) : nil
            let pair = out.appendingPathComponent("pair-\(index + 1)", isDirectory: true)
            try FileManager.default.createDirectory(at: pair, withIntermediateDirectories: true)
            let afterIsA = Bool.random()
            for (name, side) in [
                ("A", afterIsA ? after : before), ("B", afterIsA ? before : after),
            ] {
                try StillImage.writePNG(
                    try Self.sheet(side.thumbs, note: note, struck: Set(notes)),
                    to: pair.appendingPathComponent("\(name)-strip.png"))
            }
            key +=
                "pair-\(index + 1): A is \(afterIsA ? "after" : "before"), B is "
                + "\(afterIsA ? "before" : "after")\n"
            let second = Double(note) / Self.fps
            let what =
                "\(moment.trackID) at \(String(format: "%.2f", second)) s "
                + "(\(moment.name) at \(String(format: "%.1f", moment.seconds)) s); formation "
                + "\(after.drawn)\(pinned == nil ? "" : ", held to that draw")"
                + ". The strip is every second frame at 120 fps from the note, "
                + "\(notes.filter { $0 <= end }.count) notes in it, each marked.\n"
            try what.write(
                to: pair.appendingPathComponent("what.txt"), atomically: true, encoding: .utf8)
            for (label, side) in [("before", before), ("after", after)]
                + (noise.map { [("noise", $0)] } ?? [])
            {
                let sorted = side.gpu.sorted()
                let mean = sorted.reduce(0, +) / Double(max(sorted.count, 1))
                measures += String(
                    format:
                        "pair-%d %@ %@ at %.3f s: lit edge p99 %.4f, fog %.4f (%d frames); "
                        + "GPU ms mean %.2f, p95 %.2f, worst %.2f over %d frames\n",
                    index + 1, moment.trackID, label, second,
                    side.sharpness / Double(max(side.count, 1)),
                    side.fog / Double(max(side.count, 1)), side.count, mean,
                    sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count - 1) * 0.95)],
                    sorted.last ?? 0, sorted.count)
            }
        }
        try key.write(
            to: out.appendingPathComponent("key.txt"), atomically: true, encoding: .utf8)
        let url = out.appendingPathComponent("measures.txt")
        let kept = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try (kept + measures).write(to: url, atomically: true, encoding: .utf8)
    }

    /// `thumbs` in rows of `columns`, each labelled with its time after the note, and "note"
    /// on a frame where one is struck.
    static func sheet(_ thumbs: [(frame: Int, image: CGImage)], note: Int, struck: Set<Int>)
        throws -> CGImage
    {
        let (w, h) = (thumbs[0].image.width, thumbs[0].image.height + 18)
        let rows = (thumbs.count + columns - 1) / columns
        let context = try StillImage.context(width: w * columns, height: h * rows)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w * columns, height: h * rows))
        for (index, thumb) in thumbs.enumerated() {
            let (column, row) = (index % columns, index / columns)
            let y = (rows - 1 - row) * h
            context.draw(
                thumb.image,
                in: CGRect(x: column * w, y: y, width: w, height: thumb.image.height))
            let ms = Int((Double(thumb.frame - note) / fps * 1000).rounded())
            let marked = (thumb.frame - 1...thumb.frame).contains { struck.contains($0) }
            StillImage.label(
                "+\(ms) ms\(marked ? "  note" : "")", in: context, x: CGFloat(column * w + 4),
                y: CGFloat(y + thumb.image.height + 4))
        }
        return try #require(context.makeImage())
    }
}
