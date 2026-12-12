import AppKit
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The song strip in the tuning panel (ADR 0280): the director's plan reaching it through the
/// frame report's panel part, as the panel's other readouts do, and the follower's map with
/// its sound layers reaching the lanes; and, opt-in, stills of it under the panel's charts on
/// corpus tracks.
@MainActor @Suite struct SongStripViewTests {
    /// A 60 s map at 120 BPM, a main part and then a drop at each of `drops`.
    static func map(drops: [Double]) -> SongMap {
        let seconds = 60.0
        let starts = [0] + drops
        let sections = starts.indices.map { index in
            SongSection(
                startSeconds: starts[index],
                endSeconds: index + 1 < starts.count ? starts[index + 1] : seconds,
                kind: index == 0 ? .main : .drop, intensity: 0.9, rise: 0.5,
                dropRank: index == 0 ? nil : starts.count - index)
        }
        return SongMap(
            durationSeconds: seconds,
            frames: Array(
                repeating: SongMap.Frame(intensity: 0.9, level: 0.9, low: 0.8, onsetRate: 10),
                count: SongMap.frameCount(durationSeconds: seconds)),
            beats: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 120, confidence: 0.8),
            sections: sections, character: SongCharacter(calm: 0, hardness: 1, drops: 1, pace: 0.7))
    }

    /// A map handed to the renderer's director reaches the strip through `FlockFrames.panel`,
    /// and a map handed over again, as the deep map is, replaces the strip's.
    @Test func theDirectorsPlanReachesTheStripAndIsReplaced() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 0, tuning: TuningValues(), gpuTimes: GPUTimes()
        ) { _ in }
        let strip = SongStripView(
            frame: NSRect(x: 0, y: 0, width: 480, height: SongStripView.height))
        strip.show(plan: frames.panel.plan, layers: nil, seconds: nil, leadBeats: 8)
        #expect(strip.strip.layout.message == SongStrip.noPlan)
        frames.take([.map(Self.map(drops: [40]))])
        strip.show(plan: frames.panel.plan, layers: nil, seconds: nil, leadBeats: 8)
        #expect(strip.strip.layout.markers.map(\.label) == ["D1"])
        frames.take([.map(Self.map(drops: [20, 40]))])
        strip.show(plan: frames.panel.plan, layers: nil, seconds: nil, leadBeats: 8)
        #expect(strip.strip.layout.markers.map(\.label) == ["D2", "D1"])
    }

    /// The layers come last (ADR 0279): the map the follower has, which the panel reads from
    /// the view, reaches the lanes before and after them, and the map with its layers replaces
    /// the image drawn before it, which the same map again keeps. The map before the layers
    /// has no deep map here: the lanes read only whether a map has layers.
    @Test func theLayersReachTheLanesAfterTheMap() async throws {
        let first = Self.map(drops: [40])
        var whole = first
        whole.layers = SoundLayers(
            voice: SoundLayers.Layer(
                reader: .soundAnalysis,
                strength: Data(repeating: 200, count: SoundLayers.secondCount(durationSeconds: 60)),
                present: [SoundLayers.Stretch(startSeconds: 10, endSeconds: 50)]))
        let follower = SongFollower(
            source: SongSource(
                map: { [whole] _, hand in
                    hand(first)
                    try await Task.sleep(nanoseconds: 50_000_000)
                    return whole
                }, position: { nil }), clock: { 0 })
        let strip = SongStripView(
            frame: NSRect(x: 0, y: 0, width: 480, height: SongStripView.height))
        let plan = SongPlan(map: first, families: [], phraseBeats: 16)
        func show() { strip.show(plan: plan, layers: follower.map, seconds: 30, leadBeats: 8) }
        func draw() throws {
            let bitmap = try #require(strip.bitmapImageRepForCachingDisplay(in: strip.bounds))
            strip.cacheDisplay(in: strip.bounds, to: bitmap)
        }
        follower.follow(path: "/a.flac")
        for _ in 0..<100 where follower.map == nil {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        show()
        #expect(strip.strip.layout.lanesMessage == SongStrip.layersWaiting)
        try draw()
        let before = try #require(strip.image)
        show()
        #expect(strip.image === before)
        for _ in 0..<100 where follower.map?.layers == nil {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        show()
        #expect(strip.strip.layout.lanes.map { $0.reading?.reader } == [.soundAnalysis, nil, nil])
        #expect(strip.image == nil)
        try draw()
        #expect(strip.image.map { $0 !== before } == true)
    }

    // MARK: Stills

    /// The moments the stills are taken at: a track, its time, and what should show there.
    static let moments: [(track: String, seconds: Double, what: String)] = [
        ("06-caspa-louder", 180, "a stop, the drop at 3:12 just ahead"),
        ("17-josh-wink-higher-state", 150, "inside the build before the drop at 2:48"),
    ]
    /// The panel's header width at its default size.
    static let width: CGFloat = TuningPanel.size.width - 24
    static let scale: CGFloat = 2

    /// `VISUALIZER_STRIP_STILLS=<folder> ./scripts/test --filter SongStripViewTests`: the
    /// frame chart, the meters with the track's features at the moment, the beat-source and
    /// analysis lines, and the strip with its lanes, at the panel's default width and twice
    /// its points, one PNG a moment and layers, and `sheet.png`. Each moment three times:
    /// with the Music Understanding results stored under `VISUALIZER_STRIP_RESULTS` (by default
    /// the corpus's results), with SoundAnalysis's voice read over the copy as this Mac's app
    /// reads it, and with the layers still being read. The director runs the 30 s before the
    /// moment so its beat clock has had time to lock.
    @Test func renderTheStrips() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let out = environment["VISUALIZER_STRIP_STILLS"] else { return }
        let results = environment["VISUALIZER_STRIP_RESULTS"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let base = TuningValues()
        var stills: [(label: String, image: CGImage)] = []
        for moment in Self.moments {
            let track = try #require(try manifest.tracks([moment.track]).first)
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let cache = loaded.cache
            let map = cache.map
            var director = Director()
            director.startTrack(loaded.identity, seed: loaded.seed)
            director.useMap(map)
            let lead = Double(base.float(.mapLead))
            for step in 0..<(30 * 60) {
                let seconds = max(moment.seconds - 30, 0) + Double(step) / 60
                let frame = min(Int(seconds * cache.framesPerSecond), cache.features.count - 1)
                _ = director.step(
                    features: cache.features[frame], occupancy: nil, dt: 1.0 / 60, base: base,
                    position: seconds + lead)
            }
            let music = try #require(
                try UnderstandingRun.storedMusic(
                    of: track.id, results: results ?? CorpusPaths.results),
                "no Music Understanding results stored for \(track.id)")
            var understood = map
            understood.layers = SoundLayers(
                instruments: music.reading.instruments, durationSeconds: map.durationSeconds)
            var analysed = map
            analysed.layers = try SoundLayers(
                voiceWindows: await SoundLabels.windows(
                    of: loaded.file, labels: SoundLabels.voice),
                durationSeconds: map.durationSeconds)
            var pending = map
            pending.layers = nil
            let frame = min(Int(moment.seconds * cache.framesPerSecond), cache.features.count - 1)
            let id = String(track.id.prefix(2))
            for (name, layers) in [
                ("Music Understanding", understood), ("SoundAnalysis", analysed),
                ("layers being read", pending),
            ] {
                let image = try Self.panel(
                    plan: director.plan, layers: layers, seconds: moment.seconds,
                    features: cache.features[frame],
                    lines: [
                        "  " + director.beatSource.text,
                        AnalysisStatus(map: layers, playing: true).text,
                    ])
                let file = "\(id)-\(name.split(separator: " ")[0].lowercased()).png"
                try StillImage.writePNG(
                    image, to: folder.appendingPathComponent(file, isDirectory: false))
                stills.append(
                    (
                        "\(id) at \(ContactSheet.clock(moment.seconds)), \(name): \(moment.what)",
                        image
                    ))
            }
        }
        try StillImage.writePNG(
            try Self.sheet(stills),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The chart, the meters, the readout `lines` and the strip as the panel stacks them, on a
    /// dark window's gray.
    static func panel(
        plan: SongPlan?, layers: SongMap?, seconds: Double, features: LiveFeatures,
        lines: [String]
    ) throws -> CGImage {
        let chart = FrameChartView()
        let meters = AudioMeterView()
        let readout = NSTextField(labelWithString: lines.joined(separator: "\n"))
        readout.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        readout.maximumNumberOfLines = 0
        let strip = SongStripView()
        let gap: CGFloat = 6
        let heights: [CGFloat] = [
            64, 40, readout.fittingSize.height, SongStripView.height,
        ]
        let height = heights.reduce(0, +) + gap * CGFloat(heights.count + 1)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width + 2 * gap, height: height))
        container.appearance = NSAppearance(named: .darkAqua)
        container.wantsLayer = true
        container.layer?.backgroundColor = CGColor(gray: 0.16, alpha: 1)
        var top = height - gap
        for (view, viewHeight) in zip([chart, meters, readout, strip] as [NSView], heights) {
            top -= viewHeight
            view.frame = NSRect(x: gap, y: top, width: width, height: viewHeight)
            container.addSubview(view)
            top -= gap
        }
        meters.show(features)
        strip.show(
            plan: plan, layers: layers, seconds: seconds,
            leadBeats: TuningValues().float(.planLead))
        let size = container.bounds.size
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
                pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0))
        bitmap.size = size
        container.cacheDisplay(in: container.bounds, to: bitmap)
        return try #require(bitmap.cgImage)
    }

    /// The stills one under another, each with its label above it.
    static func sheet(_ stills: [(label: String, image: CGImage)]) throws -> CGImage {
        let label = 24
        let width = stills.map(\.image.width).max() ?? 1
        let height = stills.map { $0.image.height + label }.reduce(0, +)
        let context = try StillImage.context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        var top = height
        for still in stills {
            StillImage.label(still.label, in: context, x: 12, y: CGFloat(top - 18), size: 15)
            top -= label + still.image.height
            context.draw(
                still.image,
                in: CGRect(x: 0, y: top, width: still.image.width, height: still.image.height))
        }
        return try #require(context.makeImage())
    }
}
