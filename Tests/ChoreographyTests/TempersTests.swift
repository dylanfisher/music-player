import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What feeds the tempers the particles hand on, and what bounds them (ADR 0629).
@Suite struct TempersTests {
    /// A minute of a kick every half second, and every gift in it.
    private static func played(
        seed: UInt32, framesPerSecond: Int, lever: Float = 1, calm: Float = 0,
        energy: Float = 0.8, hardness: Float = 0.6
    ) -> (frame: Tempers.Frame, gifts: [Tempers.Gift], most: [Float]) {
        var tempers = Tempers()
        var gifts: [Tempers.Gift] = []
        var most: [Float] = []
        for frame in 0..<(60 * framesPerSecond) {
            let kicks = frame % (framesPerSecond / 2) == 0
            tempers.step(
                seed: seed, changes: frame / (20 * framesPerSecond), section: 0, energy: energy,
                calm: calm, hardness: hardness, hit: kicks ? 0.6 : 0, lever: lever,
                dt: 1 / Float(framesPerSecond))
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

    /// Fails if calm music, whose forms are few and soft, lets as much of them go as loud music does.
    @Test func calmMusicKeepsMoreOfItsBody() {
        for seed: UInt32 in 1...8 {
            let loud = Self.played(seed: seed, framesPerSecond: 60).most.max()!
            let calm = Self.played(seed: seed, framesPerSecond: 60, calm: 1).most.max()!
            #expect(calm <= 0.36 * loud, "\(calm) of \(loud)")
        }
    }

    /// Fails if music that is quiet and not hard, but reads as only a little calm, as a harpsichord
    /// sonata does, lets more than a fifth of its body go, or a quiet part as much as a loud one.
    @Test func quietMusicKeepsMostOfItsBody() {
        for seed: UInt32 in 1...8 {
            func most(_ energy: Float, _ hardness: Float) -> Float {
                Self.played(
                    seed: seed, framesPerSecond: 60, calm: 0.19, energy: energy, hardness: hardness
                ).most.max()!
            }
            #expect(most(0.22, 0.06) < 0.2)
            #expect(most(0.22, 0.9) <= most(0.9, 0.9))
        }
    }

    @Test func noLeverNoTempers() {
        let off = Self.played(seed: 5, framesPerSecond: 60, lever: 0)
        #expect(off.frame == Tempers.Frame() && off.gifts.isEmpty)
    }
}
