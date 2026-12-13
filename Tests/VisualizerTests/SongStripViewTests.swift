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

    /// N in the window changes the renderer's director's look, which reaches the panel's look
    /// line through `FlockFrames.panel`. Fails if the panel part leaves the look out.
    @Test func aChangeOfLookReachesThePanelsLine() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 0, tuning: TuningValues(), gpuTimes: GPUTimes()
        ) { _ in }
        frames.take([.nextLook])
        let look = try #require(frames.panel.look)
        #expect(look == renderer.director.lookStatus && look.reason == .hand)
        #expect(look.lines[0] == "look Ribbons/Hues/Orbit → " + LookStatus.label(look.look))
    }

    /// The renderer's director's lead voice reaches the panel's lead line, under the look's
    /// lines, through `FlockFrames.panel`. Fails if the panel part leaves the leads out.
    @Test func theLeadsReachThePanelsLine() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 0, tuning: TuningValues(), gpuTimes: GPUTimes()
        ) { _ in }
        var voice = LeadVoice()
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.82
        _ = voice.step(reports, sectionStart: true, dt: 1.0 / 60)
        renderer.director.leadVoice = voice
        let panel = frames.panel
        #expect(panel.leads == voice)
        let lines = TuningReadouts(
            nominalSeconds: 1.0 / 60, particles: 0, headroom: 1, timestep: .fixed,
            stepSeconds: 0, features: .untapped, look: panel.look, leads: panel.leads,
            gpuName: "", system: ""
        ).lines
        #expect(
            lines.last
                == "  lead  hue: melody 0.82 · shape: melody 0.82 · orbs: none · place: melody 0.82"
        )
        #expect(lines.dropLast().last?.hasPrefix("    arrived") == true, "under the look's lines")
    }

    /// The renderer's director's cast, drawn as a track starts, reaches the panel's cast line,
    /// under the lead line, through `FlockFrames.panel`. Fails if the panel part leaves the
    /// cast out.
    @Test func theCastReachesThePanelsLine() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 0, tuning: TuningValues(), gpuTimes: GPUTimes()
        ) { _ in }
        renderer.director.startTrack(nil, seed: 5)
        let cast = try #require(renderer.director.cast)
        let panel = frames.panel
        #expect(panel.cast == cast)
        let lines = TuningReadouts(
            nominalSeconds: 1.0 / 60, particles: 0, headroom: 1, timestep: .fixed,
            stepSeconds: 0, features: .untapped, look: panel.look, leads: panel.leads,
            cast: panel.cast, gpuName: "", system: ""
        ).lines
        #expect(lines.last == "  cast  " + cast.description)
        #expect(lines.dropLast().last?.hasPrefix("  lead  ") == true, "under the lead line")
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
        // The layers wait for the test, not for a time a loaded Mac can overrun.
        let (layersGate, releaseLayers) = AsyncStream<Void>.makeStream()
        let follower = SongFollower(
            source: SongSource(
                map: { [whole] _, hand in
                    hand(first)
                    for await _ in layersGate { break }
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
        releaseLayers.yield()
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

    /// The track the look stills are of, and the shortest change of look they show, so the
    /// middle of one is a still apart from its ends.
    static let lookTrack = "06-caspa-louder"
    static let shortestChange = 1.5

    /// `VISUALIZER_LOOK_STILLS=<folder> ./scripts/test --filter SongStripViewTests`: the panel's
    /// top with the director's lines and the look line, and the strip with the look's mark, on
    /// one corpus track at three moments around the first change of look after 30 s that lasts
    /// `shortestChange` or more with no other from 3 s before it to 4 s after it: 3 s before
    /// it, its middle, and 4 s after it finished. One PNG each, `sheet.png`, and the lines of
    /// each in `lines.txt`.
    @Test func renderTheLookLine() throws {
        guard let out = ProcessInfo.processInfo.environment["VISUALIZER_LOOK_STILLS"] else {
            return
        }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let track = try #require(try CorpusManifest.load().tracks([Self.lookTrack]).first)
        let loaded = try CorpusRenderTests.load(track, hash: try FeatureCache.sourceHash())
        let cache = loaded.cache
        let base = TuningValues()
        let lead = Double(base.float(.mapLead))
        let steps = Int(Double(cache.features.count) / cache.framesPerSecond * 60)
        /// The track played from its start, `visit` hearing each step's seconds and director
        /// until it returns false.
        func play(_ visit: (Double, Director) -> Bool) {
            var director = Director()
            director.startTrack(loaded.identity, seed: loaded.seed)
            director.useMap(cache.map)
            for step in 0..<steps {
                let seconds = Double(step) / 60
                let frame = min(Int(seconds * cache.framesPerSecond), cache.features.count - 1)
                _ = director.step(
                    features: cache.features[frame], occupancy: nil, dt: 1.0 / 60, base: base,
                    position: seconds + lead)
                if !visit(seconds, director) { return }
            }
        }
        // Each change's start and length.
        var changes: [(start: Double, seconds: Double)] = []
        var counted = 0
        play { seconds, director in
            if director.looks.changes != counted {
                counted = director.looks.changes
                changes.append((seconds, Double(director.lookStatus.change.seconds)))
            }
            return true
        }
        let picked = try #require(
            changes.indices.first { index in
                let change = changes[index]
                return change.start > 30 && change.seconds >= Self.shortestChange
                    && (index == 0 || changes[index - 1].start < change.start - 3)
                    && (index + 1 == changes.count
                        || changes[index + 1].start > change.start + change.seconds + 4)
            }, "no change of look to show: \(changes)")
        let change = changes[picked]
        let times = [
            (change.start - 3, "3 s before a change of look"),
            (change.start + change.seconds / 2, "the middle of the change"),
            (change.start + change.seconds + 4, "4 s after it finished"),
        ]
        var moments: [(what: String, seconds: Double, director: Director)] = []
        play { seconds, director in
            let next = times[moments.count]
            if seconds >= next.0 { moments.append((next.1, seconds, director)) }
            return moments.count < times.count
        }
        var stills: [(label: String, image: CGImage)] = []
        var text = ""
        for (index, moment) in moments.enumerated() {
            let frame = min(Int(moment.seconds * cache.framesPerSecond), cache.features.count - 1)
            let readouts = TuningReadouts(
                nominalSeconds: 1.0 / 60, particles: 0, headroom: 1, timestep: .fixed,
                stepSeconds: 0, features: cache.features[frame],
                director: moment.director.readout, beatSource: moment.director.beatSource,
                look: moment.director.lookStatus,
                analysis: AnalysisStatus(map: cache.map, playing: true), gpuName: "", system: "")
            // The readouts' lines from the director's on, as the panel shows them.
            let lines = Array(readouts.lines.dropFirst(4))
            text += "\(moment.what):\n" + lines.joined(separator: "\n") + "\n\n"
            let image = try Self.panel(
                plan: moment.director.plan, layers: cache.map, seconds: moment.seconds,
                features: cache.features[frame], lines: lines, look: moment.director.lookStatus)
            try StillImage.writePNG(
                image,
                to: folder.appendingPathComponent("look-\(index + 1).png", isDirectory: false))
            let at = ContactSheet.clock(moment.seconds)
            stills.append(("\(track.id.prefix(2)) at \(at): \(moment.what)", image))
        }
        try text.write(
            to: folder.appendingPathComponent("lines.txt", isDirectory: false), atomically: true,
            encoding: .utf8)
        try StillImage.writePNG(
            try Self.sheet(stills),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The chart, the meters, the readout `lines` and the strip as the panel stacks them, on a
    /// dark window's gray.
    static func panel(
        plan: SongPlan?, layers: SongMap?, seconds: Double, features: LiveFeatures,
        lines: [String], look: LookStatus? = nil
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
            leadBeats: TuningValues().float(.planLead), look: look)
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
