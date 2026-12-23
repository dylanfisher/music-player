import Foundation
import Testing
import simd

@testable import Choreography

/// A field form's camera (ADR 0276): views set in the form's own radii, which the camera floor
/// gives way to, a calm journey into the form and out that turns with its flow, and no jump
/// in the camera's distance or turn across a change of look or view, at any frame rate.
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
            look: lookDistance * frame.distance, formRadius: frame.formRadius(sphereRadius: 1),
            radii: frame.formRadii, follow: frame.follow)
        return floor.distance(formed, fieldOfView: fieldOfView, outside: 1 - frame.follow)
    }

    /// With a sphere's inside view held, the camera stands in the form's radii, the floor
    /// given way: on music that isn't calm at the view along the form's radii, outside where
    /// the form is in front of it; as calm comes in, at the inside view's, under the 0.42 of
    /// the look's distance the strands' view takes, and the treatment counts it all the way
    /// in.
    @Test func theInsideViewStandsInTheFormsRadii() {
        func shown(calm: Float) -> ShapeOrganic.Frame {
            var organic = ShapeOrganic(seed: 4)
            organic.heldView = .inside
            organic.draw(for: .sphere)
            var frame = ShapeOrganic.Frame.legacy
            for _ in 0..<Int(20 * 60) {
                frame = organic.advance(
                    ShapeOrganic.Moment(dt: 1 / 60, intensity: 0.5, calm: calm),
                    formation: .sphere)
            }
            return frame
        }
        let loud = shown(calm: 0)
        let radius = loud.formRadius(sphereRadius: 1)
        #expect(loud.follow > 0.99, "follows by \(loud.follow)")
        let along = ShapeOrganic.View.along.radii * radius
        #expect(abs(Self.distance(loud) - along) < 0.01, "\(Self.distance(loud))")
        #expect(ShapeOrganic.View.inside.camera.distance < ShapeOrganic.View.among.camera.distance)
        let inside = ShapeOrganic.View.inside
        #expect(abs(inside.radii(calm: 1) - inside.radii) < 1e-6)
        // Half calm: the journey isn't all in, and the view is half way to its inside.
        let half = ShapeOrganic.View.inside.radii(calm: 0.5)
        let middle = (ShapeOrganic.View.along.radii + ShapeOrganic.View.inside.radii) / 2
        #expect(abs(half - middle) < 1e-6)
        #expect(ShapeOrganic.View.inside.radii < 1 && ShapeOrganic.inward(radii: 0.35) > 0.99)
    }

    /// On music that isn't calm, the inside view of a form that reaches past the view along
    /// it, the mirror's planes or the tunnel's walls, stands at the oblique view's radii,
    /// outside them, and a sphere's still at the view along it (ADR 0382). Fails if the
    /// mirror or the walls stand at the view along, inside their reach, or if the showing's
    /// kind doesn't reach the view's radii.
    @Test(arguments: [
        (Formation.mirror, ShapeOrganic.View.oblique.radii),
        (.tunnel, ShapeOrganic.View.oblique.radii), (.sphere, ShapeOrganic.View.along.radii),
    ])
    func aFormReachingPastTheViewAlongIsSeenFromOutsideItOnLoudMusic(
        _ formation: Formation, radii: Float
    ) {
        var organic = ShapeOrganic(seed: 4)
        organic.heldView = .inside
        organic.draw(for: formation)
        var frame = ShapeOrganic.Frame.legacy
        for _ in 0..<Int(20 * 60) {
            frame = organic.advance(
                ShapeOrganic.Moment(dt: 1 / 60, intensity: 0.5, calm: 0), formation: formation)
        }
        let radius = frame.formRadius(sphereRadius: 1)
        #expect(frame.follow > 0.99, "follows by \(frame.follow)")
        #expect(
            abs(Self.distance(frame) - radii * radius) < 0.01,
            "\(formation) at \(Self.distance(frame) / radius) radii")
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

    /// A figure read whole, the torus knot, the Möbius strip or cymatics' standing wave, is
    /// framed whole on any music and any seed (ADR 0302, 0332):
    /// from 10 s to 60 s into a showing, calm or loud, the camera, after the floor, stands at
    /// `View.wholeRadii` of the form's radii from the flock's center, never on the calm
    /// journey into it; the form stands under a third of the object's farthest off-center;
    /// and its cover stays at 0.92 or more, so no stretch of it is let go. Fails if the
    /// journey or another view reaches the figure, or the cover is the object's own.
    @Test(arguments: [
        Formation.torusKnot, .mobius, .cymatics, .subFlocks,
    ])
    func aFigureReadWholeIsFramedWhole(_ formation: Formation) {
        var (nearest, farthest, stand, cover) = (Float.infinity, Float(0), Float(0), Float(1))
        for seed in UInt32(1)...6 {
            for calm in [Float(0), 1] {
                var organic = ShapeOrganic(seed: seed)
                organic.draw(for: formation)
                for index in 0..<(60 * 30) {
                    let frame = organic.advance(
                        ShapeOrganic.Moment(dt: 1 / 30, intensity: 1 - calm, calm: calm),
                        formation: formation)
                    guard index >= 10 * 30 else { continue }
                    let radii = Self.distance(frame) / frame.formRadius(sphereRadius: 1)
                    nearest = min(nearest, radii)
                    farthest = max(farthest, radii)
                    let f = frame.f
                    stand = max(stand, simd_length(SIMD3(f.x, f.y, f.z)))
                    cover = min(cover, frame.c.x)
                }
            }
        }
        let whole = ShapeOrganic.View.wholeRadii
        #expect(nearest > whole - 0.01 && farthest < whole + 0.01, "\(nearest) to \(farthest)")
        #expect(stand <= 0.5 / 3 + 1e-4, "stands \(stand) radii off the center")
        #expect(cover >= 0.92 - 1e-4, "cover \(cover)")
    }

    /// The field forms the calm journey is checked on, and the seeds.
    static let journeyForms: [Formation] = [.helix, .galaxy, .sphere, .torus]
    static let journeySeeds = UInt32(1)...8

    /// The camera's radii, each frame at 30 a second, over `seconds` of a showing of
    /// `formation` on calm music drawn from `seed`, after `before` seconds of a torus's
    /// showing on the same music.
    static func journey(
        _ formation: Formation, seed: UInt32, seconds: Float = 300, before: Float = 0
    ) -> [Float] {
        let fps: Float = 30
        var organic = ShapeOrganic(seed: seed)
        let calm = ShapeOrganic.Moment(dt: 1 / fps, calm: 1)
        if before > 0 {
            organic.draw(for: .torus)
            for _ in 0..<Int(before * fps) { _ = organic.advance(calm, formation: .torus) }
        }
        organic.draw(for: formation)
        return (0..<Int(seconds * fps)).map { _ in
            organic.advance(calm, formation: formation).formRadii
        }
    }

    /// A showing on calm music opens outside, where the form and its flow read: from 5 s to
    /// 10 s into it the camera stands at 1.2 of the form's radii or farther, wherever the
    /// last showing left it.
    @Test func aShowingNeverOpensInside() {
        var nearest = Float.infinity
        for formation in Self.journeyForms {
            for seed in Self.journeySeeds {
                let before = 20 + 9 * Float(seed)
                let opening = Self.journey(formation, seed: seed, seconds: 10, before: before)
                nearest = min(nearest, opening[(5 * 30)...].min()!)
            }
        }
        #expect(nearest >= 1.2, "nearest in a showing's opening: \(nearest) radii")
    }

    /// The camera's stretches under `radii`, in seconds, over a journey sampled at 30 fps.
    static func stretches(under radii: Float, _ journey: [Float]) -> [Float] {
        var stretches: [Float] = []
        var run = 0
        for value in journey + [.infinity] {
            if value < radii {
                run += 1
            } else if run > 0 {
                stretches.append(Float(run) / 30)
                run = 0
            }
        }
        return stretches
    }

    /// Inside the form is a place the journey goes to, not where it stays: over 5 minutes of
    /// a calm showing the camera spends under 0.6 of the form's radii, among the strands and
    /// nearer, at most 45% of the time, no stretch of it longer than 28 s.
    @Test func theJourneySpendsLittleOfAShowingInside() {
        var (share, longest): (Float, Float) = (0, 0)
        for formation in Self.journeyForms {
            for seed in Self.journeySeeds {
                let journey = Self.journey(formation, seed: seed)
                let inside = Self.stretches(under: 0.6, journey)
                share = max(share, inside.reduce(0, +) * 30 / Float(journey.count))
                longest = max(longest, inside.max() ?? 0)
            }
        }
        #expect(share <= 0.45, "the most of a showing under 0.6 radii: \(share)")
        #expect(longest <= 28, "the longest stretch under 0.6 radii: \(longest) s")
    }

    /// The camera comes back out: over 5 minutes of a calm showing it stands at 1.2 of the
    /// form's radii or farther at least once in every 80 s.
    @Test func theJourneyComesBackOut() {
        var longest: Float = 0
        for formation in Self.journeyForms {
            for seed in Self.journeySeeds {
                let away = Self.stretches(under: 1.2, Self.journey(formation, seed: seed))
                longest = max(longest, away.max() ?? 0)
            }
        }
        #expect(longest <= 80, "the longest stretch nearer than 1.2 radii: \(longest) s")
    }

    /// On calm music the camera turns about the form's axis with its flow, the flow's way, a
    /// slow 0.03 to 0.15 radians a second, eased in; on music that isn't calm it doesn't turn.
    @Test func theCalmCameraTurnsWithTheFlow() {
        var (slowest, fastest, step): (Float, Float, Float) = (.infinity, 0, 0)
        for formation in Self.journeyForms {
            for seed in Self.journeySeeds {
                var organic = ShapeOrganic(seed: seed)
                organic.draw(for: formation)
                var frame = ShapeOrganic.Frame.legacy
                for _ in 0..<(60 * 60) {
                    let last = frame.turn
                    frame = organic.advance(
                        ShapeOrganic.Moment(dt: 1 / 60, calm: 1), formation: formation)
                    step = max(step, abs(frame.turn - last))
                }
                #expect(frame.turn * frame.d.x > 0, "\(formation) \(seed): \(frame.turn)")
                slowest = min(slowest, abs(frame.turn))
                fastest = max(fastest, abs(frame.turn))
                var loud = ShapeOrganic(seed: seed)
                loud.draw(for: formation)
                for _ in 0..<(30 * 60) {
                    frame = loud.advance(ShapeOrganic.Moment(dt: 1 / 60), formation: formation)
                }
                #expect(frame.turn == 0, "\(formation) \(seed) on loud music: \(frame.turn)")
            }
        }
        #expect(slowest >= 0.03 && fastest <= 0.15, "\(slowest) to \(fastest) rad/s")
        #expect(step < 0.001, "the turn's largest change in a frame: \(step) rad/s")
    }

    /// The turn built up a frame at a time is the same at 10 and 120 frames a second, keeps
    /// the camera's angle to the axis, and moves it round the axis by the angle turned.
    @Test func theTurnIsTheSameAtAnyFrameRate() {
        let axis = simd_normalize(SIMD3<Float>(0.3, 1, -0.2))
        let start = FlockCamera(azimuth: 0.7, elevation: 0.3, distance: 1)
        func turned(fps: Float) -> SIMD3<Float> {
            var turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
            for _ in 0..<Int(10 * fps) {
                turn = CameraFraming.turned(turn, by: 0.05 / fps, about: axis)
            }
            return CameraFraming.neutral.apply(
                to: start, azimuth: 0.7, elevation: 0.3, axis: axis, turn: turn
            ).back
        }
        let slow = turned(fps: 10)
        let fast = turned(fps: 120)
        #expect(simd_length(slow - fast) < 1e-4, "\(slow) against \(fast)")
        #expect(abs(simd_dot(fast, axis) - simd_dot(start.back, axis)) < 1e-4)
        func across(_ back: SIMD3<Float>) -> SIMD3<Float> {
            simd_normalize(back - simd_dot(back, axis) * axis)
        }
        let angle = acos(min(simd_dot(across(fast), across(start.back)), 1))
        #expect(abs(angle - 0.5) < 1e-3, "turned \(angle) rad")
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
        (Formation.helix, Formation.tunnel), (.helix, .sphere), (.columns, .helix),
        (.sphere, .sheets), (.galaxy, .torus),
    ])
    func theCameraEasesThroughAChangeOfLook(_ from: Formation, _ to: Formation) {
        let most = Self.largestSteps(from: from, to: to)
        #expect(most.distance < 0.04 && most.axis < 0.02, "\(from) to \(to): \(most)")
    }

    /// The camera's change in distance in each frame at 60 a second, for 2 s from the frame a
    /// look of `to` takes the place of a look with no field form (cells), as a mingle starts:
    /// the new form's weight in the mix is a thousandth and slow, so it shows nothing yet.
    static func stepsAtAMinglesStart(to: Formation, seed: UInt32) -> [Float] {
        let fps: Float = 60
        var organic = ShapeOrganic(seed: seed)
        // A sphere shown first, so the treatment has run, then cells, which it leaves alone.
        organic.draw(for: .sphere)
        let (shown, left) = (Int(2 * fps), Int(5 * fps))
        var last: Float?
        var steps: [Float] = []
        for index in 0..<Int(7 * fps) {
            let started = index >= left
            if index == left { organic.draw(for: to) }
            let weight = started ? 0.001 * Float(index - left) / fps : 0
            let (from, kind): (Formation, Formation) =
                index < shown ? (.sphere, .sphere) : (.cells, .cells)
            let mix = ShapeMix(strongestOf: [
                .init(kind: from.shapeKind, variant: 0, weight: 1 - weight),
                .init(kind: to.shapeKind, variant: 0, weight: weight),
            ])
            let frame = organic.advance(
                ShapeOrganicTests.moment(index, dt: 1 / fps), formation: started ? to : kind,
                mix: mix)
            let now = Self.distance(frame)
            if let last, started { steps.append(abs(now - last)) }
            last = now
        }
        return steps
    }

    /// A mingle's start moves the camera from rest, not at once: the look's form is not yet in
    /// the picture (its weight a thousandth), so the first frame's change in distance is under
    /// a twentieth of the largest in the next two seconds. At first the treatment's share
    /// rose a frame's worth of a straight ramp, and the camera dived at full speed from the
    /// first frame of the change (peakgabber 2:47, "weird jumpy camera movement").
    @Test(arguments: [Formation.fountain, .helix, .sphere, .torus])
    func theCameraStartsFromRestAsAMingleStarts(_ to: Formation) {
        for seed in UInt32(1)...12 {
            let steps = Self.stepsAtAMinglesStart(to: to, seed: seed)
            let most = steps.max() ?? 0
            #expect(
                steps[0] <= 0.05 * most + 1e-5,
                "\(to) seed \(seed): the first frame moves \(steps[0]) of at most \(most)")
        }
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

    /// The calm camera's journey and a change of view are the same at 10, 15, 30, 60 and 120
    /// frames a second: each second's distance within 0.03 world units of 120's.
    @Test func theCamerasPathIsTheSameAtAnyFrameRate() {
        let reference = Self.path(fps: 120)
        for fps: Float in [10, 15, 30, 60] {
            let path = Self.path(fps: fps)
            let gap = zip(path, reference).map { abs($0 - $1) }.max() ?? .infinity
            #expect(path.count == reference.count && gap < 0.03, "\(fps) fps: \(gap)")
        }
    }

    /// `formation`'s frames over 60 s at `calm` and Hard Views `views`, a frame a second.
    static func frames(
        _ formation: Formation, calm: Float, views: Float
    ) -> [(frame: ShapeOrganic.Frame, whole: Float)] {
        var organic = ShapeOrganic(seed: 5)
        organic.draw(for: formation)
        return (0..<60).map { _ in
            var frame = ShapeOrganic.Frame.legacy
            for _ in 0..<15 {
                let moment = ShapeOrganic.Moment(dt: 1 / 15, calm: calm, hardViews: views)
                frame = organic.advance(moment, formation: formation)
            }
            return (frame, organic.hardView.whole)
        }
    }

    /// Music that isn't calm slows the tunnel's stream and shows the mirror whole for part of a
    /// minute, not all of it; calm music and Hard Views at 0 do neither (ADR 0531).
    @Test func hardMusicHoldsTheTunnelsWallsAndShowsTheMirrorWhole() throws {
        let tunnel = try #require(Self.frames(.tunnel, calm: 0.1, views: 1).last)
        #expect(abs(tunnel.frame.hard.stream - HardFormView.stream) < 0.01)
        let whole = Self.frames(.mirror, calm: 0.1, views: 1).filter { $0.whole > 0.5 }.count
        #expect((20...45).contains(whole), "whole for \(whole) s of 60")
        for (calm, views) in [(Float(0.9), Float(1)), (0.1, 0)] {
            for formation in [Formation.tunnel, .mirror] {
                for (frame, whole) in Self.frames(formation, calm: calm, views: views) {
                    #expect(frame.hard == .none && whole == 0)
                }
            }
        }
    }
}
