import CoreGraphics
import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Changes of look on corpus tracks measured frame to frame (ADR 0439), opt-in:
/// `VISUALIZER_LOOK_EASE=<folder> VISUALIZER_LOOK_EASE_CHANGES="<id>@<seconds>,..."
/// VISUALIZER_LOOK_EASE_LABEL=before|after ./scripts/test --filter '^VisualizerTests\.LookEaseRun'`.
/// Each track is stepped from its start at 60 frames a second, with A cast for each track off,
/// and drawn from 2.5 s before each named second to 5 s after; the change of look nearest the
/// second is the one measured, from 1 s before it to 4 s after. For each, a table a frame: the
/// picture's mean absolute change from the frame before, its light and lit share, the steer
/// kernel, and every value the director's direction, the look, the camera and the step's
/// uniforms hold. `VISUALIZER_LOOK_EASE_STRIP` names one of the changes, `<id>@<seconds>`,
/// whose frames from 2 before it to 58 after, every 2nd, are written as a strip.
/// `VISUALIZER_LOOK_EASE_PARTICLES` another count than 2 million, `VISUALIZER_LOOK_EASE_TUNE`
/// settings over the panel's, `name=value` pairs split by commas.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_LOOK_EASE"] != nil),
    .serialized, .largeStack)
struct LookEaseRun {
    static let environment = ProcessInfo.processInfo.environment
    static let framesPerSecond = 60.0
    static let before = 60
    static let after = 240

    struct Change {
        var id: String
        var seconds: Double

        init(_ text: Substring) throws {
            let parts = text.split(separator: "@")
            guard parts.count == 2, let seconds = Double(parts[1]) else {
                throw CorpusError.badManifest("a change is <id>@<seconds>, not \(text)")
            }
            (id, self.seconds) = (String(parts[0]), seconds)
        }
    }

    /// Settings set at a second, `<id>@<seconds>=name:value;name:value`, a change of look the
    /// panel makes; measured as a change unless `<seconds>` ends in `!`.
    struct Pin {
        var change: Change
        var settings: [(Tune, Double)]
        var measured: Bool

        init(_ text: Substring) throws {
            let parts = text.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { throw CorpusError.badManifest("a pin: \(text)") }
            measured = !parts[0].hasSuffix("!")
            change = try Change(Substring(parts[0].replacingOccurrences(of: "!", with: "")))
            settings = try parts[1].split(separator: ";").map { pair in
                let named = pair.split(separator: ":")
                guard named.count == 2, let tune = Tune(rawValue: String(named[0])) else {
                    throw CorpusError.badManifest("a pin's setting: \(pair)")
                }
                return (tune, try TuningValues.value(String(named[1]), of: tune).get())
            }
        }
    }

    /// A drawn frame's figures.
    struct Frame {
        /// The mean absolute change from the frame before, 0 to 255, and the frame reduced to
        /// `Self.blocks` by averaging, its display values 0 to 255, three channels a block.
        var pixel: Float = .nan
        var coarse: [Float] = []
        var light: Float = 0
        var lit: Float = 0
        var fields: [String: String] = [:]
    }

    @Test func measure() throws {
        let folder = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_LOOK_EASE"]),
            isDirectory: true)
        let label = Self.environment["VISUALIZER_LOOK_EASE_LABEL"] ?? "before"
        let changes = try (Self.environment["VISUALIZER_LOOK_EASE_CHANGES"] ?? "").split(
            separator: ","
        ).map(Change.init)
        let pins = try (Self.environment["VISUALIZER_LOOK_EASE_PIN"] ?? "").split(
            separator: "|"
        ).map(Pin.init)
        let strip = try Self.environment["VISUALIZER_LOOK_EASE_STRIP"].map {
            try Change(Substring($0))
        }
        let particles =
            Self.environment["VISUALIZER_LOOK_EASE_PARTICLES"].flatMap(Int.init) ?? 2_000_000
        let tuning = try SnapshotMoment.tuned(
            TuningValues(),
            ["trackCast=off", Self.environment["VISUALIZER_LOOK_EASE_TUNE"] ?? ""].filter {
                !$0.isEmpty
            }.joined(separator: ","))
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let out = folder.appendingPathComponent(label, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let ids = changes.map(\.id) + pins.map(\.change.id) + (strip.map { [$0.id] } ?? [])
        for id in Set(ids).sorted() {
            let loaded = try CorpusRenderTests.load(try manifest.tracks([id])[0], hash: hash)
            let seconds = changes.filter { $0.id == id }.map(\.seconds)
            try run(
                loaded, id: id, seconds: seconds, pins: pins.filter { $0.change.id == id },
                strip: strip?.id == id ? strip?.seconds : nil, particles: particles,
                tuning: tuning, out: out)
        }
    }

    func run(
        _ loaded: CorpusRun.Loaded, id: String, seconds: [Double], pins: [Pin], strip: Double?,
        particles: Int, tuning: TuningValues, out: URL
    ) throws {
        let fps = Self.framesPerSecond
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
            tuning: tuning)
        let renderer = render.renderer
        let measured = pins.filter(\.measured).map(\.change.seconds)
        let windows = (seconds + measured + (strip.map { [$0] } ?? [])).map {
            Int(($0 - 2.5) * fps)...Int(($0 + 5) * fps)
        }
        let last = windows.map(\.upperBound).max() ?? 0
        var frames: [Int: Frame] = [:]
        var starts: [Int] = []
        var lastChanges = renderer.director.looks.changes
        // The strip: frames held near its second, kept from 2 before a change's to 58 after.
        let stripWindow = strip.map { Int(($0 - 2) * fps)...Int(($0 + 3) * fps) }
        var stripStart: Int?
        var kept: [Int: CGImage] = [:]
        var previous: (frame: Int, image: [Float])?
        var pinned: [Int] = []
        let result = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: last,
            draws: { frame in windows.contains { $0 ~= frame } },
            holds: { frame in
                guard let stripWindow, let strip, stripWindow ~= frame else { return false }
                let changes = renderer.director.looks.changes
                if stripStart == nil, changes != lastChanges || pinned.contains(frame),
                    abs(Double(frame) / fps - strip) < 1.5
                {
                    stripStart = frame
                }
                return stripStart.map { frame <= $0 + 58 } ?? true
            },
            imageEvery: 1,
            onGrid: { grid in
                let image = grid.image ?? []
                if let previous, previous.frame == grid.frame - 1 {
                    frames[grid.frame, default: Frame()].pixel = Self.change(image, previous.image)
                }
                previous = (grid.frame, image)
                frames[grid.frame, default: Frame()].coarse = Self.coarse(image)
                frames[grid.frame, default: Frame()].light = grid.grid.mean
                frames[grid.frame, default: Frame()].lit = grid.grid.lit
            },
            onHeld: { frame, _ in
                let image = try StillImage.scaled(
                    StillImage.image(
                        try render.pixels(), width: render.target.width,
                        height: render.target.height), longEdge: 480)
                kept[frame] = image
                if let start = stripStart {
                    kept = kept.filter { $0.key >= start - 2 && ($0.key - start) % 2 == 0 }
                } else {
                    kept = kept.filter { $0.key >= frame - 2 }
                }
            },
            onStep: { frame, _ in
                for pin in pins where Int(pin.change.seconds * fps) == frame {
                    for (tune, value) in pin.settings { renderer.tuning[tune] = value }
                    if pin.measured { pinned.append(frame + 1) }
                }
                let changes = renderer.director.looks.changes
                if changes != lastChanges {
                    starts.append(frame)
                    lastChanges = changes
                }
                guard windows.contains(where: { $0 ~= frame }),
                    let direction = renderer.direction
                else { return }
                var fields = SnapshotValue.fields(of: direction, named: "d")
                if let step = renderer.lastStep {
                    fields.merge(SnapshotValue.fields(of: step, named: "u")) { a, _ in a }
                }
                fields.merge(renderer.director.snapshotLook.mapKeys { "look." + $0 }) { a, _ in a }
                fields.merge(renderer.director.snapshotCamera.mapKeys { "camera." + $0 }) {
                    a, _ in a
                }
                fields.merge(SnapshotValue.fields(of: renderer.pose as Any, named: "pose")) {
                    a, _ in a
                }
                fields["kernel"] = .text(renderer.snapshotSteerKernel)
                frames[frame, default: Frame()].fields = fields.mapValues(Self.text)
            })
        for line in result.log where line.contains("look:") || line.contains("burst:") {
            print("look ease \(id) log: \(line)")
        }
        for second in seconds {
            let near = starts.filter { abs(Double($0) / fps - second) < 2 }
            if near.isEmpty { print("look ease \(id)@\(second): no change of look within 2 s") }
            for start in near {
                try write(
                    frames, start: start,
                    name: String(format: "%@@%.2f", id, Double(start) / fps), out: out)
            }
        }
        for start in pinned {
            try write(
                frames, start: start,
                name: String(format: "%@@%.2f-pinned", id, Double(start) / fps), out: out)
        }
        if let stripStart {
            try writeStrip(kept, start: stripStart, name: "\(id)-strip", out: out)
        }
    }

    static func text(_ value: SnapshotValue) -> String {
        switch value {
        case .number(let number): String(format: "%.6g", number)
        case .flag(let flag): flag ? "1" : "0"
        case .text(let text): text.replacingOccurrences(of: "\t", with: " ")
        case .none: ""
        }
    }

    /// The table of the frames from `before` ahead of `start` to `after` past it.
    func write(_ frames: [Int: Frame], start: Int, name: String, out: URL) throws {
        let range = (start - Self.before)...(start + Self.after)
        let keys = Set(range.flatMap { frames[$0]?.fields.keys.map { $0 } ?? [] }).sorted()
        var lines = [(["frame", "t", "pixel", "light", "lit"] + keys).joined(separator: "\t")]
        for frame in range {
            let shown = frames[frame] ?? Frame()
            let pixel = shown.pixel
            let row =
                [
                    "\(frame)",
                    String(format: "%.4f", Double(frame - start) / Self.framesPerSecond),
                    String(format: "%.4f", pixel), String(format: "%.5f", shown.light),
                    String(format: "%.5f", shown.lit),
                ] + keys.map { shown.fields[$0] ?? "" }
            lines.append(row.joined(separator: "\t"))
        }
        var coarse = Data()
        for frame in range {
            let values = frames[frame]?.coarse ?? []
            let padded =
                values.count == Self.blockCount
                ? values : Array(repeating: -1, count: Self.blockCount)
            padded.withUnsafeBytes { coarse.append(contentsOf: $0) }
        }
        try coarse.write(to: out.appendingPathComponent("\(name).coarse", isDirectory: false))
        try (lines.joined(separator: "\n") + "\n").write(
            to: out.appendingPathComponent("\(name).tsv", isDirectory: false), atomically: true,
            encoding: .utf8)
        print("look ease \(name): change at frame \(start), \(keys.count) values")
    }

    /// The reduced frame in blocks of `blockSide` square, `blocks` across and down.
    static let blockSide = 10
    static let blocks = (
        PictureDescriptors.width / blockSide, PictureDescriptors.height / blockSide
    )
    static let blockCount = blocks.0 * blocks.1 * 3

    static func shown(_ x: Float) -> Float { pow(min(max(x, 0), 1), 1 / 2.2) * 255 }

    static func coarse(_ image: [Float]) -> [Float] {
        let width = PictureDescriptors.width
        guard image.count == width * PictureDescriptors.height * 4 else { return [] }
        var out = [Float](repeating: 0, count: blockCount)
        let area = Float(blockSide * blockSide)
        for by in 0..<blocks.1 {
            for bx in 0..<blocks.0 {
                for y in (by * blockSide)..<((by + 1) * blockSide) {
                    for x in (bx * blockSide)..<((bx + 1) * blockSide) {
                        let index = (y * width + x) * 4
                        for channel in 0..<3 {
                            out[(by * blocks.0 + bx) * 3 + channel] +=
                                shown(image[index + channel]) / area
                        }
                    }
                }
            }
        }
        return out
    }

    /// The mean absolute change of the display values, 0 to 255, over the three channels.
    static func change(_ a: [Float], _ b: [Float]) -> Float {
        guard !a.isEmpty, a.count == b.count else { return .nan }
        var sum: Float = 0
        var count = 0
        for index in stride(from: 0, to: a.count, by: 4) {
            for channel in 0..<3 {
                sum += abs(shown(a[index + channel]) - shown(b[index + channel]))
            }
            count += 3
        }
        return sum / Float(count)
    }

    /// The frames kept, as a sheet eight across, each labelled by its frame from the change.
    func writeStrip(_ kept: [Int: CGImage], start: Int, name: String, out: URL) throws {
        let frames = kept.keys.sorted()
        guard let first = frames.first.flatMap({ kept[$0] }) else { return }
        let (width, height, across) = (first.width, first.height, 8)
        let rows = (frames.count + across - 1) / across
        let context = try StillImage.context(width: width * across, height: height * rows)
        for (index, frame) in frames.enumerated() {
            let x = CGFloat(width * (index % across))
            let y = CGFloat(height * (rows - 1 - index / across))
            context.draw(
                kept[frame]!, in: CGRect(x: x, y: y, width: CGFloat(width), height: CGFloat(height))
            )
            StillImage.label(
                String(format: "%+d (%+.3f s)", frame - start, Double(frame - start) / 60),
                in: context, x: x + 6, y: y + 6)
        }
        let image = try #require(context.makeImage())
        try StillImage.writePNG(image, to: out.appendingPathComponent("\(name).png"))
        print("look ease strip \(name): \(frames.count) frames from change at frame \(start)")
    }
}

extension Dictionary where Key == String {
    fileprivate func mapKeys(_ transform: (String) -> String) -> [String: Value] {
        Dictionary(uniqueKeysWithValues: map { (transform($0.key), $0.value) })
    }
}
