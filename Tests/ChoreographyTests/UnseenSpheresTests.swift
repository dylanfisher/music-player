import Testing
import simd

@testable import Choreography

/// Unseen spheres (ADR 0544): the same seed draws the same set, sets differ, and a set comes in,
/// gives way to the next and is gone at the lever's 0.
@Suite struct UnseenSpheresTests {
    static let dt: Float = 1 / 60

    static func run(_ spheres: inout UnseenSpheres, _ seconds: Float) {
        for _ in 0..<Int(seconds / dt) { spheres.step(hides: .director, lever: 1, dt: dt) }
    }

    @Test func aSeedDrawsItsOwnSets() {
        var counts: Set<Int> = []
        for count in UInt32(1)...60 {
            let draw = UnseenSpheres.drawn(seed: 7, count: count)
            #expect(draw == UnseenSpheres.drawn(seed: 7, count: count))
            #expect(draw != UnseenSpheres.drawn(seed: 8, count: count))
            #expect((1...UnseenSpheres.most).contains(draw.spheres.count))
            #expect(draw.spheres.allSatisfy { $0.sphere.radius >= UnseenSpheres.least })
            counts.insert(draw.spheres.count)
        }
        #expect(counts.count > 5)
    }

    @Test func aSetComesInAndGivesWayToTheNext() {
        var spheres = UnseenSpheres()
        Self.run(&spheres, 1)
        #expect(spheres.frame == .init())
        spheres.roll(seed: 7)
        Self.run(&spheres, 15)
        let first = spheres.frame.spheres
        #expect(first.count == UnseenSpheres.drawn(seed: 7, count: 1).spheres.count)
        #expect(spheres.frame.amount == 1)
        var last = first
        spheres.roll(seed: 7)
        for _ in 0..<900 {
            spheres.step(hides: .director, lever: 1, dt: Self.dt)
            #expect(spheres.frame.spheres.count <= UnseenSpheres.most)
            // None jumps in place or size.
            for sphere in spheres.frame.spheres {
                guard let was = last.first(where: { $0.id == sphere.id }) else { continue }
                #expect(simd_distance(was.place, sphere.place) < 0.02)
                #expect(abs(was.radius - sphere.radius) < 0.02)
            }
            last = spheres.frame.spheres
        }
        #expect(last.count == UnseenSpheres.drawn(seed: 7, count: 2).spheres.count)
        #expect(Set(last.map(\.id)).isDisjoint(with: first.map(\.id)))
        spheres.step(hides: .director, lever: 0, dt: Self.dt)
        #expect(spheres.frame == .init())
    }
}
