import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The populations (ADR 0457): the lever from the panel to the kernel.
@Suite(.largeStack) struct PopulationsTests {
    static let step: Float = 1.0 / 60

    /// A playing layer over the whole minute.
    static func playing() -> SoundLayers.Layer {
        SoundLayers.Layer(
            reader: .musicUnderstanding,
            strength: Data(count: SoundLayers.secondCount(durationSeconds: 60)),
            present: [SoundLayers.Stretch(startSeconds: 0, endSeconds: 60)])
    }

    /// Two hundred directed frames at 2k particles on a map whose bass and drums play: at
    /// Populations 1 the lanes carry the director's share and pulls, the panel's marker shows
    /// the share, nothing is NaN and the flock goes elsewhere than at 0, where the lanes stay 0.
    /// Fails if the renderer leaves the director's frame out of the lanes, or the kernel's pull
    /// reaches no particle.
    @Test @MainActor func theLeverReachesTheKernel() throws {
        var map = SongStripViewTests.map(drops: [40])
        map.layers = SoundLayers(drums: Self.playing(), bass: Self.playing())
        func run(_ lever: Double) throws -> (
            positions: [SIMD3<Float>], lane: SIMD4<Float>, pulled: Float, marker: Float?
        ) {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 2048)
            made.tuning[.director] = 1
            made.tuning[.speciesLife] = 1
            made.tuning[.populations] = lever
            made.useMap(map)
            var (lane, pulled) = (SIMD4<Float>.zero, Float(0))
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<200 {
                made.songPosition = SongPosition(seconds: 10 + Double(frame) * 1 / 60, seeks: 0)
                made.encodeStep(
                    features: HitTravelTests.features(frame), dt: Self.step, on: commands)
                let step = try #require(made.lastStep)
                if step.population.x > lane.x { lane = step.population }
                pulled = max(pulled, step.populationAt.0.w, step.populationAt.2.w)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            let marker = made.direction?.value(of: .populations)
            return (try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }, lane, pulled, marker)
        }
        let off = try run(0)
        #expect(off.lane == .zero && off.pulled == 0 && off.marker == 0)
        let on = try run(1)
        #expect(on.lane.x > 0.5 && on.pulled > 0, "lane \(on.lane) pulls \(on.pulled)")
        #expect(on.marker.map { $0 > 0.5 } == true, "marker \(String(describing: on.marker))")
        #expect(on.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        #expect(on.positions != off.positions)
    }
}
