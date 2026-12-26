import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The cells look's clumps on the GPU (ADR 0275): its showing gathers the flock into cells
/// its own density reads, and neither it nor a calm showing of another free look brings back
/// the overwhelming clumping, a frame of nothing else.
@Suite(.largeStack) struct CellsClumpTests {
    /// Soft, steady music, which the director reads as calm.
    static let calm = LiveFeatures(
        bands: SIMD16(repeating: 0.25), level: 0.25, onsets: .zero, isTapped: true)

    /// The cells of the flock's space, a side, its clumping counts the particles in.
    static let side = 16

    /// How clumped the flock is, by where it is and not where the camera is: the share of the
    /// particles in cells of the space holding over twice the mean of the cells it fills. An
    /// even flock, of any extent, puts few there.
    static func clumping(_ positions: [SIMD4<Float>]) -> Float {
        var counts = [Int](repeating: 0, count: side * side * side)
        let half = FlockSpace.gridHalfWidth
        for p in positions {
            let cell = (SIMD3(p.x, p.y, p.z) / half + 1) / 2 * Float(side)
            let x = min(max(Int(cell.x), 0), side - 1)
            let y = min(max(Int(cell.y), 0), side - 1)
            let z = min(max(Int(cell.z), 0), side - 1)
            counts[(z * side + y) * side + x] += 1
        }
        let filled = counts.filter { $0 > 0 }
        let mean = Float(positions.count) / Float(filled.count)
        let dense = filled.filter { Float($0) > 2 * mean }.reduce(0, +)
        return Float(dense) / Float(positions.count)
    }

    /// The flock's clumping and the frame's contrast once a second from 6 s to 20 s of
    /// `formation` held by the panel on a track of `seed`, each from the lowest, with the levers
    /// in `held` at 0 and, unless `grown`, without a calm free look's own shape (ADR 0614).
    static func measures(
        _ formation: Formation, seed: UInt32 = 5, held: [Tune] = [], grown: Bool = true
    ) throws -> (clumping: [Float], contrast: [Float]) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockEventsTests.fieldParticles)
        renderer.follow(track: VisualizedTrack(title: "Calm", artist: nil, genre: nil), seed: seed)
        var tuning = TuningValues()
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        // The whole track's calm, which the clumping was measured on (ADR 0461).
        tuning[.partShare] = 0
        // The look as one whole body: a split parts it (ADR 0509).
        tuning[.cellSplit] = 0
        for lever in held { tuning[lever] = 0 }
        if !grown { renderer.directing = { $0.body.free = FreeGrowth.Frame() } }
        renderer.tuning = tuning
        var clumping: [Float] = []
        var contrast: [Float] = []
        for second in 0..<20 {
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<60 {
                renderer.encodeStep(features: Self.calm, dt: 1 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            if second >= 6 {
                clumping.append(Self.clumping(try renderer.readPositions()))
                contrast.append(try renderer.readCounts().contrast)
            }
        }
        return (clumping.sorted(), contrast.sorted())
    }

    /// Density Drag (ADR 0477) and Swimmer Showings (ADR 0488) clump the shells too, which the
    /// comparison needs as a calm look that nothing but itself clumps. With them at their
    /// defaults the shells clump as much as the cells.
    static let clumpsEveryLook: [Tune] = [.densityDrag, .swimmerShowings]

    /// Held on calm music, the cells look's median clumping is a quarter over the shells':
    /// measured 0.37 against 0.25, where the cells look before it gathered the flock had 0.14.
    /// The frame's contrast doesn't tell them apart once the camera is inside the flock, and
    /// it was highest for one compact object on black (ADR 0275). Each look's frames past a
    /// contrast of 3, the overwhelming clumping, are at most a tenth. Both bodies are round: the
    /// clumping reads an uneven extent as clumps, so the shells' own shape (ADR 0614) took them
    /// from 0.41 to 0.53, and the cells stayed at 0.63. A soak test: 3 s on a
    /// quiet machine, and fewer particles or seconds leave the two medians too close to tell
    /// apart.
    @Test(.soak) func aCellsShowingClumpsAndAnotherCalmOneDoesNot() throws {
        let cells = try Self.measures(.cells, held: Self.clumpsEveryLook, grown: false)
        let shells = try Self.measures(.shells, held: Self.clumpsEveryLook, grown: false)
        let cellsMedian = cells.clumping[cells.clumping.count / 2]
        let shellsMedian = shells.clumping[shells.clumping.count / 2]
        #expect(
            cellsMedian > 1.25 * shellsMedian,
            "cells \(cells.clumping), shells \(shells.clumping)")
        func overwhelmed(_ contrasts: [Float]) -> Float {
            Float(contrasts.filter { $0 > 3 }.count) / Float(contrasts.count)
        }
        #expect(overwhelmed(cells.contrast) <= 0.1, "cells \(cells.contrast)")
        #expect(overwhelmed(shells.contrast) <= 0.1, "shells \(shells.contrast)")
    }

    /// At the defaults the cells look clumps by itself: the mean over seven tracks' seeds of its
    /// median clumping is over 0.33. Measured 0.36, and 0.30 with Density Drag not giving way
    /// to the look (ADR 0275); one seed reads anywhere from 0.16 to 0.52.
    @Test(.soak) func aCellsShowingClumpsAtTheDefaults() throws {
        let medians = try (UInt32(1)...7).map { seed in
            let cells = try Self.measures(.cells, seed: seed).clumping
            return cells[cells.count / 2]
        }
        let mean = medians.reduce(0, +) / Float(medians.count)
        #expect(mean > 0.33, "\(mean), \(medians)")
    }
}
