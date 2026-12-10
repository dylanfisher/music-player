import CoreGraphics
import Foundation
import ImageIO
import Metal
import Testing
import UniformTypeIdentifiers

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A clip of frames from `TestPattern`, written as PNGs under `.build/visualizer-clip/`
/// for a person to look at, with the GPU time per frame at the full particle count. It takes
/// about a minute, so it runs only when `VISUALIZER_CLIP` is set. `VISUALIZER_SETTINGS` names
/// a file of settings in Copy Settings' text to draw with, as `--visualizer-settings` does,
/// and the frames go in a folder named after it.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CLIP"] != nil), .serialized)
struct FlockClipTests {
    static let width = 1920
    static let height = 1080
    static let fps = 120.0
    static let seconds = 20.0
    /// The frames written, in seconds; 10.0 is on a kick.
    static let written: [Double] = [2, 6, 10, 10.1, 14.3, 19.9]
    /// The director's run: past two sections of 64 beats at the pattern's 120 BPM, and
    /// where its sheet of a frame a beat starts.
    static let directorSeconds = 140.0
    static let sheetStart = 30.0

    static let settingsFile = ProcessInfo.processInfo.environment["VISUALIZER_SETTINGS"].map {
        URL(fileURLWithPath: $0, isDirectory: false)
    }

    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/visualizer-clip")
        .appendingPathComponent(
            settingsFile?.deletingPathExtension().lastPathComponent ?? "defaults",
            isDirectory: true)

    private func fullRenderer() throws -> FlockRenderer {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let device = try FlockRenderer.systemDevice()
        let tuning =
            try Self.settingsFile.map { try VisualizerSettings(contentsOf: $0).values }
            ?? TuningValues()
        let renderer = try FlockRenderer(
            device: device,
            particleCount: tuning.particles(tier: FlockRenderer.particleCount(for: device)))
        renderer.tuning = tuning
        return renderer
    }

    /// What `--snapshot-of visualizer` shows: no audio, 600 steps, then one frame.
    @MainActor @Test func writeAStillWithNoAudio() throws {
        let renderer = try fullRenderer()
        let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)
        let target = try renderer.makeTarget(width: Self.width, height: Self.height)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<Visualizer.snapshotSteps {
            renderer.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
        }
        renderer.encodeFrame(into: target, features: quiet, dt: 1.0 / 60, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        try Self.writePNG(
            renderer.pixels(of: target), to: Self.folder.appendingPathComponent("still.png"))
    }

    /// A still of each event, from no audio so only the event shows, after the snapshot's
    /// steps: none, a shock from the low orb mid-flight, a burst a second after it starts, a
    /// comet mid-crossing, and spread 0 and 1, with the occupancy of each; the director off,
    /// so only the event moves.
    @MainActor @Test func writeEventStills() throws {
        let quiet = LiveFeatures.untapped
        func still(
            _ name: String, spread: Double = 0, seconds: Double = 0,
            fire: (inout FlockEvents, FlockRenderer) -> Void = { _, _ in }
        ) throws {
            let renderer = try fullRenderer()
            renderer.tuning[.spread] = spread
            renderer.tuning[.director] = 0
            renderer.tuning.silenceSwarm()
            let target = try renderer.makeTarget(width: Self.width, height: Self.height)
            // Committed in batches, as frames would be, so the occupancy counts arrive.
            func steps(_ count: Int) throws {
                for index in 0..<count {
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(features: quiet, dt: 1.0 / 60, on: commands)
                    commands.commit()
                    if index % 30 == 29 { commands.waitUntilCompleted() }
                }
            }
            try steps(Visualizer.snapshotSteps)
            fire(&renderer.events, renderer)
            try steps(Int((seconds * 60).rounded()))
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: quiet, dt: 1.0 / 60, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            print(
                String(
                    format: "visualizer event %@: occupancy %.3f", name,
                    try renderer.readOccupancy()))
            try Self.writePNG(
                renderer.pixels(of: target),
                to: Self.folder.appendingPathComponent("event-\(name).png"))
        }
        try still("none")
        try still("shock", seconds: 0.3) { events, renderer in
            events.startShock(at: renderer.orbs.orbs[0].position, size: 1)
        }
        try still("burst", seconds: 1) { events, _ in events.startBurst(size: 1) }
        let crossing = TuningValues()[.cometSeconds]
        for share in [0.3, 0.5, 0.7] {
            try still(String(format: "comet-%.1f", share), seconds: crossing * share) { events, _ in
                events.startComet(size: 1)
            }
        }
        try still("spread-0", seconds: 10)
        try still("spread-1", spread: 1, seconds: 10)
    }

    /// A still of each formation and each palette over the pattern, the director off and
    /// the look held from the panel, with the GPU time a frame at the full count and at 2M
    /// (ADR 0248). The formation's stills use the start look's palette, the palettes' the
    /// ribbons.
    @Test func writeLookStills() throws {
        func still(_ name: String, count: Int?, _ set: (inout TuningValues) -> Void) throws {
            let full = try fullRenderer()
            let renderer =
                try count.map { try FlockRenderer(device: full.device, particleCount: $0) } ?? full
            renderer.tuning = full.tuning
            renderer.tuning[.director] = 0
            renderer.tuning.silenceSwarm()
            set(&renderer.tuning)
            let target = try renderer.makeTarget(width: Self.width, height: Self.height)
            var shaping = AudioShaping()
            var gpuSeconds: [Double] = []
            for index in 0..<Int(12 * Self.fps) {
                let time = Double(index) / Self.fps
                let features = shaping.features(
                    live: TestPattern.at(time), mode: .live,
                    smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / Self.fps)
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / Self.fps), headroom: 1,
                    on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                if index > Int(2 * Self.fps) {
                    gpuSeconds.append(commands.gpuEndTime - commands.gpuStartTime)
                }
            }
            print(
                String(
                    format: "visualizer look %@ at %d: GPU %.2f ms mean", name,
                    renderer.particleCount,
                    gpuSeconds.reduce(0, +) / Double(gpuSeconds.count) * 1000))
            if count == nil {
                try Self.writePNG(
                    renderer.pixels(of: target),
                    to: Self.folder.appendingPathComponent("look-\(name).png"))
            }
        }
        // VISUALIZER_LOOKS names the stills to write again, comma-separated, without timing
        // 2M.
        let only = ProcessInfo.processInfo.environment["VISUALIZER_LOOKS"].map {
            Set($0.split(separator: ",").map(String.init))
        }
        func wanted(_ name: String) -> Bool { only?.contains(name) ?? true }
        for formation in Formation.picks where wanted(formation.rawValue) {
            for count in only == nil ? [nil, 2_000_000] : [nil] {
                try still(formation.rawValue, count: count) {
                    $0[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
                }
            }
        }
        for palette in Palette.picks where wanted("palette-\(palette.rawValue)") {
            try still("palette-\(palette.rawValue)", count: nil) {
                $0[.palette] = Double(Palette.allCases.firstIndex(of: palette)!)
            }
        }
        for law in BrightnessLaw.picks where wanted("law-\(law.rawValue)") {
            try still("law-\(law.rawValue)", count: nil) {
                $0[.brightnessLaw] = Double(BrightnessLaw.allCases.firstIndex(of: law)!)
            }
        }
        for camera in CameraMove.picks where wanted("camera-\(camera.rawValue)") {
            try still("camera-\(camera.rawValue)", count: nil) {
                $0[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: camera)!)
            }
        }
    }

    @Test func writeAClip() throws {
        let renderer = try fullRenderer()
        let folder = Self.folder
        let target = try renderer.makeTarget(width: Self.width, height: Self.height)
        let frames = Int(Self.seconds * Self.fps)
        var gpuSeconds: [Double] = []
        let writtenFrames = Set(Self.written.map { Int(($0 * Self.fps).rounded()) })
        // The pattern shaped as the view shapes the live features.
        var shaping = AudioShaping()
        for index in 0..<frames {
            let commands = try #require(renderer.makeCommandBuffer())
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: TestPattern.at(time), mode: .live,
                smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / Self.fps)
            renderer.encodeFrame(
                into: target, features: features, dt: Float(1 / Self.fps),
                headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            if index > 60 { gpuSeconds.append(commands.gpuEndTime - commands.gpuStartTime) }
            if writtenFrames.contains(index) {
                let name = String(format: "frame-%05.2fs.png", time)
                try Self.writePNG(
                    renderer.pixels(of: target), to: folder.appendingPathComponent(name))
            }
        }
        let sorted = gpuSeconds.sorted()
        let mean = gpuSeconds.reduce(0, +) / Double(gpuSeconds.count)
        print(
            String(
                format: "visualizer clip %@: %d particles at %dx%d, GPU %.2f ms mean, %.2f ms p95",
                Self.folder.lastPathComponent, renderer.particleCount, Self.width, Self.height,
                mean * 1000,
                sorted[sorted.count * 95 / 100] * 1000))
    }

    /// The GPU time a frame of the pattern at each particle count, 1,920 by 1,080, after a
    /// second to settle (ADR 0247).
    @Test func measureParticleCounts() throws {
        for count in [1_000_000, 2_000_000, 3_000_000, 5_000_000] {
            let device = try FlockRenderer.systemDevice()
            let renderer = try FlockRenderer(device: device, particleCount: count)
            let target = try renderer.makeTarget(width: Self.width, height: Self.height)
            var shaping = AudioShaping()
            var gpuSeconds: [Double] = []
            for index in 0..<720 {
                let time = Double(index) / Self.fps
                let features = shaping.features(
                    live: TestPattern.at(time), mode: .live, smoothingSeconds: 0.3,
                    dt: 1 / Self.fps)
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / Self.fps), headroom: 1,
                    on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
                if index >= 120 { gpuSeconds.append(commands.gpuEndTime - commands.gpuStartTime) }
            }
            let sorted = gpuSeconds.sorted()
            print(
                String(
                    format: "visualizer particles %d: GPU %.2f ms mean, %.2f ms p95", count,
                    gpuSeconds.reduce(0, +) / Double(gpuSeconds.count) * 1000,
                    sorted[sorted.count * 95 / 100] * 1000))
        }
    }

    /// The GPU's time a frame with the calm haze, its banks and the slow trails at their most
    /// (ADR 0248, 99i3 and 99j): the director off, so nothing else moves, and those on as the director would set
    /// them for a calm track with four in ten particles trailing; and the same with them off.
    @Test func measureSlowTrails() throws {
        for count in [1_000_000, 2_000_000] {
            for on in [false, true] {
                let renderer = try FlockRenderer(
                    device: FlockRenderer.systemDevice(), particleCount: count)
                renderer.tuning[.director] = 0
                renderer.tuning.silenceSwarm()
                renderer.tuning[.spread] = 1
                renderer.tuning[.topSpeed] = 0.08
                if on {
                    var ambience = Ambience.Frame()
                    ambience.steer = 1.2
                    ambience.windSpeed = 0.08
                    ambience.cloud = 0.5
                    ambience.trail = 0.8
                    ambience.trailShare = Float(Tune.slowTrails.range.upperBound) * 0.4
                    // The banks (99j) at their default.
                    ambience.bank = Float(Tune.hazeBanks.defaultValue)
                    ambience.settle = Ambience.bankSettle
                    ambience.separation = 1 - Ambience.bankParting
                    ambience.white = Ambience.calmWhite
                    renderer.ambience = ambience
                }
                let target = try renderer.makeTarget(width: Self.width, height: Self.height)
                var gpuSeconds: [Double] = []
                for index in 0..<720 {
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeFrame(
                        into: target, features: FlockRendererTests.quiet,
                        dt: Float(1 / Self.fps), headroom: 1, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                    #expect(commands.error == nil)
                    if index >= 120 {
                        gpuSeconds.append(commands.gpuEndTime - commands.gpuStartTime)
                    }
                }
                let sorted = gpuSeconds.sorted()
                print(
                    String(
                        format: "visualizer slow trails %@ at %d: GPU %.2f ms mean, %.2f ms p95",
                        on ? "on" : "off", count,
                        gpuSeconds.reduce(0, +) / Double(gpuSeconds.count) * 1000,
                        sorted[sorted.count * 95 / 100] * 1000))
            }
        }
    }

    /// The director (ADR 0246, ADR 0247) for `directorSeconds` over the test pattern, an
    /// ambient stand-in and a hard techno one: a timeline of every beat and event printed,
    /// stills after each phrase's event, the drop's burst, each mood and the lowest and
    /// highest intensity, a sheet of one frame a beat over the 64 beats from `sheetStart`, and a
    /// strip of 8 frames across one beat. `VISUALIZER_MUSIC` limits it to one of the three.
    @Test(arguments: ["pattern", "ambient", "hard"])
    func writeADirectorRun(_ music: String) throws {
        // VISUALIZER_MUSIC names the one run to make: pattern, ambient or hard.
        if let only = ProcessInfo.processInfo.environment["VISUALIZER_MUSIC"], only != music {
            return
        }
        let source: (Double) -> LiveFeatures =
            switch music {
            case "ambient": DirectorTests.ambient
            case "hard": DirectorTests.hard
            default: TestPattern.at
            }
        let renderer = try fullRenderer()
        let folder = Self.folder.appendingPathComponent(
            music == "pattern" ? "director" : "director-\(music)", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = try renderer.makeTarget(width: Self.width, height: Self.height)
        let fps = 60.0
        let frames = Int(Self.directorSeconds * fps)
        var shaping = AudioShaping()
        var pending: [(frame: Int, name: String)] = []
        var lastBeat = renderer.director.clock.beats
        var looksSeen: Set<String> = []
        var lowest: (value: Float, frame: Int)?
        var highest: (value: Float, frame: Int)?
        let sheetColumns = 8
        let cell = (width: Self.width / sheetColumns, height: Self.height / sheetColumns)
        let sheet = try Self.srgbContext(width: Self.width, height: Self.height)
        var sheetFrames = 0
        /// The frame after a beat began, drawn for the sheet.
        var sheetDue = false
        var commands = try #require(renderer.makeCommandBuffer())
        print("visualizer director run: \(music)")
        print(
            "time     beat  bar  phrase  BPM     intensity  fast  calm  formation  occupancy  event"
        )
        for index in 0..<frames {
            let time = Double(index) / fps
            let features = shaping.features(
                live: source(time), mode: .live,
                smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / fps)
            let due = pending.filter { $0.frame == index }
            let director = renderer.director
            let drawsSheet = sheetDue
            sheetDue = false
            if due.isEmpty && !drawsSheet {
                renderer.encodeStep(features: features, dt: Float(1 / fps), on: commands)
            } else {
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / fps), headroom: 1,
                    on: commands)
            }
            commands.commit()
            if !due.isEmpty || drawsSheet || index % 30 == 29 {
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
            }
            if !due.isEmpty || drawsSheet {
                let pixels = try renderer.pixels(of: target)
                let image = try Self.srgbImage(pixels)
                for still in due {
                    try Self.writePNG(image, to: folder.appendingPathComponent(still.name + ".png"))
                    print("visualizer still \(music) \(still.name): " + Self.describe(pixels))
                }
                if drawsSheet {
                    let column = sheetFrames % sheetColumns
                    let row = sheetFrames / sheetColumns
                    sheet.draw(
                        image,
                        in: CGRect(
                            x: column * cell.width,
                            y: Self.height - (row + 1) * cell.height,
                            width: cell.width, height: cell.height))
                    sheetFrames += 1
                }
            }
            commands = try #require(renderer.makeCommandBuffer())
            pending.removeAll { $0.frame == index }
            let after = renderer.director
            let direction = try #require(renderer.direction)
            let event = direction.event
            func later(_ seconds: Double, _ name: String) {
                pending.append(
                    (index + Int(seconds * fps), String(format: "%@-%05.1fs", name, time)))
            }
            switch event {
            case .phrase(let kind)?:
                later(0.4, "phrase-" + kind.rawValue.replacingOccurrences(of: " ", with: "-"))
            case .cue(.drop)?: later(1, "drop")
            default: break
            }
            if after.looks.look != director.looks.look {
                let look = after.looks.look
                looksSeen.insert(look.description)
                later(
                    8 * Double(after.clock.beatSeconds),
                    "look-\(look.formation.rawValue)-\(look.palette.rawValue)")
            }
            if index == Int(10 * fps) { later(1 / fps, "look-start") }
            if time > 20 {
                let value = after.intensity.value
                if value < (lowest?.value ?? .infinity) { lowest = (value, index) }
                if value > (highest?.value ?? -.infinity) { highest = (value, index) }
            }
            let began = after.clock.beats != lastBeat
            sheetDue = began && time >= Self.sheetStart && sheetFrames < 64
            if began || (event != nil && event != .bar) {
                print(
                    String(
                        format: "%6.2fs  %4d  %3d  %6d  %6.1f  %9.2f  %4.2f  %4.2f  %-7@  %9@  %@",
                        time, after.clock.beats, after.clock.beats / 4 + 1,
                        after.clock.beats / after.phraseBeats + 1, after.clock.bpm,
                        after.intensity.value, after.intensity.fast, after.character.calm,
                        after.looks.look.formation.rawValue,
                        renderer.occupancy.map { String(format: "%.2f", $0) } ?? "-",
                        event?.description ?? ""))
            }
            lastBeat = after.clock.beats
        }
        commands.commit()
        commands.waitUntilCompleted()
        print("visualizer director looks seen: \(looksSeen.sorted())")
        // One beat of frames from a beat's start, 8 of them in a strip, to show the kick's thump.
        var stripBeat = renderer.director.clock.beats
        var stripFrames = 0
        var stripped = 0
        let strip = try Self.srgbContext(width: Self.width, height: Self.height)
        let stripEvery = 4
        var stripIndex = frames
        while stripped < 8 && stripIndex < frames + Int(4 * fps) {
            let time = Double(stripIndex) / fps
            let features = shaping.features(
                live: source(time), mode: .live,
                smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1 / fps)
            commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: features, dt: Float(1 / fps), headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            stripIndex += 1
            if stripFrames == 0 && renderer.director.clock.beats == stripBeat { continue }
            if stripFrames % stripEvery == 0 {
                let pixels = try renderer.pixels(of: target)
                let place = stripped
                strip.draw(
                    try Self.srgbImage(pixels),
                    in: CGRect(
                        x: (place % 4) * Self.width / 4,
                        y: Self.height - (place / 4 + 1) * Self.height / 2,
                        width: Self.width / 4, height: Self.height / 2))
                stripped += 1
                print(
                    String(
                        format: "visualizer strip %@ %d: thump %.3f, %@", music, place,
                        renderer.lastStep?.draw.w ?? 0, Self.describe(pixels)))
            }
            stripFrames += 1
            stripBeat = renderer.director.clock.beats
        }
        try Self.writePNG(
            #require(strip.makeImage()), to: folder.appendingPathComponent("strip-one-beat.png"))
        print("visualizer director log (\(music)):")
        for line in renderer.director.log.lines { print("  " + line) }
        try Self.writePNG(
            #require(sheet.makeImage()), to: folder.appendingPathComponent("sheet-64-beats.png"))
        // The intensity stills, from a second run to the frames found in this one.
        let lowFrame = try #require(lowest).frame
        let highFrame = try #require(highest).frame
        print(
            String(
                format:
                    "visualizer director intensity: lowest %.2f at %.1fs, highest %.2f at %.1fs",
                lowest!.value, Double(lowFrame) / fps, highest!.value, Double(highFrame) / fps))
        let again = try fullRenderer()
        var reshaping = AudioShaping()
        commands = try #require(again.makeCommandBuffer())
        for index in 0...max(lowFrame, highFrame) {
            let time = Double(index) / fps
            let features = reshaping.features(
                live: source(time), mode: .live,
                smoothingSeconds: again.tuning[.audioSmoothing], dt: 1 / fps)
            guard index == lowFrame || index == highFrame else {
                again.encodeStep(features: features, dt: Float(1 / fps), on: commands)
                if index % 30 == 29 {
                    commands.commit()
                    commands = try #require(again.makeCommandBuffer())
                }
                continue
            }
            again.encodeFrame(
                into: target, features: features, dt: Float(1 / fps), headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            let pixels = try again.pixels(of: target)
            print(
                "visualizer still \(music) \(index == lowFrame ? "intensity-low" : "intensity-high"): "
                    + Self.describe(pixels))
            try Self.writePNG(
                pixels,
                to: folder.appendingPathComponent(
                    index == lowFrame ? "intensity-low.png" : "intensity-high.png"))
            commands = try #require(again.makeCommandBuffer())
        }
        commands.commit()
    }

    /// The mean linear brightness of RGBA floats, the share of pixels lit, and the box those
    /// pixels fill as shares of the width and height, to compare pictures by.
    static func describe(_ pixels: [Float]) -> String {
        var sum: Float = 0
        var lit = 0
        var box = (minX: width, maxX: -1, minY: height, maxY: -1)
        for y in 0..<height {
            for x in 0..<width {
                let at = (y * width + x) * 4
                let light = 0.2126 * pixels[at] + 0.7152 * pixels[at + 1] + 0.0722 * pixels[at + 2]
                sum += light
                if light > 0.02 {
                    lit += 1
                    box = (min(box.minX, x), max(box.maxX, x), min(box.minY, y), max(box.maxY, y))
                }
            }
        }
        let count = Float(width * height)
        return String(
            format: "mean %.4f, lit %.3f, box %.2f x %.2f", sum / count, Float(lit) / count,
            Float(max(box.maxX - box.minX, 0)) / Float(width),
            Float(max(box.maxY - box.minY, 0)) / Float(height))
    }

    /// RGBA floats in extended linear Display P3, as an 8-bit sRGB PNG.
    static func writePNG(_ pixels: [Float], to url: URL) throws {
        let image = try Self.srgbImage(pixels)
        try Self.writePNG(image, to: url)
    }

    /// RGBA floats in extended linear Display P3, as an 8-bit sRGB image.
    static func srgbImage(_ pixels: [Float]) throws -> CGImage {
        var pixels = pixels
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        let image = try pixels.withUnsafeMutableBytes { bytes in
            try #require(
                CGContext(
                    data: bytes.baseAddress, width: Self.width, height: Self.height,
                    bitsPerComponent: 32, bytesPerRow: Self.width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage())
        }
        let context = try Self.srgbContext(width: Self.width, height: Self.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        return try #require(context.makeImage())
    }

    static func srgbContext(width: Int, height: Int) throws -> CGContext {
        let srgb = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        return try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: srgb,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
}
