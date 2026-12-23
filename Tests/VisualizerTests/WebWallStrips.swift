import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The web of walls (ADR 0470) as stills, opt-in: `VISUALIZER_WALLS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.WebWallStrips'`. Generated calm and medium music, the director on,
/// 2,000,000 particles, two seeds, five frames 2 s apart from 40 s, in
/// `<name>-<formation>-<music>-<seed>.png`, with how strong the walls are and how much of them
/// is still standing 2, 5 and 10 s on (`WebWalls`). `VISUALIZER_WALLS_SET` moves levers
/// (`filaments=0,flowStrength=0`), `VISUALIZER_WALLS_NAME` names the run, and
/// `VISUALIZER_WALLS_FORMATIONS`, `_MUSIC` and `_SEEDS` narrow or widen it. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_WALLS"] != nil),
    .serialized, .largeStack)
struct WebWallStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let begins = 40

    static func list(_ key: String, _ usual: String) -> [String] {
        (environment["VISUALIZER_WALLS_" + key] ?? usual).split(separator: ",").map(String.init)
    }

    @Test func drawTheWalls() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_WALLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let name = Self.environment["VISUALIZER_WALLS_NAME"] ?? "now"
        for formation in Self.list("FORMATIONS", "ribbons") {
            for music in Self.list("MUSIC", "calm,medium") {
                for seed in Self.list("SEEDS", "7,21") {
                    let label = "\(name)-\(formation)-\(music)-\(seed)"
                    let stills = try Self.stills(
                        try #require(Formation(rawValue: formation)), music: music,
                        seed: try #require(UInt32(seed)), label: label)
                    try CannonStrips.write(stills, to: out.appendingPathComponent(label + ".png"))
                }
            }
        }
    }

    static func stills(
        _ formation: Formation, music: String, seed: UInt32, label: String
    ) throws -> [(CGImage, String)] {
        var tuning = TuningValues()
        // Nothing that holds the whole flock.
        tuning[.macroEvents] = 0
        tuning[.fieldTakeovers] = 0
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        for set in list("SET", "") {
            let parts = set.split(separator: "=").map(String.init)
            tuning[try #require(Tune(rawValue: parts[0]))] = try #require(Double(parts[1]))
        }
        let render = try CorpusRender(
            particles: 2_000_000,
            track: music == "medium"
                ? VisualizedTrack(title: "Busy", artist: "Test", genre: "House")
                : OrganicStills.track(music),
            seed: seed, map: nil,
            width: CannonStrips.width, height: CannonStrips.height, tuning: tuning)
        let live: (Double) -> LiveFeatures =
            music == "medium" ? { CellFoamTests.busy($0) } : OrganicStills.source(music)
        let held = [0, 2, 4, 5, 6, 8, 10].map { Int(Double(begins + $0) * fps) }
        var walls: [Int: WebWalls] = [:]
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0..<held.last!).map { live(Double($0) / fps) }, framesPerSecond: fps,
            draws: { held.contains($0) }, holds: { held.contains($0) },
            onHeld: { frame, _ in
                let second = frame / Int(fps) - begins
                walls[second] = WebWalls(try render.renderer.readPositions())
                guard second != 5, second != 10 else { return }
                let step = try #require(render.renderer.lastStep)
                let shape = try #require(render.renderer.direction).look.shape
                stills.append(
                    (
                        try StillImage.image(
                            try render.pixels(), width: CannonStrips.width,
                            height: CannonStrips.height),
                        String(
                            format: "%@ %d s, pull %.2f, species %.2f, flow %.2f, shape %.2f",
                            label, begins + second, abs(step.fine.z),
                            step.species.x / FlockRenderer.speciesScale, step.steer.w,
                            shape.formed)
                    ))
            })
        let first = try #require(walls[0])
        let line = String(
            format: "walls %@: strength %.3f, standing after 2 s %.2f, 5 s %.2f, 10 s %.2f",
            label, first.strength, try #require(walls[2]).kept(from: first),
            try #require(walls[5]).kept(from: first), try #require(walls[10]).kept(from: first))
        print(line)
        return stills
    }
}

/// Where the flock's walls are, wherever the camera is: the density on a grid of `side` cells,
/// less its mean over the cells `reach` around, over the two's sum, so a thin wall reads over 0
/// and the dark beside it under 0, -1 to 1 so a few dense knots don't outweigh the walls, and
/// an even body reads as nothing but the chance of its counts.
struct WebWalls {
    static let side = 64
    static let halfWidth: Float = 1.2
    static let reach = 3

    /// Each cell's value, 0 where the body is thin.
    let relief: [Float]
    /// The mean square of the relief, less the counts' own chance.
    let excess: Float
    /// How far the walls stand out from what is around them.
    var strength: Float { max(excess, 0).squareRoot() }

    init(_ positions: [SIMD4<Float>]) {
        let side = Self.side
        let cells = side * side * side
        var counts = [Float](repeating: 0, count: cells)
        let scale = Float(side) / (2 * Self.halfWidth)
        positions.withUnsafeBufferPointer { positions in
            counts.withUnsafeMutableBufferPointer { counts in
                for index in positions.indices {
                    let p = positions[index]
                    let x = Int((p.x + Self.halfWidth) * scale)
                    let y = Int((p.y + Self.halfWidth) * scale)
                    let z = Int((p.z + Self.halfWidth) * scale)
                    guard x >= 0, y >= 0, z >= 0, x < side, y < side, z < side else { continue }
                    counts[(z * side + y) * side + x] += 1
                }
            }
        }
        var around = counts
        for stride in [1, side, side * side] { around = Self.blurred(around, stride: stride) }
        let filled = around.filter { $0 > 1 }
        let usual = filled.reduce(0, +) / Float(max(filled.count, 1))
        var relief = [Float](repeating: 0, count: cells)
        var squares: Float = 0
        var read = 0
        for cell in 0..<cells where around[cell] > 0.5 * usual {
            let value = (counts[cell] - around[cell]) / (counts[cell] + around[cell])
            relief[cell] = value
            squares += value * value - 1 / (4 * around[cell])
            read += 1
        }
        self.relief = relief
        excess = squares / Float(max(read, 1))
    }

    /// The mean along one axis, over the cells `reach` either side.
    private static func blurred(_ values: [Float], stride: Int) -> [Float] {
        var out = values
        for cell in values.indices {
            let along = cell / stride % side
            var sum: Float = 0
            var count: Float = 0
            for step in -reach...reach where along + step >= 0 && along + step < side {
                sum += values[cell + step * stride]
                count += 1
            }
            out[cell] = sum / count
        }
        return out
    }

    /// The share of the walls of `earlier` still standing here, wherever the whole of them has
    /// slid to within `slide` cells, since a drawing that slides is still the same drawing: 1
    /// for the same walls, 0 for others. The counts' own chance differs from one time to the
    /// next, so it adds nothing.
    func kept(from earlier: Self) -> Float {
        let most = strength * earlier.strength
        guard most > 0 else { return 0 }
        let slides = -Self.slide...Self.slide
        var best: Float = 0
        for z in slides {
            for y in slides {
                for x in slides {
                    best = max(best, product(with: earlier, x, y, z))
                }
            }
        }
        return best / most
    }

    static let slide = 4

    /// The mean product of the reliefs with this one's read `x`, `y` and `z` cells on, over
    /// one cell in 27.
    private func product(with earlier: Self, _ x: Int, _ y: Int, _ z: Int) -> Float {
        let side = Self.side
        let on = (z * side + y) * side + x
        var sum: Float = 0
        var read: Float = 0
        relief.withUnsafeBufferPointer { here in
            earlier.relief.withUnsafeBufferPointer { before in
                for k in stride(from: Self.slide, to: side - Self.slide, by: 3) {
                    for j in stride(from: Self.slide, to: side - Self.slide, by: 3) {
                        for i in stride(from: Self.slide, to: side - Self.slide, by: 3) {
                            let cell = (k * side + j) * side + i
                            guard before[cell] != 0, here[cell + on] != 0 else { continue }
                            sum += before[cell] * here[cell + on]
                            read += 1
                        }
                    }
                }
            }
        }
        return read > 0 ? sum / read : 0
    }
}
