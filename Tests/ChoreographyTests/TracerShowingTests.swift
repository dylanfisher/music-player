import Foundation
import Testing

@testable import Choreography

/// Tracers as the look (ADR 0500): some showings, by the track's seed and likelier on faster
/// music, draw a sparse share of long tracers in a color of their own over a dimmed body;
/// each eases in and out with the look; Tracer Showings 0 changes nothing.
@Suite(.largeStack) struct TracerShowingTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// The drawn showings over 20 changes of look on each of 40 tracks at `pace`.
    static func draws(pace: Float) -> [TracerShowing.Drawn] {
        var draws: [TracerShowing.Drawn] = []
        for seed in UInt32(1)...40 {
            var showing = TracerShowing()
            for change in 1...20 {
                showing.step(
                    changes: change, seed: seed, pace: pace, lever: 1, beat: Self.beat, dt: 0)
                // Long enough for the one before to fall back and this one to start.
                for _ in 0..<Int(4 / Self.dt) {
                    showing.step(
                        changes: change, seed: seed, pace: pace, lever: 1, beat: Self.beat,
                        dt: Self.dt)
                }
                if showing.active.drawn { draws.append(showing.active) }
            }
        }
        return draws
    }

    /// Faster music draws more showings than calm music, each near its chance: 10 to 25% of
    /// looks.
    @Test func showingsAreLikelierOnFastMusicThanCalm() {
        let (calm, fast) = (Self.draws(pace: 0.1).count, Self.draws(pace: 0.9).count)
        #expect(abs(Float(calm) / 800 - TracerShowing.chances.lowerBound) < 0.04, "\(calm)")
        #expect(abs(Float(fast) / 800 - TracerShowing.chances.upperBound) < 0.05, "\(fast)")
        #expect(fast > calm + 60, "\(calm) against \(fast)")
    }

    /// The draws cover their ranges: the share from a few lines to a moderate share, never
    /// the whole flock; the lengthening; the body's dim; and each color, a hue, white and the
    /// palette's, with monochrome in about half.
    @Test func aShowingDrawsCountLengthAndColorOverTheirRanges() {
        let draws = Self.draws(pace: 0.9)
        let shares = draws.map(\.share)
        #expect(shares.allSatisfy { TracerShowing.shares.contains($0) })
        #expect(shares.min()! < 0.002 && shares.max()! > 0.015, "\(shares)")
        let longers = draws.map(\.longer)
        #expect(longers.allSatisfy { TracerShowing.longers.contains($0) })
        #expect(longers.max()! - longers.min()! > 1)
        #expect(draws.allSatisfy { TracerShowing.dims.contains($0.dim) })
        let hues = draws.filter { $0.tint == 1 && $0.hue >= 0 }
        let whites = draws.filter { $0.tint == 1 && $0.hue < 0 }
        let palettes = draws.filter { $0.tint == 0 }
        #expect(hues.count > 20 && whites.count > 10 && palettes.count > 10)
        #expect(hues.allSatisfy { $0.hue < 1 } && Set(hues.map { Int($0.hue * 4) }).count == 4)
        let mono = Float(draws.filter(\.mono).count) / Float(draws.count)
        #expect(abs(mono - TracerShowing.monoChance) < 0.15, "\(mono)")
    }

    /// A whole showing, eased in: the tracers' share is the drawn one, the body's light down
    /// by the dim, the tracers' line lifted by as much, longer, and tinted as drawn.
    @Test func aShowingTakesTheTracersAndTheBodyToItsDraw() throws {
        var showing = TracerShowing()
        var change = 0
        while !showing.active.drawn {
            change += 1
            try #require(change < 100)
            for _ in 0..<Int(4 / Self.dt) {
                showing.step(
                    changes: change, seed: 3, pace: 1, lever: 1, beat: Self.beat, dt: Self.dt)
            }
        }
        #expect(showing.share == 1)
        var direction = Direction(base: TuningValues())
        direction.tracers = 0.007
        direction.light = 2
        showing.apply(to: &direction)
        let drawn = showing.active
        #expect(direction.tracers == drawn.share)
        #expect(abs(direction.light - 2 * (1 - drawn.dim)) < 1e-6)
        let frame = direction.tracerShowing
        #expect(frame.share == 1 && frame.longer == drawn.longer)
        let each = TracerShowing.lineLight(at: drawn.share)
        #expect(abs(frame.light * (1 - drawn.dim) - each) < 1e-4 * each)
        // The fewest lines are the brightest; many are as bright as ever.
        #expect(TracerShowing.lineLight(at: 0.0005) == TracerShowing.brightest)
        #expect(TracerShowing.lineLight(at: 0.03) == 1)
        #expect(frame.tint == drawn.tint && frame.hue == drawn.hue)
        #expect(direction.value(of: .tracerShowings) == 1)
        // The tracers off, or every particle one as before ADR 0434, are left alone.
        for share: Float in [0, 1] {
            var left = Direction(base: TuningValues())
            left.tracers = share
            showing.apply(to: &left)
            var unchanged = Direction(base: TuningValues())
            unchanged.tracers = share
            #expect(left == unchanged)
        }
    }

    /// Nothing jumps: over 120 changes of look on three tracks, a track change among them,
    /// from the first frame, the share moves no faster than the ease's smoothstep allows, and
    /// a drawn value changes only while the showing is out.
    @Test func showingsEaseInAndOutAndNothingJumps() {
        var showing = TracerShowing()
        var (last, steepest, most): (Float, Float, Float) = (0, 0, 0)
        var lastDrawn = showing.active
        var changedWhileIn = 0
        for index in 0..<Int(720 / Self.dt) {
            let seconds = Float(index) * Self.dt
            showing.step(
                changes: Int(seconds / 6), seed: UInt32(1 + Int(seconds / 240)), pace: 1,
                lever: 1, beat: Self.beat, dt: Self.dt)
            steepest = max(steepest, abs(showing.share - last))
            // A draw is taken only from nothing shown: it starts to grow in on the frame it's
            // taken, or is taken on the frame the last fell back to nothing.
            if showing.active != lastDrawn && last > 0 && showing.share > 0 { changedWhileIn += 1 }
            (last, most, lastDrawn) = (showing.share, max(most, showing.share), showing.active)
        }
        #expect(most == 1, "no tracer showing came in")
        #expect(steepest <= 1.5 * Self.dt / TracerShowing.leastSeconds + 1e-5, "\(steepest)")
        #expect(changedWhileIn == 0)
    }

    /// At Tracer Showings 0 no showing is drawn and a direction is left as it was.
    @Test func atZeroNothingChanges() {
        var showing = TracerShowing()
        for index in 0..<Int(120 / Self.dt) {
            showing.step(
                changes: index / 360, seed: 3, pace: 1, lever: 0, beat: Self.beat, dt: Self.dt)
            #expect(showing.share == 0)
        }
        var direction = Direction(base: TuningValues())
        direction.tracers = 0.007
        let before = direction
        showing.apply(to: &direction)
        #expect(direction == before)
    }

    /// Through the director on the test pattern: on one of the first eight tracks' seeds a
    /// showing in five minutes makes the tracers the look, their share then within the draw's
    /// range; at Tracer Showings 0 none does, and the frames match the lever's 1 until the
    /// first showing starts.
    @Test func theDirectorDrawsTracerShowings() throws {
        func run(_ lever: Double, seed: UInt32) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.tracerShowings] = lever
            return DirectorTests.run(
                seconds: 300, base: base, director: Director(seed: seed),
                source: DirectorTests.pattern)
        }
        let found = (UInt32(1)...8).lazy.map { ($0, run(1, seed: $0)) }.first {
            $0.1.contains { $0.direction.tracerShowing.share > 0.99 }
        }
        let (seed, on) = try #require(found)
        let full = on.filter { $0.direction.tracerShowing.share > 0.99 }
        #expect(full.allSatisfy { $0.direction.tracers <= TracerShowing.shares.upperBound + 1e-3 })
        let off = run(0, seed: seed)
        #expect(off.allSatisfy { $0.direction.tracerShowing == TracerShowing.Frame() })
        let first = try #require(on.firstIndex { $0.direction.tracerShowing.share > 0 })
        #expect(first > 0)
        #expect(zip(on[..<first], off[..<first]).allSatisfy { $0.direction == $1.direction })
    }

    /// A showing turns the palette mono only where the track's cast holds mono, and when it
    /// falls back the palette eases to the one the look had, never left mono (ADR 0500).
    @Test func aMonoShowingKeepsToTheCastAndTheLooksPaletteReturns() throws {
        var (monos, returns) = (0, 0)
        for seed in UInt32(1)...8 {
            var director = Director(seed: seed)
            director.startTrack(nil, seed: seed)
            var base = TrackCastTests.casting()
            base[.tracerShowings] = 1
            var was: Palette?
            var due: (Int, Int)?
            var count = director.looks.changes
            for index in 1...Int(300 * 10) {
                _ = director.step(
                    features: DirectorTests.hard(Double(index) / 10), occupancy: nil, dt: 0.1,
                    base: base)
                let palette = director.looks.look.palette
                if director.looks.changes != count, let cast = director.cast,
                    director.looks.lastReason != .hand
                {
                    #expect([cast.home, cast.contrast].contains(palette), "seed \(seed)")
                }
                count = director.looks.changes
                if let from = director.tracerShowing.monoFrom {
                    if was == nil { monos += 1 }
                    was = from
                } else if let from = was {
                    was = nil
                    if palette == from { returns += 1 }
                    if palette == .mono, from != .mono { due = (index + 200, count) }
                }
                if let (at, changes) = due, index >= at {
                    due = nil
                    #expect(palette != .mono || changes != count, "seed \(seed) stayed mono")
                }
            }
        }
        #expect(monos > 0 && returns > 0, "\(monos) mono showings, \(returns) returns")
    }
}
