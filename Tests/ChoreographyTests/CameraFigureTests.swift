import Foundation
import Testing
import simd

@testable import Choreography

/// The spoken figure looked at (ADR 0598, `CameraFigure`).
@Suite struct CameraFigureTests {
    /// A figure that stands from under the middle to the frame's top is found there.
    @Test func aFigureIsFoundWhereItStands() throws {
        let camera = FlockCamera(azimuth: 0.4, elevation: 0.2, distance: 1)
        let view = CameraKnot.View(
            projection: camera.viewProjection(fieldOfView: 1.2, aspect: 16.0 / 9),
            right: camera.right, up: camera.up)
        let (across, down) = (32, 18)
        let cells = (0..<across * down).map { index -> Float in
            let (column, row) = (index % across, index / across)
            return (12..<20).contains(column) && row >= 6 ? 1 : 0
        }
        let figure = try #require(CameraFigure.middle(cells, across: across, view: view))
        #expect(abs(simd_dot(figure, camera.right)) < 0.02, "\(figure)")
        #expect(abs(simd_dot(figure, camera.up) - tan(0.6) / 3) < 0.05, "\(figure)")
        #expect(
            CameraFigure.middle([Float](repeating: 0, count: 576), across: 32, view: view) == nil)
    }

    /// As someone speaks the camera turns to the figure in one slow move, a phrase that
    /// stretches it hardly moves it, and after the talk it is as if there were none.
    @Test func theCameraTurnsToTheFigureAndComesHome() {
        func run(talks: Bool) -> [CameraRig.Pose] {
            var rig = CameraRig()
            return (0..<6000).map { frame in
                var inputs = CameraRig.Inputs()
                inputs.dt = 1.0 / 60
                inputs.floor.follow(0.3, dt: 1)
                inputs.lookDistance = 1
                let seconds = Float(frame) / 60
                // The talk's own ease is over 3 s; its phrases are 4 s long.
                let since = seconds < 40 ? 1 - exp(-seconds / 3) : exp(-(seconds - 40) / 3)
                inputs.talk = talks && seconds < 60 ? since : 0
                let phrase = sin(2 * .pi * seconds / 4)
                inputs.figure = SIMD3(0, 0.3 + 0.05 * phrase, 0)
                return rig.step(inputs)
            }
        }
        let (told, plain) = (run(talks: true), run(talks: false))
        let late = told[1800..<2400]
        #expect(late.allSatisfy { abs($0.camera.target.y - 0.3) < 0.02 })
        for (last, next) in zip(told, told.dropFirst()) {
            // In world units a second: no jump as a talk starts or ends.
            #expect(simd_length(next.camera.target - last.camera.target) * 60 < 0.1)
        }
        #expect(plain.allSatisfy { $0.camera.target == .zero })
        #expect(told.last?.camera.target == .zero)
    }
}
