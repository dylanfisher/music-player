import Foundation

/// The evolving style's camera and orbs (plan item 25, ADR 0456): at the boundaries the shape
/// relay may take (`LookBlend.reasons`), the style takes Evolving Style's share, and where the
/// director's pick changed the look's camera move, its orb arrangement or its orb count, the
/// style holds the one on screen or steps to a near one instead: a camera move to a
/// neighbour (`neighbours`), an arrangement to a neighbour, a count by one. Holding weighs as
/// much as every open step together, and a near home's move, arrangement or count, or a count
/// nearer a home's, is lifted as the relay lifts a home's formation. The camera move changes
/// through the look's shape, eased over the change's length, so the style adds no cut.
///
/// The randomness is the style's own, seeded from the play's seed; the director draws its
/// whole pick first, so its own draws are unchanged. At Evolving Style 0 nothing is drawn.
package struct CameraOrbsRelay {
    /// Mixed into the play's seed, so these draws aren't the numbers' nor the formations'.
    static let seedMix: UInt32 = 0x0456_CA0B

    private(set) var seed: UInt32?
    private var random = SeededRandom(seed: 0)

    /// What the style hands the look director at a boundary it takes.
    package struct Choice {
        /// The looks near the music.
        var homes: [Look]
        /// The draws for this change's steps.
        var draws: SeededRandom
    }

    /// The camera moves one step from `camera`: from the orbit in and out or over the top,
    /// from in and out inside, and back.
    static func neighbours(_ camera: CameraMove) -> [CameraMove] {
        switch camera {
        case .director: []
        case .orbit: [.push, .above]
        case .push: [.orbit, .inside]
        case .inside: [.push]
        case .above: [.orbit]
        }
    }

    /// The arrangements one step from `arrangement`: the paths gather to a ring or a solid's
    /// corners, a ring opens to a line.
    static func neighbours(_ arrangement: OrbArrangement) -> [OrbArrangement] {
        switch arrangement {
        case .director: []
        case .paths: [.ring, .solid]
        case .ring: [.paths, .line, .solid]
        case .line: [.ring]
        case .solid: [.paths, .ring]
        }
    }

    /// At Evolving Style `weight`, with the play's `seed`: whether the style takes this
    /// boundary's camera and orbs, with `homes`, the looks near the music.
    mutating func choose(weight: Float, seed: UInt32, homes: [Look]) -> Choice? {
        guard weight > 0 else { return nil }
        if self.seed != seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.seedMix)
        }
        guard random.next() < weight else { return nil }
        return Choice(homes: homes, draws: SeededRandom(seed: UInt32(random.next() * 16_777_216)))
    }

    /// `held`, the axis's value on screen, where the director's `picked` is the same; else
    /// `held` or one of its `neighbours` that is `open`, by `weight`, `held` weighed as every
    /// open neighbour together (at least 1), each lifted where `home` has it. `picked` where
    /// none is open.
    static func step<Value: Equatable>(
        held: Value, picked: Value, neighbours: [Value], open: (Value) -> Bool,
        weight: (Value) -> Float, home: (Value) -> Bool, random: inout SeededRandom
    ) -> Value {
        guard picked != held else { return held }
        var choices = neighbours.filter { open($0) && weight($0) > 0 }.map { ($0, weight($0)) }
        if open(held) { choices.append((held, max(choices.map(\.1).reduce(0, +), 1))) }
        guard !choices.isEmpty else { return picked }
        let lifted = choices.map { ($0.0, $0.1 * (home($0.0) ? ShapeRelay.homeLift : 1)) }
        return LookDirector.pick(lifted.map(\.0), avoiding: [], random: &random) { value in
            lifted.first { $0.0 == value }!.1
        }
    }

    /// `held` where the director's `picked` is the same; else `held` or one more or fewer,
    /// never further outside `range` nor outside the orbs' bounds, `held` weighed as both
    /// steps together, each lifted where it is one of `homes` or nearer one than `held`.
    static func count(
        held: Int, picked: Int, range: ClosedRange<Int>, homes: [Int], random: inout SeededRandom
    ) -> Int {
        guard picked != held else { return held }
        func off(_ count: Int) -> Int {
            max(range.lowerBound - count, count - range.upperBound, 0)
        }
        let choices = [held - 1, held + 1].filter {
            (Orbs.fewest...Orbs.most).contains($0) && off($0) <= off(held)
        }
        return step(
            held: held, picked: picked, neighbours: choices, open: { _ in true },
            weight: { _ in 1 },
            home: { count in
                homes.contains { $0 == count || abs($0 - count) < abs($0 - held) }
            }, random: &random)
    }
}

extension LookDirector {
    /// `next`, the director's pick for a change from `left`, with its camera move and orbs
    /// the style's steps from `left`'s (ADR 0456): the moves open are the cast's where there
    /// is one, never inside with `outside`, weighed as the director weighs them.
    static func stepped(
        _ next: Look, from left: Look, traits: TrackCharacter.Traits, cast: TrackCast?,
        outside: Bool, kept: KeptPull, choice: inout CameraOrbsRelay.Choice
    ) -> Look {
        let homes = choice.homes
        var look = next
        look.camera = CameraOrbsRelay.step(
            held: left.camera, picked: next.camera,
            neighbours: CameraOrbsRelay.neighbours(left.camera),
            open: { !(outside && $0 == .inside) && cast?.cameras.contains($0) != false },
            weight: { weight($0, traits) * kept.camera($0, with: next.formation) },
            home: { camera in homes.contains { $0.camera == camera } }, random: &choice.draws)
        look.arrangement = CameraOrbsRelay.step(
            held: left.arrangement, picked: next.arrangement,
            neighbours: CameraOrbsRelay.neighbours(left.arrangement), open: { _ in true },
            weight: { weight($0, traits) },
            home: { arrangement in homes.contains { $0.arrangement == arrangement } },
            random: &choice.draws)
        let range = orbRange(traits)
        look.orbs = CameraOrbsRelay.count(
            held: left.orbs, picked: next.orbs,
            range: range.fewest...min(range.most, Orbs.most), homes: homes.map(\.orbs),
            random: &choice.draws)
        return look
    }
}

extension Director {
    /// The style's choice of the camera and orbs at a change of look for `reason`
    /// (ADR 0456), nil where it doesn't take it: at Evolving Style 0, with the relay off,
    /// while playback is paused (ADR 0455), for a reason the director doesn't take on its
    /// own, a takeover asked for or on screen. Out of line, so the change's frame stays small.
    @inline(never) mutating func cameraOrbsRelay(
        _ reason: LookDirector.Reason, takeover: Bool?, base: TuningValues
    ) -> CameraOrbsRelay.Choice? {
        let weight = base.float(.evolvingStyle)
        guard weight > 0, style.relay.isOn, !style.paused, LookBlend.reasons.contains(reason),
            takeover != true, looks.look.formation != .takeover
        else { return nil }
        return style.steps.choose(
            weight: weight, seed: trackSeed, homes: promotedNear().map(\.look))
    }
}
