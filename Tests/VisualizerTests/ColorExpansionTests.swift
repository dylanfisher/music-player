import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The color expansion (ADR 0258): the key and chord hue, timbre warmth, element layers,
/// trails that cool, and what the shaders do with heat, depth and density.
@Suite(.serialized, .largeStack) struct ColorExpansionTests {
    @Test func noChannelOutlastsThePanelsFadeSoTheFlushKeepsItsWindow() {
        for warmth in stride(from: Float(0), through: 1, by: 0.25) {
            for amount in stride(from: Float(0), through: 1, by: 0.25) {
                let scales = TrailCooling.scales(amount: amount, warmth: warmth)
                #expect(scales.max() == 1 && scales.min() > 0, "\(scales) at \(warmth), \(amount)")
                // A flush fades the trails within `flushFade`; no channel takes longer.
                let times = FlockRenderer.flushFade * scales
                #expect(times.max() <= FlockRenderer.flushFade, "\(times)")
            }
        }
    }

    @Test func theTrailsTilesFadeEachChannelOnItsOwnClock() throws {
        let harness = try TileHarness(width: 64, height: 64)
        let scales = TrailCooling.scales(amount: 1, warmth: 1)
        let keeps = TrailCooling.keeps(dt: 1.0 / 120, seconds: 1, scales: scales)
        let planes = try harness.fadedPlanes(from: 4000, keeps: keeps, frames: 120)
        for (index, plane) in [planes.x, planes.y, planes.z, planes.w].enumerated() {
            let want = 4000 * pow(keeps[index], 120)
            #expect(abs(plane - want) < 0.03 * want + 1, "plane \(index): \(plane) against \(want)")
        }
        #expect(planes.x > planes.y && planes.y > planes.z)
    }

    static func orbs() -> [Orb] {
        [
            SIMD3<Float>(0.2, 0.1, 0), SIMD3<Float>(-0.3, 0.2, 0),
            SIMD3<Float>(0, -0.4, 0.1), SIMD3<Float>(0.4, -0.2, -0.1),
        ].map { Orb(center: SIMD4($0, 0.07), axis: SIMD4(0, 1, 0, 1), color: .zero, screen: .zero) }
    }

    @Test func aChangeOfTrackEndsAStrikeAndItsRest() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 1000)
        func steps(_ frames: Int, burst: Float) {
            for _ in 0..<frames {
                renderer.lightning.step(
                    dt: 1.0 / 60, weight: 1, burst: burst, accent: 0, pulse: 0,
                    orbs: Self.orbs(), accentsAllowed: true)
            }
        }
        func track(_ title: String) -> VisualizedTrack {
            VisualizedTrack(title: title, artist: nil, genre: nil)
        }
        renderer.follow(track: track("one"), seed: 1)
        steps(12, burst: 2)
        #expect(renderer.lightning.isActive)
        renderer.follow(track: track("two"), seed: 2)
        #expect(!renderer.lightning.isActive)
        // A strike that has ended starts a rest, which a change of track also ends.
        steps(12, burst: 2)
        steps(80, burst: 0)
        #expect(!renderer.lightning.isActive)
        renderer.follow(track: track("three"), seed: 3)
        steps(12, burst: 2)
        #expect(renderer.lightning.isActive)
    }
}
