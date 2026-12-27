import Testing

@testable import Analysis
@testable import Choreography

/// How much of the flock a new form has as the music leads it (`FormSpread`, ADR 0639).
@Suite(.largeStack) struct FormSpreadTests {
    private static let dt: Float = 1.0 / 60

    /// The share each step of a spread drawn to take 20 s, begun after 20 s of a part of energy 0.5,
    /// as the music goes on with `energy` and, with `kicks`, a full kick each half second.
    private static func shares(
        lever: Float = 1, kicks: Bool = false, energy: (Float) -> Float
    ) -> [Float] {
        var heard = FormSpread.Heard()
        for _ in 0..<1200 { heard.hear(energy: 0.5, hit: 0, lever: lever, dt: dt) }
        var spread = FormSpread(seconds: 20, ends: false)
        var shares: [Float] = [0]
        while spread.share < 1, shares.count < 10_000 {
            let step = shares.count
            heard.hear(
                energy: energy(Float(step) * dt), hit: kicks && step % 30 == 0 ? 1 : 0,
                lever: lever, dt: dt)
            spread.step(dt: dt, heard: heard)
            shares.append(spread.share)
        }
        return shares
    }

    /// A louder part and kicks each bring the form on, a quieter part holds it up and lets the old form
    /// take places back, and with the music let go of it the change takes the time drawn. Fails if the
    /// share runs on a curve of its own.
    @Test func theMusicLeadsThePace() {
        let even = Self.shares { _ in 0.5 }.count
        let kicked = Self.shares(kicks: true) { _ in 0.5 }.count
        let loud = Self.shares { $0 > 3 ? 0.9 : 0.5 }.count
        #expect(Float(kicked) < 0.75 * Float(even), "\(kicked) of \(even)")
        #expect(Float(loud) < 0.85 * Float(even), "\(loud) of \(even)")
        let quiet = Self.shares { $0 > 8 ? 0.05 : 0.5 }
        #expect(quiet.count > even, "\(quiet.count) of \(even)")
        let at = Int(8.5 / Self.dt)
        #expect(quiet[at + 240] < quiet[at] - 0.03, "\(quiet[at]) to \(quiet[at + 240])")
        let free = Self.shares(lever: 0, kicks: true) { $0 > 8 ? 0.05 : 0.5 }
        #expect(abs(Float(free.count) * Self.dt - 20) < 1, "\(free.count)")
    }

    /// Whatever the music does it ends, within the most it was given, and never jumps.
    @Test func itAlwaysEnds() {
        for seed: UInt32 in 1...40 {
            var random = SeededRandom(seed: seed)
            let levels = (0..<20).map { _ in random.next() }
            for silent in [true, false] {
                let shares = Self.shares(kicks: seed % 2 == 0) {
                    silent ? 0 : levels[Int($0 / 3) % 20]
                }
                #expect(shares.last == 1)
                #expect(Float(shares.count - 1) * Self.dt <= 20 * FormSpread.longest + 0.1)
                let most = zip(shares, shares.dropFirst()).map { abs($0 - $1) }.max()!
                #expect(most < 0.02, "seed \(seed): \(most) in a step")
            }
        }
        // A change that ends sooner, as before a drop, ends it sooner.
        var spread = FormSpread(seconds: 20, ends: false)
        spread.shorten(to: 4)
        for _ in 0..<241 { spread.step(dt: Self.dt, heard: FormSpread.Heard()) }
        #expect(spread.share == 1)
    }

    /// The director's mingles are led by the music at Spreading Form 1 and draw their holds at 0, as
    /// before it; and one cut short goes on from the shape it has.
    @Test func theDirectorLeadsAMingleByIt() throws {
        for lever in [0.0, 1] {
            var held = 0
            for seed: UInt32 in 1...12 {
                var base = LookMingleTests.base()
                (base[.mingleHold], base[.formSpread]) = (1, lever)
                var director = DirectorPhraseTests.director(
                    LookMingleTests.map(calm: 0.8), seed: seed, at: 6)
                director.changeLook(.hand, over: 10, base: base, mingle: true)
                held += director.looks.mingleHold == nil ? 0 : 1
                #expect(director.looks.mingles && (director.looks.spread != nil) == (lever > 0))
                guard lever > 0 else { continue }
                director.looks.step(dt: 3)
                let mingle = try #require(director.looks.mingle)
                #expect(mingle.share > 0 && mingle.share < 1, "\(mingle.share)")
                let before = director.looks.shape
                director.looks.unmingle(over: 0.5)
                #expect(director.looks.shape == before && director.looks.spread == nil)
            }
            #expect((held > 0) == (lever == 0), "\(held) held at \(lever)")
        }
    }
}
