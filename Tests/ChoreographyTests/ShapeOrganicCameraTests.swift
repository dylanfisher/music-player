import Foundation
import Testing

@testable import Choreography

/// A field form's camera (ADR 0276): views set in the form's own radii, which the camera floor
/// gives way to, a slow calm path through and around the form, and no jump in the camera's
/// distance or turn across a change of look or view, at any frame rate.
@Suite struct ShapeOrganicCameraTests {
    static let fieldOfView = Float(Tune.fieldOfView.defaultValue)
    static let lookDistance = Float(Tune.cameraDistance.defaultValue)

    /// The camera's distance from the flock's center for `frame`, as the renderer sets it:
    /// the look's distance, the form's, and the floor for a flock reaching the whole sphere,
    /// all of it in, given way by how much the camera follows the form.
    static func distance(_ frame: ShapeOrganic.Frame) -> Float {
        var floor = CameraFloor()
        floor.follow(1, dt: 1)
        let formed = CameraFraming.formDistance(
            look: lookDistance * frame.distance, formRadius: ShapeKind.radiusShare * frame.size,
            radii: frame.formRadii, follow: frame.follow)
        return floor.distance(formed, fieldOfView: fieldOfView, outside: 1 - frame.follow)
    }

    /// Inside a sphere, with its view held, the camera stands at the inside view's radii of
    /// the form, under the 0.42 of the look's distance the strands' view takes, the floor
    /// given way, and the treatment counts it all the way in.
    @Test func theInsideViewStandsInTheFormsRadii() {
        var organic = ShapeOrganic(seed: 4)
        organic.heldView = .inside
        organic.draw(for: .sphere)
        var frame = ShapeOrganic.Frame.legacy
        for _ in 0..<Int(20 * 60) {
            frame = organic.advance(
                ShapeOrganic.Moment(dt: 1 / 60, intensity: 0.5), formation: .sphere)
        }
        let radius = ShapeKind.radiusShare * frame.size
        let distance = Self.distance(frame)
        #expect(ShapeOrganic.View.inside.camera.distance < ShapeOrganic.View.among.camera.distance)
        #expect(frame.follow > 0.99, "follows by \(frame.follow)")
        #expect(abs(distance - ShapeOrganic.View.inside.radii * radius) < 0.01, "\(distance)")
        #expect(distance < radius, "\(distance) against the form's radius \(radius)")
        #expect(frame.e.z > 0.99, "inward \(frame.e.z)")
    }

    /// Calm music moves the camera slowly through the form and around it: over 5 minutes of
    /// calm, an obliquely framed sphere is seen from inside and from outside, never as far as
    /// framing it whole (1.74 of its radii), and never faster than half its radius a second.
    /// Without calm the camera keeps the view's distance.
    @Test func calmMusicTravelsThroughTheForm() {
        func run(calm: Float) -> (low: Float, high: Float, fastest: Float) {
            var organic = ShapeOrganic(seed: 7)
            organic.heldView = .oblique
            organic.draw(for: .sphere)
            var (low, high, fastest): (Float, Float, Float) = (.infinity, 0, 0)
            var last: Float?
            for index in 0..<Int(300 * 60) {
                let frame = organic.advance(
                    ShapeOrganic.Moment(dt: 1 / 60, calm: calm), formation: .sphere)
                guard index >= 30 * 60 else { continue }
                low = min(low, frame.formRadii)
                high = max(high, frame.formRadii)
                if let last { fastest = max(fastest, abs(frame.formRadii - last) * 60) }
                last = frame.formRadii
            }
            return (low, high, fastest)
        }
        let calm = run(calm: 1)
        #expect(calm.low < 0.5 && calm.high > 1.2 && calm.high < 1.74, "\(calm)")
        #expect(calm.fastest < 0.5, "\(calm)")
        let loud = run(calm: 0)
        #expect(abs(loud.low - ShapeOrganic.View.oblique.radii) < 0.01, "\(loud)")
        #expect(abs(loud.high - ShapeOrganic.View.oblique.radii) < 0.01, "\(loud)")
    }

    /// The camera's largest change in distance, in world units, and in its turn to the axis,
    /// in a frame at `fps`, over 12 seeds, while a look of `from` crossfades over a second
    /// into a look of `to`, a fresh showing drawn for it, on music turning calm and back.
    static func largestSteps(from: Formation, to: Formation, fps: Float = 60) -> (
        distance: Float, axis: Float
    ) {
        var most: (distance: Float, axis: Float) = (0, 0)
        for seed in UInt32(1)...12 {
            var organic = ShapeOrganic(seed: seed)
            organic.draw(for: from)
            var last: (Float, Float)?
            for index in 0..<Int(8 * fps) {
                let t = min(max(Float(index) / fps - 3, 0), 1)
                if index == Int(3 * fps) { organic.draw(for: to) }
                let mix = ShapeMix(strongestOf: [
                    .init(kind: from.shapeKind, variant: 0, weight: 1 - t),
                    .init(kind: to.shapeKind, variant: 0, weight: t),
                ])
                let frame = organic.advance(
                    ShapeOrganicTests.moment(index, dt: 1 / fps),
                    formation: index < Int(3 * fps) ? from : to, mix: mix)
                let now = (Self.distance(frame), frame.alongAxis)
                if let last {
                    most.distance = max(most.distance, abs(now.0 - last.0))
                    most.axis = max(most.axis, abs(now.1 - last.1))
                }
                last = now
            }
        }
        return most
    }

    /// No jump in the camera across a change of look or view: leaving a field form for a shape
    /// of places and for a field, another field form, and arriving from an object of places.
    /// At 60 frames a second the distance moves under 0.04 world units a frame and the turn
    /// to the axis under 0.02: leaving a field form for a shape of places, the camera goes
    /// from inside the form out to the floor as the treatment fades over a second, the
    /// largest step (0.029); a cut moves it 0.5 and more.
    @Test(arguments: [
        (Formation.helix, Formation.torusKnot), (.helix, .sphere), (.columns, .helix),
        (.sphere, .sheets), (.galaxy, .torus),
    ])
    func theCameraEasesThroughAChangeOfLook(_ from: Formation, _ to: Formation) {
        let most = Self.largestSteps(from: from, to: to)
        #expect(most.distance < 0.04 && most.axis < 0.02, "\(from) to \(to): \(most)")
    }

    /// The camera's distance, sampled each second over 60 s of a sphere's showing on calm
    /// music, then a torus's, stepped at `fps`.
    static func path(fps: Float) -> [Float] {
        var organic = ShapeOrganic(seed: 5)
        organic.draw(for: .sphere)
        var samples: [Float] = []
        let steps = Int(60 * fps)
        for index in 0..<steps {
            if index == steps / 2 { organic.draw(for: .torus) }
            let formation: Formation = index < steps / 2 ? .sphere : .torus
            let moment = ShapeOrganic.Moment(dt: 1 / fps, calm: 0.9)
            let frame = organic.advance(moment, formation: formation)
            if (index + 1) % Int(fps) == 0 { samples.append(Self.distance(frame)) }
        }
        return samples
    }

    /// The calm camera's path and a change of view are the same at 10, 15, 30, 60 and 120
    /// frames a second: each second's distance within 0.03 world units of 120's.
    @Test func theCamerasPathIsTheSameAtAnyFrameRate() {
        let reference = Self.path(fps: 120)
        for fps: Float in [10, 15, 30, 60] {
            let path = Self.path(fps: fps)
            let gap = zip(path, reference).map { abs($0 - $1) }.max() ?? .infinity
            #expect(path.count == reference.count && gap < 0.03, "\(fps) fps: \(gap)")
        }
    }
}
