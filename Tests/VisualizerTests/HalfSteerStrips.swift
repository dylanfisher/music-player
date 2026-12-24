import CoreGraphics
import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The flock steered whole each step, by halves and by the parts it takes now (ADR 0558), side by
/// side, opt-in: `VISUALIZER_PARTS=<folder> ./scripts/test --filter
/// '^VisualizerTests\.HalfSteerStrips/'`, 2M particles at 120 Hz, the same seed and music each way.
/// `_WAYS=every,halves,steady,parts` picks the ways, `steady` with no longer turns at rest (ADR
/// 0565). `_BODY=<formations>` (`free` for none) holds each in
/// turn, over `_MUSIC` (hard or calm); `_MAP=<a song map's plist>` plays a stand-in for a track,
/// the director free. `_AT=<start>:<seconds>:<between>` picks the frames. Prints how wide, how fast, how
/// full and how bright each flock is. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PARTS"] != nil),
    .serialized, .largeStack)
struct HalfSteerStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_PARTS_\(name)"] }
    static let fps = 120.0
    static let (width, height) = (1920, 1080)
    static let bodies = (value("BODY") ?? "sphere").split(separator: ",").map(String.init)

    @Test(arguments: bodies) func drawEachWay(_ body: String) async throws {
        try await FlockPipelines.accentsBuilt()
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_PARTS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let music = Self.value("MUSIC") ?? "hard"
        let map = try Self.value("MAP").map {
            try PropertyListDecoder().decode(
                SongMap.self, from: Data(contentsOf: URL(fileURLWithPath: $0)))
        }
        let at = (Self.value("AT") ?? "6:4:1").split(separator: ":").compactMap { Double($0) }
        var stills: [(CGImage, String)] = []
        for way in (Self.value("WAYS") ?? "every,halves,parts").split(separator: ",") {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
            made.halfSteer.isOff = way == "every"
            if way == "halves" { made.halfSteer.turn = 1 / 60 }
            if way == "steady" { made.halfSteer.restTurns = 1 }
            made.halfSteer.tick = Float(1 / Self.fps)
            if let formation = Formation(rawValue: body) {
                made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            }
            made.follow(
                track: VisualizedTrack(
                    title: "Strip", artist: "Test", genre: music == "calm" ? "Ambient" : "Techno"),
                seed: 7)
            if let map { made.useMap(map) }
            let target = try made.makeTarget(width: Self.width, height: Self.height)
            var shaping = AudioShaping()
            let step = max(Int(at[2] * Self.fps), 1)
            for frame in 0...Int((at[0] + at[1]) * Self.fps) {
                let seconds = Double(frame) / Self.fps
                let live =
                    map.map { LocalTimeStrips.music($0, seconds) }
                    ?? (music == "calm"
                        ? DirectorTests.ambient(seconds) : DirectorTests.hard(seconds))
                let features = shaping.features(
                    live: live, mode: .live, smoothingSeconds: 0, dt: 1 / Self.fps)
                if map != nil {
                    made.songPosition = SongPosition(seconds: seconds, seeks: 0)
                }
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: target, features: features, dt: Float(1 / Self.fps), headroom: 1,
                    on: commands)
                commands.commit()
                await commands.completed()
                #expect(commands.error == nil)
                let since = frame - Int(at[0] * Self.fps)
                guard since >= 0, since % step == 0 else { continue }
                let pixels = try made.pixels(of: target)
                let figures = try Self.figures(made, pixels)
                print("parts \(body) \(way) \(String(format: "%.2f", seconds)) s \(figures)")
                stills.append(
                    (
                        try StillImage.image(pixels, width: Self.width, height: Self.height),
                        "\(way) \(String(format: "%.2f", seconds)) s"
                    ))
            }
        }
        try DetonationStrips.write(
            stills, to: out.appendingPathComponent("\(Self.value("NAME") ?? body)-\(music).png"))
    }

    /// The flock's mean radius and the median and 95th percentile of its speeds, both over the
    /// flock's reach; the share of a million cells it fills; the picture's mean light, its lit share
    /// and how sharp its edges are, the 99th percentile of the step from a pixel to the next.
    /// Last, how far the crowd stands in rows along the density grid (`lattice`).
    static func figures(_ made: FlockRenderer, _ pixels: [Float]) throws -> String {
        let step = try #require(made.lastStep)
        let (at, v) = (try made.readPositions(), try made.readVelocities())
        let reach = step.reach.x
        let radius = at.reduce(0.0) { $0 + Double(simd_length($1.lowHalfAndZ)) } / Double(at.count)
        let speeds = v.map { simd_length($0.lowHalfAndZ) / reach }.sorted()
        var cells = Set<SIMD3<Int32>>()
        for place in at { cells.insert(SIMD3<Int32>(place.lowHalfAndZ * 40, rounding: .down)) }
        var light: [Float] = []
        light.reserveCapacity(pixels.count / 4)
        for pixel in stride(from: 0, to: pixels.count, by: 4) {
            light.append((pixels[pixel] + pixels[pixel + 1] + pixels[pixel + 2]) / 3)
        }
        let mean = light.reduce(0, +) / Float(light.count)
        let lit = Double(light.count { $0 > 0.02 }) / Double(light.count)
        var steps: [Float] = []
        for index in stride(from: 1, to: light.count, by: 7) {
            steps.append(abs(light[index] - light[index - 1]))
        }
        steps.sort()
        return String(
            format:
                "radius %.4f speed %.4f %.4f cells %d light %.4f lit %.3f edge %.4f lattice %.2f",
            radius, speeds[speeds.count / 2], speeds[speeds.count * 95 / 100], cells.count, mean,
            lit, steps[steps.count * 99 / 100], lattice(at))
    }

    /// How much more the crowd is ranked along the density grid's axes than across them: its
    /// amplitude at periods of 1 to 4 cells along the three, over that along the four between
    /// them. About 1 with no lattice.
    static func lattice(_ at: [SIMD4<Float>]) -> Double {
        let cell = Double(2 * FlockSpace.gridHalfWidth) / Double(FlockRenderer.gridCells)
        let places = stride(from: 0, to: at.count, by: 32).map {
            SIMD3<Double>(at[$0].lowHalfAndZ) / cell
        }
        func amplitude(_ ways: [SIMD3<Double>]) -> Double {
            var power = 0.0
            for way in ways {
                for period in stride(from: 1.0, through: 4, by: 0.2) {
                    var sum = SIMD2<Double>.zero
                    for place in places {
                        let turn = 2 * Double.pi * simd_dot(place, way) / period
                        sum += SIMD2(cos(turn), sin(turn))
                    }
                    power += simd_length_squared(sum) / Double(ways.count)
                }
            }
            return power.squareRoot()
        }
        let across = [SIMD3(1.0, 1, 1), SIMD3(-1.0, 1, 1), SIMD3(1.0, -1, 1), SIMD3(1.0, 1, -1)]
        return amplitude([SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)])
            / amplitude(across.map(simd_normalize))
    }
}

extension SIMD4<Float> {
    fileprivate var lowHalfAndZ: SIMD3<Float> { SIMD3(x, y, z) }
}
