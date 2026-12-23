import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The lines drawn along the flash's arms (ADR 0537) on this Mac's GPU.
@Suite(.serialized, .largeStack) struct FlashThreadsTests {
    static func flock(_ lever: Double) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 32768)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.flashTravel] = lever
        return made
    }

    /// Steps `made` through `frames`, a flash of `size` starting on the first of all.
    static func step(
        _ made: FlockRenderer, _ frames: Range<Int>, size: Float, dt: Float = 1 / 60
    ) throws {
        let commands = try #require(made.makeCommandBuffer())
        for frame in frames {
            made.directing = {
                $0.flash.level = size
                $0.flash.size = frame == 0 ? size : 0
            }
            made.encodeStep(features: HitTravelTests.features(frame), dt: dt, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
    }

    /// The joints of the threads held: each one's particle and place.
    static func joints(_ made: FlockRenderer) throws -> [UInt32: SIMD3<Float>] {
        let buffer = try #require(made.swarmGrid.flash.threads.buffer)
        let copy = try #require(
            made.queue.device.makeBuffer(length: buffer.length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: buffer, sourceOffset: 0, to: copy, destinationOffset: 0, size: buffer.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let arms = copy.contents() + 32 + 4 * FlashThreads.cells
        let places = arms + FlashThreads.arms * FlashThreads.armBytes
        var out: [UInt32: SIMD3<Float>] = [:]
        for arm in 0..<FlashThreads.arms {
            let words = (arms + arm * FlashThreads.armBytes).assumingMemoryBound(to: UInt32.self)
            // Its serial, and its particles chosen.
            guard words[3] != 0, words[7] == 2 else { continue }
            for joint in 0..<FlashThreads.joints where words[joint] != .max {
                let place = places.load(
                    fromByteOffset: (arm * FlashThreads.joints + joint) * FlashThreads.jointBytes,
                    as: SIMD4<Float>.self)
                // Another thread may have taken its particle since.
                if place.w > 0 { out[words[joint] & 0x3F_FFFF] = SIMD3(place.x, place.y, place.z) }
            }
        }
        return out
    }

    /// A thread's ends are its particles' own places, on the step they light and 18 steps on,
    /// past a sort, when they have moved. Fails if a joint keeps the place it was chosen at, or
    /// goes by where a particle lies in memory.
    @Test func aThreadsEndsFollowTheirParticles() throws {
        let made = try Self.flock(1)
        try Self.step(made, 0..<8, size: 1)
        let early = try Self.joints(made)
        #expect(made.swarmGrid.flash.threads.isLit)
        try Self.step(made, 8..<26, size: 1)
        let late = try Self.joints(made)
        let places = try made.readPositions()
        #expect(late.count > 60, "\(late.count) joints")
        let followed = late.filter { identity, place in
            let at = places[Int(identity)]
            return SIMD3(at.x, at.y, at.z) == place
        }.count
        // One a newer thread took is left where it was.
        #expect(Double(followed) > 0.95 * Double(late.count), "\(followed) of \(late.count)")
        let moved = early.filter { identity, place in
            late[identity].map { simd_distance($0, place) > 1e-3 } ?? false
        }.count
        #expect(moved > 5, "\(moved) of \(early.count) moved")
    }

    /// With half of the flock steered a step (ADR 0536) a joint is told its place every other step:
    /// it is at most a step's motion behind its particle, and as many threads are held as with
    /// every particle steered. Fails if the threads age by both halves' seconds, or lose a joint
    /// on the step its particle sits out.
    @Test func theThreadsFollowAFlockSteeredByHalves() throws {
        func held(halves: Bool) throws -> (FlockRenderer, [UInt32: SIMD3<Float>]) {
            let made = try Self.flock(1)
            made.halfSteer.least = 1
            made.halfSteer.isOff = !halves
            // 0.45 s: threads aged twice as fast would be gone by now.
            try Self.step(made, 0..<54, size: 1, dt: 1 / 120)
            return (made, try Self.joints(made))
        }
        let whole = try held(halves: false).1
        let (made, joints) = try held(halves: true)
        let places = try made.readPositions()
        let near = joints.filter { identity, place in
            let at = places[Int(identity)]
            return simd_distance(SIMD3(at.x, at.y, at.z), place) < 0.03
        }.count
        print("threads by halves: \(joints.count) joints, \(whole.count) whole, \(near) near")
        #expect(Double(joints.count) > 0.6 * Double(whole.count))
        #expect(Double(near) > 0.95 * Double(joints.count))
    }

    /// At 0 no thread is held or drawn, and the picture is to the bit the one with the threads'
    /// pass left out; at 1 a flash draws them. Fails if the draw doesn't wait for a flash.
    @Test func theLeverAt0DrawsNoThread() throws {
        func picture(_ lever: Double, threads: Bool = true) throws -> (FlockRenderer, [Float]) {
            let made = try Self.flock(lever)
            try Self.step(made, 0..<10, size: Float(lever))
            if !threads { made.swarmGrid.flash.threads.isLit = false }
            let target = try made.makeTarget(width: 320, height: 200)
            let tone = Self.held(made, target)
            let commands = try #require(made.makeCommandBuffer())
            let scene = try #require(tone(commands))
            if !threads { made.swarmGrid.flash.threads.isLit = false }
            made.encodeTone(scene, into: target, on: commands)
            commands.commit()
            return (made, try made.pixels(of: target))
        }
        let (off, dark) = try picture(0)
        #expect(!off.swarmGrid.flash.threads.isLit && off.swarmGrid.flash.threads.buffer == nil)
        #expect(try picture(0, threads: false).1 == dark)
        #expect(try picture(1).1 != picture(1, threads: false).1)
    }

    /// The next frame's scene, all but its last pass.
    private static func held(_ made: FlockRenderer, _ target: MTLTexture)
        -> (MTLCommandBuffer) -> FlockRenderer.Tone?
    {
        {
            made.encodeScene(
                width: target.width, height: target.height,
                features: HitTravelTests.features(10), dt: 1 / 60, headroom: 1, on: $0)
        }
    }
}
