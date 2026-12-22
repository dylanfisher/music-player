import Testing

@testable import Choreography

/// The flash that travels (ADR 0460), as the director directs it.
@Suite struct FlashTravelTests {
    /// Hard music lets the whole lever through, medium most of it, calm none; a kick starts a
    /// flash and a snare a smaller one at its sweep; the lever at 0 gives no frame. Mutation:
    /// the calm's fade left out fails.
    @Test func theFlashIsStrongOnHardMusicAndOffOnCalm() {
        let hard = FlashTravel.share(calm: 0, hardness: 0.9)
        let medium = FlashTravel.share(calm: 0.2, hardness: 0.5)
        let calm = FlashTravel.share(calm: 0.95, hardness: 0.1)
        #expect(
            abs(hard - 1) < 1e-6 && medium > 0.5 && medium < hard && calm == 0, "\(hard) \(medium)")
        var flash = FlashTravel()
        flash.follow(seed: 7)
        let kicked = flash.step(
            lever: 1, calm: 0, hardness: 0.9, kicked: true, snared: true, hit: 1, dt: 1.0 / 60)
        #expect(kicked.level > 0.75 && kicked.size == 1 && !kicked.fromSnare, "\(kicked)")
        let snared = flash.step(
            lever: 1, calm: 0, hardness: 0.9, kicked: false, snared: true, hit: 1, dt: 1.0 / 60)
        #expect(snared.size == FlashTravel.snareSize && snared.fromSnare)
        let quiet = flash.step(
            lever: 1, calm: 1, hardness: 0.9, kicked: true, snared: false, hit: 1, dt: 1.0 / 60)
        #expect(quiet == .none)
        let off = flash.step(
            lever: 0, calm: 0, hardness: 0.9, kicked: true, snared: false, hit: 1, dt: 1.0 / 60)
        #expect(off == .none)
    }

    /// A struck note starts a chain, and one struck within `noteGap` of it, as in a fast run,
    /// starts none; a new track's first count is no strike. Mutation: without the gap the
    /// second note starts one too.
    @Test func aNoteStartsAChainAndAFastRunStartsNoMore() {
        var flash = FlashTravel()
        flash.follow(seed: 7)
        let dt: Float = 0.05
        var starts: [Bool] = []
        for count in [3, 4, 5, 5, 6, 6] { starts.append(flash.strike(count, dt: dt)) }
        #expect(starts == [false, true, false, false, true, false])
        flash.follow(seed: 8)
        let first = flash.strike(9, dt: dt)
        #expect(!first)
    }
}
