import Testing
import simd

@testable import Choreography

/// Strands that follow a line (ADR 0554).
@Suite struct LineStrandsTests {
    /// The strands' frame after `seconds` of a line that leads whole and swells to 1.
    static func after(_ seconds: Float, lever: Float) -> LineStrands {
        var strands = LineStrands()
        for index in 0..<Int(seconds * 60) {
            strands.step(
                lead: 1, swell: index < 480 ? 0 : 1, height: 0, open: 1, lever: lever, dt: 1 / 60)
        }
        return strands
    }

    /// A swell reaches the first strands before the last, then all of them; at 0 none.
    @Test func eachStrandComesInItsOwnTime() {
        let early = Self.after(8.3, lever: 1).frame.late
        #expect(early.x > 0.2 && early.x > 2 * early.y && early.y > early.z && early.z > early.w)
        #expect(Self.after(14, lever: 1).frame.late.w > 0.4)
        #expect(Self.after(14, lever: 0) == LineStrands())
    }

    /// A look with strands is likelier where a line leads, and as before where none does.
    @Test func aLineLeansTowardStrands() {
        #expect(LineStrands.weight(.columns, leading: 1) > 2)
        #expect(LineStrands.weight(.sphere, leading: 1) == 1)
        #expect(LineStrands.weight(.columns, leading: 0) == 1)
    }
}
