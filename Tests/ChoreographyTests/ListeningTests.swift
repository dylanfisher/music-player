import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What the particles are given to hear of the music's parts (ADR 0640).
@Suite(.largeStack) struct ListeningTests {
    private static let dt: Float = 1 / 60

    /// A bass that plays under a line has a small area, one that leads has most of the body, and a part
    /// that rests loses its own. Fails if a claim asks for no more of the body.
    @Test func aPartThatLeadsHasMostOfTheBody() throws {
        func shares(bass: Float, line: Float, leads: PartClaims.Part) throws -> SIMD4<Float> {
            var claims = [Float](repeating: 0, count: PartClaims.Part.allCases.count)
            (claims[PartClaims.Part.bass.rawValue], claims[PartClaims.Part.line.rawValue]) =
                (bass, line)
            return try #require(
                Listening.shares(claims, strengths: claims) { $0 == leads ? 1 : 0 })
        }
        let under = try shares(bass: 0.3, line: 0.7, leads: .line)
        let leading = try shares(bass: 0.7, line: 0.3, leads: .bass)
        #expect(under.x < 0.25 && under.x > 0.05, "\(under)")
        #expect(leading.x > 0.6, "\(leading)")
        #expect(try shares(bass: 0, line: 0.7, leads: .line).x == 0)
        #expect(
            Listening.shares([0, 0, 0, 0, 0, 0], strengths: [0, 0, 0, 0, 0, 0]) { _ in 0 } == nil)
    }

    /// Hard music's hits push, each is over soon after, and at Listening Areas 0 there is nothing.
    @Test func theHitsPushAndAreOver() {
        func direct(_ lever: Double) -> [Listening.Frame] {
            var director = Director()
            director.startTrack(nil, seed: 3)
            var base = TuningValues()
            base[.listeningAreas] = lever
            return (0..<(20 * 60)).map { frame in
                let seconds = Double(frame) / 60
                return director.step(
                    features: BassNotesTests.music(seconds), occupancy: nil, dt: Self.dt,
                    base: base
                ).listening
            }
        }
        let on = direct(1)
        #expect(on.contains { $0.pushes.contains { $0.part == .drums } })
        #expect(on.contains { $0.pushes.contains { $0.part == .bass } })
        #expect(on.allSatisfy { $0.pushes.count <= Listening.most && $0.weight == 1 })
        #expect(on.allSatisfy { abs($0.shares.sum() - 1) < 0.01 })
        #expect(direct(0).allSatisfy { $0 == Listening.Frame() })
        var alone = Listening()
        alone.step(
            shares: nil, landing: [Listening.Push(.bass, at: .zero, size: 1)], bassSounds: true,
            calm: 0, lever: 1, dt: Self.dt)
        #expect(alone.frame.pushes.count == 1)
        for _ in 0..<(4 * 60) {
            alone.step(
                shares: nil, landing: [], bassSounds: true, calm: 0, lever: 1, dt: Self.dt)
        }
        #expect(alone.frame.pushes.isEmpty)
    }
}
