import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The hard forms (ADR 0514) on this Mac's GPU: over hard music, more of the flock lies on the
/// faces while they stand than the same seed has there at Hard Forms 0, and once they dissolve
/// it drifts off. `LeverZeroPassesTests` holds that nothing runs at 0.
@Suite(.largeStack) struct HardFormWiringTests {
    static let begins = 4 * 60

    /// The share of the flock within `HardFormShaders.thick` twice over of a face of `faces`.
    static func settled(_ renderer: FlockRenderer, on faces: [HardForms.Face]) throws -> Float {
        let u = try #require(renderer.lastStep)
        let centre = SIMD3(u.thrown.x, u.thrown.y, u.thrown.z)
        let positions = try renderer.readPositions()
        let on = positions.filter { stored in
            let d = (SIMD3(stored.x, stored.y, stored.z) - centre) / u.reach.x
            return faces.contains { face in
                let o = d - face.corner
                let (x, y) = (simd_dot(o, face.across), simd_dot(o, face.along))
                return (0...face.size.x).contains(x) && (0...face.size.y).contains(y)
                    && abs(simd_dot(o, simd_cross(face.across, face.along)))
                        < 2 * HardFormShaders.thick
            }
        }
        return Float(on.count) / Float(positions.count)
    }

    @Test func particlesSettleOnTheFacesAndLeave() throws {
        var shares: [[Float]] = []
        var faces: [HardForms.Face] = []
        var seconds = 0
        for lever in [1.0, 0] {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 32768)
            made.tuning[.hardForms] = 0
            // Nothing that holds the whole flock, which lets the forms go.
            made.tuning[.macroEvents] = 0
            made.tuning[.fieldTakeovers] = 0
            made.follow(
                track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
            var read: [Float] = []
            var frame = 0
            var gone = false
            while lever > 0 ? !gone : frame < seconds * 60 {
                if frame == Self.begins {
                    made.tuning[.hardForms] = lever
                    made.director.hardForms.always = true
                }
                let commands = try #require(made.makeCommandBuffer())
                for step in frame..<(frame + 60) {
                    made.encodeStep(
                        features: DirectorTests.hard(Double(step) / 60), dt: 1.0 / 60,
                        on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                frame += 60
                let now = made.direction?.hardForms ?? .init()
                if !now.faces.isEmpty {
                    (faces, made.director.hardForms.always) = (now.faces, false)
                }
                if frame > Self.begins { read.append(try Self.settled(made, on: faces)) }
                gone = !faces.isEmpty && now.faces.isEmpty
                try #require(frame < 90 * 60, "the showing never ended")
            }
            if lever > 0 { seconds = frame / 60 }
            shares.append(read)
        }
        // From the third second, when all the faces are in, to the end of the stand.
        let standing = 3..<(shares[0].count - 5)
        func mean(_ read: [Float]) -> Float { read[standing].reduce(0, +) / Float(standing.count) }
        let (held, plain) = (mean(shares[0]), mean(shares[1]))
        print("hard forms: \(held) on the faces, at 0 \(plain); after, \(shares[0].last!)")
        #expect(held > 3 * plain)
        #expect(shares[0].last! < held / 2)
    }
}
