import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A solo piano's note is plainly seen (ADR 0593): where it lands the flock moves more than it does by
/// itself, and the rest of the body doesn't go with it. With Piano Answers at 0 the pass doesn't run.
@Suite(.largeStack, .serialized) struct NoteLeadTests {
    @Test func aSoloNoteMovesItsPlaceAndNotTheBody() throws {
        func run(answered: Bool) throws -> PianoFormWiringTests.Run {
            try PianoFormWiringTests.run(
                .swell, on: .sphere, frames: [18], answered: answered, pinned: false, lead: 1)
        }
        let (on, off) = (try run(answered: true), try run(answered: false))
        #expect(NoteLeadShaders.runs(on.step))
        #expect(!NoteLeadShaders.runs(off.step))
        let look = SIMD3(on.step.noteShape.x, on.step.noteShape.y, on.step.noteShape.z)
        let note = SIMD3(on.step.notes.0.x, on.step.notes.0.y, on.step.notes.0.z)
        let reach = on.step.reach.x
        var (near, itself, far) = ([Float](), [Float](), [Float]())
        for index in on.positions[0].indices {
            let start = off.positions[0][index]
            let offset = start - note
            let aside = simd_length(offset - simd_dot(offset, look) * look) / reach
            let own = off.positions[1][index] - start
            let move = simd_length(on.positions[1][index] - on.positions[0][index] - own)
            if aside < 0.35 {
                near.append(move)
                itself.append(simd_length(own))
            }
            if aside > 0.95 { far.append(move) }
        }
        func mean(_ values: [Float]) -> Float { values.reduce(0, +) / Float(max(values.count, 1)) }
        #expect(near.count > 200)
        #expect(mean(near) > 1.2 * mean(itself), "\(mean(near)) against \(mean(itself)) by itself")
        #expect(mean(far) < 0.3 * mean(near), "\(mean(far)) far from it")
    }

    @Test func theLeverAtZeroRunsNoPass() throws {
        let run = try PianoFormWiringTests.run(nil, on: .sphere, frames: [1], answered: true)
        #expect(!NoteLeadShaders.runs(run.step))
    }
}
