import Analysis
import Foundation

/// The track's cast's side of `Director` (99u2), apart so the director's step stays short.
extension Director {
    /// Draws the cast of a track starting now, from `seed`, or with none from the director's
    /// own draws, and the character known so far: the tags' guess or the neutral one.
    mutating func drawCast(seed: UInt32?) {
        let seed = seed ?? UInt32(random.next() * Float(UInt32.max))
        drawCast(
            TrackCast(
                seed: seed, traits: character.traits,
                source: character.isMeasured ? .sound : .guess),
            why: "the track's start")
    }

    /// Draws the cast again, from the same seed, as the director comes to know the track:
    /// while `planning`, from the map's character as the character takes it beside the tags,
    /// and its deep map's longest key, at the first step with the map and again with its deep
    /// map, which changes only the home hue; else when the guess it was drawn from is
    /// measured by the sound, and again where the measure comes to lean plainly calm or hard,
    /// or stops, as the one drawn from didn't (`TrackCast.leaning`), so no cast keeps a
    /// formation the track's character never gets, nor misses the calm ones it gets. A draw
    /// changes no look on screen: the next change picks inside it.
    mutating func stepCast(planning: Bool) {
        guard let cast else { return }
        if planning, let plan {
            let source: TrackCast.Source = plan.map.deep == nil ? .map : .deepMap
            guard source != cast.source else { return }
            let traits = (character.prior ?? plan.traits).mixed(
                with: plan.traits, TrackCharacter.mapShare)
            let key = plan.map.deep.flatMap { TrackCast.mainKey($0.keys) }
            drawCast(
                TrackCast(seed: cast.seed, traits: traits, source: source, key: key),
                why: source == .map ? "the map" : "the deep map")
        } else if character.isMeasured,
            !cast.measured
                || TrackCast.leaning(character.traits, measured: true)
                    != TrackCast.leaning(cast.traits, measured: true)
        {
            drawCast(
                TrackCast(
                    seed: cast.seed, traits: character.traits, source: .sound, key: cast.key),
                why: "the measured character")
        }
    }

    private mutating func drawCast(_ drawn: TrackCast, why: String) {
        let same = drawn.description == cast?.description
        cast = drawn
        guard !same else { return }
        note("cast: \(drawn.description), from \(why)")
    }

    /// The cast the looks keep to, nil with the panel's switch off.
    func castInUse(_ base: TuningValues) -> TrackCast? {
        base.isOn(.trackCast) ? cast : nil
    }

    /// The hue the key leads to (`HueLead`): with the cast, the home hue of the key heard now
    /// and its mode; without it, the key's own.
    func keyHue(_ color: Colorist.Frame, base: TuningValues) -> Float {
        guard let cast = castInUse(base), let tonic = colorist.key.tonic else {
            return color.keyHue
        }
        return cast.homeHue(tonic: tonic, minorness: colorist.key.minorness)
    }
}
