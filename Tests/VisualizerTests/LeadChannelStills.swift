import CoreGraphics
import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills and figures of the lead voice on the shape, the orbs and the place (99u2, ADR 0271),
/// opt-in: `VISUALIZER_LEAD_CHANNELS=<folder> ./scripts/test --filter LeadChannelStills`. For
/// each track the director alone runs the whole track at a Lead voice of 0 and of its default:
/// per channel, the share of time it is led and the correlation of the value it owns with its
/// lead's; the form's centre's travel on the frame between the place's lowest and highest led
/// notes; and how much of the place's aim each look shows. Moments are chosen by the data: for
/// the place, two seconds over which the lead's note moved furthest, held whole, on a look
/// that shows the aim; for the orbs, two seconds over which the layers' share moved furthest,
/// held whole. Each is drawn at 2 million particles, a pair two seconds apart, played from the
/// track's start, before (0) and after (the default). One labelled sheet, `sheet.png`, each
/// still full size, and `README.md` with the figures, in the folder; with
/// `VISUALIZER_LEAD_FIGURES_ONLY=1`, the figures alone, drawing nothing.
@Suite(.largeStack) struct LeadChannelStills {
    static let environment = ProcessInfo.processInfo.environment

    static let tracks = ["05", "02", "30"]
    /// The moments each track asks for: who leads which channel, and how many.
    static let asks: [String: [(lead: LeadVoice.Driver, channel: LeadVoice.Channel, count: Int)]] =
        [
            "05": [(.piano, .place, 2)],
            "02": [(.melody, .place, 2), (.layers, .orbs, 1)],
        ]
    static let channels: [LeadVoice.Channel] = [.shape, .orbs, .place]
    /// The pull over which a frame counts as held by its lead, and the share of the place's
    /// aim over which a look counts as showing it.
    static let held: Float = 0.8
    static let shows: Float = 0.5
    /// The seconds between the two stills of a pair, and between moments.
    static let pair = 2.0
    static let apart = 15.0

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
            let aim = direction.body.aim / LeadChannels.placeReach
            return ((aim.x + aim.y) / 2, trace.channels.side(of: trace.channels.place.value))
        case .orbs:
            return (direction.orchestrated.pathRadius, trace.channels.orbs.value)
        case .hue:
            return nil
        }
    }

    /// How much of the aim the frame shows, as the renderer takes it: whole where the camera
    /// stands outside the flock, a lead's `FormBody.insideLook` of it from inside.
    static func shown(_ direction: Direction) -> Float {
        let outside = CameraFloor.outside(direction.look.shape, organic: direction.shapeOrganic)
        return outside + (1 - outside) * direction.body.held * FormBody.insideLook
    }

    /// One frame of a run, as the moments and the travel read it.
    struct Frame {
        var formation: Formation
        var place: LeadVoice.Driver?
        var orbs: LeadVoice.Driver?
        var placePull: Float
        var orbsPull: Float
        /// The place's lead's note now, and the layers' share.
        var key: Float
        var layers: Float
        /// The place's note's side among the track's notes, -1 to 1.
        var side: Float
        /// The form's centre on the frame, from its middle, in frame halves.
        var screen: SIMD2<Float>
        var shown: Float
        /// The lead's part of the centre as round 3 drew it: the key's place on `PitchMap`
        /// across `FormBody.reach`, times the ambience's give and the share the camera stands
        /// outside the flock.
        var round3: SIMD2<Float>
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

    /// How far the form's centre moves on the frame, in shares of its width and height,
    /// between the frames on the place's lowest tenth of led notes and its highest.
    static func travel(_ frames: [Frame]) -> SIMD2<Float> {
        let led = frames.filter { $0.place != nil }
        guard led.count > 10 else { return .zero }
        let keys = led.map(\.key).sorted()
        let (low, high) = (keys[keys.count / 10], keys[keys.count * 9 / 10])
        func mean(_ chosen: [Frame]) -> SIMD2<Float> {
            chosen.map(\.screen).reduce(.zero, +) / Float(max(chosen.count, 1))
        }
        let moved = mean(led.filter { $0.key >= high }) - mean(led.filter { $0.key <= low })
        return moved / 2
    }

    /// How far the form's centre moves on the frame, in shares of its width and height, from
    /// the track's lowest led note to its highest: the least-squares slope of the centre on
    /// the note's side, over the frames `after`'s place is pulled over `held` (the same frames
    /// before, whose pull is 0), across the side's whole range.
    static func span(_ frames: [Frame], after: [Frame]) -> SIMD2<Float> {
        let pulled = zip(frames, after).filter { $1.place != nil && $1.placePull > held }.map {
            frame, led in
            var frame = frame
            frame.side = led.side
            return frame
        }
        guard pulled.count > 10 else { return .zero }
        let n = Float(pulled.count)
        let meanSide = pulled.map(\.side).reduce(0, +) / n
        let meanScreen = pulled.map(\.screen).reduce(.zero, +) / n
        var (cross, square) = (SIMD2<Float>.zero, Float(0))
        for frame in pulled {
            cross += (frame.side - meanSide) * (frame.screen - meanScreen)
            square += (frame.side - meanSide) * (frame.side - meanSide)
        }
        // A side of -1 to 1 is 2 of it; frame halves to shares of the frame halve it again.
        return cross / max(square, 1e-9)
    }

    /// Up to `count` moments of `frames` at `fps` where `lead` holds `channel` whole over a
    /// pair, the place on a look that shows it, its value moving furthest over the pair
    /// first, `apart` from each other, past the opening.
    static func moments(
        _ frames: [Frame], fps: Double, lead: LeadVoice.Driver, channel: LeadVoice.Channel,
        count: Int
    ) -> [Double] {
        let step = Int(fps / 4)
        let gap = Int(pair * fps)
        func holds(_ frame: Frame) -> Bool {
            channel == .place
                ? frame.place == lead && frame.placePull > held && frame.shown > shows
                : frame.orbs == lead && frame.orbsPull > held
        }
        var scored: [(second: Double, moved: Float)] = []
        for index in stride(from: Int(LeadStills.settle * fps), to: frames.count - gap, by: step)
        where holds(frames[index]) && holds(frames[index + gap]) {
            let (from, to) = (frames[index], frames[index + gap])
            let moved = channel == .place ? abs(to.key - from.key) : abs(to.layers - from.layers)
            scored.append((Double(index) / fps, moved))
        }
        var chosen: [Double] = []
        for candidate in scored.sorted(by: { $0.moved > $1.moved }) where chosen.count < count {
            if chosen.allSatisfy({ abs($0 - candidate.second) >= apart }) {
                chosen.append(candidate.second)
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
        let fps = CorpusRun.framesPerSecond
        var rows: [[DropStills.Still]] = []
        var readme = [
            "# The lead voice on the shape, the orbs and the place", "",
            "Lead voice 0 (before) against \(strength) (after), the director alone over each "
                + "whole track at \(fps) fps. Per channel: the share of time it is led, and the "
                + "correlation of the value it owns with its lead's over the led frames, then "
                + "over those its pull is over \(Self.held) (the shape: the cover's lean against "
                + "the note's side, where a form is treated; the place: the aim along the "
                + "diagonal against the note's side among the track's notes; the orbs: the "
                + "paths' radius against the layers' share).", "",
            "| track | channel | led before | led after | r before | r after | mean pull after | pulled over 0.8: time, r |",
            "|---|---|---|---|---|---|---|---|",
        ]
        var travelLines: [String] = []
        var lookLines: [String] = []
        var momentLines: [String] = []
        for id in Self.tracks {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let cache = loaded.cache
            var figures: [[(led: Double, r: Float, pull: Float, held: Double, heldR: Float)]] = []
            var runs: [[Frame]] = []
            for value in [0, strength] {
                var base = TuningValues()
                base[.leadVoice] = value
                var frames: [Frame] = []
                var led = [Int](repeating: 0, count: Self.channels.count)
                var pulls = [Float](repeating: 0, count: Self.channels.count)
                var pairs = [[(Float, Float)]](repeating: [], count: Self.channels.count)
                var held = [[(Float, Float)]](repeating: [], count: Self.channels.count)
                _ = DirectorTimeline.run(
                    track: loaded.identity, seed: loaded.seed, map: cache.map,
                    framesPerSecond: fps, base: base,
                    observe: { _, direction, trace in
                        let channels = trace.channels
                        let shown = Self.shown(direction)
                        frames.append(
                            Frame(
                                formation: trace.formation, place: trace.leads.lead(of: .place),
                                orbs: trace.leads.lead(of: .orbs), placePull: channels.place.pull,
                                orbsPull: channels.orbs.pull, key: channels.place.value,
                                layers: channels.orbs.value,
                                side: channels.side(of: channels.place.value),
                                screen: direction.body.aim * shown, shown: shown,
                                round3: channels.place.pull * FormBody.reach
                                    * PitchMap.side(of: channels.place.value)
                                    * direction.ambience.aim
                                    * CameraFloor.outside(
                                        direction.look.shape, organic: direction.shapeOrganic)))
                        for (index, channel) in Self.channels.enumerated()
                        where trace.leads.lead(of: channel) != nil {
                            led[index] += 1
                            pulls[index] += channels[channel].pull
                            if let pair = Self.values(channel, direction, trace) {
                                pairs[index].append(pair)
                                if channels[channel].pull > Self.held { held[index].append(pair) }
                            }
                        }
                    },
                    features: { frame in
                        frame <= cache.features.count ? cache.features[frame - 1] : nil
                    })
                let count = Double(max(frames.count, 1))
                figures.append(
                    (0..<Self.channels.count).map { index in
                        (
                            Double(led[index]) / count,
                            Self.correlation(pairs[index].map(\.0), pairs[index].map(\.1)),
                            pulls[index] / Float(max(led[index], 1)),
                            Double(held[index].count) / count,
                            Self.correlation(held[index].map(\.0), held[index].map(\.1))
                        )
                    })
                runs.append(frames)
            }
            for (index, channel) in Self.channels.enumerated() {
                let (before, after) = (figures[0][index], figures[1][index])
                readme.append(
                    String(
                        format: "| %@ | %@ | %.0f%% | %.0f%% | %.2f | %.2f | %.2f | %.0f%%, %.2f |",
                        track.id, channel.label, 100 * before.led, 100 * after.led, before.r,
                        after.r, after.pull, 100 * after.held, after.heldR))
            }
            let (before, after) = (Self.travel(runs[0]), Self.travel(runs[1]))
            let (spanBefore, spanAfter) = (
                Self.span(runs[0], after: runs[1]), Self.span(runs[1], after: runs[1])
            )
            let round3 = Self.span(
                runs[1].map {
                    var f = $0
                    f.screen = f.round3
                    return f
                }, after: runs[1])
            travelLines.append(
                String(
                    format: "- %@: tenth to tenth, across %.3f → %.3f of the width, up %.3f → "
                        + "%.3f of the height; lowest to highest note, pulled over 0.8, across "
                        + "%.3f → %.3f, up %.3f → %.3f; the lead's part as round 3 drew it, "
                        + "across %.3f, up %.3f",
                    track.id, before.x, after.x, before.y, after.y, spanBefore.x, spanAfter.x,
                    spanBefore.y, spanAfter.y, round3.x, round3.y))
            // How much of the place's aim each look shows while the place is led, after.
            var looks: [Formation: (sum: Float, count: Int)] = [:]
            for frame in runs[1] where frame.place != nil {
                looks[frame.formation, default: (0, 0)].sum += frame.shown
                looks[frame.formation, default: (0, 0)].count += 1
            }
            lookLines.append(
                "- \(track.id): "
                    + looks.sorted { $0.value.count > $1.value.count }.map {
                        String(
                            format: "%@ %.2f (%.0f%%)", $0.key.rawValue,
                            $0.value.sum / Float($0.value.count),
                            100 * Double($0.value.count) / Double(runs[1].count))
                    }.joined(separator: ", "))
            var moments: [Double] = []
            for ask in Self.asks[id] ?? [] {
                let chosen = Self.moments(
                    runs[1], fps: fps, lead: ask.lead, channel: ask.channel, count: ask.count)
                moments += chosen
                momentLines.append(
                    "- \(track.id), \(ask.lead.label) leading the \(ask.channel.label): "
                        + (chosen.isEmpty
                            ? "none found"
                            : chosen.map { ContactSheet.clock($0) }.joined(
                                separator: ", ")))
            }
            guard Self.environment["VISUALIZER_LEAD_FIGURES_ONLY"] == nil, !moments.isEmpty else {
                continue
            }
            for value in [0, strength] {
                rows.append(
                    try Self.stills(
                        of: id, loaded, at: moments.sorted().flatMap { [$0, $0 + Self.pair] },
                        strength: value, folder: folder))
            }
        }
        readme += [
            "",
            "The form's centre's travel on the frame, from the place's lowest tenth of led "
                + "notes to its highest, before → after (the director alone, the aim times the "
                + "share of it the look shows):",
        ]
        readme += travelLines
        readme += [
            "",
            "The share of the place's aim each look shows while the place is led, after "
                + "(1: the camera outside, the whole picture moves; from inside, "
                + "\(FormBody.insideLook) as a turn of the look), and its share of the track:",
        ]
        readme += lookLines
        readme += ["", "Moments, chosen by the data, each drawn with a still \(Self.pair) s on:"]
        readme += momentLines
        readme += [
            "",
            "Labels: track, time, before or after, who leads the place and the orbs, the place's "
                + "note followed and the layers' share, and the flock's centre on the frame "
                + "from its middle, in shares of the width and the height (right and up).",
        ]
        try (readme.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title:
                    "the lead voice on the place and the orbs: before (0), then after, pairs 2 s apart"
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
                // The flock's centre through the frame's matrix, from the middle, in shares of
                // the width and the height.
                var centre = SIMD2<Float>.zero
                var aim = SIMD2<Float>.zero
                if let u = render.renderer.lastStep {
                    let clip = u.viewProjection * SIMD4<Float>(0, 0, 0, 1)
                    centre = SIMD2(clip.x, clip.y) / max(clip.w, 1e-6) / 2
                    aim = SIMD2(u.body.y, u.body.z)
                }
                let label =
                    "\(id) \(ContactSheet.clock(seconds))\(strength == 0 ? " before" : "")"
                    + " place \(voice.lead(of: .place)?.label ?? "-")"
                    + " orbs \(voice.lead(of: .orbs)?.label ?? "-")"
                    + String(
                        format: " key %.0f pull %.2f layers %.2f c %+.2f %+.2f aim %+.2f %+.2f",
                        channels.place.value, channels.place.pull, channels.orbs.value, centre.x,
                        centre.y, aim.x, aim.y)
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
