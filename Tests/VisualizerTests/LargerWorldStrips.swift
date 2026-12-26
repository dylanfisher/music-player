import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The world past the old edge (ADR 0573) over time, opt-in: `VISUALIZER_WORLD=<folder>
/// ./scripts/test --filter '^VisualizerTests\.LargerWorldStrips/'`, 2M particles at 60 Hz, the
/// lever at 0 and at 1, the same seed and music. `_BODY` a formation or `free`; `_MUSIC` hard or
/// calm; `_MAP` a song map's plist, played by a stand-in for the track; `_SIZE` the frame,
/// `_SEED` the play's, `_COMPOSED` for compositions alone, `_AT=<start>:<seconds>:<between>` the frames, `_NAME` the file, `_LEVERS`
/// what the lever is set to, or the one `_TUNE` names, as `cameraExplore` (ADR 0596). `_PLACE=<fill>` holds
/// a composition that small in from 6 s before the first still.
/// `_OPEN` holds the flocks of their own (ADR 0603) that likely, 0 to 1.
/// Prints the frame's mean time on the GPU over the stills' seconds, how many are out, how many of them the frame holds, how far the body's light reaches
/// and how far off the camera is. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_WORLD"] != nil),
    .serialized, .largeStack)
struct LargerWorldStrips {
    static func value(_ name: String) -> String? {
        ProcessInfo.processInfo.environment["VISUALIZER_WORLD_\(name)"]
    }
    static let fps = 60.0

    @Test func drawTheWorld() async throws {
        try await FlockPipelines.accentsBuilt()
        let out = URL(
            fileURLWithPath: try #require(ProcessInfo.processInfo.environment["VISUALIZER_WORLD"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let music = Self.value("MUSIC") ?? "hard"
        let map = try Self.value("MAP").map {
            try PropertyListDecoder().decode(
                SongMap.self, from: Data(contentsOf: URL(fileURLWithPath: $0)))
        }
        let at = (Self.value("AT") ?? "20:20:4").split(separator: ":").compactMap { Double($0) }
        let size = (Self.value("SIZE") ?? "1920x1080").split(separator: "x").compactMap { Int($0) }
        let body = Self.value("BODY") ?? "free"
        var rows: [[(CGImage, String)]] = []
        for lever in (Self.value("LEVERS") ?? "0,1").split(separator: ",").compactMap({ Double($0) }
        ) {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
            made.halfSteer.tick = Float(1 / Self.fps)
            made.canvas.compilesNow = true
            made.tuning[Self.value("TUNE").flatMap(Tune.init) ?? .largerWorld] = lever
            if let formation = Formation(rawValue: body) {
                made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            }
            made.follow(
                track: VisualizedTrack(
                    title: "Strip", artist: "Test", genre: music == "calm" ? "Ambient" : "Techno"),
                seed: UInt32(Self.value("SEED") ?? "7") ?? 7)
            if let map { made.useMap(map) }
            made.director.ikebana.always = Self.value("COMPOSED") != nil
            var isPlaced = false
            if let fill = Self.value("PLACE").flatMap(Float.init) {
                var place = Ikebana.Placement(
                    share: 1, way: simd_normalize(SIMD2(-0.8, 0.5)), fill: fill, off: 0.3)
                (place.growth.scale, place.growth.length) = (1.86, 1.1)
                made.directing = { if isPlaced { $0.body.place = place } }
            }
            if let open = Self.value("OPEN").flatMap(Float.init) {
                let before = made.directing
                made.directing = {
                    before?(&$0)
                    guard $0.largerWorld.flocks.weight > 0 else { return }
                    $0.largerWorld.flocks.open = open
                    $0.largerWorld.flocks.extra = open * SmallFlocks.mostExtra
                    if let mingle = Self.value("MINGLE").flatMap(Float.init) {
                        $0.largerWorld.flocks.mingle = mingle
                    }
                }
            }
            let target = try made.makeTarget(width: size[0], height: size[1])
            var shaping = AudioShaping()
            var took: [Double] = []
            var row: [(CGImage, String)] = []
            let from = map == nil ? 0 : max(at[0] - 40, 0)
            for frame in 0...Int((at[0] + at[1] - from) * Self.fps) {
                let seconds = from + Double(frame) / Self.fps
                isPlaced = seconds >= at[0] - 6
                let live =
                    map.map { LocalTimeStrips.music($0, seconds) }
                    ?? (music == "calm"
                        ? DirectorTests.ambient(seconds) : DirectorTests.hard(seconds))
                let features = shaping.features(
                    live: live, mode: .live, smoothingSeconds: 0, dt: 1 / Self.fps)
                if map != nil { made.songPosition = SongPosition(seconds: seconds, seeks: 0) }
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: target, features: features, dt: Float(1 / Self.fps), headroom: 1,
                    on: commands)
                commands.commit()
                await commands.completed()
                #expect(commands.error == nil)
                took.append(1000 * (commands.gpuEndTime - commands.gpuStartTime))
                let since = frame - Int((at[0] - from) * Self.fps)
                guard since >= 0, since % max(Int(at[2] * Self.fps), 1) == 0 else { continue }
                let pixels = try made.pixels(of: target)
                let text = String(format: "%g: %.1f s ", lever, seconds)
                let told = try text + Self.figures(made)
                print("world \(body) \(music) \(told)")
                row.append((try StillImage.image(pixels, width: size[0], height: size[1]), told))
            }
            rows.append(row)
            took = took.suffix(Int(at[1] * Self.fps)).sorted()
            print(
                String(
                    format: "world %g took %.3f ms, p95 %.3f", lever,
                    took.reduce(0, +) / Double(took.count), took[took.count * 95 / 100]))
        }
        let wide = 640
        let high = wide * size[1] / size[0]
        let line = high + 18
        let columns = rows.map(\.count).max() ?? 0
        let context = try StillImage.context(width: wide * columns, height: line * rows.count)
        for (index, row) in rows.enumerated() {
            for (column, still) in row.enumerated() {
                let (x, y) = (column * wide, (rows.count - 1 - index) * line)
                context.draw(still.0, in: CGRect(x: x, y: y, width: wide, height: high))
                StillImage.label(still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + high + 4))
            }
        }
        let name = Self.value("NAME") ?? "\(body)-\(music)"
        try StillImage.writePNG(
            try #require(context.makeImage()), to: out.appendingPathComponent("\(name).png"))
        if Self.value("WHOLE") != nil {
            for (index, still) in (rows.last ?? []).enumerated() {
                try StillImage.writePNG(
                    still.0, to: out.appendingPathComponent("\(name)-\(index).png"))
            }
        }
    }

    /// How many stand past the old edge and how many of them in the frame, the share called out, the
    /// reach the camera frames and its distance.
    static func figures(_ made: FlockRenderer) throws -> String {
        let step = try #require(made.lastStep)
        let axis = SIMD3(step.wide.0.x, step.wide.0.y, step.wide.0.z)
        var (out, seen) = (0, 0)
        for place in try made.readPositions() {
            var q = SIMD3(place.x, place.y, place.z)
            q -= step.wide.0.w * simd_dot(q, axis) * axis
            guard simd_length(q) > LargerWorldGrid.border * FlockSpace.gridHalfWidth else {
                continue
            }
            out += 1
            let clip = step.viewProjection * SIMD4(place.x, place.y, place.z, 1)
            if clip.w > 0.1, abs(clip.x) < clip.w, abs(clip.y) < clip.w { seen += 1 }
        }
        let far = made.direction?.farView ?? FarView.Frame()
        return String(
            format: "out %d seen %d called %.2f reach %.2f eye %.2f asked %.2f framed %.2f "
                + "place %.2f of %.2f in %.2f orbit %.3f visit %d open %.2f quiet %.2f flocks %@",
            out, seen,
            made.largerWorld.space.share, made.occupancyCount.reach ?? 0, made.pose?.depth ?? 0,
            made.pose?.asked ?? 0, made.pose?.framedDistance ?? 0,
            made.direction?.body.place.fill ?? 0, made.direction?.body.place.share ?? 0,
            far.near, far.orbit, made.direction?.largerWorld.space.visit.isOn == true ? 1 : 0,
            made.direction?.largerWorld.flocks.open ?? 0,
            made.direction?.largerWorld.flocks.quiet ?? 0,
            try SmallFlockWiringTests.flocks(made).map {
                String(format: "%.2f/%.2f@%.1f", $0.mass, $0.size, simd_length($0.at))
            }.joined(separator: " "))
    }
}
