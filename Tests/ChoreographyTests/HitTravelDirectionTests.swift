import Testing
import simd

@testable import Choreography

/// How the kick travels through the body (ADR 0445), as the director directs it.
@Suite struct HitTravelDirectionTests {
    /// The front's speed is Hit Speed's widths of the body a beat times the look's pace, a
    /// faster beat a faster front, and the beat held to its range; Hits Travel 0 or Hit Speed 0
    /// is no travel. Mutation: the speed not divided by the beat fails.
    @Test func theSpeedIsTheBodysWidthsABeat() {
        var travel = HitTravel()
        travel.follow(seed: 3, changes: 1)
        #expect(HitTravel.paces.contains(travel.pace))
        let frame = travel.frame(share: 1, widths: 1.5, beat: 0.5)
        let width = 2 * FlockSpace.sphereRadius
        #expect(abs(frame.speed - 1.5 * travel.pace * width / 0.5) < 1e-5, "\(frame)")
        #expect(abs(travel.frame(share: 1, widths: 1.5, beat: 0.25).speed - 2 * frame.speed) < 1e-4)
        #expect(
            travel.frame(share: 1, widths: 1.5, beat: 0.01).speed
                == travel.frame(
                    share: 1, widths: 1.5, beat: HitTravel.beats.lowerBound
                ).speed)
        #expect(travel.frame(share: 0.4, widths: 1.5, beat: 0.5).share == 0.4)
        #expect(travel.frame(share: 0, widths: 1.5, beat: 0.5) == .none)
        #expect(travel.frame(share: 1, widths: 0, beat: 0.5) == .none)
    }

    /// Each kick draws a new way, a unit mostly in the camera's plane, round every side over
    /// many kicks; the same seed draws the same ways, another seed others; a pace is drawn
    /// only on a change of look. Mutation: a way drawn once per look fails; a lean past
    /// `lean` fails.
    @Test func eachKickEntersFromAWayOfItsOwn() {
        func ways(_ seed: UInt32) -> [SIMD3<Float>] {
            var travel = HitTravel()
            travel.follow(seed: seed, changes: 1)
            return (0..<200).map { _ in travel.drawWay() }
        }
        let drawn = ways(9)
        #expect(drawn == ways(9))
        #expect(drawn != ways(10))
        #expect(Set(drawn.map { "\($0)" }).count == drawn.count)
        for way in drawn {
            #expect(abs(simd_length(way) - 1) < 1e-5)
            #expect(abs(way.z) <= HitTravel.lean / simd_length(SIMD2(way.x, way.y)) * 1.0001)
        }
        let quarters = Set(drawn.map { ($0.x > 0 ? 1 : 0) + ($0.y > 0 ? 2 : 0) })
        #expect(quarters.count == 4)
        var travel = HitTravel()
        travel.follow(seed: 9, changes: 1)
        let pace = travel.pace
        _ = travel.drawWay()
        travel.follow(seed: 9, changes: 1)
        #expect(travel.pace == pace)
        travel.follow(seed: 9, changes: 2)
        #expect(travel.pace != pace)
    }
}
