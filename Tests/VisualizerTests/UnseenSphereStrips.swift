import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The unseen spheres (ADR 0544) as stills, opt-in: `VISUALIZER_SPHERES=<folder> ./scripts/test
/// --filter '^VisualizerTests\.UnseenSphereStrips/'`. Generated hard music with the director on
/// and a formation held, a set brought in by hand after 8 s, 2M particles: a sheet of frames
/// through its coming in and one of a frame every 100 ms once it stands, each from a medium
/// camera and from a close one on the largest sphere. `VISUALIZER_SPHERES_BODIES` holds other
/// formations, `_SETS` names which of the track's sets, by count, and `_FPS` steps at another
/// rate. Each still prints how the flock lies about the largest sphere. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SPHERES"] != nil),
    .serialized, .largeStack)
struct UnseenSphereStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = environment["VISUALIZER_SPHERES_FPS"].flatMap(Double.init) ?? 60
    static let (width, height) = (1280, 720)
    static let bodies = (environment["VISUALIZER_SPHERES_BODIES"] ?? "sphere,ribbons")
        .split(separator: ",").map(String.init)
    static let sets = (environment["VISUALIZER_SPHERES_SETS"] ?? "1,2").split(separator: ",")
        .compactMap { Int($0) }
    /// The seconds after the key of the stills through the set's coming in, and of the first of
    /// those a tenth of a second apart.
    static let through: [Double] = [1, 2, 3.5, 5, 6.5, 8, 10, 12, 14, 16]
    static let runs = 16.1

    @Test(arguments: bodies, sets) func drawASet(_ body: String, set: Int) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SPHERES"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        for held in [
            Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet, .chainDetonation,
        ] {
            tuning[held] = 0
        }
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"),
            seed: 7, map: nil, width: Self.width, height: Self.height, tuning: tuning)
        let made = render.renderer
        let medium = ChainStrips.pose(at: 2.2, from: .zero)
        made.pinnedPose = medium
        let fires = Int(8 * Self.fps)
        let slow = Set(Self.through.map { fires + Int($0 * Self.fps) })
        let fast = Set((0..<15).map { fires + Int((Self.runs + 0.1 * Double($0)) * Self.fps) })
        var sheets: [String: [(CGImage, String)]] = [:]
        func keep(_ camera: String, _ frame: Int) throws {
            let image = try StillImage.image(
                try render.pixels(), width: Self.width, height: Self.height)
            let name = "\(body)-\(set)-\(camera)-\(slow.contains(frame) ? "in" : "run")"
            let since = Double(frame - fires) / Self.fps
            if slow.contains(frame), since > 9 {
                try StillImage.writePNG(
                    image, to: out.appendingPathComponent("\(name)-\(Int(since)).png"))
            }
            sheets[name, default: []].append((image, String(format: "%@ +%.1f s", name, since)))
        }
        let last = (fast.max() ?? 0) + 1
        _ = try render.run(
            features: (0..<(last + 1)).map { DirectorTests.hard(Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: last,
            draws: { slow.contains($0) || fast.contains($0) },
            holds: { slow.contains($0) || fast.contains($0) },
            onHeld: { frame, _ in
                try keep("medium", frame)
                let ball = made.sphereView.last.values.max { $0.w < $1.w } ?? SIMD4(0, 0, 0, 0.3)
                if slow.contains(frame) { print("\(body)-\(set) \(try Self.lie(made, ball))") }
                made.pinnedPose = ChainStrips.pose(
                    at: max(4.5 * ball.w, 0.6), from: SIMD3(ball.x, ball.y, ball.z))
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: render.target, features: .untapped, dt: 0, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                try keep("close", frame)
                made.pinnedPose = medium
            },
            onStep: { frame, _ in
                guard frame == fires - 1 else { return }
                for _ in 0..<set { made.fire(.spheres) }
                let draw = UnseenSpheres.drawn(seed: 7, count: UInt32(set))
                print("set \(set): \(draw.arrangement) \(draw.spheres.map(\.sphere))")
            })
        for (name, stills) in sheets {
            try DetonationStrips.write(stills, to: out.appendingPathComponent("\(name).png"))
        }
    }

    /// The share of the flock, in thousandths, in each tenth of the radius out from the middle of
    /// `ball` to twice it, and the most any hundredth of it holds near the surface.
    private static func lie(_ made: FlockRenderer, _ ball: SIMD4<Float>) throws -> String {
        var hundredths = [Int](repeating: 0, count: 200)
        let places = try made.readPositions()
        for place in places {
            let far = simd_distance(place, SIMD4(ball.x, ball.y, ball.z, place.w)) / ball.w
            if far < 2 { hundredths[Int(far * 100)] += 1 }
        }
        let tenths = (0..<20).map { tenth in
            let held = hundredths[(10 * tenth)..<(10 * tenth + 10)].reduce(0, +)
            return String(format: "%.1f", Double(held) * 1000 / Double(places.count))
        }
        let most = Double(hundredths[90..<130].max() ?? 0) * 1000 / Double(places.count)
        return String(format: "lie r %.2f most %.1f: ", ball.w, most)
            + tenths.joined(separator: " ")
    }

    /// What spheres cost at 2M: the GPU's time for a step with none, 1, 4 and 12 standing, whole
    /// at 60 Hz.
    @Test(.enabled(if: environment["VISUALIZER_SPHERES_COST"] != nil), arguments: [0, 1, 4, 12])
    func theCost(_ count: Int) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for held in [Tune.macroEvents, .directorComet, .cannon, .chainDetonation] {
            made.tuning[held] = 0
        }
        var frame = UnseenSphereWiringTests.standing(
            (0..<count).map {
                let turn = 2.4 * Float($0)
                let far = 0.7 * (Float($0) / 12).squareRoot()
                return SIMD4(far * cos(turn), 0.2 * sin(3 * turn), far * sin(turn), 0.16)
            })
        for index in frame.spheres.indices {
            frame.spheres[index].keeps = 0.08
            (frame.spheres[index].pace, frame.spheres[index].wild) = (1, 0.5)
        }
        made.directing = { [frame] in $0.unseenSpheres = frame }
        var times: [Double] = []
        for index in 0..<900 {
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(index) / 60), dt: 1 / 60, on: commands)
            commands.commit()
            await commands.completed()
            if index >= 300 { times.append((commands.gpuEndTime - commands.gpuStartTime) * 1000) }
        }
        times.sort()
        print(
            "sphere cost, \(count): mean \(times.reduce(0, +) / Double(times.count)) ms, median "
                + "\(times[times.count / 2]), p95 \(times[times.count * 95 / 100]), worst "
                + "\(times[times.count - 1])")
    }
}
