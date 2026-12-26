import TestSupport
import Testing
import simd

@testable import Choreography

/// A calm free form's own growth (`FreeGrowth`, ADR 0614).
@Suite(.largeStack) struct FreeGrowthTests {
    static let dt: Float = 1.0 / 60

    /// The body's growth 20 s into a calm showing of the track `seed`.
    static func body(_ seed: UInt32, calm: Float = 1, free: Float = 1) -> FreeGrowth.Frame {
        var growth = FreeGrowth(seed: seed)
        growth.draw()
        var frame = FreeGrowth.Frame()
        for _ in 0..<1200 { frame = growth.advance(dt: dt, calm: calm, free: free) }
        return frame
    }

    /// Calm free bodies grow, each track's its own, some long and some flat; hard music and a
    /// formation keep the bound.
    @Test func eachCalmFreeBodyIsItsOwn() {
        let bodies = (UInt32(1)...40).map { Self.body($0) }
        #expect(bodies.allSatisfy { $0.share > 0.7 })
        #expect(Set(bodies.map(\.growth.place)).count == 40)
        let runs = bodies.map(\.growth.run)
        #expect(runs.min()! < -1 && runs.max()! > 0.5)
        #expect(Self.body(3) == Self.body(3))
        #expect(Self.body(3, calm: 0).share == 0 && Self.body(3, free: 0).share == 0)
    }

    /// Over showings, a new track and a calm that comes and goes nothing jumps: what the
    /// renderer reads moves no faster than a showing's ease lets it.
    @Test func nothingJumps() {
        var growth = FreeGrowth(seed: 5)
        var last = growth.advance(dt: Self.dt, calm: 1, free: 1)
        for index in 0..<(240 * 60) {
            if index % (25 * 60) == 60 { growth.draw() }
            if index == 100 * 60 { growth.reseed(77) }
            let calm: Float = index % (90 * 60) < 60 * 60 ? 1 : 0
            let frame = growth.advance(dt: Self.dt, calm: calm, free: 1)
            #expect(abs(frame.share - last.share) < 0.006)
            if last.share > 0, frame.share > 0 {
                #expect(simd_distance(frame.growth.place, last.growth.place) < 0.001)
                #expect(simd_distance(frame.growth.way, last.growth.way) < 0.001)
                #expect(abs(frame.growth.run - last.growth.run) < 0.01)
            }
            last = frame
        }
    }

    /// A composition over a free body's growth: the free body's whole at its share 0, its own at
    /// 1, and between them no step from one frame of its ease to the next.
    @Test func aCompositionTakesTheBodyOver() {
        var free = Self.body(2)
        free.share = 0.8
        var place = Ikebana.Placement()
        #expect(place.over(free).growth == free.growth && place.over(free).share == 0.8)
        #expect(place.over(FreeGrowth.Frame()) == place)
        (place.growth.lean, place.growth.length, place.growth.scale) = (0.2, 1.4, 1.9)
        place.growth.place = free.growth.place
        var last = place.over(free)
        for index in 1...400 {
            place.share = Float(index) / 400
            let over = place.over(free)
            #expect(
                abs(over.share * over.growth.share - last.share * last.growth.share) < 0.01)
            #expect(abs(over.growth.length - last.growth.length) < 0.01)
            last = over
        }
        #expect(abs(last.growth.length - 1.4) < 1e-4 && last.share == 1)
    }

    /// Through the director on calm music: the body grows, and Bound Outline at 0 keeps the
    /// bound.
    @Test func boundOutlineAtZeroKeepsTheBound() {
        func most(_ lever: Double) -> Float {
            var base = TuningValues()
            base[.boundOutline] = lever
            base[.formation] = Double(Formation.allCases.firstIndex(of: .field)!)
            return DirectorTests.run(
                seconds: 90, base: base, director: Director(seed: 3),
                source: DirectorTests.ambient
            ).map(\.direction.body.free.share).max()!
        }
        #expect(most(1) > 0.5 && most(0) == 0)
    }
}
