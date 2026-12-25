import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Strands that walk with a line (ADR 0575).
@Suite struct LineStrandsTests {
    /// The strands after `seconds` of a line that leads by `lead`, a new note every half second.
    static func after(
        _ seconds: Float, lead: Float = 1, lever: Float = 1, notes: Bool = true,
        each: (LineStrands.Frame) -> Void = { _ in }
    ) -> LineStrands {
        var strands = LineStrands()
        for index in 0..<Int(seconds * 60) {
            let key: Float = notes ? 60 + Float(index / 30 % 5) : 60
            strands.step(
                LineStrands.Moment(
                    lead: lead, melody: MelodyReading(key: key, confidence: 0.8), swell: 0,
                    open: 1, slow: 0.5, speed: 1, seed: 7),
                lever: lever, dt: 1 / 60)
            each(strands.frame)
        }
        return strands
    }

    /// The groups glide a few at a time, arrive and stay; with no line, no notes or the lever at
    /// 0 none does.
    @Test func aFewStrandsWalkAtATime() {
        var last = SIMD8<Float>.zero
        let walked = Self.after(30) {
            let going = (0..<8).filter { [steps = $0.steps] in steps[$0] != last[$0] }
            #expect(going.count <= LineStrands.most)
            last = $0.steps
        }
        #expect(walked.frame.steps.min() >= 1 && walked.frame.steps.sum() > 16)
        var stopped = walked
        for _ in 0..<120 {
            stopped.step(
                LineStrands.Moment(
                    lead: 0, melody: .none, swell: 0, open: 1, slow: 0.5, speed: 1, seed: 7),
                lever: 1, dt: 1 / 60)
        }
        #expect(stopped.frame.amount == 0 && stopped.frame.steps.sum() > 16)
        // A new track with no line sends them home.
        for _ in 0..<360 {
            stopped.step(
                LineStrands.Moment(
                    lead: 0, melody: .none, swell: 0, open: 1, slow: 0.5, speed: 1, seed: 8),
                lever: 1, dt: 1 / 60)
        }
        #expect(stopped.frame == LineStrands.Frame())
        #expect(Self.after(30, lead: 0).frame == LineStrands.Frame())
        #expect(Self.after(30, notes: false).frame.steps.sum() <= 1)
        #expect(Self.after(30, lever: 0) == LineStrands())
    }

    /// A look with strands is likelier where a line leads, and as before where none does.
    @Test func aLineLeansTowardStrands() {
        #expect(LineStrands.weight(.columns, leading: 1) > 2)
        #expect(LineStrands.weight(.sphere, leading: 1) == 1)
        #expect(LineStrands.weight(.columns, leading: 0) == 1)
    }
}
