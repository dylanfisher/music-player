import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills and figures of the lead voice on the shape, the orbs and the place (99u2, ADR 0271),
/// opt-in: `VISUALIZER_LEAD_CHANNELS=<folder> ./scripts/test --filter LeadChannelStills`. For
/// each track the director alone runs the whole track at a Lead voice of 0 and of its default:
/// per channel, the share of time it is led and the correlation of the value it owns with its
/// lead's over the led frames. Moments where the brief asks (the piano leading the shape and
/// the place on C U Soon, the melody on Breathe, the layers leading the orbs on Wormhole) are
/// drawn at 2 million particles in pairs two seconds apart, played from the track's start,
/// before (0) and after (the default). One labelled sheet, `sheet.png`, each still full size,
/// and `README.md` with the figures, in the folder; with `VISUALIZER_LEAD_FIGURES_ONLY=1`, the
/// figures alone, drawing nothing.
@Suite struct LeadChannelStills {
    static let environment = ProcessInfo.processInfo.environment

    /// The tracks, the channels whose lead each moment needs and by whom, and how many moments.
    static let asks:
        [(id: String, lead: LeadVoice.Driver, channels: [LeadVoice.Channel], count: Int)] = [
            ("05", .piano, [.shape, .place], 2),
            ("02", .melody, [.shape, .place], 2),
            ("30", .layers, [.orbs], 1),
        ]
    static let channels: [LeadVoice.Channel] = [.shape, .orbs, .place]
    /// The pull over which a frame counts as held by its lead.
    static let held: Float = 0.8
    /// The seconds between the two stills of a pair.
    static let pair = 2.0

    /// What a channel owns and what its lead gives, in a frame: the form's lean (where a form
    /// is treated, else nil), the aim along the diagonal in reaches, the paths' radius.
    static func values(
        _ channel: LeadVoice.Channel, _ direction: Direction, _ trace: DirectorTrace
    ) -> (owned: Float, led: Float)? {
        switch channel {
        case .shape:
            guard direction.shapeOrganic.a.x > 0 else { return nil }
            return (direction.shapeOrganic.c.y, trace.channels.lean)
        case .place:
            let aim = direction.body.aim / FormBody.reach
            return ((aim.x + aim.y) / 2, PitchMap.side(of: trace.channels.place.value))
        case .orbs:
            return (direction.orchestrated.pathRadius, trace.channels.orbs.value)
        case .hue:
            return nil
        }
    }

    /// Pearson's correlation of `a` and `b`, 0 with fewer than two pairs.
    static func correlation(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count > 1 else { return 0 }
        let n = Float(a.count)
        let (ma, mb) = (a.reduce(0, +) / n, b.reduce(0, +) / n)
        var (ab, aa, bb): (Float, Float, Float) = (0, 0, 0)
        for (x, y) in zip(a, b) {
            ab += (x - ma) * (y - mb)
            aa += (x - ma) * (x - ma)
            bb += (y - mb) * (y - mb)
        }
        return ab / max((aa * bb).squareRoot(), 1e-9)
    }

    /// Up to `count` moments where `wanted` holds, one a frame: from the longest stretches
    /// first, past the opening, at least 15 s apart, each so the pair's second still falls in
    /// the stretch too, in time order.
    static func moments(_ wanted: [Bool], count: Int) -> [Double] {
        let fps = CorpusRun.framesPerSecond
        var stretches: [(start: Double, length: Double)] = []
        var start: Int?
        for index in 0...wanted.count {
            let on = index < wanted.count && wanted[index]
            if on, start == nil { start = index }
            if !on, let first = start {
                let from = max(Double(first) / fps, LeadStills.settle)
                let length = Double(index) / fps - from
                if length >= pair + 1 { stretches.append((from, length)) }
                start = nil
            }
        }
        var chosen: [Double] = []
        for stretch in stretches.sorted(by: { $0.length > $1.length }) where chosen.count < count {
            let moment = stretch.start + stretch.length / 2 - pair / 2
            if chosen.allSatisfy({ abs($0 - moment) >= LeadStills.apart }) { chosen.append(moment) }
        }
        // A track led in one long stretch gives more moments within it, a third of the way in
        // and on.
        for stretch in stretches.sorted(by: { $0.length > $1.length }) {
            for moment in stride(
                from: stretch.start + stretch.length / 3, to: stretch.start + stretch.length - pair,
                by: LeadStills.apart)
            where chosen.count < count
                && chosen.allSatisfy({ abs($0 - moment) >= LeadStills.apart })
            {
                chosen.append(moment)
            }
        }
        return chosen.sorted()
    }

    @Test func renderTheLeadChannels() throws {
        guard let out = Self.environment["VISUALIZER_LEAD_CHANNELS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let strength = Tune.leadVoice.defaultValue
        var rows: [[DropStills.Still]] = []
        var readme = [
            "# The lead voice on the shape, the orbs and the place", "",
            "Lead voice 0 (before) against \(strength) (after), the director alone over each "
                + "whole track at \(CorpusRun.framesPerSecond) fps. Per channel: the share of "
                + "time it is led, and the correlation of the value it owns with its lead's over "
                + "the led frames (the shape: the form's cover's lean against the lead's note's "
                + "side on the diagonal, where a form is treated; the place: the form's aim "
                + "along the diagonal against the note's side; the orbs: the paths' radius "
                + "against the layers' share).", "",
            "| track | channel | led before | led after | r before | r after | mean pull after | pulled over 0.8: time, r |",
            "|---|---|---|---|---|---|---|---|",
        ]
        var momentLines: [String] = []
        for ask in Self.asks {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(ask.id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let cache = loaded.cache
            var figures: [[(led: Double, r: Float, pull: Float, spread: SIMD2<Float>)]] = []
            var wanted: [Bool] = []
            for value in [0, strength] {
                var base = TuningValues()
                base[.leadVoice] = value
                var frames = 0
                var led = [Int](repeating: 0, count: Self.channels.count)
                var pairs = [[(Float, Float)]](repeating: [], count: Self.channels.count)
                var pulls = [Float](repeating: 0, count: Self.channels.count)
                var held = [[(Float, Float)]](repeating: [], count: Self.channels.count)
                _ = DirectorTimeline.run(
                    track: loaded.identity, seed: loaded.seed, map: cache.map,
                    framesPerSecond: CorpusRun.framesPerSecond, base: base,
                    observe: { _, direction, trace in
                        frames += 1
                        for (index, channel) in Self.channels.enumerated()
                        where trace.leads.lead(of: channel) != nil {
                            led[index] += 1
                            pulls[index] += trace.channels[channel].pull
                            if let pair = Self.values(channel, direction, trace) {
                                pairs[index].append(pair)
                                if trace.channels[channel].pull > Self.held {
                                    held[index].append(pair)
                                }
                            }
                        }
                        guard value != 0 else { return }
                        wanted.append(
                            ask.channels.allSatisfy { trace.leads.lead(of: $0) == ask.lead })
                    },
                    features: { frame in
                        frame <= cache.features.count ? cache.features[frame - 1] : nil
                    })
                figures.append(
                    (0..<Self.channels.count).map { index in
                        (
                            Double(led[index]) / Double(max(frames, 1)),
                            Self.correlation(
                                pairs[index].map(\.0), pairs[index].map(\.1)),
                            pulls[index] / Float(max(led[index], 1)),
                            SIMD2(
                                Float(held[index].count) / Float(max(frames, 1)),
                                Self.correlation(held[index].map(\.0), held[index].map(\.1)))
                        )
                    })
            }
            for (index, channel) in Self.channels.enumerated() {
                let (before, after) = (figures[0][index], figures[1][index])
                readme.append(
                    String(
                        format: "| %@ | %@ | %.0f%% | %.0f%% | %.2f | %.2f | %.2f | %.0f%%, %.2f |",
                        track.id, channel.label, 100 * before.led, 100 * after.led, before.r,
                        after.r, after.pull, 100 * after.spread.x, after.spread.y))
            }
            let moments = Self.moments(wanted, count: ask.count)
            momentLines.append(
                "- \(track.id): "
                    + moments.map { ContactSheet.clock($0) }.joined(separator: ", ")
                    + " (\(ask.lead.label) leading \(ask.channels.map(\.label).joined(separator: ", ")))"
            )
            guard Self.environment["VISUALIZER_LEAD_FIGURES_ONLY"] == nil, !moments.isEmpty else {
                continue
            }
            for value in [0, strength] {
                let stills = try Self.stills(
                    of: ask.id, loaded, at: moments.flatMap { [$0, $0 + Self.pair] },
                    strength: value, folder: folder)
                rows.append(stills)
            }
        }
        readme += ["", "Moments, each drawn with a still \(Self.pair) s on:"]
        readme += momentLines
        readme += [
            "",
            "Labels: track, time, before or after, then who leads the shape, the place and the "
                + "orbs, and the lead's note (key) and the orbs' layers share as followed.",
        ]
        try (readme.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title:
                    "the lead voice on the shape, the place and the orbs: before (0), then after, pairs 2 s apart"
            ),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The stills of `loaded` at `seconds` at a Lead voice of `strength`, each written to
    /// `folder` full size too.
    static func stills(
        of id: String, _ loaded: CorpusRun.Loaded, at seconds: [Double], strength: Double,
        folder: URL
    ) throws -> [DropStills.Still] {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.leadVoice] = strength
        let frames = Set(seconds.map { Int(($0 * fps).rounded()) })
        var made: [DropStills.Still] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: frames.max()! + 1, draws: { frames.contains($0) },
            holds: { frames.contains($0) },
            onHeld: { _, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                let director = render.renderer.director
                let voice = director.leadVoice
                let channels = director.leadChannels
                func lead(_ channel: LeadVoice.Channel) -> String {
                    voice.lead(of: channel)?.label ?? "-"
                }
                let label =
                    "\(id) \(ContactSheet.clock(seconds))\(strength == 0 ? " before" : "")"
                    + " shape \(lead(.shape)) place \(lead(.place)) orbs \(lead(.orbs))"
                    + String(
                        format: " key %.0f/%.0f layers %.2f", channels.shape.value,
                        channels.place.value, channels.orbs.value)
                let name = "\(id)-\(Int(seconds * 10))-\(strength == 0 ? "before" : "after").png"
                try StillImage.writePNG(image, to: folder.appendingPathComponent(name))
                made.append(
                    DropStills.Still(
                        label: label,
                        image: try StillImage.scaled(image, longEdge: DropStills.edge)))
            },
            onStep: { _, _ in })
        return made
    }
}
