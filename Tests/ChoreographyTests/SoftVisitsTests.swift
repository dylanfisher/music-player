import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// Soft looks as short visits on sharp music (ADR 0426): their cap in bars, the picks' weight
/// and the free flock's aims by the music's sharpness, the visit's end on a bar, and the focal
/// shell whole in a soft look.
@Suite(.largeStack) struct SoftVisitsTests {
    /// Visits that heard `sharpness` for a minute at 120 BPM, a bar 2 s.
    static func heard(_ sharpness: Float) -> SoftVisits {
        var visits = SoftVisits()
        for _ in 0..<600 {
            visits.hear(sharpness: sharpness, barSeconds: 2, resting: false, dt: 0.1)
        }
        return visits
    }

    /// Under the rule's start nothing changes: no cap, the picks' and aims' factors exactly 1.
    /// The sharper the music past it, the fewer the bars, to `bars.whole` at its end.
    /// Mutation: the cap not read from the reach fails.
    @Test func theSharperTheMusicTheShorterTheVisit() throws {
        let calm = Self.heard(0.3)
        #expect(calm.reach == 0)
        #expect(calm.cap == nil)
        #expect(calm.weight(.field) == 1)
        #expect(calm.aimScale == 1)
        let middle = try #require(Self.heard(0.55).cap)
        let sharpest = try #require(Self.heard(0.9).cap)
        #expect(abs(sharpest - SoftVisits.bars.whole * 2) < 0.01, "\(sharpest)")
        #expect(middle > sharpest && middle < SoftVisits.bars.start * 2, "\(middle)")
        let sharp = Self.heard(0.9)
        #expect(abs(sharp.weight(.vortex) - SoftVisits.pickWeight) < 1e-4)
        #expect(sharp.weight(.torusKnot) == 1)
        #expect(abs(sharp.aimScale - SoftVisits.aimShare) < 1e-4)
    }

    /// A free look, and the sheets seen from inside them, count toward the visit; the sheets
    /// seen from outside and a shape don't, and a visit is over half a bar before its cap.
    /// Mutation: the sheets' camera not read fails.
    @Test func aSoftLooksVisitIsOverNearItsCap() {
        var look = Look.start
        look.formation = .sheets
        look.camera = .inside
        #expect(SoftVisits.isSoft(look))
        look.camera = .orbit
        #expect(!SoftVisits.isSoft(look))
        look.formation = .cells
        #expect(SoftVisits.isSoft(look))
        look.formation = .torusKnot
        #expect(!SoftVisits.isSoft(look))
        var band = FreeTime()
        band.visits = Self.heard(0.9)
        for _ in 0..<60 { band.step(dt: 0.1, formation: .field, soft: true) }
        #expect(!band.visits.isOver)
        #expect(!band.isDue(within: 0, calm: 0))
        for _ in 0..<15 { band.step(dt: 0.1, formation: .field, soft: true) }
        #expect(band.visits.isOver)
        #expect(band.isDue(within: 0, calm: 0))
        band.step(dt: 0.1, formation: .sphere, soft: false)
        #expect(!band.visits.isOver)
    }

    /// A visit due on sharp music waits while the music rests and for `restBars` after it, so
    /// the change doesn't hold back the burst of the music's return. Mutation: the rest not
    /// read fails.
    @Test func aVisitWaitsOutARest() {
        var band = FreeTime()
        band.visits = Self.heard(0.9)
        for _ in 0..<100 { band.step(dt: 0.1, formation: .field, soft: true) }
        #expect(band.visits.isOver)
        band.visits.hear(sharpness: 0.9, barSeconds: 2, resting: true, dt: 0.1)
        #expect(!band.visits.isOver)
        for _ in 0..<35 { band.visits.hear(sharpness: 0.9, barSeconds: 2, resting: false, dt: 0.1) }
        #expect(!band.visits.isOver)
        for _ in 0..<10 { band.visits.hear(sharpness: 0.9, barSeconds: 2, resting: false, dt: 0.1) }
        #expect(band.visits.isOver)
    }

    /// On sharp music the free flock's band aims lower, so a short free share is no reason to
    /// bring a free look back, and the picks weigh a free look less. Mutation: the aims not
    /// scaled fails.
    @Test func sharpMusicAimsForLessOfTheFreeLooks() {
        var short = FreeTime()
        short.step(dt: 6, formation: .field)
        short.step(dt: 94, formation: .sphere)
        #expect(short.weight(.sphere) == 0)
        short.visits = Self.heard(0.9)
        #expect(short.weight(.sphere) == 1)
        #expect(abs(short.weight(.field) - SoftVisits.pickWeight) < 1e-4)
    }

    /// A free look's focal shell is whole on sharp music, as a shape's is, and 0.6 of it on
    /// music under the rule. Mutation: the sharp music not read fails.
    @Test func aSoftLookComesIntoFocusAsFullyOnSharpMusic() {
        var look = Look.start
        look.formation = .vortex
        let free = LookShape.of(look)
        #expect(FocalShell.depth(of: free) == 0.6)
        #expect(FocalShell.depth(of: free, sharp: 1) == 1)
        look.formation = .torusKnot
        #expect(FocalShell.depth(of: LookShape.of(look)) == 1)
    }

    /// The director's soft visits over `seconds` of `source` from `seed`: the share of the
    /// shown time in soft looks, the longest visit and the cap, in seconds, and the reach.
    static func run(
        _ seconds: Double, seed: UInt32, base: TuningValues = TuningValues(),
        _ source: (Double) -> LiveFeatures
    ) -> (share: Float, longest: Float, cap: Float?, reach: Float) {
        var director = Director()
        director.startTrack(nil, seed: seed)
        var shaping = AudioShaping()
        let dt = 1.0 / 30
        var (soft, shown, visit, longest): (Float, Float, Float, Float) = (0, 0, 0, 0)
        for index in 0..<Int(seconds / dt) {
            let features = shaping.features(
                live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(dt), base: base)
            if director.takenOver { continue }
            shown += Float(dt)
            visit = SoftVisits.isSoft(director.looks.look) ? visit + Float(dt) : 0
            soft += visit > 0 ? Float(dt) : 0
            longest = max(longest, visit)
        }
        let visits = director.looks.band.visits
        return (soft / shown, longest, visits.cap, visits.reach)
    }

    /// Over three minutes of generated hard music, which reads sharp, no soft visit outlasts
    /// the rule's cap by more than a bar, on 80% of ten seeds, with A cast for each track off
    /// (its default; 8 of 10) and on; on ambient music the rule never holds. Mutations: the bar's
    /// end of a visit not read (`DirectorBeats`) fails; with the cast off, a visit over not ending
    /// a running mingle (`|| looks.band.visits.isOver` in `DirectorBeats`) fails (5), a visit over
    /// not leaving the 9-beat hold (`&& !looks.band.visits.isOver`) fails (5), and a free look
    /// not weighed less while the character is unmeasured (`LookDirector.unmeasured`) fails (7).
    @Test(arguments: [false, true]) func onSharpMusicTheDirectorKeepsSoftLooksBrief(
        cast: Bool
    ) async {
        let base = cast ? TrackCastTests.casting() : TuningValues()
        let seeds = UInt32(1)...10
        let kept = await withTaskGroup(of: Bool.self) { group in
            for seed in seeds {
                group.addTask {
                    let run = Self.run(180, seed: seed, base: base, DirectorTests.hard)
                    guard let cap = run.cap, run.reach > 0.5 else { return false }
                    return run.longest <= cap + cap / SoftVisits.bars.whole
                }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(kept >= 8, "\(kept) of \(seeds.count) seeds kept their visits short")
        let calm = Self.run(120, seed: 3, base: base, DirectorTests.ambient)
        #expect(calm.reach == 0, "\(calm)")
    }

    /// A soft visit that has held half its cap weighs every free look 0 in a pick, so a change
    /// (a cut's, a section's) leaves the soft looks instead of going to another; before that,
    /// and for a look that isn't free, the weights are as they were. Mutation: `isSpent` read
    /// as always false fails.
    @Test func aSpentVisitLeavesTheSoftLooks() {
        var visits = SoftVisits()
        visits.hear(sharpness: 1, barSeconds: 2, resting: false, dt: 60)
        let cap = visits.cap!
        visits.step(dt: cap * 0.4, soft: true, hidden: false)
        #expect(!visits.isSpent)
        #expect(abs(visits.weight(.vortex) - SoftVisits.pickWeight) < 1e-3)
        visits.step(dt: cap * 0.2, soft: true, hidden: false)
        #expect(visits.isSpent)
        #expect(visits.weight(.vortex) == 0 && visits.weight(.torus) == 1)
        visits.step(dt: 1, soft: false, hidden: false)
        #expect(!visits.isSpent)
    }
}
