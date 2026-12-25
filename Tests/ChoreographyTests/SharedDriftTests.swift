import Testing

@testable import Analysis
@testable import Choreography

/// Values that drift together (plan entry 4aa B, ADR 0585): the orchestrator's and the evolving
/// style's. The pinned directions of `PartTraitsTests` and its neighbors hold the director at
/// Shared Drift 0.
@Suite struct SharedDriftTests {
    private static let tunes = ParameterOrchestrator.specs.map(\.tune)

    /// Steps an orchestrator of `seed` over ten minutes of medium music, and gives each
    /// value's place in its own travel, a second a row.
    private static func places(seed: UInt32, lever: Double) -> [[Float]] {
        var orchestrator = ParameterOrchestrator(seed: seed)
        var base = TuningValues()
        base[.sharedDrift] = lever
        var rows: [[Float]] = []
        for index in 0..<6000 {
            let values = orchestrator.step(
                base: base,
                moment: ParameterOrchestrator.Moment(
                    dt: 0.1, driftRate: 1, fade: 1, depth: 1, calm: 0, hardness: 0.5, drive: 0.5,
                    isBreakdown: false, build: 0, sectionKind: nil))
            if index % 10 == 0, index > 300 { rows.append(tunes.map { values[$0] }) }
        }
        for lane in tunes.indices {
            let low = rows.map { $0[lane] }.min()!
            let high = rows.map { $0[lane] }.max()!
            for row in rows.indices {
                rows[row][lane] = high > low ? (rows[row][lane] - low) / (high - low) : 0.5
            }
        }
        return rows
    }

    /// The share of the time half of the shared values or more stand in the outer fifths of
    /// their travel together grows several times over that of values each on its own clock; a
    /// value that keeps out moves as it did.
    @Test func valuesReachTheirEndsTogether() {
        func together(_ rows: [[Float]]) -> Double {
            let shared = Self.tunes.indices.filter { SharedDrift.tunes.contains(Self.tunes[$0]) }
            let hits = rows.count { row in
                2 * shared.count { row[$0] < 0.2 || row[$0] > 0.8 } >= shared.count
            }
            return Double(hits) / Double(rows.count)
        }
        var (alone, shared) = (0.0, 0.0)
        for seed: UInt32 in 1...4 {
            let (off, on) = (Self.places(seed: seed, lever: 0), Self.places(seed: seed, lever: 1))
            alone += together(off) / 4
            shared += together(on) / 4
            for lane in Self.tunes.indices where !SharedDrift.tunes.contains(Self.tunes[lane]) {
                #expect(zip(off, on).allSatisfy { $0[lane] == $1[lane] }, "\(Self.tunes[lane])")
            }
        }
        #expect(shared > 0.15 && shared > 2 * alone, "\(shared) against \(alone)")
    }

    /// At a lever of 0 a value stands where its own clock has it, and wholly calm music takes
    /// no quick value past the middle.
    @Test func zeroIsTheValuesOwnClockAndCalmStaysCalm() {
        for seed: UInt32 in 1...8 {
            var drift = SharedDrift(seed: seed, tunes: Self.tunes)
            for elapsed in stride(from: Float(0), to: 300, by: 10) {
                drift.step(elapsed: elapsed)
                for (index, tune) in Self.tunes.enumerated() {
                    #expect(drift.place(0.3, at: index, lever: 0, calm: 0) == 0.3)
                    if SharedDrift.quick.contains(tune) {
                        #expect(drift.place(0.3, at: index, lever: 1, calm: 1) <= 0.5)
                    }
                }
            }
        }
    }

    /// The style moves four genes or more the same ways for three phrases, only ones that may
    /// drift together; at 0 it has no heading and lays its genome at its plain weight.
    @Test func theStyleKeepsADirection() throws {
        let start = LookGenes.of(TuningValues(), look: .start)
        func run(drift: Double, calm: Double = 0) -> [(genes: LookGenes, heading: StyleHeading?)] {
            var style = EvolvingStyle()
            return (0..<5).map { phrase in
                let music = EvolvingStyle.Music(
                    energy: 0.7, sharpness: 0.5, kind: .main, barSeconds: 2, calm: calm,
                    drift: drift)
                style.phrase(start: start, music: music, seconds: Float(phrase) * 8, seed: 5)
                return (style.to!, style.heading)
            }
        }
        let headed = run(drift: 1)
        let heading = try #require(headed[1].heading)
        #expect(StyleHeading.size.contains(heading.genes.count))
        #expect(heading.genes.isSubset(of: SharedDrift.tunes))
        #expect(headed[2].heading?.ways == heading.ways && headed[3].heading?.ways == heading.ways)
        let moved = heading.ways.count { tune, rate in
            (headed[3].genes[tune] - headed[0].genes[tune]) * rate > 0
        }
        #expect(moved >= StyleHeading.size.lowerBound - 1, "\(moved) of \(heading.ways.count)")
        for tune in SharedDrift.quick where heading.genes.contains(tune) {
            let calm = heading.moved(start, step: 0.1, calm: 1, floor: 0)
            #expect(calm[tune] <= start[tune])
        }

        let alone = run(drift: 0)
        #expect(alone.allSatisfy { $0.heading == nil })
        for (before, after) in zip(alone, alone.dropFirst()) {
            #expect(Tune.styleGenes.count { before.genes[$0] != after.genes[$0] } <= 1)
        }
        #expect(StyleHeading.weight(0.37, drift: 0) == 0.37)
    }
}
