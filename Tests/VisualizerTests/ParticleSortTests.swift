import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The particles sorted by cell (ADR 0251) step and draw to the bit as unsorted ones.
@Suite struct ParticleSortTests {
    static let particles = 65_536

    /// A flock with every part that reads a particle's number on: a shape, lit by its normal,
    /// wiping into another over a share of the flock, the noise, the cells' blasts, the slow
    /// trails from a sliding start, the bursts and shocks.
    private func renderer(sortSteps: Int) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        made.tuning[.director] = 0
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .torusKnot)!)
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = 0.5
        ambience.trailStart = 0.3
        made.ambience = ambience
        made.sortSteps = sortSteps
        made.steerUniforms = { u in
            u.shapeKinds.z = Float(ShapeKind.torus.rawValue)
            u.shapeWeights.y = 0.6 * u.shapeWeights.x
        }
        return made
    }

    private func bits(_ values: [Float]) -> [UInt32] { values.map(\.bitPattern) }
    private func bits(_ values: [SIMD4<Float>]) -> [UInt32] {
        values.flatMap { [$0.x, $0.y, $0.z, $0.w].map(\.bitPattern) }
    }

    /// Sorted every third step against never, through the lines drawn in tiles and as lines,
    /// the sprites, the slow trails and a cut of the count drawn and its return: the same
    /// frames, the same slow trails, and the same particles by identity, to the bit. The
    /// sorted flock's sums in the tiles are in another order, but of whole numbers.
    @Test func aSortedFlockStepsAndDrawsAsAnUnsortedOne() throws {
        let sorted = try renderer(sortSteps: 3)
        let unsorted = try renderer(sortSteps: 0)
        let targets = try [sorted, unsorted].map { try $0.makeTarget(width: 480, height: 270) }
        let dt: Float = 1.0 / 60
        for frame in 0..<72 {
            for renderer in [sorted, unsorted] {
                switch frame {
                case 18: renderer.draw(count: Self.particles * 3 / 4)
                case 30:
                    renderer.tuning[.streaks] = Double(
                        StreakMode.allCases.firstIndex(of: .sprites)!)
                case 42:
                    renderer.tuning[.streaks] = TuningValues()[.streaks]
                    renderer.rasterizes = false
                case 54: renderer.draw(count: Self.particles)
                default: break
                }
                if frame % 12 == 0 { renderer.fire(.burst) }
                if frame % 12 == 6 { renderer.fire(.shock) }
            }
            var frames: [[UInt32]] = []
            for (renderer, target) in zip([sorted, unsorted], targets) {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.loud, dt: dt, headroom: 1,
                    on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                if frame % 6 == 5 { frames.append(bits(try renderer.pixels(of: target))) }
            }
            if let first = frames.first {
                #expect(first == frames[1], "frame \(frame)")
                #expect(first.contains { $0 != 0 }, "frame \(frame) is black")
            }
        }
        #expect(sorted.particlesSorted)
        #expect(!unsorted.particlesSorted)
        #expect(bits(try sorted.readSlowTrails()) == bits(try unsorted.readSlowTrails()))
        #expect(bits(try sorted.readPositions()) == bits(try unsorted.readPositions()))
        #expect(bits(try sorted.readVelocities()) == bits(try unsorted.readVelocities()))
        #expect(
            bits(try sorted.readPreviousPositions()) == bits(try unsorted.readPreviousPositions()))
        #expect(bits(try sorted.readLights()) == bits(try unsorted.readLights()))
    }
}
