import Foundation
import simd

/// Colors that go together (ADR 0567): a dominant, a support and a rare accent, with a deep tone
/// and the color on the way between the first two, drawn from the track's seed and character, and
/// drawn again all through it (`SchemeWalk`). The palettes say how colors lie over the flock; the
/// scheme says which. The angles are steps of hue in OKLab, where equal steps look equal, from the base hue, so the hue's lead turns
/// the scheme as a whole (rule 12). Values in, values out.
package struct ColorScheme: Equatable, Sendable {
    /// How the colors relate.
    package enum Kind: Int, CaseIterable, Sendable {
        /// One hue, pale to deep.
        case one
        /// Hues side by side.
        case neighbors
        /// Neighbors, and now and then their opposite.
        case spark
        /// A cool and a warm, or any two hues far apart.
        case opposed
        /// Three hues spread over most of the wheel.
        case wide
        /// A pale body with vivid edges.
        case pale
        /// Every hue, by the way each particle heads.
        case rainbow

        /// How readily a track of `traits` draws it: hard music few colors, calm music pale ones.
        func weight(_ traits: TrackCharacter.Traits) -> Float {
            switch self {
            case .one: 0.5 + 1.6 * traits.hardness
            case .neighbors: 1.2
            case .spark: 0.8 + 0.6 * traits.hardness
            case .opposed: 0.9
            case .wide: 0.8 * (1.3 - traits.hardness)
            case .pale: 0.2 + 1.1 * traits.calm
            case .rainbow: 0.7
            }
        }

        /// The support's and the accent's turns from the dominant in degrees, each a middle and how
        /// far the draw takes it either way.
        fileprivate var turns: (support: SIMD2<Float>, accent: SIMD2<Float>) {
            switch self {
            case .one: (SIMD2(30, 8), SIMD2(-26, 8))
            case .neighbors: (SIMD2(52, 14), SIMD2(-48, 14))
            case .spark: (SIMD2(32, 12), SIMD2(178, 24))
            case .opposed: (SIMD2(150, 18), SIMD2(68, 14))
            case .wide: (SIMD2(88, 16), SIMD2(-98, 16))
            case .pale: (SIMD2(56, 20), SIMD2(-64, 16))
            case .rainbow: (SIMD2(120, 10), SIMD2(-120, 10))
            }
        }

        /// The dominant's, the support's and the accent's saturation, as a share of the most.
        fileprivate var vivid: SIMD3<Float> {
            switch self {
            case .one: SIMD3(0.88, 0.95, 0.4)
            case .neighbors, .wide, .rainbow: SIMD3(0.8, 0.92, 1)
            case .spark, .opposed: SIMD3(0.84, 0.88, 1)
            case .pale: SIMD3(0.5, 0.95, 0.9)
            }
        }

        /// The light of the support against the dominant's: one hue parts by light and dark.
        fileprivate var supportLight: Float { self == .one ? 0.3 : 1 }

        /// The lit tone's saturation: one hue goes from pale to deep across a body.
        fileprivate var litVivid: Float { self == .one ? 0.4 : vivid.y }

        /// How far the palettes' colors show through a body's tones: one hue has only its tones to
        /// give a body depth.
        fileprivate var shows: Float { self == .one ? 0 : self == .rainbow ? 1 : 0.7 }

        /// The support's and the accent's shares of the flock; the dominant has the rest.
        fileprivate var shares: SIMD2<Float> {
            switch self {
            case .one: SIMD2(0.4, 0.08)
            case .neighbors: SIMD2(0.3, 0.08)
            case .spark: SIMD2(0.26, 0.05)
            case .opposed: SIMD2(0.26, 0.05)
            case .wide: SIMD2(0.28, 0.08)
            case .pale: SIMD2(0.32, 0.06)
            case .rainbow: SIMD2(0.33, 0.1)
            }
        }
    }

    /// Where the dominant sits, 0 to 1 around the wheel the base hue runs on.
    package var home: Float
    /// The kind and its details in one number, 0 to 1, so a gene holds a scheme.
    package var draw: Float

    init(home: Float, draw: Float) {
        (self.home, self.draw) = (home, draw)
    }

    /// The scheme of a track of `traits`, drawn from three numbers of its seed: any home on the
    /// wheel, the kind by the character's weights, seldom `last` again, and its details.
    init(
        traits: TrackCharacter.Traits, home: Float, kind: Float, detail: Float,
        after last: Kind? = nil
    ) {
        let weights = Kind.allCases.map { $0.weight(traits) * ($0 == last ? Self.again : 1) }
        var left = kind * weights.reduce(0, +)
        var picked = 0
        while picked < weights.count - 1, left >= weights[picked] {
            left -= weights[picked]
            picked += 1
        }
        self.init(
            home: Self.home(atAngle: home * 360),
            draw: (Float(picked) + 0.98 * detail + 0.01) / Float(weights.count))
    }

    /// How likely a kind is to be drawn after itself, as a share of its weight.
    private static let again: Float = 0.2

    private var place: Float { min(max(draw, 0), 0.9999) * Float(Kind.allCases.count) }
    package var kind: Kind { Kind(rawValue: Int(place))! }
    /// The share of the kind's draw left for its details.
    private var detail: Float { place - place.rounded(.down) }

    /// Which way round the wheel the support lies.
    fileprivate var side: Float { detail < 0.5 ? 1 : -1 }

    package var description: String {
        String(format: "\(kind) from %.0f°", home * 360)
    }

    /// How far the key moves the home, in turns, over the circle of fifths.
    static let keyArc: Float = 0.12

    /// The home in the key of `tonic`, nil for none known.
    func home(tonic: Int?) -> Float {
        let turned = home + (tonic.map { PitchMap.hue(ofClass: $0) - 0.5 } ?? 0) * Self.keyArc
        return turned - turned.rounded(.down)
    }

    /// How far from the home to its deep tone's and its lit tone's hue the timbre's ends lie: the
    /// base hue turns the whole scheme, so at the tones' own hues the scheme would leave its home.
    static let endReach: Float = 0.35

    /// The hues a cool and a warm sound lean to, in place of blue and orange: some of the way to
    /// the deep tone and to the lit one.
    var ends: (cool: Float, warm: Float) {
        let colors = colors(hue: home, saturation: 1)
        func end(_ color: SIMD3<Float>) -> Float {
            KeyHue.glide(home, toward: Self.wheelHue(color), share: Self.endReach)
        }
        return (end(colors.deep), end(colors.lit))
    }

    // MARK: The colors

    /// The colors at one frame, in the linear light the particles are lit in.
    package struct Colors: Equatable, Sendable {
        package var dominant = SIMD3<Float>.zero
        package var support = SIMD3<Float>.zero
        package var accent = SIMD3<Float>.zero
        package var deep = SIMD3<Float>.zero
        /// Halfway from the dominant to the support round the wheel, so a run from one to the
        /// other passes a color and not the gray between them.
        package var way = SIMD3<Float>.zero
        /// The tone of a body's lit side, the deep one's opposite: the support, or as far toward
        /// it as a light goes without graying what it falls on.
        package var lit = SIMD3<Float>.zero
        /// The support's and the accent's shares.
        package var shares = SIMD2<Float>.zero
        /// How far the palettes' colors show through a body's tones.
        package var shows: Float = 0
        /// How far the colors run round the whole wheel, 0 to 1.
        package var rainbow: Float = 0

        /// `share` of the way to `other`.
        package func mixed(toward other: Colors, share: Float) -> Colors {
            func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a + (b - a) * share }
            return Colors(
                dominant: mix(dominant, other.dominant), support: mix(support, other.support),
                accent: mix(accent, other.accent), deep: mix(deep, other.deep),
                way: mix(way, other.way), lit: mix(lit, other.lit),
                shares: shares + (other.shares - shares) * share,
                shows: shows + (other.shows - shows) * share,
                rainbow: rainbow + (other.rainbow - rainbow) * share)
        }

        /// The color orb `index` has, the dominant's most often.
        package func orb(_ index: Int) -> SIMD3<Float> {
            [dominant, way, dominant, support, deep, dominant, accent, way][index % 8]
        }
    }

    /// The most degrees the lit tone lies from the dominant.
    private static let widestTone: Float = 72

    /// The scheme with its dominant at `hue`, 0 to 1 around the wheel, at `saturation`.
    package func colors(hue: Float, saturation: Float) -> Colors {
        let kind = kind
        // Three numbers of the detail, each running smoothly up and down as it moves, so a small
        // move of the gene is a small move of the colors.
        func roll(_ turns: Float, _ start: Float) -> Float {
            sin(2 * .pi * (turns * detail + start))
        }
        let base = Self.clear(Self.angle(ofWheelHue: hue))
        let support = side * (kind.turns.support.x + kind.turns.support.y * roll(3, 0.1))
        let accent = side * (kind.turns.accent.x + kind.turns.accent.y * roll(5, 0.4))
        let vivid = kind.vivid * min(saturation / Float(Tune.saturation.defaultValue), 1.05)
        let light = 1 + 0.12 * roll(4, 0.7)
        let dominant = vivid.x * (1 + 0.1 * roll(2, 0.2))
        let deepAngle = Self.deepened(base)
        return Colors(
            dominant: Self.pigment(base, vivid: dominant) * light,
            support: Self.pigment(base + support, vivid: vivid.y) * kind.supportLight,
            accent: Self.pigment(base + accent, vivid: vivid.z) * 1.25,
            deep: Self.pigment(deepAngle, vivid: max(vivid.x, 0.9)) * 0.5,
            way: Self.pigment(base + support / 2, vivid: max(vivid.x, vivid.y))
                * (0.5 + 0.5 * kind.supportLight),
            lit: Self.pigment(
                base + min(max(support, -Self.widestTone), Self.widestTone), vivid: kind.litVivid),
            shares: kind.shares, shows: kind.shows, rainbow: kind == .rainbow ? 1 : 0)
    }

    // MARK: OKLab

    /// Linear Display P3, which the picture is in, to OKLab's cones, and those to its axes.
    private static let cones = simd_float3x3(rows: [
        SIMD3(0.4813798544, 0.4621183697, 0.0565017758),
        SIMD3(0.2288319449, 0.6532168128, 0.1179512422),
        SIMD3(0.0839457557, 0.2241652689, 0.6918889754),
    ])
    private static let axes = simd_float3x3(rows: [
        SIMD3(0.2104542553, 0.7936177850, -0.0040720468),
        SIMD3(1.9779984951, -2.4285922050, 0.4505937099),
        SIMD3(0.0259040371, 0.7827717662, -0.8086757660),
    ])
    private static let conesBack = cones.inverse
    private static let axesBack = axes.inverse

    static func lab(_ color: SIMD3<Float>) -> SIMD3<Float> {
        let cone = cones * color
        return axes * SIMD3(cbrt(cone.x), cbrt(cone.y), cbrt(cone.z))
    }

    static func linear(_ lab: SIMD3<Float>) -> SIMD3<Float> {
        let cone = axesBack * lab
        return simd_max(conesBack * (cone * cone * cone), .zero)
    }

    /// The most saturated colors, as OKLab, a step of the wheel each, and their hues' angles in
    /// degrees, rising from the first by one turn in all.
    private static let wheel: [(lab: SIMD3<Float>, angle: Float)] = {
        var last: Float?
        return (0...96).map { step in
            let color = lab(Orbs.linearColor(hue: Float(step) / 96, saturation: 1))
            var angle = atan2(color.z, color.y) * 180 / .pi
            while let last, angle < last - 1 { angle += 360 }
            last = angle
            return (color, angle)
        }
    }()

    /// The OKLab angle, in degrees, of `hue` on the wheel the base hue runs on.
    static func angle(ofWheelHue hue: Float) -> Float {
        let place = (hue - hue.rounded(.down)) * Float(wheel.count - 1)
        let index = min(Int(place), wheel.count - 2)
        let from = wheel[index].angle
        return from + (wheel[index + 1].angle - from) * (place - Float(index))
    }

    /// Where on the wheel the base hue runs on the OKLab `angle` lies.
    static func home(atAngle angle: Float) -> Float {
        let (place, share) = Self.place(ofAngle: angle)
        return (Float(place) + share) / Float(wheel.count - 1)
    }

    /// The step of the wheel before `angle`, and how far to the next.
    private static func place(ofAngle angle: Float) -> (Int, Float) {
        let first = wheel[0].angle
        let wrapped = angle - 360 * ((angle - first) / 360).rounded(.down)
        let after = min(max(wheel.firstIndex { $0.angle > wrapped } ?? 0, 1), wheel.count - 1)
        let (from, to) = (wheel[after - 1].angle, wheel[after].angle)
        return (after - 1, min(max((wrapped - from) / max(to - from, 1e-3), 0), 1))
    }

    /// The hue of `color` on the wheel the base hue runs on.
    package static func wheelHue(_ color: SIMD3<Float>) -> Float {
        let (high, low) = (color.max(), color.min())
        guard high - low > 1e-6 else { return 0 }
        // The wheel is in light encoded by a curve, which `linearColor`'s cubic is close to.
        let coded = simd_float3(
            cbrtCoded(color.x / high), cbrtCoded(color.y / high), cbrtCoded(color.z / high))
        let gap = max(coded.max() - coded.min(), 1e-6)
        let sixth: Float =
            coded.x >= coded.y && coded.x >= coded.z
            ? (coded.y - coded.z) / gap
            : coded.y >= coded.z ? 2 + (coded.z - coded.x) / gap : 4 + (coded.x - coded.y) / gap
        let hue = sixth / 6
        return hue - hue.rounded(.down)
    }

    private static func cbrtCoded(_ value: Float) -> Float { pow(max(value, 0), 1 / 2.4) }

    /// A color of the hue at `angle` as saturated as `vivid`, 0 to 1. What a hue needs to look good
    /// is judged by eye: neon green is passed by quickly and never at its whole, and yellows give
    /// some of their light to the blues, so no hue outshines the rest by being itself.
    static func pigment(_ angle: Float, vivid: Float) -> SIMD3<Float> {
        let gap = angle - 142 - 360 * ((angle - 142) / 360).rounded()
        let near = exp(-(gap / 26) * (gap / 26))
        let turned = angle + 0.7 * gap * near
        let (place, share) = place(ofAngle: turned)
        let (from, to) = (wheel[place], wheel[place + 1])
        var color = from.lab + (to.lab - from.lab) * share
        let strength = min(vivid, 1) * (1 - 0.18 * near)
        color.y *= strength
        color.z *= strength
        color.x += (0.97 - color.x) * 0.45 * (1 - strength)
        let light = linear(color)
        let luma = simd_dot(light, SIMD3(0.2289746, 0.6917385, 0.0792869))
        return light * min(max(pow(0.35 / max(luma, 1e-3), 0.3), 0.72), 1.35)
    }

    /// The angle of the deep tone under a color at `angle`: toward red under a yellow, toward blue
    /// under a green and toward violet under a rose, since a dark yellow reads as olive.
    static func deepened(_ angle: Float) -> Float {
        let x = angle - 360 * ((angle - 30) / 360).rounded(.down)
        return x <= 112
            ? x + 30 * sin(.pi * (x - 112) / 82)
            : x <= 275
                ? x + 38 * sin(.pi * (x - 112) / 163) : x + 16 * sin(.pi * (x - 332) / 58)
    }

    /// The angle a dominant at `angle` takes: past the greenish yellows quickly, to a gold or a
    /// lime, since a body's faint parts in one read as olive.
    private static func clear(_ angle: Float) -> Float {
        let gap = angle - 107 - 360 * ((angle - 107) / 360).rounded()
        return angle + 0.8 * gap * exp(-(gap / 16) * (gap / 16))
    }

    /// `color` as a light that tones a body, its brightest channel 1: as saturated as it can be
    /// while it has `least` of a white's light, since a pure blue would take the body's light with
    /// it.
    package static func tone(_ color: SIMD3<Float>, least: Float) -> SIMD3<Float> {
        let high = color / max(color.max(), 1e-4)
        let luma = simd_dot(high, SIMD3(0.2289746, 0.6917385, 0.0792869))
        guard luma < least else { return high }
        return high + (1 - high) * ((least - luma) / (1 - luma))
    }
}

/// The scheme's colors as the picture has them: a new scheme comes in over some seconds from the
/// colors shown, while the hue's own moves, eased already, turn the dominant at once and the other
/// colors after it. A drum turns the hue by a few degrees, which near green, passed by quickly,
/// would swing the others through a sixth of the wheel and back.
package struct ColorSchemeShow: Sendable {
    /// The seconds the other colors take to follow the dominant.
    static let followSeconds: Float = 0.8
    /// The seconds a new scheme takes.
    static let easeSeconds: Float = 6
    package private(set) var colors = ColorScheme.Colors()
    private var scheme: ColorScheme?
    private var from: ColorScheme.Colors?
    private var followed: ColorScheme.Colors?
    private var since: Float = 0

    package init() {}

    /// A frame of `dt` with `scheme`, its dominant at `hue`.
    package mutating func step(
        _ scheme: ColorScheme, hue: Float, saturation: Float, dt: Float
    ) {
        // A gene easing in moves the scheme a little each frame; only another scheme crosses.
        if let was = self.scheme,
            was.kind != scheme.kind || was.side != scheme.side
                || abs(was.draw - scheme.draw) > 0.02
                || abs(KeyHue.wrapped(was.home - scheme.home)) > 0.02
        {
            (from, since) = (colors, 0)
        }
        self.scheme = scheme
        let turned = scheme.colors(hue: hue, saturation: saturation)
        let followed = self.followed ?? turned
        var goal = followed.mixed(
            toward: turned, share: SongCues.share(dt, Self.followSeconds))
        // A new scheme's own colors: `from` eases them in.
        if from != nil, since == 0 { goal = turned }
        goal.dominant = turned.dominant
        self.followed = goal
        guard let from else {
            colors = goal
            return
        }
        since += dt
        colors = from.mixed(toward: goal, share: Self.eased(since))
        if since >= Self.easeSeconds { self.from = nil }
    }

    /// The colors `seconds` from now, as far as a scheme still coming in tells them.
    package func colors(in seconds: Float) -> ColorScheme.Colors {
        guard let from, let followed else { return colors }
        return from.mixed(toward: followed, share: Self.eased(since + seconds))
    }

    private static func eased(_ seconds: Float) -> Float {
        let x = min(seconds / easeSeconds, 1)
        return x * x * (3 - 2 * x)
    }
}

/// Where the scheme sits on the wheel as the hue follows it, gliding to a new scheme's or a new
/// key's, so no change of track or seek moves the hue in one frame.
struct ColorSchemePlace: Sendable {
    static let glideSeconds: Float = 1.5
    /// How far the base hue, left to wander, may go from the home, in turns: the picture's colors
    /// drift without leaving the scheme.
    static let wander: Float = 0.15
    /// The home, the key's place beside it, and the timbre's ends.
    private(set) var home: Float = 0
    private(set) var key: Float = 0
    private(set) var cool: Float = 0
    var warm: Float { cool + span }
    /// From the cool end to the warm, eased as a way and not as two hues, whose shorter way round
    /// would flip where they pass opposite.
    private var span: Float = 0
    private var started = false

    /// The first scheme comes in over `glideSeconds` from the frame's `hue` and `color` with none.
    private(set) var presence: Float = 0

    mutating func step(
        toward scheme: ColorScheme, tonic: Int?, from hue: Float, _ color: Colorist.Frame, dt: Float
    ) {
        if !started {
            (home, key, cool) = (hue, color.keyHue, color.coolHue)
            span = KeyHue.wrapped(color.warmHue - color.coolHue)
            started = true
        }
        presence = min(presence + dt / Self.glideSeconds, 1)
        let share = SongCues.share(dt, Self.glideSeconds)
        let ends = scheme.ends
        home = KeyHue.glide(home, toward: scheme.home, share: share)
        key = KeyHue.glide(key, toward: scheme.home(tonic: tonic), share: share)
        cool = KeyHue.glide(cool, toward: ends.cool, share: share)
        span += (KeyHue.wrapped(ends.warm - ends.cool) - span) * share
    }

    /// How far from the home a pitch turns the scheme, against its own hue's distance: a tune
    /// carries the colors along with it and leaves them the scheme's.
    static let pitchReach: Float = 0.8

    /// The hue a pitch's own `hue` leads to under a scheme.
    func led(_ hue: Float) -> Float {
        let share = (1 - Self.pitchReach) * presence
        return KeyHue.glide(hue, toward: home, share: share)
    }

    /// `hue` held near the home, by the sine of the gap, so it never jumps opposite.
    func held(_ hue: Float) -> Float {
        let near = home + Self.wander * sin(2 * .pi * (hue - home))
        return near - near.rounded(.down)
    }
}

/// The scheme's side of `Director`.
extension Director {
    /// The scheme on screen, nil at Color Schemes 0: the one the panel or the audition holds, or
    /// the last drawn.
    func scheme(_ base: TuningValues) -> ColorScheme? {
        guard base.float(.colorSchemes) > 0 else { return nil }
        let draw = base.float(.schemeDraw)
        return draw > 0
            ? ColorScheme(home: base.float(.schemeHue), draw: draw)
            : schemeWalk.scheme ?? cast?.scheme
    }

    /// Draws the next scheme where one is due, at the map's `position`, nil with none.
    private mutating func walkSchemes(
        at position: Double?, began: Bool, _ base: TuningValues, _ dt: Float
    ) {
        guard base.float(.colorSchemes) > 0, base.float(.schemeDraw) == 0,
            let opening = cast?.scheme
        else { return }
        let changes = schemeWalk.changes
        let next = schemeWalk.step(
            SchemeWalk.Moment(
                opening: opening, traits: character.traits, seed: trackSeed,
                section: position.flatMap { at in plan.map { $0.map.section(at: at) } },
                looks: looks.changes, bar: began && clock.beats % Self.barBeats == 0),
            dt: dt)
        if schemeWalk.changes > changes {
            note("colors: \(schemeWalk.isFree ? "the palettes' own" : next.description)")
        }
    }

    /// How much of the intensity's white two palettes mixing leave out.
    static let mixWhite: Float = 0.7

    /// Gives `direction` its scheme, and the timbre's two ends from it.
    mutating func stepScheme(
        _ direction: inout Direction, at position: Double?, began: Bool, base: TuningValues,
        dt: Float
    ) {
        walkSchemes(at: position, began: began, base, dt)
        guard let scheme = scheme(base) else {
            schemePlace = ColorSchemePlace()
            return
        }
        schemePlace.step(
            toward: scheme, tonic: colorist.key.tonic, from: direction.baseHue, direction.color,
            dt: dt)
        let held = base.float(.schemeDraw) > 0 ? 1 : schemeWalk.held
        let share = base.float(.colorSchemes) * schemePlace.presence * held
        (direction.scheme, direction.schemeShare) = (scheme, share)
        // Two palettes mixing are pale enough by themselves without the drift's paler side and the
        // intensity's white, which ease back in as the mix ends.
        let mixing = direction.look.palettesMixing * share
        direction.whiteness *= 1 - Self.mixWhite * mixing
        direction.saturation += mixing * max(base.float(.saturation) - direction.saturation, 0)
        direction.color.coolHue = KeyHue.glide(
            Colorist.coolHue, toward: schemePlace.cool, share: share)
        direction.color.warmHue = KeyHue.glide(
            Colorist.warmHue, toward: schemePlace.warm, share: share)
        // Mixed as points on the wheel, so the share never moves it the other way round.
        let from = 2 * Float.pi * direction.baseHue
        let to = 2 * Float.pi * schemePlace.held(direction.baseHue)
        let mixed =
            atan2(
                (1 - share) * sin(from) + share * sin(to),
                (1 - share) * cos(from) + share * cos(to)) / (2 * .pi)
        direction.baseHue = mixed - mixed.rounded(.down)
        direction.color.keyHue = KeyHue.glide(
            direction.color.keyHue, toward: schemePlace.key, share: share)
    }
}
