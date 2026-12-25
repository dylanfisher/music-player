import Testing
import simd

@testable import Choreography

/// What is out in the empty part of a view (ADR 0578).
struct OpenSpaceTests {
    private static func showing(
        seed: UInt32, changes: Int = 0, energy: Float = 1, calm: Float = 0
    ) -> OpenSpace.Frame {
        var space = OpenSpace()
        for change in 0...changes {
            space.step(changes: change, seed: seed, energy: energy, calm: calm, dt: 100)
        }
        return space.frame
    }

    /// Most showings have something out there, some next to nothing, on calm music as on loud; only a
    /// loud part's hits throw any off.
    @Test func mostShowingsHaveSomething() {
        let shares = (0..<200).map { Self.showing(seed: UInt32($0), changes: 1, calm: 1).share }
        let bare = shares.count { $0 < 0.05 }
        #expect((10...60).contains(bare), "\(bare) of 200 bare")
        #expect(shares.allSatisfy { (0...1).contains($0) })
        #expect(Self.showing(seed: 3, energy: 1, calm: 1).thrown == 0)
        #expect(Self.showing(seed: 3, energy: 0.3).thrown == 0)
        #expect(Self.showing(seed: 3).thrown > 0.15)
        #expect(Self.showing(seed: 3) == Self.showing(seed: 3))
    }

    /// A body in the middle that fills the frame, and a view from inside, leave no room; a small
    /// one and one off to a side do, and the first mass goes to the emptier side.
    @Test func theyGoWhereTheViewIsEmpty() {
        #expect(OpenSpaceView.View(middle: .zero, reach: 1.85).empty == 0)
        #expect(OpenSpaceView.View(middle: .zero, reach: 0.4, eye: 0.9).empty == 0)
        #expect(OpenSpaceView.View(middle: .zero, reach: 0.4).empty > 0.9)
        for seed in UInt32(0)..<20 {
            var place = OpenSpaceView()
            place.step(
                Self.showing(seed: seed), .init(middle: SIMD2(0.8, 0), reach: 0.7), weight: 1,
                dt: 1.0 / 60)
            let first = place.places[0]
            #expect(first.way.x * first.far < 0)
        }
    }

    /// The other side found empty, they go round the body and never through it, slowly.
    @Test func theyFollowTheViewRoundTheBody() {
        let frame = Self.showing(seed: 4)
        var place = OpenSpaceView()
        for _ in 0..<600 {
            place.step(frame, .init(middle: SIMD2(0.8, 0), reach: 0.7), weight: 1, dt: 1.0 / 60)
        }
        for _ in 0..<1200 {
            let last = place.places[0]
            place.step(frame, .init(middle: SIMD2(-0.8, 0), reach: 0.7), weight: 1, dt: 1.0 / 60)
            let now = place.places[0]
            #expect(now.far > 0.7)
            #expect(simd_distance(now.way * now.far, last.way * last.far) * 60 < 1)
        }
        #expect(place.places[0].way.x > 0)
    }
}
