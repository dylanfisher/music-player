import Testing

@testable import Choreography

/// The camera's patterns as data (99v2c, ADR 0319).
@Suite struct CameraPatternTests {
    /// The table draws each row by its odds, and the two old patterns keep their old split of
    /// the draws below 0.85. Mutation: the jump-and-ease row left out of the table fails.
    @Test func theTableDrawsEachRowByItsOdds() {
        var counts: [CameraCuts.Pattern: Int] = [:]
        for index in 0..<1000 { counts[CameraPattern.drawn(Float(index) / 1000), default: 0] += 1 }
        for row in CameraPattern.table {
            #expect(abs(Float(counts[row.pattern] ?? 0) / 1000 - row.odds) < 0.002, "\(row)")
        }
        #expect(CameraPattern.drawn(0.549) == .nudgeAndFlip)
        #expect(CameraPattern.drawn(0.551) == .everyFourBeats)
    }

    /// Jump and ease, with a shape's views and without: over a sequence's first four bars the
    /// camera jumps on each bar's first beat and nowhere else, and from each bar's third beat
    /// an eased move lasts the two beats to the next bar's first. Mutations: the row's ease made a
    /// rest fails the eases; the ease's length a beat fails the arrival.
    @Test func aJumpAndEaseJumpsOnTheBarAndArrivesOnTheNext() throws {
        let perBeat = CameraTierTests.framesPerBeat
        for formation in [Formation.torus, .director] {
            var found = false
            for seed in UInt32(1)..<200 where !found {
                var cuts = CameraCuts(seed: seed)
                var start: Int?
                var (jumps, eases, lengths) = ([Int](), [Int](), [Float]())
                for index in 0..<(48 * perBeat) {
                    let moment = CameraTierTests.moment(
                        index, hardness: 0.9, calm: 0.1, sectionBeats: 16, formation: formation)
                    let tweening = cuts.isTweening
                    let frame = cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1)
                    if start == nil, let sequence = cuts.activeSequence {
                        guard sequence.pattern == .jumpEase else { break }
                        start = index
                    }
                    guard let first = start, index < first + 16 * perBeat else { continue }
                    let at = index - first
                    if frame.cut { jumps.append(at) }
                    if !tweening, cuts.isTweening {
                        eases.append(at)
                        lengths.append(try #require(cuts.tween).duration)
                    }
                }
                guard start != nil else { continue }
                found = true
                let bars = (0..<4).map { $0 * 4 * perBeat }
                #expect(jumps == bars, "\(formation): jumps at \(jumps)")
                #expect(eases == bars.map { $0 + 2 * perBeat }, "\(formation): eases at \(eases)")
                // Each ease, started on its beat, lasts the two beats to the next bar's jump.
                let bar = 2 * Float(perBeat) * CameraTierTests.dt
                #expect(
                    lengths.allSatisfy { abs($0 - bar) < 1e-3 }, "\(formation): \(lengths) s")
            }
            #expect(found, "no seed drew the row for \(formation)")
        }
    }
}
