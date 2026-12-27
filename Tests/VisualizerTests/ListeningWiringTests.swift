import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Parts of the body that hear parts of the music, on the GPU (ADR 0640).
@Suite(.serialized, .largeStack) struct ListeningWiringTests {
    private static func flock() throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        (made.tuning[.manyFlocks], made.tuning[.largerWorld]) = (0, 0)
        made.follow(
            track: VisualizedTrack(title: "Listening", artist: "Test", genre: "Techno"), seed: 7)
        return made
    }

    private static func step(
        _ made: FlockRenderer, _ features: LiveFeatures, framesPerSecond: Int = 60
    ) throws {
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(features: features, dt: 1 / Float(framesPerSecond), on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
    }

    private static func heard(_ made: FlockRenderer) throws -> [SIMD4<Float>] {
        let marks = try #require(made.sorter.marks[.hearing])
        let read = try #require(
            made.device.makeBuffer(length: marks.length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: marks, sourceOffset: 0, to: read, destinationOffset: 0, size: marks.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let held = read.contents().bindMemory(to: SIMD4<UInt8>.self, capacity: made.particleCount)
        return (0..<made.particleCount).map { SIMD4<Float>(held[$0]) / 255 }
    }

    /// In hard music the areas form, each part has some of the flock, and the pushes run; at Listening
    /// Areas 0 none of it runs or is made, and a bass note's heave is whole. On a fast display in parts
    /// too, where they are handed on in every other step.
    @Test(arguments: [false, true]) func theAreasFormAndAtZeroNothingRuns(fast: Bool) async throws {
        let fps = fast ? 120 : 60
        try await FlockPipelines.accentsBuilt()
        for lever in [1.0, 0] {
            let made = try Self.flock()
            made.tuning[.listeningAreas] = lever
            if fast { made.halfSteer.least = 1 }
            var ran = 0
            for frame in 0..<(3 * fps) {
                try Self.step(
                    made, DirectorTests.hard(Double(frame) / Double(fps)), framesPerSecond: fps)
                if made.passesAfterSteer(try #require(made.lastStep)).contains(.listening) {
                    ran += 1
                }
            }
            guard lever > 0 else {
                #expect(ran == 0 && made.sorter.marks[.hearing] == nil && made.bassTaken == 0)
                #expect(made.swarmGrid.listening.grid == nil)
                continue
            }
            #expect(ran > 20)
            let heard = try Self.heard(made)
            let all = heard.reduce(SIMD4<Float>.zero, +)
            let asked = try #require(made.direction).listening.shares
            for part in 0..<3 {
                #expect(all[part] / all.sum() > 0.3 * asked[part], "\(all / all.sum()) of \(asked)")
            }
            // Areas, not an even mix: most hear one part far more than the rest.
            let sure = heard.map { $0.max() }.reduce(0, +) / Float(heard.count)
            #expect(sure > 0.55, "\(sure)")
        }
    }

    /// One push in the middle, taken as fully by both sides: the side that hears the drums has gone the
    /// farthest and is on its way back while the side that hears the bass is still on its way out.
    @Test func oneAndTheSamePushMovesTheAreasApartInTime() async throws {
        try await FlockPipelines.accentsBuilt()
        let quiet = LiveFeatures(
            bands: SIMD16(repeating: 0.3), level: 0.3, onsets: .zero, isTapped: true)
        func played(_ force: Float) throws -> (isDrums: [Bool], places: [[SIMD4<Float>]]) {
            let made = try Self.flock()
            made.tuning[.manyFlocks] = 0
            var push = Listening.Push(.bass, at: .zero, size: 1)
            // Not wholly either part's, so it teaches none.
            (push.felt, push.force) = (SIMD4(0.9, 0.9, 0.9, 0.9), force)
            var since: Float?
            made.directing = { direction in
                direction.listening = Listening.Frame()
                (direction.listening.weight, direction.listening.rate) = (1, 0)
                guard let now = since else { return }
                (push.since, push.pushed) = (now, min(now, 0.1))
                direction.listening.pushes = [push]
                since = now + 1 / 60
            }
            for _ in 0..<90 { try Self.step(made, quiet) }
            try made.restoreOrder()
            let isDrums = try made.readPositions().map { $0.x > made.lastStep!.thrown.x }
            try ShoalWiringTests.write(
                isDrums.map { $0 ? UInt32(255) << 8 : 255 },
                to: #require(made.sorter.marks[.hearing]), on: made)
            since = 1 / 60
            var places: [[SIMD4<Float>]] = []
            for frame in 0..<72 {
                try Self.step(made, quiet)
                if frame % 4 == 3 { places.append(try made.readPositions()) }
            }
            return (isDrums, places)
        }
        let (isDrums, pushed) = try played(120)
        let (_, still) = try played(0)
        func moved(_ drums: Bool) -> [Float] {
            zip(pushed, still).map { pushed, still in
                let far = isDrums.indices.lazy.filter { isDrums[$0] == drums }.map {
                    simd_distance(pushed[$0], still[$0])
                }.sorted()
                return far[far.count * 3 / 4]
            }
        }
        let (drums, bass) = (moved(true), moved(false))
        // A step here is a fifteenth of a second.
        #expect(drums[1] > 3 * bass[1], "\(drums) \(bass)")
        let turn = try #require(drums[..<6].indices.max { drums[$0] < drums[$1] })
        #expect(drums[turn..<8].min()! < 0.75 * drums[turn], "\(drums)")
        #expect(bass[7] > 1.5 * bass[turn], "\(bass)")
    }
}
