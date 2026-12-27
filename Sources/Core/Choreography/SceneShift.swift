import Foundation
import simd

/// A big shift shown another way (ADR 0553). Where the map's section turns and the scene stays, or
/// is only starting to assemble, the light, the color, the density or the depth answers instead,
/// sized by how far the intensity turned: the owner, on Untitled60 at 3:34, "representing this
/// change in intensity/synth via the light is excellent". Which one is drawn for each turn, by the
/// track's own leanings and never the same twice running, with a second under it on a large turn;
/// some turns get little. It comes in over seconds and ebbs over the bars after, so it never
/// flashes. Under Turn Answer; at 0 nothing changes. Values in, values out.
struct SceneShift {
    enum Way: Int, CaseIterable {
        /// Brighter on a turn up, dimmer on a turn down.
        case light
        /// The hue turned, and on a large turn another palette.
        case color
        /// The body drawn in on a turn up, and let out on a turn down.
        case density
        /// The band of focus narrowed onto the body's middle, or opened to all of it.
        case depth
    }

    /// The turn of the intensity it is sized from and at which it is whole, and the least size that
    /// shows.
    static let turns: ClosedRange<Float> = 0.05...0.4
    static let leastSize: Float = 0.1
    /// The seconds it comes in over, on fast music and on gentle, and ebbs over.
    static let into: ClosedRange<Float> = 1.2...3
    static let ebbSeconds: Float = 18
    /// The size over which a second way joins, and its share.
    static let large: Float = 0.6
    static let secondShare: Float = 0.6
    /// At a whole turn: the light's stops up and down, how far round the hue goes and the seconds
    /// it and a palette take, the spread, the orbs' pull, and the band's strength and width.
    static let stops = (up: Float(1), down: Float(-0.7))
    static let hue: ClosedRange<Float> = 0.1...0.3
    static let colorSeconds: Float = 5
    static let spread: Float = 0.16
    static let pull: Float = 0.3
    static let band: Float = 0.55
    /// How far past a turn's most a whole lead opens the light: the look it starts spreads the body
    /// thinner, which alone dims it.
    static let opens: Float = 1.8
    private static let salt: UInt32 = 0x0553_5C1F

    /// Each way's turn it eases toward, and now: signed, up over 0.
    private(set) var aims = SIMD4<Float>.zero
    private(set) var values = SIMD4<Float>.zero
    /// The hue still to turn.
    private(set) var hueLeft: Float = 0
    private(set) var last: Way?
    private var section: Int?
    private var into: Float = 2
    private var hueSeconds = SceneShift.colorSeconds

    /// How large the turn from intensity `from` to `to` is, -1 to 1.
    static func size(from: Float, to: Float) -> Float {
        let turn = to - from
        return (turn < 0 ? -1 : 1) * TrackCharacter.smooth(abs(turn), turns)
    }

    static func weight(_ way: Way, _ size: Float) -> Float {
        switch way {
        case .light: 1.3
        case .color: 0.6 + 0.5 * abs(size)
        case .density: 0.9
        case .depth: 0.7
        }
    }

    /// Takes the turn of `size` into `section`, whose draws are its own, and returns the ways
    /// drawn and whether the palette may change.
    mutating func turn(
        _ size: Float, into section: Int, gentle: Float, seed: UInt32
    ) -> (ways: [Way], palette: Bool, random: SeededRandom) {
        var random = SeededRandom(
            seed: seed ^ Self.salt ^ (UInt32(truncatingIfNeeded: section) &* 0x85EB_CA6B))
        into = Self.into.lowerBound + (Self.into.upperBound - Self.into.lowerBound) * gentle
        var ways: [Way] = []
        for share in abs(size) > Self.large ? [1, Self.secondShare] : [1] {
            let own = 0.7 + 0.5 * random.next()
            let way = LookDirector.pick(
                Way.allCases, avoiding: ways + (last.map { [$0] } ?? []), random: &random
            ) { Self.weight($0, size) * DropActs.leaning(40 + $0.rawValue, seed: seed) }
            aims[way.rawValue] = min(max(size * share * own, -1), 1)
            ways.append(way)
        }
        last = ways[0]
        if ways.contains(.color) {
            hueSeconds = Self.colorSeconds
            let turn =
                Self.hue.lowerBound + random.next() * (Self.hue.upperBound - Self.hue.lowerBound)
            hueLeft = (random.next() < 0.5 ? -1 : 1) * turn * abs(size)
        }
        return (ways, ways.contains(.color) && abs(size) > Self.large, random)
    }

    /// Opens the light and turns the hue by `size` over `seconds`, for a lead that comes in at `at`
    /// (`LeadEntrance`), whichever way a section's turn has them.
    mutating func open(_ size: Float, over seconds: Float, seed: UInt32, at: Double) {
        var random = SeededRandom(seed: seed ^ Self.salt ^ UInt32(truncatingIfNeeded: Int(at)))
        into = seconds
        aims[Way.light.rawValue] = max(aims[Way.light.rawValue], Self.opens * size)
        hueSeconds = seconds
        let turn =
            Self.hue.lowerBound + random.next() * (Self.hue.upperBound - Self.hue.lowerBound)
        hueLeft = (random.next() < 0.5 ? -1 : 1) * turn * size
    }

    /// Steps `dt` in map section `section`, nil with none or after a jump, and returns whether it
    /// was just entered.
    mutating func step(section: Int?, lever: Float, dt: Float) -> Bool {
        defer { self.section = section }
        guard lever > 0 else {
            (aims, values, hueLeft) = (.zero, .zero, 0)
            return false
        }
        aims *= exp(-dt / Self.ebbSeconds)
        values += (lever * aims - values) * SongCues.share(dt, into)
        if simd_abs(values).max() < 1e-4, simd_abs(aims).max() < 1e-4 {
            (aims, values) = (.zero, .zero)
        }
        guard let section, let before = self.section else { return false }
        return section == before + 1
    }

    /// The hue to turn over this step.
    mutating func hueStep(dt: Float) -> Float {
        guard hueLeft != 0 else { return 0 }
        let step = abs(hueLeft) < 1e-4 ? hueLeft : hueLeft * SongCues.share(dt, hueSeconds)
        hueLeft -= step
        return step
    }

    /// Lays the light and the density on `direction`.
    func apply(to direction: inout Direction) {
        let (light, dense) = (values[Way.light.rawValue], values[Way.density.rawValue])
        if light != 0 {
            direction.light *= exp2(light * (light > 0 ? Self.stops.up : -Self.stops.down))
        }
        if dense != 0 {
            direction.spread = min(max(direction.spread - Self.spread * dense, 0), 1)
            direction.orbAttraction = MomentAnswer.scaled(
                direction.orbAttraction, 1 + Self.pull * dense, in: .orbAttraction)
        }
    }

    /// `frame`, the focal band's, on the body's middle and narrower by a turn up, wider and let go
    /// by one down.
    func deepened(_ frame: FocalShell.Frame) -> FocalShell.Frame {
        let depth = values[Way.depth.rawValue]
        guard depth != 0 else { return frame }
        var frame = frame
        if depth > 0 {
            frame.strength += (max(frame.strength, Self.band) - frame.strength) * depth
            frame.place *= 1 - depth
            frame.width += (FocalShell.sharpWidth - frame.width) * 0.7 * depth
        } else {
            frame.strength *= 1 + depth
            frame.width += (FocalShell.softWidth - frame.width) * -depth
        }
        return frame
    }
}

extension Director {
    /// Answers a section of the map that turns while the scene stays, at the map's `position`. A
    /// drop's section and one whose look changed quickly have theirs.
    @inline(never) mutating func stepSceneShift(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        stepPressures(&direction, at: position, base, dt)
        // Not through the answers' budget, which left a tenth of it: it stands in for a new look.
        let lever = base.float(.turnAnswer)
        let section = position.flatMap { at in plan.map { $0.map.section(at: at) } }
        let entered = sceneShift.step(section: section, lever: lever, dt: dt)
        if entered, let section, let map = plan?.map, plan?.opensWithDrop(section) != true,
            sinceLook > dt || looks.mingles || staysInForm(base), !takenOver
        {
            let size = shiftSize(
                SceneShift.size(
                    from: map.sections[section - 1].intensity, to: map.sections[section].intensity),
                into: section, base)
            if abs(size) >= SceneShift.leastSize {
                shiftScene(size, into: section, why: "section \(section + 1)", base)
            }
        }
        hueJump.target += sceneShift.hueStep(dt: dt) * hueLead.free
        sceneShift.apply(to: &direction)
    }

    /// Shows a shift of `size` in one or two ways the track's seed draws for `section`, for `why`.
    mutating func shiftScene(_ size: Float, into section: Int, why: String, _ base: TuningValues) {
        var (ways, palette, random) = sceneShift.turn(
            size, into: section, gentle: gentle, seed: trackSeed)
        if palette, looks.mingle == nil, LookFrame.fixedLook(base).palette == .director {
            let open = castInUse(base).map { [$0.home, $0.contrast] } ?? Palette.picks
            let others = open.filter {
                $0 != looks.look.palette && LookDirector.weight($0, character.traits) > 0
            }
            if !others.isEmpty {
                looks.usePalette(
                    LookDirector.pick(others, avoiding: [], random: &random) {
                        LookDirector.weight($0, character.traits)
                    }, over: SceneShift.colorSeconds)
            }
        }
        note(
            "shift: \(why)" + String(format: " by %.2f, ", size)
                + ways.map { "\($0)" }.joined(separator: " and "))
    }
}
