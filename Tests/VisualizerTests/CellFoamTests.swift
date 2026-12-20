import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The cell-wall foam (ADR 0470): a web of bright walls round dark cells in a busy main part
/// with distinct bands, where `SwarmPhysics` turns the species on.
@Suite(.serialized, .largeStack) struct CellFoamTests {
    static let fps = 60.0
    static let width = 960
    static let height = 540

    /// Busy music with distinct bands: a kick on each beat in the lows, held mids, quiet highs.
    static func busy(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 128
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        var bands = SIMD16<Float>.zero
        for band in Orbs.groups[0] { bands[band] = min(1, 0.82 + 0.15 * kick) }
        for band in Orbs.groups[1] { bands[band] = 0.5 + 0.05 * pulse(every: beat / 2) }
        for band in Orbs.groups[2] { bands[band] = 0.12 + 0.1 * pulse(every: beat / 4) }
        return LiveFeatures(
            bands: bands, level: min(1, 0.9 + 0.08 * kick),
            onsets: SIMD3(kick, pulse(every: 2 * beat, offset: beat), pulse(every: beat / 4)),
            isTapped: true)
    }

    /// The share of the lit pixels of a still that are a thin bright ridge: more than 2.5 times
    /// as bright as both pixels `reach` away along one of four directions, read on the
    /// luminance averaged over `scale` by `scale` blocks.
    static func ridgeShare(
        _ pixels: [Float], width: Int, height: Int, scale: Int = 4, reach: Int = 3
    ) -> Float {
        let w = width / scale
        let h = height / scale
        var luma = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                var sum: Float = 0
                for dy in 0..<scale {
                    for dx in 0..<scale {
                        let index = ((scale * y + dy) * width + scale * x + dx) * 4
                        sum +=
                            0.2126 * pixels[index] + 0.7152 * pixels[index + 1]
                            + 0.0722 * pixels[index + 2]
                    }
                }
                luma[y * w + x] = sum / Float(scale * scale)
            }
        }
        let sorted = luma.sorted()
        let top = sorted[Int(Float(sorted.count - 1) * 0.99)]
        guard top > 0 else { return 0 }
        let lit = 0.15 * top
        var ridges = 0
        var litCount = 0
        let ways = [(1, 0), (0, 1), (1, 1), (1, -1)]
        for y in reach..<(h - reach) {
            for x in reach..<(w - reach) {
                let at = luma[y * w + x]
                guard at > lit else { continue }
                litCount += 1
                let dim = at / 2.5
                for (dx, dy) in ways {
                    let a = luma[(y + reach * dy) * w + x + reach * dx]
                    let b = luma[(y - reach * dy) * w + x - reach * dx]
                    if a < dim && b < dim {
                        ridges += 1
                        break
                    }
                }
            }
        }
        return litCount > 0 ? Float(ridges) / Float(litCount) : 0
    }

    struct Run {
        var foam: Float
        var noise: Float
    }

    static let environment = ProcessInfo.processInfo.environment

    /// The flock over `busy` at `particles`, `with` set on the panel, and with `physics` the
    /// director off and the swarm's frame stepped by `SwarmPhysics` in a busy main part with
    /// distinct bands, its species full on: the mean ridge share of a frame each second from
    /// `from` to `until`, each still handed to `still`.
    static func run(
        particles: Int = 2_000_000, from: Double = 12, until: Double = 30,
        physics: Bool = true, _ with: (inout TuningValues) -> Void = { _ in },
        still: (Int, [Float]) throws -> Void = { _, _ in }
    ) throws -> Run {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .ribbons)!)
        if physics { renderer.tuning[.director] = 0 }
        with(&renderer.tuning)
        renderer.follow(
            track: VisualizedTrack(title: "Busy", artist: "Test", genre: "House"), seed: 7)
        let target = try renderer.makeTarget(width: width, height: height)
        var shaping = AudioShaping()
        var swarm = SwarmPhysics()
        let moment = SwarmPhysics.Moment(
            kind: .main, isBreakdown: false, build: 0, calm: 0, isIdle: false,
            beatSeconds: 60 / 128, dt: Float(1 / fps), drive: 0.9, distinctBands: 0.9,
            macroActive: false)
        var foams: [Float] = []
        var noises: [Float] = []
        for index in 0...Int(until * fps) {
            try autoreleasepool {
                if physics { renderer.swarm = swarm.step(moment) }
                let features = shaping.features(
                    live: busy(Double(index) / fps), mode: .live, smoothingSeconds: 0,
                    dt: 1 / fps)
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / fps), headroom: 1,
                    on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                if Double(index) / fps >= from, index % Int(fps) == 0 {
                    let pixels = try renderer.pixels(of: target)
                    foams.append(ridgeShare(pixels, width: width, height: height))
                    noises.append(renderer.lastStep?.order.x ?? -1)
                    try still(index, pixels)
                }
            }
        }
        func mean(_ values: [Float]) -> Float { values.reduce(0, +) / Float(values.count) }
        return Run(foam: mean(foams), noise: mean(noises))
    }

    /// At the swarm's values of a busy main part the flow drew a web of bright walls round dark
    /// cells, a ridge share of 0.101; the part's raised noise breaks it to 0.056.
    @Test func aBusyMainPartBreaksTheCellFoam() throws {
        let foam = try Self.run().foam
        #expect(foam < 0.08, "\(foam)")
    }

    /// ADR 0470's table: the foam with one lever moved at a time, the director off at the
    /// panel's values (`off-…`), the swarm frame of a busy main part (`main…`) or the director
    /// on (`default`), with a still every 5 s. It runs only when `VISUALIZER_FOAM` names the
    /// folder to write into; `VISUALIZER_FOAM_ROWS` narrows the rows (comma-separated).
    @Test(.enabled(if: environment["VISUALIZER_FOAM"] != nil))
    func foamTable() throws {
        let folder = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_FOAM"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func off(_ tune: Tune, _ value: Double) -> (inout TuningValues) -> Void {
            {
                $0[.director] = 0
                $0[tune] = value
            }
        }
        let rows: [(String, (inout TuningValues) -> Void)] = [
            ("default", { _ in }),
            ("main", { _ in }),
            ("main-species1", { $0[.speciesLife] = 1 }),
            ("off", { $0[.director] = 0 }),
            (
                "off-silent",
                {
                    $0[.director] = 0
                    $0.silenceSwarm()
                }
            ),
            ("off-species0", off(.speciesLife, 0)),
            ("off-species1", off(.speciesLife, 1)),
            ("off-escape0", off(.cellEscape, 0)),
            ("off-escape0.8", off(.cellEscape, 0.8)),
            ("off-explode0", off(.cellExplode, 0)),
            ("off-separation0.8", off(.separation, 0.8)),
            ("off-separation2.4", off(.separation, 2.4)),
            ("off-slime0", off(.slimeTrails, 0)),
            ("off-slime0.8", off(.slimeTrails, 0.8)),
            ("off-jitter0", off(.swarmJitter, 0)),
            ("off-waves0", off(.excitationWaves, 0)),
            ("off-gravity0", off(.planetGravity, 0)),
            ("off-flow0", off(.flowStrength, 0)),
            ("off-flow3", off(.flowStrength, 3)),
            ("off-cohesion0", off(.cohesion, 0)),
            ("off-crowd12", off(.crowdDensity, 12)),
            ("off-jitter1", off(.swarmJitter, 1)),
            ("off-jitter0.65", off(.swarmJitter, 0.65)),
            ("off-jitter0.75", off(.swarmJitter, 0.75)),
            ("off-jitter0.85", off(.swarmJitter, 0.85)),
        ]
        let only = Self.environment["VISUALIZER_FOAM_ROWS"].map {
            Set($0.split(separator: ",").map(String.init))
        }
        var lines: [String] = []
        for (name, set) in rows where only?.contains(name) ?? true {
            let result = try Self.run(physics: name.hasPrefix("main"), set) { index, pixels in
                guard index % (5 * Int(Self.fps)) == 0 else { return }
                try StillImage.writePNG(
                    StillImage.image(pixels, width: Self.width, height: Self.height),
                    to: folder.appendingPathComponent(name + "-\(index / Int(Self.fps)).png"))
            }
            let line = String(
                format: "%@ foam %.4f noise %.3f", name, result.foam, result.noise)
            print(line)
            lines.append(line)
        }
        try lines.joined(separator: "\n").write(
            to: folder.appendingPathComponent("table.txt"), atomically: true, encoding: .utf8)
    }
}
