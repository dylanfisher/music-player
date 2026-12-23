import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The shocks, bursts, comets and spread (ADR 0246): their bookkeeping on the CPU, and what
/// they do to the flock on this Mac's GPU, each against the same run without them, which
/// repeats exactly.
@Suite struct FlockEventsTests {
    static let quiet = LiveFeatures.untapped
    static let step: Float = 1.0 / 60
    /// Enough particles that a cell inside the sphere holds about two on average, so the
    /// occupancy means something.
    static let fieldParticles = 65536

    @Test func aShockWidensAtItsSpeedAndEndsAtItsReach() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startShock(at: SIMD3(0.1, 0, 0), size: 1)
        events.advance(dt: 0.25, tuning: tuning)
        let shock = events.shapes.shocks[0]
        #expect(abs(shock.center.w - 0.25 * tuning.float(.shockSpeed)) < 1e-5)
        #expect(shock.center.x == 0.1)
        #expect(shock.shape.x > 0 && shock.shape.z > 0 && shock.shape.z < 1)
        let life = tuning.float(.shockReach) / tuning.float(.shockSpeed)
        events.advance(dt: life, tuning: tuning)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
    }

    /// A hit so faint that its reach rounds to 0 is still a finite shock: its share of life
    /// gone was 0 / 0, whose nan the steer pass gave to every particle it reached.
    @Test func theFaintestShockIsFinite() {
        var tuning = TuningValues()
        tuning[.shockSpeed] = 6
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startShock(at: .zero, size: .leastNonzeroMagnitude)
        for _ in 0..<2 {
            for shock in events.shapes.shocks {
                #expect(shock.shape.sum().isFinite && shock.center.sum().isFinite)
            }
            events.advance(dt: Self.step, tuning: tuning)
        }
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
    }

    @Test func aFullArrayReplacesTheShockWithLeastLeft() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        for index in 0..<FlockEvents.shockCount {
            events.startShock(at: SIMD3(Float(index), 0, 0), size: index == 2 ? 0.2 : 1)
        }
        events.startShock(at: SIMD3(9, 0, 0), size: 1)
        let centers = events.shapes.shocks.map(\.center.x)
        #expect(centers.contains(9))
        #expect(!centers.contains(2))
        #expect(centers.count == FlockEvents.shockCount)
    }

    /// Each rise of an onset starts a shock at each of its orbs, the mid and high ones weaker;
    /// a falling onset, or one that rose during a step of zero, starts none.
    @Test func anOnsetRiseStartsAShockAtItsOrbs() {
        let tuning = TuningValues()
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        var events = FlockEvents()
        events.advance(dt: Self.step, tuning: tuning)
        events.follow(onsets: .zero, isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        var started = events.shapes.shocks.filter { $0 != .none }
        #expect(started.count == 1)
        #expect(started.first?.center.x == orbs.orbs[0].center.x)
        events.follow(onsets: SIMD3(0.4, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(0.4, 1, 0), isTapped: true, orbs: orbs, dt: 0)
        #expect(events.shapes.shocks.filter { $0 != .none }.count == 1)
        events.follow(onsets: SIMD3(0.4, 1, 1), isTapped: true, orbs: orbs, dt: Self.step)
        started = events.shapes.shocks.filter { $0 != .none }
        // The high onset's orb, and nothing for the mid one, which rose while paused.
        #expect(started.count == 2)
        #expect(started[1].shape.z < started[0].shape.z)
    }

    /// High onsets rising every tenth of a second start shocks no more than
    /// `FlockEvents.minorGapSeconds` apart, lit by `FlockEvents.minorLight` of a kick's of the
    /// same size, while kicks as fast start a shock each (ADR 0403). Mutations: no gap starts
    /// ten high shocks; a minor shock lit as a kick's reads the kick's light.
    @Test func minorShocksAreSpacedAndLitLessThanAKicks() {
        var tuning = TuningValues()
        tuning[.minorShocks] = 1
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        func run(_ group: Int) -> (started: Int, light: Float) {
            var events = FlockEvents()
            events.advance(dt: Self.step, tuning: tuning)
            events.follow(onsets: .zero, isTapped: true, orbs: orbs, dt: Self.step)
            var (started, light): (Int, Float) = (0, 0)
            for frame in 0..<60 {
                var onsets = SIMD3<Float>.zero
                onsets[group] = frame % 6 == 0 ? 1 : 0
                events.follow(onsets: onsets, isTapped: true, orbs: orbs, dt: Self.step)
                // A shock started this step has not widened yet.
                let new = events.shapes.shocks.filter { $0.shape.z > 0 && $0.center.w == 0 }
                if !new.isEmpty {
                    started += 1
                    light = max(light, new.map(\.shape.z).max() ?? 0)
                }
                events.advance(dt: Self.step, tuning: tuning)
            }
            return (started, light)
        }
        let kicks = run(0)
        let highs = run(2)
        #expect(kicks.started == 10, "\(kicks.started) kicks' shocks")
        #expect(highs.started == 4, "\(highs.started) high shocks")
        #expect(
            abs(highs.light - FlockEvents.minorLight * kicks.light) < 1e-4,
            "\(highs.light) against \(kicks.light)")
    }

    /// The first step with something tapped only notes the onsets: a pulse still decaying from
    /// before isn't a new onset.
    @Test func theFirstTappedStepStartsNoShock() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        var events = FlockEvents()
        events.advance(dt: Self.step, tuning: TuningValues())
        events.follow(onsets: SIMD3(0.9, 0.9, 0.9), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
        events.follow(onsets: .zero, isTapped: false, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(0.9, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
    }

    /// A retrigger while the pulse is still high is the same hit.
    @Test func aRetriggerSoonAfterAnOnsetStartsNoSecondShock() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 3)
        var events = FlockEvents()
        events.advance(dt: Self.step, tuning: TuningValues())
        events.follow(onsets: .zero, isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(0.6, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.filter { $0 != .none }.count == 1)
        events.follow(onsets: SIMD3(0.1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        events.follow(onsets: SIMD3(1, 0, 0), isTapped: true, orbs: orbs, dt: Self.step)
        #expect(events.shapes.shocks.filter { $0 != .none }.count == 2)
    }

    @Test func theScatterEasesFromOneToZeroOverItsTime() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        #expect(events.scatter == 0)
        events.startBurst(size: 1)
        #expect(events.scatter == 1)
        let seconds = tuning.float(.burstSeconds)
        var last: Float = 1
        for _ in 0..<10 {
            events.advance(dt: seconds / 10 - 1e-4, tuning: tuning)
            #expect(events.scatter < last)
            last = events.scatter
        }
        events.advance(dt: 1e-2, tuning: tuning)
        #expect(events.scatter == 0)
    }

    /// A running event keeps the values it started with (rule 3): the director moving its
    /// values while a burst, a shock and a comet run changes none of them.
    @Test func aRunningEventKeepsTheValuesItStartedWith() {
        let start = TuningValues()
        var moved = start
        moved[.burstSeconds] = start[.burstSeconds] / 3
        moved[.shockSpeed] = start[.shockSpeed] * 2
        moved[.shockWidth] = start[.shockWidth] * 2
        moved[.shockReach] = start[.shockReach] / 2
        moved[.shockKick] = start[.shockKick] * 2
        moved[.cometSeconds] = start[.cometSeconds] / 2
        moved[.cometRadius] = start[.cometRadius] * 2
        func run(_ later: TuningValues) -> [(Float, FlockEvents.Shapes)] {
            var events = FlockEvents()
            events.advance(dt: 0, tuning: start)
            events.startBurst(size: 1)
            events.startShock(at: SIMD3(0.2, 0, 0), size: 1)
            events.startComet(size: 1)
            var out: [(Float, FlockEvents.Shapes)] = []
            for _ in 0..<90 {
                events.advance(dt: Self.step, tuning: later)
                out.append((events.scatter, events.shapes))
            }
            return out
        }
        let kept = run(start)
        let changed = run(moved)
        for (index, (a, b)) in zip(kept, changed).enumerated() {
            #expect(a.0 == b.0, "scatter at frame \(index): \(a.0) against \(b.0)")
            #expect(a.1.shocks == b.1.shocks, "shocks at frame \(index)")
            #expect(a.1.comets == b.1.comets, "comets at frame \(index)")
        }
    }

    /// On the galaxy, a flat figure, a burst's shock lights a fifth as much, and no more in a
    /// step as the galaxy eases out; its push and another shock's light are as they were.
    @Test func aBurstOnAFlatFormationKeepsItsPushAndLosesItsLight() {
        var events = FlockEvents()
        events.advance(dt: 0, tuning: TuningValues())
        events.startShock(at: .zero, size: 1)
        events.startBurst(size: 1)
        let whole = events.shapes.shocks
        events.burstLight = FlockEvents.burstLight(on: ShapeMix(.galaxy, variant: 3))
        let flat = events.shapes.shocks
        #expect(flat[0] == whole[0])
        #expect(flat[1].center == whole[1].center && flat[1].shape.x == whole[1].shape.x)
        #expect(abs(flat[1].shape.z - FlockEvents.flatLight * whole[1].shape.z) < 1e-6)
        #expect(FlockEvents.burstLight(on: ShapeMix(.torus)) == 1)
        var last = events.burstLight
        for step in 1...30 {
            let shapes = ShapeMix(.galaxy, variant: 3)
                .mixed(with: ShapeMix(.torus), LookEase.share(Float(step) / 30, slow: false))
            let light = FlockEvents.burstLight(on: shapes)
            #expect(light >= last && light - last < 0.1, "\(last) to \(light) at \(step)")
            last = light
        }
        #expect(last == 1)
    }

    /// A takeover's bar shake never replaces a burst already running, or starting this step.
    @Test func aShakeKeepsTheDirectorsBurst() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startBurst(size: 1)
        events.advance(dt: 0.5, tuning: tuning)
        let scatter = events.scatter
        let shocks = events.shapes.shocks
        events.startShake(size: 0.3)
        #expect(events.scatter == scatter && events.shapes.shocks == shocks)
        // Alone it shakes, and a second shake restarts the first.
        var alone = FlockEvents()
        alone.advance(dt: 0, tuning: tuning)
        alone.startShake(size: 0.3)
        #expect(alone.scatter == 0.3)
        // Once the burst's scatter has ended, a shake evicts no one else's shock; its scatter
        // still shakes the flock.
        var full = FlockEvents()
        full.advance(dt: 0, tuning: tuning)
        full.startBurst(size: 0.2)
        full.advance(dt: tuning.float(.burstSeconds) + 0.01, tuning: tuning)
        #expect(full.scatter == 0)
        for _ in 0..<FlockEvents.shockCount { full.startShock(at: .zero, size: 3) }
        full.advance(dt: 0.1, tuning: tuning)
        let held = full.shapes.shocks
        #expect(held.allSatisfy { $0 != .none }, "a shock ended before the shake")
        full.startShake(size: 0.3)
        #expect(full.shapes.shocks == held && full.scatter == 0.3)
    }

    /// A parting shock takes only free slots and other parting shocks' slots.
    @Test func aPartingShockNeverEvictsADropsShock() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        for _ in 0..<FlockEvents.shockCount { events.startShock(at: .zero, size: 0.1) }
        let before = events.shapes.shocks
        events.startPart(size: 1)
        #expect(events.shapes.shocks == before)
        var mixed = FlockEvents()
        mixed.advance(dt: 0, tuning: tuning)
        mixed.startShock(at: .zero, size: 0.1)
        for _ in 0..<(FlockEvents.shockCount + 3) { mixed.startPart(size: 1) }
        let shocks = mixed.shapes.shocks
        #expect(shocks.allSatisfy { $0 != .none })
        #expect(shocks.contains { $0.center.x == 0 && $0.center.y == 0 && $0.center.z == 0 })
    }

    /// On a flat formation a hit's shock runs slower and narrower with its kick whole; a
    /// burst's own shock is as it was (ADR 0531).
    @Test func aFlatFormationsShockTravelsAsANarrowFront() {
        func shocks(flat: Float, after: Float) -> [Shock] {
            var events = FlockEvents()
            events.flat = flat
            events.advance(dt: 0, tuning: TuningValues())
            events.startShock(at: .zero, size: 1)
            events.startBurst(size: 1)
            events.advance(dt: after, tuning: TuningValues())
            return events.shapes.shocks
        }
        let (whole, flat) = (shocks(flat: 0, after: 0), shocks(flat: 1, after: 0))
        #expect(abs(flat[0].shape.y - FlockEvents.flatWidth * whole[0].shape.y) < 1e-5)
        // The velocity its passing adds.
        func kick(_ shock: Shock, _ pace: Float) -> Float { shock.shape.x * shock.shape.y / pace }
        #expect(abs(kick(flat[0], FlockEvents.flatPace) - kick(whole[0], 1)) < 1e-4)
        #expect(flat[1] == whole[1])
        let (gone, slow) = (shocks(flat: 0, after: 0.1), shocks(flat: 1, after: 0.1))
        #expect(gone[0].center.w > 0)
        #expect(abs(slow[0].center.w - FlockEvents.flatPace * gone[0].center.w) < 1e-4)
        #expect(slow[1] == gone[1])
    }
}
