import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The light a hard kick takes from the cells near it, on the GPU (ADR 0607).
@Suite(.serialized, .largeStack) struct LightDrainWiringTests {
    /// The light of each of `made`'s particles, by its place in the list.
    private static func lights(_ made: FlockRenderer) throws -> [Float] {
        try made.readLights().map { Float($0.x) + Float($0.y) + Float($0.z) }
    }

    /// Near the kick the light goes at once, further out later and less, far off none goes, and it
    /// is back within a second.
    @Test func theDarkPassesFromTheKickOutward() throws {
        func run(_ size: Float, strobe: Float = 0) throws -> (
            lights: [[Float]], places: [SIMD4<Float>]
        ) {
            let made = try HalfSteerTests.flock(count: 65536, inParts: false)
            var frame = 0
            made.directing = { direction in
                direction.kickWave = 0
                direction.lightDrain = frame == 200 ? size : 0
                direction.strobeDrain = SIMD4(0.4, 0, 0, frame == 200 ? strobe : 0)
            }
            var (lights, places): ([[Float]], [SIMD4<Float>]) = ([], [])
            while frame < 270 {
                try autoreleasepool {
                    let commands = try #require(made.makeCommandBuffer())
                    made.encodeStep(features: FlockRendererTests.quiet, dt: 1 / 60, on: commands)
                    commands.commit()
                    if frame % 30 == 0 || frame >= 198 { commands.waitUntilCompleted() }
                }
                if frame >= 200 { lights.append(try Self.lights(made)) }
                if frame == 200 { places = try made.readPositions().map { SIMD4($0) } }
                frame += 1
            }
            #expect(places.count > 60000)
            return (lights, places)
        }
        let (none, drained, strobed) = (try run(0), try run(1), try run(0, strobe: 1))
        /// The share of its light a ring of the body has kept `frames` after the kick.
        func kept(
            _ frames: Int, _ ring: Range<Float>,
            of drained: (lights: [[Float]], places: [SIMD4<Float>])
        ) -> Float {
            var (before, after): (Float, Float) = (0, 0)
            for (index, place) in none.places.enumerated()
            where ring.contains(simd_length(SIMD3(place.x, place.y, place.z))) {
                before += none.lights[frames][index]
                after += drained.lights[frames][index]
            }
            return after / max(before, 1e-6)
        }
        func kept(_ frames: Int, _ ring: Range<Float>) -> Float { kept(frames, ring, of: drained) }
        for frames in [0, 1, 2, 4, 6, 9, 12, 20, 40, 65] {
            let rings = [0..<0.2, 0.2..<0.4, 0.4..<0.6, 0.6..<0.9, 0.9..<1.4].map {
                kept(frames, $0)
            }
            print("light drain \(frames): \(rings)")
        }
        let near = (0..<20).map { kept($0, 0..<0.2) }
        #expect(near.min()! < 0.3)
        #expect(near.firstIndex(of: near.min()!)! <= 5)
        // The dark reaches further out later, and the body is never dark all at once.
        #expect(kept(1, 0.6..<0.9) > kept(6, 0.6..<0.9) + 0.1)
        #expect((0..<20).allSatisfy { kept($0, 0..<1.4) > 0.4 })
        #expect(kept(65, 0..<0.9) > 0.97)
        // A drop's strobe darkens it the same way, and it is lit again for the next flash.
        let flash = (0..<30).map { kept($0, 0..<1.4, of: strobed) }
        print("light drain of a strobe: \(flash)")
        #expect(flash.min()! < 0.8 && flash.min()! > 0.15)
        #expect(flash[0] > flash.min()! + 0.1)
        #expect(flash[20] > 0.85)
    }
}
