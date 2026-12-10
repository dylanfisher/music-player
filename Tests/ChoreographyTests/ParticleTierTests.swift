import Testing

@testable import Choreography

/// The default count for each Apple chip's GPU (ADR 0251), by Metal's GPU family generation
/// (7 the M1's, 8 the M2's, 9 the M3's and M4's, 10 the M5's) and its cores.
@Suite struct ParticleTierTests {
    @Test(
        arguments: [
            (7, 8, 500_000),  // M1
            (7, 14, 500_000),  // M1 Pro
            (7, 16, 1_000_000),  // M1 Pro
            (7, 24, 1_000_000),  // M1 Max
            (7, 32, 2_000_000),  // M1 Max
            (7, 48, 3_000_000),  // M1 Ultra
            (7, 64, 4_000_000),  // M1 Ultra
            (8, 8, 500_000),  // M2
            (8, 10, 500_000),  // M2
            (8, 16, 1_000_000),  // M2 Pro
            (8, 19, 1_000_000),  // M2 Pro
            (8, 30, 2_000_000),  // M2 Max
            (8, 38, 2_000_000),  // M2 Max
            (8, 60, 4_000_000),  // M2 Ultra
            (8, 76, 4_000_000),  // M2 Ultra
            (9, 8, 500_000),  // M3
            (9, 10, 500_000),  // M3 and M4
            (9, 14, 1_000_000),  // M3 Pro, M4 Pro
            (9, 18, 1_000_000),  // M3 Pro
            (9, 20, 1_000_000),  // M4 Pro
            (9, 30, 2_000_000),  // M3 Max
            (9, 32, 3_000_000),  // M4 Max
            (9, 40, 3_000_000),  // M3 Max, M4 Max
            (9, 60, 4_000_000),  // M3 Ultra
            (9, 80, 4_000_000),  // M3 Ultra
            (10, 10, 1_000_000),  // M5
            (10, 16, 2_000_000),  // M5 Pro
            (10, 20, 2_000_000),  // M5 Pro
            (10, 32, 4_000_000),  // M5 Max
            (10, 40, 4_000_000),  // M5 Max
            (10, 80, 4_000_000),  // M5 Ultra
            (11, 40, 4_000_000),  // a generation newer than any known
        ] as [(Int, Int, Int)])
    func theTierForEachChip(generation: Int, cores: Int, count: Int) {
        #expect(ParticleTier.count(generation: generation, cores: cores) == count)
    }

    /// An Intel GPU keeps the small count whatever it is.
    @Test func anIntelGPUKeepsTheOtherCount() {
        #expect(ParticleTier.count(generation: nil, cores: nil) == ParticleTier.otherGPU)
        #expect(ParticleTier.count(generation: nil, cores: 64) == ParticleTier.otherGPU)
    }

    /// An Apple GPU that doesn't say its cores is taken for the smallest, a base M1's: too
    /// many particles drags every frame and a pick of more in the panel is one click, so an
    /// unreadable Max gets the least that is safe, 1M on an M5.
    @Test func anUnreadableCoreCountIsTheSmallest() {
        #expect(ParticleTier.unknownCores == 8)
        #expect(ParticleTier.count(generation: 7, cores: nil) == 500_000)
        #expect(ParticleTier.count(generation: 10, cores: nil) == 1_000_000)
    }
}
