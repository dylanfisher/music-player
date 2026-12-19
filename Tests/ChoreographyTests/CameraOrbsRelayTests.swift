import Testing

@testable import Analysis
@testable import Choreography

/// The evolving style's camera and orbs (plan item 25, ADR 0456): at Evolving Style 1 every
/// change the director makes on its own is the style's, and each holds the camera move, the
/// orb arrangement and the count on screen or steps one from it; so the camera changes at
/// fewer of those changes than the director's own picks do.
@Suite(.largeStack) struct CameraOrbsRelayTests {
    /// A change of look in a run: its reason, the look it left and the look it took, and
    /// whether the style took its camera and orbs.
    struct Change {
        var reason: LookDirector.Reason
        var left: Look
        var look: Look
        var stepped: Bool
        var fromTakeover: Bool
    }

    /// Three minutes of `EvolvingStyleTests.sections` with `seed` at Evolving Style `weight`.
    static func run(seed: UInt32, weight: Double) -> [Change] {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(EvolvingStyleTests.sections)
        var base = TuningValues()
        base[.evolvingStyle] = weight
        var changes: [Change] = []
        var look = director.looks.look
        var count = director.looks.changes
        let dt = Float(1 / DirectorTests.fps)
        for index in 0..<Int(180 * DirectorTests.fps) {
            let time = Double(index) / DirectorTests.fps
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: dt,
                base: director.evolvedNumbers(over: base), position: time)
            let looks = director.looks
            if looks.changes != count {
                changes.append(
                    Change(
                        reason: looks.lastReason, left: look, look: looks.look,
                        stepped: looks.stepped, fromTakeover: look.formation == .takeover))
            }
            (look, count) = (looks.look, looks.changes)
        }
        return changes
    }

    /// At 1, every change for a reason the director takes on its own, but from a takeover, is
    /// the style's, and each moves the camera, the arrangement and the count at most one step;
    /// at 0 none is; and the camera changes at fewer of those changes at 1 than at 0.
    @Test func atOneTheCameraAndOrbsHoldOrStepOne() {
        let own = { (changes: [Change]) in
            changes.filter { LookBlend.reasons.contains($0.reason) && !$0.fromTakeover }
        }
        let zero = own(Self.run(seed: 3, weight: 0))
        let one = own(Self.run(seed: 3, weight: 1))
        #expect(zero.allSatisfy { !$0.stepped })
        #expect(one.count >= 5, "\(one.count) changes")
        #expect(one.allSatisfy { $0.stepped })
        for change in one {
            let (left, look) = (change.left, change.look)
            #expect(
                look.camera == left.camera
                    || CameraOrbsRelay.neighbours(left.camera).contains(look.camera))
            #expect(
                look.arrangement == left.arrangement
                    || CameraOrbsRelay.neighbours(left.arrangement).contains(look.arrangement))
            #expect(abs(look.orbs - left.orbs) <= 1)
        }
        let moved = { (changes: [Change]) in
            Double(changes.filter { $0.look.camera != $0.left.camera }.count)
                / Double(max(changes.count, 1))
        }
        #expect(moved(one) < moved(zero), "\(moved(one)) against \(moved(zero))")
    }

    /// A step holds where the director's pick is the one on screen, never leaves the open
    /// moves, and a home's move is taken more often than without it.
    @Test func aStepHoldsStaysOpenAndLeansHome() {
        var random = SeededRandom(seed: 5)
        func step(_ picked: CameraMove, home: CameraMove? = nil, outside: Bool = false)
            -> CameraMove
        {
            CameraOrbsRelay.step(
                held: .push, picked: picked, neighbours: CameraOrbsRelay.neighbours(.push),
                open: { !(outside && $0 == .inside) }, weight: { _ in 1 },
                home: { $0 == home }, random: &random)
        }
        #expect(step(.push) == .push)
        #expect((0..<200).allSatisfy { _ in step(.above, outside: true) != .inside })
        let plain = (0..<400).filter { _ in step(.above) == .inside }.count
        let homed = (0..<400).filter { _ in step(.above, home: .inside) == .inside }.count
        #expect(Double(homed) > 1.5 * Double(plain), "\(homed) against \(plain)")
        let counts = (0..<200).map { _ in
            CameraOrbsRelay.count(held: 4, picked: 7, range: 5...7, homes: [], random: &random)
        }
        #expect(counts.allSatisfy { $0 == 4 || $0 == 5 })
    }
}
