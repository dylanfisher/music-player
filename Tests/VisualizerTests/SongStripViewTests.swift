import AppKit
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The song strip in the tuning panel (ADR 0280): the director's plan reaching it through the
/// frame report's panel part, as the panel's other readouts do; and, opt-in, stills of it under
/// the panel's charts on corpus tracks.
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
        let strip = SongStripView(frame: NSRect(x: 0, y: 0, width: 480, height: 84))
        strip.show(plan: frames.panel.plan, seconds: nil, leadBeats: 8)
        #expect(strip.strip.layout.message == SongStrip.noPlan)
        frames.take([.map(Self.map(drops: [40]))])
        strip.show(plan: frames.panel.plan, seconds: nil, leadBeats: 8)
        #expect(strip.strip.layout.markers.map(\.label) == ["D1"])
        frames.take([.map(Self.map(drops: [20, 40]))])
        strip.show(plan: frames.panel.plan, seconds: nil, leadBeats: 8)
        #expect(strip.strip.layout.markers.map(\.label) == ["D2", "D1"])
    }

    // MARK: Stills

    /// The moments the stills are taken at: a track, its time, and what should show there.
    static let moments: [(track: String, seconds: Double, what: String)] = [
        ("06-caspa-louder", 180, "a stop, the drop at 3:12 just ahead"),
        ("17-josh-wink-higher-state", 150, "inside the build before the drop at 2:48"),
        ("22-burial-archangel", 60, "a single build, few events"),
    ]
    /// The panel's header width at its default size.
    static let width: CGFloat = TuningPanel.size.width - 24
    static let scale: CGFloat = 2

    /// `VISUALIZER_STRIP_STILLS=<folder> ./scripts/test --filter SongStripViewTests`: the
    /// frame chart, the meters with the track's features at the moment, and the strip, at the
    /// panel's default width and twice its points, one PNG a moment and `sheet.png`.
    @Test func renderTheStrips() throws {
        guard let out = ProcessInfo.processInfo.environment["VISUALIZER_STRIP_STILLS"] else {
            return
        }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var stills: [(label: String, image: CGImage)] = []
        for moment in Self.moments {
            let track = try #require(try manifest.tracks([moment.track]).first)
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            var director = Director()
            director.startTrack(loaded.identity, seed: loaded.seed)
            director.useMap(loaded.cache.map)
            let cache = loaded.cache
            let frame = min(Int(moment.seconds * cache.framesPerSecond), cache.features.count - 1)
            let image = try Self.panel(
                plan: director.plan, seconds: moment.seconds, features: cache.features[frame])
            let id = String(track.id.prefix(2))
            try StillImage.writePNG(
                image, to: folder.appendingPathComponent("\(id).png", isDirectory: false))
            stills.append(
                ("\(id) at \(ContactSheet.clock(moment.seconds)): \(moment.what)", image))
        }
        try StillImage.writePNG(
            try Self.sheet(stills),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The chart, the meters and the strip as the panel stacks them, on a dark window's gray.
    static func panel(plan: SongPlan?, seconds: Double, features: LiveFeatures) throws -> CGImage {
        let chart = FrameChartView()
        let meters = AudioMeterView()
        let strip = SongStripView()
        let gap: CGFloat = 6
        let heights: [CGFloat] = [64, 40, SongStripView.height]
        let height = heights.reduce(0, +) + gap * CGFloat(heights.count + 1)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width + 2 * gap, height: height))
        container.wantsLayer = true
        container.layer?.backgroundColor = CGColor(gray: 0.16, alpha: 1)
        var top = height - gap
        for (view, viewHeight) in zip([chart, meters, strip] as [NSView], heights) {
            top -= viewHeight
            view.frame = NSRect(x: gap, y: top, width: width, height: viewHeight)
            container.addSubview(view)
            top -= gap
        }
        meters.show(features)
        strip.show(plan: plan, seconds: seconds, leadBeats: TuningValues().float(.planLead))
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
