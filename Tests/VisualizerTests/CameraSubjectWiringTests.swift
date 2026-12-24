import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// What the camera looks at besides the flock's middle (ADR 0561), on this Mac's GPU: the limb a
/// leading line draws out is where the renderer says it is, the count finds the flock denser
/// there, and the camera turns to it.
@Suite(.serialized, .largeStack) struct CameraSubjectWiringTests {
    @Test func theCameraTurnsToWhatTheCountAndTheLimbSay() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try LeadPartWiringTests.flock(.whole, lift: 0)
        let led = try #require(made.direction?.leadPart)
        let limb = try #require(made.leadPartView.middle)
        #expect(simd_dot(limb, try #require(made.pose).camera.right) > 0.3)
        made.directing = {
            $0.leadPart = led
            ($0.camera.subject.kind, $0.camera.subject.share) = (.lead, 1)
            $0.camera.subject.count = 1
        }
        for frame in 240..<840 { try DetonationWiringTests.step(made, frame, fps: 60) }
        let pose = try #require(made.pose)
        print(
            "camera subject: looks at \(pose.camera.target), knot \(String(describing: made.occupancyCount.knot))"
        )
        #expect(simd_length(pose.camera.target) > 0.25)
        #expect(simd_length(pose.aim) < 0.05)
        // At 0 the count looks for nothing.
        made.tuning[.cameraExplore] = 0
        for frame in 840..<960 { try DetonationWiringTests.step(made, frame, fps: 60) }
        #expect(made.occupancyCount.knot == nil)
    }
}
