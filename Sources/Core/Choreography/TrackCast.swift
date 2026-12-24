import Analysis
import Foundation

/// A track's cast (rule 15, 99u2): the small set the director works with on one track, drawn
/// from its seed and character, so two tracks of one character look unlike each other and one
/// track holds together. 4 formations: one free look, the cells look, one of the shape
/// library's and one more with a shape or a force of its own. The free flock's band (ADR 0275)
/// needs that many: a look out of its aim changes to one that is neither the current nor the
/// last, of the kind the band asks for, free, the cells or neither. Two palettes, a home that
/// takes all its color from the base hue, so the hue's lead shows in every particle, and a
/// contrast, any palette, for the peaks and a quarter of the other changes;
/// two camera moves, one at least outside the flock; a home hue; and a scheme of colors.
/// `LookDirector` picks inside it, but for the N key, the panel's fixed picks and a planned
/// drop's move that the cast has nothing for. Values in, values out: a draw from the same seed
/// and character gives the same cast.
package struct TrackCast: Equatable, Sendable {
    /// A key: its tonic, a pitch class with C at 0, and its mode.
    package struct Key: Equatable, Sendable {
        package var tonic: Int
        package var minor: Bool
    }

    /// What a cast was drawn from: the tags' guess or the neutral one, the character the
    /// sound measured, the map's or the map's with its deep map's key.
    package enum Source: Equatable, Sendable {
        case guess, sound, map, deepMap
    }

    package private(set) var formations: [Formation]
    /// The palette the looks keep to, and the one a burst brings in.
    package private(set) var home: Palette
    package private(set) var contrast: Palette
    package private(set) var cameras: [CameraMove]
    /// The track's colors (ADR 0567), in use with the rest of the cast or without.
    package private(set) var scheme: ColorScheme
    /// The seed it was drawn from, which a redraw keeps, and from what.
    package private(set) var seed: UInt32
    package private(set) var source: Source
    var measured: Bool { source != .guess }
    /// The character it was drawn from, and the map's key, nil with none.
    package private(set) var traits: TrackCharacter.Traits
    package private(set) var key: Key?
    /// Whether it leans hard and calm (`leaning`).
    private(set) var leans: Leaning
    /// The character its home hue is of: the first draw's, and the one the key arrived or
    /// changed with, so a draw for the character alone leaves the hue where it was.
    private var hueTraits: TrackCharacter.Traits
    /// A share drawn from the seed that places the home hue inside its arc beside the key,
    /// so two tracks of one character and key differ.
    private var place: Float
    /// What the contrast's share of a change is multiplied by: over 1 where the harmony moves
    /// (`ArcAnswer`, ADR 0476).
    private(set) var contrastScale: Float = 1

    /// The share of a change that isn't a burst's in which the contrast comes in, any palette,
    /// so the palettes that ignore the base hue still mark one track from the next.
    static let contrastShare: Float = 0.25
    /// How wide the arc is that the key places the home hue in, and the seed beside it, in
    /// turns; and how far toward red the energy takes it.
    static let keyArc: Float = 0.16
    static let seedArc: Float = 0.06
    static let energyRed: Float = 0.15

    /// The cast of a track `seed` names, whose character is `traits`, drawn from `source`,
    /// and whose map gives `key`; drawn again from `last`, it leans as `leaning` says from
    /// last's leaning, and keeps last's home hue but where the key arrives or changes. Arc
    /// Answer's `rough`, -1 to 1, leans the formations and palettes toward the rough or smooth
    /// ones, and its `harmony`, -1 to 1, the contrast's share (ADR 0476); at 0 neither.
    init(
        seed: UInt32, traits: TrackCharacter.Traits, source: Source, key: Key? = nil,
        last: TrackCast? = nil, rough: Float = 0, harmony: Float = 0
    ) {
        let measured = source != .guess
        var random = SeededRandom(seed: seed)
        let leans = Self.leaning(traits, measured: measured, was: last?.leans)
        let (hard, calm) = (leans.hard, leans.calm)
        /// Whether `formation` drives the flock faster than its pace (the vortex): a calm
        /// cast's free look holds all its free time, and one that fast keeps the flock over
        /// the speed its slow trails end at all track long.
        func fast(_ formation: Formation) -> Bool {
            var look = Look.start
            look.formation = formation
            return LookShape.of(look).pace > 1
        }
        func formationWeight(_ formation: Formation) -> Float {
            formation == .takeover || !hard && Formation.hard.contains(formation)
                || !calm && Formation.calm.contains(formation) || calm && fast(formation)
                ? 0
                : LookDirector.weight(formation, traits)
                    * ArcAnswer.lean(ArcAnswer.edge(formation), rough: rough)
        }
        /// One of `choices` with a weight, by weight, none of `chosen`.
        func draw<Choice: Equatable>(
            _ choices: [Choice], _ chosen: [Choice], _ weight: (Choice) -> Float
        ) -> Choice {
            let open = choices.filter { !chosen.contains($0) && weight($0) > 0 }
            return LookDirector.pick(open, avoiding: [], random: &random, weight: weight)
        }
        let fields = Formation.picks.filter { Formation.free.contains($0) && $0 != .cells }
        var formations = [draw(fields, [], formationWeight), .cells]
        formations.append(
            draw(Formation.picks.filter { $0.isLibraryShape }, formations, formationWeight))
        let bound = Formation.picks.filter { !Formation.free.contains($0) }
        formations.append(draw(bound, formations, formationWeight))
        func paletteWeight(_ palette: Palette) -> Float {
            !hard && Palette.hard.contains(palette)
                ? 0
                : LookDirector.weight(palette, traits)
                    * ArcAnswer.lean(ArcAnswer.edge(palette), rough: rough)
        }
        let home = draw(Palette.picks.filter { $0.hueUse == .all }, [], paletteWeight)
        let contrast = draw(Palette.picks, [home], paletteWeight)
        let first = draw(CameraMove.picks, []) { LookDirector.weight($0, traits) }
        let second = draw(CameraMove.picks, first == .inside ? [first] : [first, .inside]) {
            LookDirector.weight($0, traits)
        }
        self.formations = formations
        (self.home, self.contrast) = (home, contrast)
        cameras = [first, second]
        (self.seed, self.source, self.traits, self.key) = (seed, source, traits, key)
        self.leans = leans
        hueTraits = last.map { $0.key == key ? $0.hueTraits : traits } ?? traits
        place = random.next()
        contrastScale = exp2(harmony)
        scheme = ColorScheme(
            traits: traits, home: random.next(), kind: random.next(), detail: random.next())
    }

    /// Whether a cast of `traits` takes hard members, and calm ones. A cast is drawn a few
    /// times a track, while the character still moves, so it takes a hard or a calm formation
    /// or palette only where the track is plainly hard or calm already: a weight that falls to
    /// 0 later leaves a member the looks can't pick. A track that becomes plainly calm or hard
    /// after its draw draws its cast again (`Director.stepCast`). A cast that `was` leaning
    /// one way stops only `Director.calmLeaving` under the line, as the log's calm does, so a
    /// trait hovering at the line doesn't draw it again at each crossing.
    static func leaning(
        _ traits: TrackCharacter.Traits, measured: Bool, was: Leaning? = nil
    ) -> Leaning {
        func over(_ value: Float, _ line: Float, _ leant: Bool?) -> Bool {
            value >= line - (leant == true ? Director.calmLeaving : 0)
        }
        return Leaning(
            hard: measured && over(traits.hardness, LookDirector.hardLooks, was?.hard),
            calm: over(traits.calm, LookDirector.calmLooks, was?.calm))
    }

    /// This cast drawn again from the sound's measured `traits`, `since` seconds after it was
    /// last drawn from the sound, in sections `section` seconds long: once the guess is
    /// measured, and after where the leaning changes, at most once a section; nil where it
    /// stays, as a cast drawn from the map does for the track.
    func remeasured(_ traits: TrackCharacter.Traits, since: Float, section: Float) -> TrackCast? {
        guard source == .guess || source == .sound else { return nil }
        let leans = Self.leaning(traits, measured: true, was: self.leans)
        guard !measured || leans != self.leans && since >= section else { return nil }
        return TrackCast(seed: seed, traits: traits, source: .sound, key: key, last: self)
    }

    /// Whether a cast takes hard members, and calm ones.
    struct Leaning: Equatable, Sendable {
        var hard: Bool
        var calm: Bool
    }

    /// Whether `look`'s formation, palette and camera are all in the cast.
    func holds(_ look: Look) -> Bool {
        formations.contains(look.formation) && [home, contrast].contains(look.palette)
            && cameras.contains(look.camera)
    }

    /// The palette of a change: the contrast for a burst, unless `massed` keeps the tracer
    /// from it; for any other change, the home, or by `contrastShare`, scaled by the harmony's
    /// motion, the contrast.
    func palette(burst: Bool, massed: Bool, random: inout SeededRandom) -> Palette {
        let roll = random.next()
        if massed && contrast == .tracer { return home }
        if burst { return contrast }
        return roll < Self.contrastShare * contrastScale ? contrast : home
    }

    // MARK: The home hue

    /// The home hue, 0 to 1 around the wheel, of the music in `tonic`, nil for none known,
    /// `minorness` minor from 0 (major) to 1, at the cast's tempo and energy. The mode and the
    /// tempo set the arc, warm for fast and major and cool for slow and minor, as listeners
    /// match them (Palmer et al. 2013); the key's hue through `PitchMap` places it inside the
    /// arc, the seed a little beside it, and the energy takes it toward red, as loud, punchy
    /// music goes with redder colors (Whiteford et al. 2018). With no key the seed places it.
    func homeHue(tonic: Int?, minorness: Float) -> Float {
        let mode = tonic == nil ? 0.5 : 1 - min(max(minorness, 0), 1)
        let traits = hueTraits
        let warmth = 0.5 * traits.pace + 0.5 * mode
        let offset =
            tonic.map {
                (PitchMap.hue(ofClass: $0) - 0.5) * Self.keyArc + (place - 0.5) * Self.seedArc
            } ?? (place - 0.5) * (Self.keyArc + Self.seedArc)
        let hue = Colorist.hue(warmth: warmth) + offset
        let energy = 0.7 * traits.hardness + 0.3 * traits.drops
        let red = KeyHue.glide(hue - hue.rounded(.down), toward: 0, share: Self.energyRed * energy)
        return red - red.rounded(.down)
    }

    /// The home hue of the map's key, or with none, the seed's.
    var homeHue: Float {
        homeHue(tonic: key?.tonic, minorness: key.map { $0.minor ? 1 : 0 } ?? 0)
    }

    /// The key of the map's `keys` that lasts longest, by their confidence; nil for none.
    static func mainKey(_ keys: [DeepMap.KeySpan]) -> Key? {
        var lengths: [Int: Double] = [:]
        for span in keys {
            lengths[span.tonic + (span.minor ? 12 : 0), default: 0] +=
                (span.endSeconds - span.startSeconds) * Double(span.confidence)
        }
        guard let longest = lengths.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) })
        else { return nil }
        return Key(tonic: longest.key % 12, minor: longest.key >= 12)
    }

    // MARK: Words

    /// "field, helix, rings · mono, ember · orbit, push · home 212°", for the log and the
    /// tuning panel.
    package var description: String {
        formations.map(\.rawValue).joined(separator: ", ") + " · \(home.rawValue), "
            + "\(contrast.rawValue) · " + cameras.map(\.rawValue).joined(separator: ", ")
            + String(format: " · home %.0f°", homeHue * 360) + " · \(scheme.description)"
    }

    /// The tuning panel's line.
    package var line: String { "cast  " + description }
}
