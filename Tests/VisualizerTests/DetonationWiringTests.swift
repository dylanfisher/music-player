import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A chain of detonations (ADR 0540) on this Mac's GPU, fired by hand: each pocket it finds is
/// denser than the flock's middling, draws together and is then emptied, one after another, whole,
/// steered by halves or over the wide canvas (ADR 0538); at the lever's 0 the flock is the same to
/// the bit as with none asked for.
@Suite(.serialized, .largeStack) struct DetonationWiringTests {
    static let count = 65536
    enum Way: CaseIterable { case whole, halves, wide }

    static func flock(lever: Double = 1, _ way: Way = .whole) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        made.tuning[.chainDetonation] = lever
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .directorComet] {
            made.tuning[held] = 0
        }
        (made.halfSteer.least, made.halfSteer.isOff) = (1, way != .halves)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        // The music's own kicks throw the pockets about, more so by the drums' floor.
        made.tuning[.drumPresence] = 0
        // So do its bass notes, a part of the body each (ADR 0542).
        made.tuning[.bassNotes] = 0
        // And an act on a drop the music's rise sets off (ADR 0543).
        made.tuning[.dropActs] = 0
        made.tuning[.momentum] = 0
        (made.tuning[.swellStir], made.tuning[.wobbleRock]) = (0, 0)
        made.tuning[.shapeMemory] = 0
        if way == .wide { (made.canvas.compilesNow, made.drawnSize) = (true, (5120, 1498)) }
        return made
    }

    static func step(_ made: FlockRenderer, _ frame: Int, fps: Double) throws {
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(
            features: DirectorTests.hard(Double(frame) / fps), dt: Float(1 / fps), on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
    }

    @Test(arguments: Way.allCases) func pocketsGatherAndEmptyInOrder(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let made = try Self.flock(way)
        let begins = Int((way == .wide ? 8 : 4) * fps)
        for frame in 0..<begins { try Self.step(made, frame, fps: fps) }
        #expect(made.canvas.isOn == (way == .wide))
        made.fire(.detonation)
        struct Seen {
            var middle: SIMD3<Float>
            var radius: Float
            var found = 0
            var gathered = 0
            var left: Int?
            var blew: Int?
        }
        var seen: [Int: Seen] = [:]
        var order: [Int] = []
        // Until the last has emptied: how many there are and how far apart is the chain's own.
        for frame in begins..<(begins + Int(8 * fps)) {
            try Self.step(made, frame, fps: fps)
            if !order.isEmpty, order.allSatisfy({ seen[$0]?.left != nil }) { break }
            let pockets = made.detonation.pockets
            let at = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            func inside(_ one: Seen) -> Int {
                at.reduce(0) { $0 + (simd_distance($1, one.middle) < 0.6 * one.radius ? 1 : 0) }
            }
            for pocket in pockets {
                if seen[pocket.place] == nil {
                    let found = try #require(made.swarmGrid.pockets.middle(pocket.place))
                    let (axis, stretch) = try #require(
                        made.lastStep.map {
                            (SIMD3($0.wide.0.x, $0.wide.0.y, $0.wide.0.z), $0.wide.1.x)
                        })
                    let middle = found + stretch * simd_dot(found, axis) * axis
                    var one = Seen(middle: middle, radius: Detonation.radii.lowerBound)
                    one.found = inside(one)
                    one.gathered = one.found
                    seen[pocket.place] = one
                    order.append(pocket.place)
                }
                var one = seen[pocket.place]!
                if let since = pocket.since {
                    one.blew = one.blew ?? frame
                    if since >= 0.15, one.left == nil { one.left = inside(one) }
                } else {
                    one.gathered = inside(one)
                }
                seen[pocket.place] = one
            }
        }
        let chain = order.compactMap { seen[$0] }
        for one in chain { print("detonation \(way): \(one)") }
        #expect(chain.count >= Detonation.counts.lowerBound)
        let stretch = 1 + (made.lastStep?.wide.1.x ?? 0)
        let evenly = Float(Self.count) * pow(0.6 * Detonation.radii.lowerBound, 3) / stretch
        #expect(chain.allSatisfy { Float($0.found) > evenly }, "none denser than an even ball")
        // The first may blow before it has drawn much in, 0.14 s after a chain by hand starts.
        // A look's own strands may draw a tenth of a pocket away as it gathers.
        #expect(chain.dropFirst().allSatisfy { 10 * $0.gathered > 9 * $0.found })
        #expect(chain.reduce(0) { $0 + $1.gathered } > 3 * chain.reduce(0) { $0 + $1.found } / 2)
        #expect(chain.allSatisfy { $0.left ?? .max < $0.gathered / 2 })
        let blows = chain.compactMap(\.blew)
        #expect(blows.count == chain.count && zip(blows, blows.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func atZeroNothingChanges() throws {
        let made = [try Self.flock(lever: 0), try Self.flock(lever: 0)]
        for frame in 0..<120 {
            if frame == 30 { made[1].fire(.detonation) }
            for flock in made { try Self.step(flock, frame, fps: 60) }
            #expect(made[1].detonation == .init())
            #expect(!made[1].passesAfterSteer(try #require(made[1].lastStep)).contains(.detonation))
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
    }
}
