import Testing
import simd

@testable import Choreography

/// Where the camera goes next (ADR 0561).
@Suite struct CameraCourseTests {
    /// Forty places a camera at the front goes on to, one after another.
    private func places(_ seed: UInt32, energy: Float = 0.5) -> [CameraCourse.Place] {
        var course = CameraCourse(seed: seed)
        (course.share, course.energy) = (1, energy)
        var at = CameraCourse.Place(angle: 0, elevation: 0, distance: 1)
        return (0..<40).map { _ in
            at = course.roam(from: at, calm: 0, register: 0, view: 0, over: 8)
            course.went(at)
            return at
        }
    }

    @Test func eachTrackRoamsItsOwnWayAndTheSameSeedTheSame() {
        #expect(places(4) == places(4))
        func mean(_ seed: UInt32, _ value: (CameraCourse.Place) -> Float) -> Float {
            places(seed).map(value).reduce(0, +) / 40
        }
        let heights = (1...12).map { mean($0) { $0.elevation } }
        let distances = (1...12).map { mean($0) { $0.distance } }
        // One track's camera stays low or close, another's high or far.
        #expect(heights.max()! - heights.min()! > 0.25, "\(heights)")
        #expect(distances.max()! - distances.min()! > 0.12, "\(distances)")
    }

    @Test func aPlaceJustSeenWeighsLess() {
        var course = CameraCourse(seed: 4)
        let from = CameraCourse.Place(angle: 0, elevation: 0, distance: 1)
        let to = CameraCourse.Place(angle: 1.5, elevation: 0.2, distance: 0.8)
        let fresh = course.weight(to, from: from)
        course.went(to)
        #expect(course.weight(to, from: from) < 0.3 * fresh)
    }

    @Test func aLoudPartIsSeenNearerThanAQuietOne() {
        func mean(_ energy: Float) -> Float {
            (1...8).flatMap { places($0, energy: energy) }.map(\.distance).reduce(0, +) / 320
        }
        #expect(mean(1) < mean(0) - 0.05)
    }

    @Test func aTurnTooWideForItsTimeIsRareAndAWideOneTakesLonger() {
        var course = CameraCourse(seed: 4)
        course.share = 1
        let from = CameraCourse.Place(angle: 0, elevation: 0, distance: 1)
        let places = [0.4, 2.8].map {
            CameraCourse.Place(angle: $0, elevation: 0, distance: 0.9)
        }
        let wide = (0..<200).filter { _ in course.pick(places, from: from, over: 1.5) == 1 }.count
        #expect(wide < 10)
        #expect(course.unhurried(4, turn: 2.4, climb: 0) > 5)
        course.share = 0
        #expect(course.unhurried(4, turn: 2.4, climb: 0) == 4)
    }

    @Test func aStayIsLikelyOnAGoodViewAndNotForLong() {
        func stays(_ good: Float, _ since: Float) -> Int {
            var course = CameraCourse(seed: 9)
            course.since = since
            return (0..<400).filter { _ in course.stays(good: good) }.count
        }
        #expect(stays(1, 0) > stays(0, 0))
        #expect(stays(1, 90) < 20)
    }
}
