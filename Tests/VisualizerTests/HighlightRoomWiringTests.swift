import CoreGraphics
import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The highlights' room reaches the last pass (ADR 0532).
@Suite(.serialized, .largeStack) struct HighlightRoomWiringTests {
    /// One flock drawn at `headroom` with the room wide open, at the lever's 0 and 1, with the
    /// white count's counters.
    static func pair(headroom: Float) throws -> [(pixels: [Float], counts: [UInt32])] {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockRenderer.largestSplat)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.whiteCeiling] = 1
        // The plain pipelines throughout: the accents' would come in once compiled.
        renderer.tuning[.accentMargin] = headroom > 1 ? 1 : 0.1
        let target = try renderer.makeTarget(width: 240, height: 160)
        let steps = try #require(renderer.makeCommandBuffer())
        for _ in 0..<60 {
            renderer.encodeStep(features: FlockRendererTests.loud, dt: 1.0 / 60, on: steps)
        }
        steps.commit()
        return try [0, 1].map { lever in
            renderer.tuning[.hdrHighlights] = lever
            // As seconds of dark frames leave it; a frame of no time doesn't move it.
            renderer.lightCeiling.room.step(dt: 100, share: 0, headroom: 8)
            let commands = try #require(renderer.makeCommandBuffer())
            let read = DispatchSemaphore(value: 0)
            let counts = LightCeilingTests.Counts()
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 0, headroom: headroom,
                on: commands)
            commands.addCompletedHandler { [whiteCount = renderer.whiteCount] _ in
                counts.values = Array(
                    UnsafeBufferPointer(
                        start: whiteCount.buffer.contents().bindMemory(
                            to: UInt32.self, capacity: WhiteCount.counters),
                        count: WhiteCount.counters))
                read.signal()
            }
            commands.commit()
            read.wait()
            return (try renderer.pixels(of: target), counts.values)
        }
    }

    static func brightest(_ pixels: [Float]) -> [Float] {
        stride(from: 0, to: pixels.count, by: 4).map {
            max(pixels[$0], pixels[$0 + 1], pixels[$0 + 2])
        }
    }

    /// At headroom 1 the lever changes no pixel; at 16 it raises the brightest past the usual
    /// cap, moves none under the knee, dims none, and leaves the counts, which the ceiling, the
    /// director and the room itself read, as they were.
    @Test func theRoomRaisesOnlyTheHighlightsOfAnHDRPicture() async throws {
        try await FlockPipelines.accentsBuilt()
        let sdr = try Self.pair(headroom: 1)
        #expect(sdr[0].pixels == sdr[1].pixels && sdr[0].counts == sdr[1].counts)
        let hdr = try Self.pair(headroom: 16)
        #expect(hdr[0].counts == hdr[1].counts)
        let (off, on) = (Self.brightest(hdr[0].pixels), Self.brightest(hdr[1].pixels))
        let cap = 1 + FlockRenderer.highlightRoom
        #expect(off.max()! <= cap + 0.01 && on.max()! > cap + 0.5, "\(off.max()!), \(on.max()!)")
        #expect(zip(off, on).allSatisfy { $0 >= 1 || $0 == $1 })
        #expect(zip(off, on).allSatisfy { $1 >= $0 - 0.01 })
        let bright = hdr[1].counts[3 * WhiteCount.slots..<4 * WhiteCount.slots].reduce(0, +)
        #expect(bright > 0)
    }
}

/// Stills of the highlights' room, opt-in: `VISUALIZER_HDR_ROOM=<folder> ./scripts/test --filter
/// '^VisualizerTests\.HighlightRoomStills'`. Generated hard and calm music, the director on, 2M
/// particles at headroom 8, the lever at 0 and 1, five frames of one run, each divided by the
/// headroom, in `<music>-<formation>-<lever>.png`, and a line for each second of the share past
/// `HighlightRoom.bright` and how far open the room was in `shares.tsv`. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_HDR_ROOM"] != nil),
    .serialized, .largeStack)
struct HighlightRoomStills {
    static let headroom: Float = 8

    @Test func drawTheRoom() async throws {
        try await FlockPipelines.accentsBuilt()
        let out = URL(
            fileURLWithPath: ProcessInfo.processInfo.environment["VISUALIZER_HDR_ROOM"]!,
            isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var lines = ["run\tsecond\tbright\topen\tbrightest\tpast the usual cap"]
        for music in ["hard", "calm"] {
            for formation in [Formation.ribbons, .shells, .cells] {
                for lever in [0.0, 1] {
                    let label = "\(music)-\(formation.rawValue)-\(Int(lever))"
                    lines += try Self.run(music, formation, lever: lever, label: label, into: out)
                }
            }
        }
        try lines.joined(separator: "\n").write(
            to: out.appendingPathComponent("shares.tsv"), atomically: true, encoding: .utf8)
    }

    static func run(
        _ music: String, _ formation: Formation, lever: Double, label: String, into out: URL
    ) throws -> [String] {
        var tuning = TuningValues()
        tuning[.hdrHighlights] = lever
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        let render = try CorpusRender(
            particles: 2_000_000, track: OrganicStills.track(music), seed: 7, map: nil,
            width: CannonStrips.width, height: CannonStrips.height, tuning: tuning)
        render.headroom = headroom
        let live = OrganicStills.source(music)
        let held = stride(from: 600, through: 1500, by: 60).map { $0 }
        var lines: [String] = []
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0..<held.last! + 1).map { live(Double($0) / 60) }, framesPerSecond: 60,
            draws: { _ in true }, holds: { held.contains($0) },
            onHeld: { frame, _ in
                let target = render.target
                var pixels = try render.pixels()
                let values = HighlightRoomWiringTests.brightest(pixels)
                let past = Double(values.count { $0 > 3.05 }) / Double(values.count)
                lines.append(
                    String(
                        format: "%@\t%d\t%.4f\t%.2f\t%.2f\t%.5f", label, frame / 60,
                        Double(values.count { $0 > HighlightRoom.bright })
                            / Double(values.count),
                        render.renderer.lightCeiling.room.open, values.max()!, past))
                guard frame % 180 == 0 else { return }
                for at in pixels.indices where at % 4 != 3 { pixels[at] /= headroom }
                stills.append(
                    (
                        try StillImage.image(pixels, width: target.width, height: target.height),
                        "\(label) \(frame / 60) s"
                    ))
            })
        try CannonStrips.write(stills, to: out.appendingPathComponent(label + ".png"))
        return lines
    }
}
