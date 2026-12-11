import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The cells look's clumps on the GPU (ADR 0275): its showing gathers the flock into cells the
/// frame's contrast reads, and neither it nor a calm showing of another free look brings back
/// the overwhelming clumping, a frame of nothing else.
@Suite struct CellsClumpTests {
    /// Soft, steady music, which the director reads as calm.
    static let calm = LiveFeatures(
        bands: SIMD16(repeating: 0.25), level: 0.25, onsets: .zero, isTapped: true)

    /// The frame's contrast once a second from 6 s to 20 s of `formation` held by the panel,
    /// from the lowest.
    static func contrasts(_ formation: Formation) throws -> [Float] {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockEventsTests.fieldParticles)
        renderer.follow(track: VisualizedTrack(title: "Calm", artist: nil, genre: nil), seed: 5)
        var tuning = TuningValues()
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        renderer.tuning = tuning
        var contrasts: [Float] = []
        for second in 0..<20 {
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<60 {
                renderer.encodeStep(features: Self.calm, dt: 1 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            if second >= 6 { contrasts.append(try renderer.readCounts().contrast) }
        }
        return contrasts.sorted()
    }

    /// Held on calm music, the cells look's median contrast stands a tenth over the shells',
    /// where both were alike when the noise kept the cells from forming; and each look's
    /// frames past a contrast of 3, the overwhelming clumping, are at most a tenth, the cells'
    /// own above all. A soak test: 4 s on a quiet machine, and fewer particles or seconds leave
    /// the two medians too close to tell apart.
    @Test(.soak) func aCellsShowingClumpsAndAnotherCalmOneDoesNot() throws {
        let cells = try Self.contrasts(.cells)
        let shells = try Self.contrasts(.shells)
        let cellsMedian = cells[cells.count / 2]
        let shellsMedian = shells[shells.count / 2]
        #expect(cellsMedian > shellsMedian + 0.1, "cells \(cells), shells \(shells)")
        func overwhelmed(_ contrasts: [Float]) -> Float {
            Float(contrasts.filter { $0 > 3 }.count) / Float(contrasts.count)
        }
        #expect(overwhelmed(cells) <= 0.1, "cells \(cells)")
        #expect(overwhelmed(shells) <= 0.1, "shells \(shells)")
    }
}
