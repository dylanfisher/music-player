import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flocks' places as the GPU counts them, up to the camera that sees them (ADR 0643).
@Suite(.serialized, .largeStack) struct CameraFlocksWiringTests {
    /// Eight seconds of hard music with half of the flock let out.
    private static func played(_ lever: Double) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.tuning[.cameraFlocks] = lever
        made.follow(
            track: VisualizedTrack(title: "Tempers", artist: "Test", genre: "Techno"), seed: 7)
        made.directing = { $0.tempers.most = 0.5 }
        for second in 0..<8 {
            for half in 0..<2 {
                let commands = try #require(made.makeCommandBuffer())
                for frame in 0..<30 {
                    let at = Double(second) + Double(half) / 2 + Double(frame) / 60
                    made.encodeStep(features: DirectorTests.hard(at), dt: 1.0 / 60, on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
            }
        }
        return made
    }

    /// Particles that have parted lie where the count says a flock is, more than chance would have there;
    /// at 0 nothing is counted or made. Fails if the blocks or the places are laid out wrong.
    @Test func theCountFindsTheFlocksWhereTheyAre() throws {
        let off = try Self.played(0)
        #expect(off.swarmGrid.places.buffer == nil)
        #expect(off.swarmGrid.places.seen(at: off.seconds) == FlockPlaces.Seen())
        let made = try Self.played(1)
        let seen = made.swarmGrid.places.seen(at: made.seconds)
        let drawn = try #require(seen.drawn)
        #expect(drawn.share > 0.0004 && drawn.share < 0.5 && drawn.wide < 1.2, "\(drawn)")
        try made.restoreOrder()
        let marks = try #require(made.sorter.marks[.temper])
        let held = try Self.words(marks, on: made)
        let places = try made.readPositions()
        let free = places.indices.filter { held[$0] & (1 << 22) != 0 }
        let near = free.filter { simd_distance(places[$0].xyz, drawn.at) < 0.5 }
        // In the grid's ball of 2.9 a place taken by chance has a two-hundredth of them this near.
        #expect(Double(near.count) > 0.02 * Double(free.count), "\(near.count) of \(free.count)")
    }

    private static func words(_ buffer: MTLBuffer, on made: FlockRenderer) throws -> [UInt32] {
        let read = try #require(
            made.device.makeBuffer(length: buffer.length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: buffer, sourceOffset: 0, to: read, destinationOffset: 0, size: buffer.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let words = read.contents().bindMemory(to: UInt32.self, capacity: made.particleCount)
        return (0..<made.particleCount).map { words[$0] }
    }
}

extension SIMD4<Float> {
    fileprivate var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}
