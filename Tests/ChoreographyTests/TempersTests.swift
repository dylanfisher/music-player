import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What feeds the tempers the particles hand on, and what bounds them (ADR 0629).
@Suite struct TempersTests {
    /// A minute of a kick every half second, and every gift in it.
    private static func played(
        seed: UInt32, framesPerSecond: Int, lever: Float = 1
    ) -> (frame: Tempers.Frame, gifts: [Tempers.Gift], most: [Float]) {
        var tempers = Tempers()
        var gifts: [Tempers.Gift] = []
        var most: [Float] = []
        for frame in 0..<(60 * framesPerSecond) {
            let kicks = frame % (framesPerSecond / 2) == 0
            tempers.step(
                seed: seed, changes: frame / (20 * framesPerSecond), section: 0, energy: 0.8,
                calm: 0, hit: kicks ? 0.6 : 0, lever: lever, dt: 1 / Float(framesPerSecond))
            if let gift = tempers.frame.gift { gifts.append(gift) }
            most.append(tempers.frame.most)
        }
        return (tempers.frame, gifts, most)
    }

    @Test func aSeedGivesTheSameTempersAtAnyFrameRate() {
        let slow = Self.played(seed: 5, framesPerSecond: 60)
        let fast = Self.played(seed: 5, framesPerSecond: 120)
        #expect(slow.gifts == fast.gifts && slow.gifts.count > 10)
        #expect(Self.played(seed: 6, framesPerSecond: 60).gifts != slow.gifts)
        for gift in slow.gifts {
            #expect(abs(simd_length(gift.temper) - 1) < 1e-4)
            #expect(Tempers.reaches.contains(gift.reach))
        }
    }

    /// Some tracks let hardly any out and some most of it, and none more than may be.
    @Test func howMuchMayBeOutIsTheTracksOwn() {
        let tracks = (1...24).map { Self.played(seed: $0, framesPerSecond: 60).most }
        #expect(tracks.joined().allSatisfy { $0 >= 0 && $0 <= Tempers.mostShare })
        let means = tracks.map { $0.reduce(0, +) / Float($0.count) }
        #expect(means.min()! < 0.1 && means.max()! > 0.45, "\(means.sorted())")
    }

    @Test func noLeverNoTempers() {
        let off = Self.played(seed: 5, framesPerSecond: 60, lever: 0)
        #expect(off.frame == Tempers.Frame() && off.gifts.isEmpty)
    }
}
