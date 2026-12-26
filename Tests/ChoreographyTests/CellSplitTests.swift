import Testing
import simd

@testable import Choreography

/// When a body divides and how it eases (ADR 0509): the chance leans to soft, repeating parts
/// and long mingles, only a look with a body splits, and every cut, the forces and the
/// swimmers handed over move a little a step.
@Suite(.largeStack) struct CellSplitTests {
    static let dt: Float = 1.0 / 60

    static func moment(
        _ seed: UInt32, changes: Int = 1, body: Float = 1, suit: Float = 1, pace: Float = 0.5,
        lever: Float = 1
    ) -> CellSplit.Moment {
        CellSplit.Moment(
            changes: changes, seed: seed, body: body, free: 1, suit: suit, pace: pace, beat: 0.5,
            axis: SIMD3(0, 0, 1), lever: lever)
    }

    @Test func soundsThatSuitItSplitMoreAndOnlyABodySplits() {
        func share(_ made: (UInt32) -> CellSplit.Moment) -> Float {
            Float((0..<2000).filter { CellSplit.drawn(made(UInt32($0))) != nil }.count) / 2000
        }
        let soft = CellSplit.suit(partHardness: 0.1, sectionSeconds: 90, mingleSeconds: 60)
        let hard = CellSplit.suit(partHardness: 0.9, sectionSeconds: 15, mingleSeconds: 0)
        #expect(share { Self.moment($0, suit: soft) } > share { Self.moment($0, suit: hard) } + 0.3)
        #expect(share { Self.moment($0, suit: hard) } > 0.1)
        #expect(share { Self.moment($0, body: 0) } == 0)
        #expect(share { Self.moment($0, lever: 0) } == 0)
    }

    /// Every split takes 8 to 32 bars, longer in bars on faster music, in two to four cuts, the
    /// first off the middle, and no two of them alike.
    @Test func splitsAreLongUnevenAndUnlike() throws {
        var firsts: Set<Float> = []
        var counts: Set<Int> = []
        var bars: [Float: Float] = [:]
        for pace: Float in [0, 1] {
            for seed in UInt32(0)..<200 {
                let made = try #require(
                    CellSplit.drawn(Self.moment(seed, pace: pace), always: true))
                let long = made.seconds / 2
                #expect((8...32).contains(long), "\(long)")
                bars[pace, default: 0] += long / 200
                #expect((2...CellSplit.mostCuts).contains(made.cuts.count))
                #expect(CellSplit.offsets.contains(made.cuts[0].offset))
                #expect(made.cuts.allSatisfy { abs(simd_length($0.way) - 1) < 1e-4 })
                #expect(made.cuts.dropFirst().allSatisfy { $0.parent >= 0 && $0.side != 0 })
                counts.insert(made.cuts.count)
                firsts.insert(made.cuts[0].offset)
            }
        }
        #expect(counts.count == 3 && firsts.count > 190)
        #expect(bars[1]! > 1.8 * bars[0]!)
    }

    /// Over whole splits, one of which loses its body midway to a change of look, nothing steps:
    /// the forces, each cut and the swimmers' share move at most their own pace a step, and all
    /// are back at 0 at the end. The share handed over reaches the swimmers through the swimmer
    /// showing.
    @Test func everythingEases() {
        for seed in UInt32(1)...12 {
            var split = CellSplit()
            split.always = true
            var last = split.frame
            var (most, open, handed) = (Float(0), Float(0), Float(0))
            for step in 0..<(200 * 60) {
                let seconds = Float(step) * Self.dt
                let leaves = seed % 3 == 0 && seconds > 25
                split.step(
                    Self.moment(
                        seed, changes: seconds > 150 || leaves ? 2 : 1,
                        body: seconds > 150 || leaves ? 0 : 1), dt: Self.dt)
                let now = split.frame
                #expect(
                    abs(now.amount - last.amount) <= CellSplit.easePace * Self.dt * 1.01)
                #expect(
                    abs(now.released - last.released) <= CellSplit.releasePace * Self.dt * 1.01)
                // A cut may only drop at once with no force left behind it.
                if now.cuts.count == last.cuts.count {
                    for (a, b) in zip(now.cuts, last.cuts) where now.seed == last.seed {
                        #expect(abs(a.open - b.open) < 0.01)
                    }
                } else if now.cuts.isEmpty {
                    #expect(last.amount < 0.01 || last.cuts.allSatisfy { $0.open < 0.01 })
                }
                most = max(most, now.amount)
                open = max(open, now.cuts.map(\.open).max() ?? 0)
                handed = max(handed, now.released)
                last = now
            }
            #expect(most > 0.9 && open > 0.4, "seed \(seed): \(most), \(open)")
            if seed % 3 != 0 { #expect(handed > 0.15, "\(seed): \(handed)") }
            #expect(last == CellSplit.Frame())
        }
        var (swimmers, body) = (Swimmers.Frame.none, FormBody.Frame.neutral)
        swimmers.share = 0.2
        SwimmerShowing().apply(to: &swimmers, &body, released: 0.5)
        #expect(abs(swimmers.share - 0.6) < 1e-6)
    }

    /// A drop's cut is half open within a fifth of a second, lies across the picture and off the
    /// middle, another way for each draw, and ends with nothing left of it.
    @Test func aDropsCutLandsOnTheHit() throws {
        var ways: Set<Float> = []
        for seed in UInt32(0)..<40 {
            var split = CellSplit()
            var random = SeededRandom(seed: seed)
            split.cut(random: &random, size: 1)
            let first = try #require(split.frame.cuts.first)
            #expect(CellSplit.struckOffsets.contains(first.offset))
            #expect(abs(first.way.z) <= CellSplit.struckLean)
            ways.insert(first.way.x)
            let still = Self.moment(3, body: 0)
            for _ in 0..<12 { split.step(still, dt: Self.dt) }
            #expect(split.frame.amount == 1)
            #expect(split.frame.cuts[0].open > 0.5, "\(seed): \(split.frame.cuts[0].open)")
            #expect(split.frame.strike > CellSplit.strikes.holds)
            for _ in 0..<(8 * 60) { split.step(still, dt: Self.dt) }
            #expect(split.frame == CellSplit.Frame())
        }
        #expect(ways.count == 40)
    }

    /// The mass's middle is the dense body's, wherever the frame's middle and the dust are.
    @Test func theMassIsTheDenseBodys() throws {
        var cells = [Float](repeating: 1, count: 32 * 18)
        for row in 10..<14 { for column in 22..<26 { cells[row * 32 + column] = 200 } }
        let view = CameraKnot.View(
            projection: matrix_identity_float4x4, right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0))
        let mass = try #require(CameraKnot.mass(cells, across: 32, view: view))
        #expect(simd_length(mass - SIMD3(0.5, 1.0 / 3, 0)) < 0.02, "\(mass)")
        #expect(CameraKnot.mass(cells.map { _ in 0 }, across: 32, view: view) == nil)
    }
}
