import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// One kick's flash (ADR 0460) as stills, opt-in: `VISUALIZER_CHAIN_STRIPS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.ChainStrips'`. Generated hard music with the director on and one
/// formation held, two seeds, 2M particles, each seen from a medium, a close and a far camera that
/// looks at the cell the flash starts in: the first kick's frame after 10 s and 50, 100, 200, 400
/// and 800 ms on, every other flash held back so the one is seen alone, in
/// `chain-<camera>-<seed>.png`, and what the flash adds to the same frames in
/// `chain-<camera>-<seed>-alone.png`, whose light it prints. `VISUALIZER_CHAIN_FORMATION` holds
/// another formation, `VISUALIZER_CHAIN_FRAMES` other frames, and `VISUALIZER_CHAIN_BOLT=1` draws
/// Chain Lightning's bolt (ADR 0266) alone in place of the flash. `VISUALIZER_CHAIN_NOTE=1` strikes
/// a piano's note in place of the kick, `VISUALIZER_CHAIN_PALETTE` holds a palette, and
/// `VISUALIZER_CHAIN_CAMERAS=medium` draws those cameras alone. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CHAIN_STRIPS"] != nil),
    .serialized, .largeStack)
struct ChainStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    /// The stills' pixels, from `VISUALIZER_CHAIN_SIZE`, as `3456x2234`: streaks are longer in
    /// pixels on a larger one.
    static let size = (environment["VISUALIZER_CHAIN_SIZE"] ?? "1920x1080")
        .split(separator: "x").compactMap { Int($0) }
    static let (width, height) = (size[0], size[1])
    /// The eye's distances from what it looks at; 0.45 is the owner's closest (round 10).
    static let cameras: [(name: String, distance: Float)] = [
        ("medium", 1.6), ("close", 0.45), ("whole", 3.6),
    ]
    static let after = (environment["VISUALIZER_CHAIN_FRAMES"] ?? "0,3,6,12,24,48")
        .split(separator: ",").compactMap { Int($0) }
    static let bolt = environment["VISUALIZER_CHAIN_BOLT"] == "1"
    static let note = environment["VISUALIZER_CHAIN_NOTE"] == "1"

    static let drawn = environment["VISUALIZER_CHAIN_CAMERAS"].map { list in
        cameras.indices.filter { list.contains(cameras[$0].name) }
    }

    @Test(arguments: [7, 21] as [UInt32], drawn ?? [0, 1, 2]) func drawAChain(
        seed: UInt32, camera: Int
    )
        throws
    {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_CHAIN_STRIPS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let (name, distance) = Self.cameras[camera]
        var (whole, alone): ([(CGImage, String)], [(CGImage, String)]) = ([], [])
        try Self.stills(seed: seed, distance: distance) { ms, pixels, added in
            print("chain \(name) \(seed) +\(ms) ms: \(added.reduce(0, +)) of light added")
            var added = added
            for alpha in stride(from: 3, to: added.count, by: 4) { added[alpha] = 1 }
            let label = "\(name), seed \(seed), +\(ms) ms"
            func still(_ pixels: [Float], _ suffix: String) throws -> (CGImage, String) {
                let image = try StillImage.image(pixels, width: Self.width, height: Self.height)
                try StillImage.writePNG(
                    image, to: out.appendingPathComponent("\(name)-\(seed)-\(ms)\(suffix).png"))
                return (image, label)
            }
            whole.append(try still(pixels, ""))
            alone.append(try still(added, "-alone"))
        }
        try CannonStrips.write(whole, to: out.appendingPathComponent("chain-\(name)-\(seed).png"))
        try CannonStrips.write(
            alone, to: out.appendingPathComponent("chain-\(name)-\(seed)-alone.png"))
    }

    /// The hard music, or with `note` a piano over it that strikes one note past 10 s.
    static func heard(_ frame: Int) -> LiveFeatures {
        var made = DirectorTests.hard(Double(frame) / fps)
        guard note else { return made }
        made.piano = 0.9
        let since = Float(frame - 610) / Float(fps)
        made.notes = since < 0 ? .zero : SIMD8(64, 0.9 * exp(-since / 2), 0, 0, 0, 0, 0, 0)
        return made
    }

    /// Each still after the first kick past 10 s: its milliseconds, its pixels and what the
    /// flash adds to them, from the same flock drawn again with a step of zero without it.
    static func stills(
        seed: UInt32, distance: Float, onStill: (Int, [Float], [Float]) throws -> Void
    ) throws {
        var tuning = TuningValues()
        // As `FlashTravelWiringTests`: the kick's answer is the flash, whole.
        for held in [Tune.partShare, .answerBudget, .drumVerbs, .macroEvents, .fieldTakeovers] {
            tuning[held] = 0
        }
        let formation = environment["VISUALIZER_CHAIN_FORMATION"] ?? "ribbons"
        tuning[.chainLightning] = bolt ? 1 : 0
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == formation }))
        if let palette = environment["VISUALIZER_CHAIN_PALETTE"] {
            tuning[.palette] = Double(
                try #require(Palette.allCases.firstIndex { $0.rawValue == palette }))
        }
        let render = try CorpusRender(
            particles: 2_000_000, track: OrganicStills.track("hard"), seed: seed, map: nil,
            width: width, height: height, tuning: tuning)
        let made = render.renderer
        made.pinnedPose = pose(at: distance, from: .zero)
        var (lit, stepped): (Int?, Int) = (nil, 0)
        made.directing = {
            stepped += 1
            if lit != nil || stepped < 600 || bolt || note { $0.flash.size = 0 }
            if lit != nil || stepped < 600 { $0.flash.note = false }
        }
        func isHeld(_ frame: Int) -> Bool { lit.map { after.contains(frame - $0) } ?? false }
        func again(_ flash: Bool) throws -> [Float] {
            made.steerUniforms =
                flash
                ? nil
                : {
                    $0.flash = .zero
                    $0.lightning.x = 0
                }
            defer { made.steerUniforms = nil }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: render.target, features: .untapped, dt: 0, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try render.pixels()
        }
        _ = try render.run(
            features: (0..<960).map(heard),
            framesPerSecond: fps, last: 900,
            // Drawn frames commit their steps, so the kick's cell can be read after it.
            draws: { $0 > 600 && lit == nil || isHeld($0) }, holds: isHeld,
            onHeld: { frame, _ in
                let pixels = try render.pixels()
                let (with, without) = (try again(true), try again(false))
                try onStill(
                    Int((Double(frame - lit!) / fps * 1000).rounded()), pixels,
                    zip(with, without).map { max($0 - $1, 0) })
            },
            onStep: { frame, _ in
                guard lit == nil, frame > 602 else { return }
                if bolt {
                    // A drop's burst strikes; this one is the lightning's alone.
                    if frame == 603 {
                        made.lightning.step(
                            dt: 0, weight: 1, burst: 2, accent: 0, pulse: 0, orbs: made.orbs.orbs,
                            accentsAllowed: true)
                    }
                    guard made.lightning.isActive else { return }
                    lit = frame + 1
                    made.pinnedPose = pose(at: distance, from: .zero)
                    return
                }
                guard let flash = made.direction?.flash,
                    note ? flash.note : flash.size > 0 && !flash.fromSnare
                else { return }
                // The hit's step finds the densest cell, and the next lights it.
                lit = frame + 1
                let commands = try #require(made.makeCommandBuffer())
                commands.commit()
                commands.waitUntilCompleted()
                made.pinnedPose = pose(at: distance, from: foundPlace(made))
            })
    }

    /// The middle of the cell the last seed's step found, as `flashField` ranks them.
    static func foundPlace(_ renderer: FlockRenderer) -> SIMD3<Float> {
        let flash = renderer.swarmGrid.flash
        let best = flash.densest.contents().load(
            fromByteOffset: flash.seedSlot * FlashField.seedStride, as: UInt32.self)
        let cells = FlockRenderer.gridCells
        let index = Int(best & 0x3FFFF)
        let cell = SIMD3(index % cells, index / cells % cells, index / (cells * cells))
        return ((SIMD3<Float>(cell) + 0.5) / Float(cells) * 2 - 1) * FlockSpace.gridHalfWidth
    }

    /// The camera `distance` from `place`, a little above it.
    static func pose(at distance: Float, from place: SIMD3<Float>) -> CameraRig.Pose {
        var camera = FlockCamera(azimuth: 0.6, elevation: 0.2, distance: distance)
        camera.target = place
        let fieldOfView = TuningValues().float(.fieldOfView)
        return CameraRig.Pose(
            camera: camera, fieldOfView: fieldOfView, aim: .zero, outside: 0,
            framedDistance: distance, floored: distance, depth: distance, cut: false,
            viewProjection: camera.viewProjection(
                fieldOfView: fieldOfView, aspect: Float(width) / Float(height)))
    }
}
