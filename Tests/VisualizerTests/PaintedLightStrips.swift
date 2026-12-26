import CoreGraphics
import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Dense bodies' light (ADR 0579) as stills, opt-in:
/// `VISUALIZER_PAINTED=<folder> ./scripts/test --filter '^VisualizerTests\.PaintedLightStrips/'`.
/// Generated music with the director on and a formation held, 2M particles, from a camera that
/// stands: each of `shots` just before a kick and 33, 67 and 217 ms on, at headroom 1 and 3.2, in
/// `<shot>-<frame>-h<headroom>.png`. Prints for each what is left of the dense area, the pixels the
/// light around passes 1 in (`measure`), and each kick's rise in the picture's light. `_SHOTS` names some of them. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PAINTED"] != nil),
    .serialized, .largeStack)
struct PaintedLightStrips {
    struct Shot {
        var name: String
        var formation: Formation
        var seed: UInt32
        var distance: Float
        var isCalm = false
        var brightness = 1.0
        /// What is fired by hand just before the held frames, for a loud moment.
        var fires: FlockRenderer.HandEvent?
    }

    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (1920, 1080)
    static let shots = [
        Shot(name: "ring", formation: .rings, seed: 7, distance: 2.4, brightness: 2),
        Shot(name: "sphere", formation: .sphere, seed: 21, distance: 2.4),
        Shot(name: "ribbons", formation: .ribbons, seed: 21, distance: 2.4),
        Shot(name: "columns", formation: .columns, seed: 4, distance: 2.4),
        Shot(name: "knot", formation: .torusKnot, seed: 11, distance: 2.4),
        Shot(name: "close", formation: .sphere, seed: 21, distance: 1.1),
        Shot(name: "burst", formation: .ribbons, seed: 21, distance: 2.4, fires: .burst),
        Shot(name: "comet", formation: .columns, seed: 4, distance: 2.4, fires: .comet),
        Shot(name: "calm-galaxy", formation: .galaxy, seed: 4, distance: 2.4, isCalm: true),
        Shot(name: "sparse-ribbons", formation: .ribbons, seed: 7, distance: 0.7),
        Shot(name: "sparse-field", formation: .field, seed: 7, distance: 1.4),
    ]
    static let wanted = environment["VISUALIZER_PAINTED_SHOTS"]?.split(separator: ",")
        .map(String.init)

    /// What is left of the pixels of `shown`, drawn up to `cap`, that `dense` names: the share
    /// within 5% of the cap, the 10th, 50th and 90th percentiles of the brightest channel, the
    /// steps of 1/32 of the cap and of 5 degrees of hue that hold 1% of them, and the
    /// mean saturation; then the whole frame's mean luminance over the cap.
    static func measure(_ shown: [Float], dense: (Int) -> Bool, cap: Float) -> String {
        var (tops, hues): ([Float], [Int]) = ([], [Int](repeating: 0, count: 72))
        var (saturation, light): (Float, Float) = (0, 0)
        for index in 0..<(shown.count / 4) {
            let color = SIMD3(shown[4 * index], shown[4 * index + 1], shown[4 * index + 2])
            light += (color * SIMD3(0.2289746, 0.6917385, 0.0792869)).sum() / cap
            guard dense(index), color.max() > 0 else { continue }
            tops.append(color.max() / cap)
            saturation += 1 - color.min() / color.max()
            hues[Int(ColorScheme.wheelHue(color) * 72) % 72] += 1
        }
        let mean = light / Float(shown.count / 4)
        guard tops.count > 1000 else { return "no dense area, luminance \(mean)" }
        tops.sort()
        var steps = [Int](repeating: 0, count: 33)
        for top in tops { steps[min(Int(top * 32), 32)] += 1 }
        let least = tops.count / 100
        func at(_ share: Float) -> Float { tops[Int(share * Float(tops.count - 1))] }
        return String(
            format: "dense %.1f%% clipped %.1f%% light %.2f %.2f %.2f steps %d hues %d "
                + "saturation %.2f luminance %.4f",
            100 * Float(tops.count) / Float(shown.count / 4),
            100 * Float(tops.filter { $0 >= 0.95 }.count) / Float(tops.count),
            at(0.1), at(0.5), at(0.9), steps.count { $0 >= least }, hues.count { $0 >= least },
            saturation / Float(tops.count), mean)
    }

    @Test(arguments: shots.indices.filter { wanted?.contains(shots[$0].name) ?? true })
    func draw(_ index: Int) async throws {
        try await FlockPipelines.accentsBuilt()
        let shot = Self.shots[index]
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_PAINTED"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet] {
            tuning[held] = 0
        }
        tuning[.brightness] *= shot.brightness
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: shot.formation)!)
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(
                title: "Painted", artist: "Test", genre: shot.isCalm ? "Ambient" : "Techno"),
            seed: shot.seed, map: nil, width: Self.width, height: Self.height, tuning: tuning)
        render.hdrHeadroom = 3.2
        let made = render.renderer
        made.pinnedPose = ChainStrips.pose(at: shot.distance, from: .zero)
        // The 24th kick of `DirectorTests.hard`, at 10.43 s.
        let held = [625, 627, 629, 638]
        var lights: [Int: Float] = [:]
        _ = try render.run(
            features: (0...640).map {
                let seconds = Double($0) / Self.fps
                return shot.isCalm ? DirectorTests.ambient(seconds) : DirectorTests.hard(seconds)
            },
            framesPerSecond: Self.fps, last: 640, draws: { $0 > 560 },
            holds: { held.contains($0) }, hdr: { held.contains($0) },
            onGrid: {
                lights[$0.frame] =
                    $0.grid.luminance.reduce(0, +) / Float($0.grid.luminance.count)
            },
            onHeld: { frame, _ in
                let around = try #require(made.lineTiles?.around)
                let looked = try made.pixelsOfPairs(around)
                let step = LookAround.step(height: Self.height)
                func dense(_ pixel: Int) -> Bool {
                    let (x, y) = (pixel % Self.width, pixel / Self.width)
                    return looked[2 * (y / step * around.width + x / step)]
                        >= 1
                }
                for (target, headroom) in [
                    (render.target, Float(1)), (try #require(render.hdrTarget), 3.2),
                ] {
                    let cap = DenseLightStills.cap(headroom)
                    let pixels = try made.pixels(of: target)
                    print(
                        "painted \(shot.name) \(frame) h\(headroom):",
                        Self.measure(pixels, dense: dense, cap: cap))
                    var shown = pixels
                    for at in shown.indices where at % 4 != 3 { shown[at] /= cap }
                    try StillImage.writePNG(
                        try StillImage.image(shown, width: Self.width, height: Self.height),
                        to: out.appendingPathComponent("\(shot.name)-\(frame)-h\(headroom).png"))
                }
            },
            onStep: { frame, _ in
                if frame == 624, let event = shot.fires { made.fire(event) }
            })
        // Each beat's brightest frame over the darkest before it, from the picture at headroom 1.
        let beat = 60 / 138 * Self.fps
        let rises = [21.0, 22, 23, 24].compactMap { number -> Float? in
            let at = number * beat
            let (before, after) = (
                (Int(at) - 6...Int(at)).compactMap { lights[$0] },
                (Int(at) + 1...Int(at) + 12).compactMap { lights[$0] }
            )
            guard let low = before.min(), let high = after.max(), low > 0 else { return nil }
            return high / low
        }
        print("painted \(shot.name) rises:", rises)
    }
}

extension FlockRenderer {
    /// The two channels of each pixel of `texture`, an `rg16Float`, widened from halves.
    fileprivate func pixelsOfPairs(_ texture: MTLTexture) throws -> [Float] {
        let count = texture.width * texture.height * 2
        let shared = try #require(
            device.makeBuffer(length: count * 2, options: .storageModeShared))
        let commands = try #require(makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
            to: shared, destinationOffset: 0, destinationBytesPerRow: texture.width * 4,
            destinationBytesPerImage: texture.width * texture.height * 4)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        return try Self.widen(shared, count: count)
    }
}
