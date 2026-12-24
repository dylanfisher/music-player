import Foundation

/// The evolving style's shape relay (plan item 25, ADR 0454): at a change of formation the
/// director makes on its own (a section's, a share's, a calm look's drift; `LookBlend.reasons`)
/// to a formed look, the style takes Evolving Style's share of them and chooses the next
/// formation itself among those with a hard edge (`CameraStay.hasEdge`), weighted toward
/// formations near the one on screen in character and toward those of the homes near the
/// music, never the one on screen nor the last. A free look the director picks for the free
/// flock's share stays the director's, so the relay never hands a formed look to a cloud.
/// The hand-over is a mingle over at least the long blend's shortest length (`LookBlend`), so
/// the old formation leaves at weight 0 as the new one comes in at it, one leading at a time
/// (against mush, rules 1 and 2). Where a home is near, the relay brings in its palette with
/// the formation, the home's whose formation it chose if one is, else the first; else the
/// palette is the director's. Drops, takeovers, a returning section's recall and the audition
/// keep their own.
///
/// The randomness is the relay's own, seeded from the play's seed; the director still makes
/// its pick at a boundary the relay takes, and discards it, so every later draw of its own is
/// as it was. At Evolving Style 0 nothing is drawn (rule 2).
package struct ShapeRelay {
    /// What a home's formation's weight is multiplied by.
    static let homeLift: Float = 3
    /// The distance in character over which a formation's weight falls by e.
    static let nearScale: Float = 0.5
    /// Mixed into the play's seed, so the relay's draws aren't the numbers' (`EvolvingStyle`).
    static let seedMix: UInt32 = 0x0454_5E1A

    /// What the style hands the look director at a boundary it takes.
    package struct Choice {
        var formation: Formation
        /// A near home's palette, nil with no home near.
        var palette: Palette?
        /// The hand-over's length, at least.
        var seconds: Float
        /// Draws for the cells look's conditions, where the relay brings it in and the
        /// director's pick didn't.
        var cells: SeededRandom
    }

    /// Whether the relay takes boundaries at all; a test turns it off to compare the numbers'
    /// evolution alone with the director at Evolving Style 0.
    var isOn = true
    private(set) var seed: UInt32?
    private var random = SeededRandom(seed: 0)

    /// At Evolving Style `weight`, with the play's `seed`: whether the style takes this
    /// boundary, and if so its formation from `weights` (the director's own weights of the
    /// formations it may pick, the one on screen and the last left out), each lifted by its
    /// nearness in character to `current` and by `homeLift` where one of `homes`, the looks
    /// near the music, has it; the hand-over over `seconds`. Nil where it declines, or where
    /// nothing is left.
    mutating func choose(
        weight: Float, seed: UInt32, current: Formation, weights: [(Formation, Float)],
        homes: [Look], seconds: Float
    ) -> Choice? {
        guard isOn, weight > 0 else { return nil }
        if self.seed != seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.seedMix)
        }
        guard random.next() < weight else { return nil }
        let lifted = weights.map { formation, own in
            let apart = Self.character(formation, from: current)
            let near = Float(exp(Double(-apart / Self.nearScale)))
            let home = homes.contains { $0.formation == formation }
            return (formation, own * near * (home ? Self.homeLift : 1))
        }
        guard lifted.contains(where: { $0.1 > 0 }) else { return nil }
        let formation = LookDirector.pick(lifted.map(\.0), avoiding: [], random: &random) {
            formation in lifted.first { $0.0 == formation }!.1
        }
        let cells = SeededRandom(seed: UInt32(random.next() * 16_777_216))
        let palette = (homes.first { $0.formation == formation } ?? homes.first)?.palette
        return Choice(formation: formation, palette: palette, seconds: seconds, cells: cells)
    }

    /// How far apart two formations are in character: the distance between their shapes'
    /// spread, pace, pull, spin, flow, formed share, mirror, view from within and cells.
    static func character(_ a: Formation, from b: Formation) -> Float {
        func traits(_ formation: Formation) -> [Float] {
            var look = Look.start
            look.formation = formation
            let shape = LookShape.of(look)
            return [
                shape.spread, shape.pace, shape.attraction / 2.5, shape.spin / 2.2, shape.flow,
                shape.formed, shape.mirror, shape.within, shape.cells + shape.vortex,
            ]
        }
        return zip(traits(a), traits(b)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +)
            .squareRoot()
    }

    /// The hand-over's length on a `beat`: the long blend's shortest (`LookBlend`).
    static func seconds(beat: Float) -> Float {
        min(
            max(
                LookBlend.bars.lowerBound * Float(Director.barBeats) * beat,
                LookBlend.seconds.lowerBound),
            LookBlend.seconds.upperBound)
    }
}

extension Director {
    /// The style's choice at a change of look for `reason` (ADR 0454), among `among` where
    /// given (a camera stay's formations with an edge), nil where the relay doesn't take it:
    /// at Evolving Style 0, while playback is paused (ADR 0455), for a reason the director
    /// doesn't take on its own (a drop's is a burst), a takeover asked for, a formation the
    /// panel fixes, or a takeover on screen.
    /// Out of line, so the change's frame stays small.
    @inline(never) mutating func shapeRelay(
        _ reason: LookDirector.Reason, among: [Formation]?, takeover: Bool?, base: TuningValues
    ) -> ShapeRelay.Choice? {
        let weight = base.float(.evolvingStyle)
        guard weight > 0, !style.paused, LookBlend.reasons.contains(reason), takeover != true,
            LookFrame.fixedLook(base).formation == .director, looks.look.formation != .takeover
        else { return nil }
        let traits = character.traits
        let avoiding: Set = [looks.look.formation, looks.lastFormation, .takeover]
        var open = (among ?? Formation.picks).filter {
            !avoiding.contains($0) && CameraStay.hasEdge($0) && looks.isReady($0, mingle: true)
                && LookDirector.weight($0, traits) > 0
        }
        // With a cast the relay keeps to it; with nothing of it left, the director picks.
        if let cast = castInUse(base) { open = open.filter(cast.formations.contains) }
        let banded = open.contains { looks.band.weight($0) > 0 }
        let weights = open.map { formation in
            (
                formation,
                LookDirector.weight(formation, traits)
                    * LineStrands.weight(formation, leading: lineStrands.leading)
                    * (banded ? min(looks.band.weight(formation), 1) : 1)
            )
        }
        return style.relay.choose(
            weight: weight, seed: trackSeed, current: looks.look.formation, weights: weights,
            homes: promotedNear().map(\.look),
            seconds: ShapeRelay.seconds(beat: clock.beatSeconds))
    }
}
