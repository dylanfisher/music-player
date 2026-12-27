import Analysis
import Foundation
import simd

/// What a section's change moves before it moves the form (ADR 0645, plan entry 39 C). The owner: "i'd
/// much rather see the scene slowly assemble and morph shapes, rather than spin and change into a new
/// shape quickly".
///
/// Each section has a place on eight pressures that the flock already answers: how many leave the body
/// and how often something new is given them, how the flock lines up, how far it spreads, the light, the
/// hue, and which parts of the music the body hears most. A section's change moves them from where they
/// were, as far as the music turned, some of them much and some hardly at all, by the track's own
/// leanings; a section that returns has the place it had. A new form is offered by chance, by how far
/// the music turned and how much it has turned since the last one, so a small turn mostly keeps the form
/// and one form may last a track. Nothing here says which pressure answers which music.
///
/// The places are laid from the map and the seed alone, so a seek finds the same. Under Scene Pressures,
/// at 0 of which every section offers a form. Values in, values out.
struct ScenePressures {
    enum Pressure: Int, CaseIterable {
        /// How many may leave the body (`Tempers`), and how often and how readily tempers are given.
        case leaving, giving
        /// How far a patch in line keeps in line: Local Order.
        case order
        case spread, light, hue
        /// The bass's share of the body over the drums', and a line's and the voice's over both
        /// (`Listening`).
        case low, sung
    }

    /// A place on each pressure, -1 to 1, by `Pressure`'s order.
    typealias Place = SIMD8<Float>
    /// What is heard over a stretch: with a map its intensity, its low bands, its onsets, and how
    /// strong the voice, the lines, the bass and the drums are.
    typealias Heard = SIMD8<Float>

    /// A section as laid: how far the music turned into it, 0 to 1, and its place.
    struct Laid: Equatable {
        var turn: Float
        var place: Place
        var heard: Heard
    }

    /// The distance between two stretches at which the music has turned a little and wholly.
    static let turns: ClosedRange<Float> = 0.04...0.7
    /// The onsets a second that count as much as a whole intensity.
    static let onsets: Float = 10
    /// What a part coming in whole counts beside a whole intensity.
    static let parts: Float = 0.7
    /// How far a whole turn moves the place, and the power by which a smaller one moves it less.
    static let step: Float = 1.7
    static let stepPower: Float = 0.6
    /// How much of a turn's way the music's rise or fall sets by the track's leaning; the rest is by lot.
    static let led: Float = 0.8
    /// The share of a turn by which the place goes back to the track's own.
    static let homing: Float = 0.3
    /// How likely a form is offered: how keen a track is on a new one, and what the turns since the last
    /// one count for beside the one now.
    static let keen: ClosedRange<Float> = 1.4...2.6
    static let owedShare: Float = 0.35
    /// The seconds of music with no turn that count as a whole one.
    static let owedSeconds: Float = 240
    /// The stretch read for a turn inside a section, and the bars a change of another axis takes in a form
    /// that stays, on hard music and gentle.
    static let window = 12.0
    static let axisBars: ClosedRange<Float> = 2...6
    /// How large `SceneShift` answers a whole turn that the intensity alone doesn't show.
    static let answered: Float = 0.7
    /// The seconds the place shown follows over.
    static let easeSeconds: Float = 2.5
    /// What a whole pressure moves: the leanings' sum in `Tempers`, the octaves of the tempers' giving,
    /// Local Order, the spread, the light's stops, the hue in turns, and the octaves of a part's share.
    static let leaves: Float = 0.32
    static let gives: Float = 1
    static let orders: Float = 0.9
    static let spreads: Float = 0.12
    static let stops: Float = 0.4
    static let hues: Float = 0.12
    static let shares: Float = 1.2
    private static let salt: UInt32 = 0x0645_5CE1

    /// The place shown now, eased, and what it eases to.
    private(set) var shown = Place.zero
    private(set) var aim = Place.zero
    /// How far the music has turned since the form on screen came in, in whole turns.
    private(set) var owed: Float = 0
    /// The last form that isn't free or a takeover, and how the music was when one was last asked for or
    /// a section started.
    private(set) var formed: Formation?
    private var form: Formation?
    private var asked: (heard: Heard, seconds: Float)?
    /// The last turn asked about that no section started.
    private(set) var lastTurn: Float = 0
    private var laid: [Laid] = []
    private var laidFor: (seed: UInt32, roots: [Int?], bars: Int)?
    private var section: Int?

    /// How far the music turned between two stretches, 0 to 1.
    static func turn(from: Heard, to: Heard) -> Float {
        // Even all along, so a small turn is a small one and not none.
        min(
            max(
                (simd_distance(from, to) - turns.lowerBound)
                    / (turns.upperBound - turns.lowerBound), 0), 1)
    }

    /// What is heard from `start` to `end` of `plan`'s map.
    static func heard(_ plan: SongPlan, from start: Double, to end: Double) -> Heard {
        let times = stride(from: start, to: max(end, start + 0.5), by: 0.5)
        var sum = SIMD3<Float>.zero
        var count: Float = 0
        for time in times {
            let frame = plan.map.frame(at: time)
            sum += SIMD3(frame.intensity, frame.low, min(frame.onsetRate / onsets, 1))
            count += 1
        }
        sum /= max(count, 1)
        var parts = SIMD4<Float>.zero
        if let claims = plan.partClaims, let first = claims.bar(at: start),
            let last = claims.bar(at: max(end - 0.5, start))
        {
            for bar in first...max(first, last) {
                func strength(_ part: PartClaims.Part) -> Float {
                    claims.strengths[bar][part.rawValue]
                }
                parts += SIMD4(
                    strength(.voice), max(strength(.line), strength(.piano), strength(.synth)),
                    strength(.bass), strength(.drums))
            }
            parts /= Float(max(last - first, 0) + 1)
        }
        return Heard(lowHalf: SIMD4(sum, 0), highHalf: Self.parts * parts)
    }

    private static func random(_ seed: UInt32, _ number: Int) -> SeededRandom {
        SeededRandom(seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: number) &* 0x9E37_79B9))
    }

    /// Where the track of `seed` has its pressures when nothing has moved them, how far each may go from
    /// there, and which way each goes as the music rises.
    static func leanings(_ seed: UInt32) -> (home: Place, reach: Place, rise: Place) {
        var random = random(seed, -1)
        var (home, reach, rise) = (Place.zero, Place.zero, Place.zero)
        for lane in 0..<Place.scalarCount {
            home[lane] = 0.7 * (random.next() - 0.5)
            reach[lane] = 0.35 + 0.65 * random.next()
            rise[lane] = 2 * random.next() - 1
        }
        // A louder part is never the darker for it.
        rise[Pressure.light.rawValue] = 0.4 + 0.6 * abs(rise[Pressure.light.rawValue])
        return (home, reach, rise)
    }

    /// The place a turn of size `turn` goes to from `place`, as the music `rises`, -1 to 1.
    static func moved(
        _ place: Place, turn: Float, rises: Float, seed: UInt32, _ random: inout SeededRandom
    ) -> Place {
        let (home, reach, rise) = leanings(seed)
        guard turn > 0 else { return place }
        // By lot, most of it on a few of them, so one turn is told by the light and the next by the flocks.
        var way = Place.zero
        for lane in 0..<Place.scalarCount {
            let lot = 2 * random.next() - 1
            way[lane] = lot * lot * lot + led * rises * rise[lane]
        }
        way *= reach / max(simd_length(way), 1e-3)
        var place = place + homing * turn * (home - place) + step * pow(turn, stepPower) * way
        // Past an end it comes back in, so a turn there moves it too.
        for lane in 0..<Place.scalarCount {
            if place[lane] > 1 { place[lane] = 2 - place[lane] }
            if place[lane] < -1 { place[lane] = -2 - place[lane] }
        }
        return place.clamped(lowerBound: Place(repeating: -1), upperBound: Place(repeating: 1))
    }

    /// The sections of a track that hears `heard` in each, with each one's `roots`.
    static func lay(_ heard: [Heard], roots: [Int?], seed: UInt32) -> [Laid] {
        var laid: [Laid] = []
        for index in heard.indices {
            guard let last = laid.last else {
                laid.append(Laid(turn: 0, place: leanings(seed).home, heard: heard[index]))
                continue
            }
            let turn = turn(from: heard[index - 1], to: heard[index])
            var random = random(seed, index)
            let place =
                roots[index].map { laid[$0].place }
                ?? moved(
                    last.place, turn: turn, rises: rises(heard[index - 1], heard[index]),
                    seed: seed, &random)
            laid.append(Laid(turn: turn, place: place, heard: heard[index]))
        }
        return laid
    }

    /// How far the music rises from one stretch to another, -1 to 1.
    static func rises(_ from: Heard, _ to: Heard) -> Float {
        min(max(2 * (to[0] - from[0]), -1), 1)
    }

    /// How likely a turn of size `turn` offers the track of `seed` a new form with `owed` turned since the last.
    static func chance(turn: Float, owed: Float, seed: UInt32) -> Float {
        var random = random(seed, -2)
        let keen = keen.lowerBound + (keen.upperBound - keen.lowerBound) * random.next()
        let asks = turn + owedShare * owed
        return 1 - exp(-keen * asks * asks)
    }

    /// The sections of `plan`, laid again only for another one.
    mutating func sections(_ plan: SongPlan, seed: UInt32) -> [Laid] {
        let bars = plan.partClaims?.starts.count ?? 0
        if laidFor?.seed != seed || laidFor?.roots != plan.roots || laidFor?.bars != bars {
            laidFor = (seed, plan.roots, bars)
            laid = Self.lay(
                plan.map.sections.map {
                    Self.heard(plan, from: $0.startSeconds, to: $0.endSeconds)
                }, roots: plan.roots, seed: seed)
        }
        return laid
    }

    /// Whether the turn of `size` offers a new form, by lot number `number`. One not offered counts
    /// toward the next.
    mutating func offers(_ size: Float, seed: UInt32, number: Int, lever: Float) -> Bool {
        guard lever > 0 else { return true }
        var random = Self.random(seed, number &* 7 &+ 3)
        let chance = Self.chance(turn: size, owed: owed, seed: seed)
        if random.next() < 1 - lever * (1 - chance) { return true }
        owed += size
        return false
    }

    /// The turn from how the music was when this was last asked to `heard`, at `seconds`, which moves the
    /// place too; nil before `after` seconds have gone by since.
    mutating func ask(_ heard: Heard, at seconds: Float, after: Float, seed: UInt32) -> Float? {
        let asked = asked ?? (heard, seconds)
        if self.asked == nil { self.asked = asked }
        guard seconds - asked.seconds >= after || seconds < asked.seconds else { return nil }
        let turn = Self.turn(from: asked.heard, to: heard)
        var random = Self.random(seed, 1_000_003 &+ Int(seconds))
        aim = Self.moved(
            aim, turn: turn, rises: Self.rises(asked.heard, heard), seed: seed, &random)
        self.asked = (heard, seconds)
        lastTurn = turn
        return turn
    }

    /// Steps `dt` in section `section` of `laid`, nil with no map, with `form` on screen. Returns how far
    /// the hue goes over this step, in turns.
    mutating func step(
        section: Int?, laid: [Laid], form: Formation, seconds: Float, seed: UInt32, lever: Float,
        dt: Float
    ) -> Float {
        guard lever > 0 || shown != .zero else {
            self = ScenePressures()
            return 0
        }
        if form != self.form {
            // A form that comes back after a free look is the one it was.
            if !Formation.free.contains(form), form != .takeover, form != formed {
                (formed, owed) = (form, 0)
            }
            self.form = form
        }
        owed += dt / Self.owedSeconds
        if let section, laid.indices.contains(section) {
            if section != self.section {
                (aim, asked) = (laid[section].place, (laid[section].heard, seconds))
            }
        } else if self.section != nil || aim == .zero {
            aim = Self.leanings(seed).home
        }
        self.section = section
        let hue = shown[Pressure.hue.rawValue]
        shown += (min(lever, 1) * aim - shown) * SongCues.share(dt, Self.easeSeconds)
        if lever == 0, simd_abs(shown).max() < 1e-4 { shown = .zero }
        return Self.hues * (shown[Pressure.hue.rawValue] - hue)
    }

    subscript(pressure: Pressure) -> Float { shown[pressure.rawValue] }

    /// What the tempers take: what is added to the leanings of how many leave, and what their giving is
    /// multiplied by.
    var tempers: (leaves: Float, gives: Float) {
        shown == .zero
            ? (0, 1) : (Self.leaves * self[.leaving], exp2(Self.gives * self[.giving]))
    }

    /// Lays the order, the spread and the light on `direction`.
    func apply(to direction: inout Direction) {
        direction.pressed = simd_abs(shown).max()
        guard shown != .zero else { return }
        direction.localOrder = min(
            max(direction.localOrder - Self.orders * self[.order], -2), 2)
        direction.spread = min(max(direction.spread + Self.spreads * self[.spread], 0), 1)
        direction.light *= exp2(Self.stops * self[.light])
    }

    /// `shares` of the body, by `Listening.Part`'s order, as the pressures lean them.
    func leaned(_ shares: SIMD4<Float>) -> SIMD4<Float> {
        guard shown != .zero else { return shares }
        let (low, sung) = (Self.shares * self[.low], Self.shares * self[.sung])
        let leaned = shares * SIMD4(exp2(low), exp2(-low), exp2(sung), exp2(sung))
        return leaned.sum() > 0 ? leaned / leaned.sum() : shares
    }
}

extension Director {
    /// How the music is now: `ScenePressures.window` of the map before `position`, or with none, the
    /// intensity, the hardness, the pace and the calm of the part heard.
    private func heardNow(at position: Double?) -> ScenePressures.Heard {
        if let plan, let position {
            return ScenePressures.heard(
                plan, from: max(position - ScenePressures.window, 0), to: position)
        }
        let traits = part.mixed(character.traits)
        return ScenePressures.Heard(
            intensity.value, 0, 0, 0, traits.hardness, traits.pace, traits.calm, 0)
    }

    /// Steps the pressures into `direction` at the map's `position`. Out of line, so `step`'s frame stays
    /// small.
    @inline(never) mutating func stepPressures(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.scenePressures)
        let plan = position == nil || lever == 0 ? nil : plan
        let hue = pressures.step(
            section: position.flatMap { at in plan.map { $0.map.section(at: at) } },
            laid: plan.map { pressures.sections($0, seed: trackSeed) } ?? [],
            form: looks.look.formation, seconds: trackSeconds, seed: trackSeed, lever: lever, dt: dt
        )
        hueJump.target += hue * hueLead.free
        pressures.apply(to: &direction)
    }

    /// Leans which parts of the music the body hears (`stepListening`).
    @inline(never) func leanListening(_ direction: inout Direction) {
        guard direction.listening != Listening.Frame() else { return }
        direction.listening.shares = pressures.leaned(direction.listening.shares)
    }

    /// Whether the last change of look kept the form, under Scene Pressures.
    @inline(never) func staysInForm(_ base: TuningValues) -> Bool {
        base.float(.scenePressures) > 0 && looks.from.formation == looks.look.formation
    }

    /// `size`, a turn of the intensity into `section` as `SceneShift` answers it, or how far the music as a
    /// whole turned where that is more.
    @inline(never) mutating func shiftSize(
        _ size: Float, into section: Int, _ base: TuningValues
    ) -> Float {
        let lever = base.float(.scenePressures)
        guard lever > 0, let plan else { return size }
        let laid = pressures.sections(plan, seed: trackSeed)
        let turned = lever * ScenePressures.answered * laid[section].turn
        guard turned > abs(size) else { return size }
        return laid[section].heard[0] < laid[section - 1].heard[0] ? -turned : turned
    }

    /// How far the pressures choose between a new form and the one on screen: Scene Pressures, but 0 where
    /// the panel holds the form, which leaves a change only the look's other axes.
    private func offering(_ base: TuningValues) -> Float {
        LookFrame.fixedLook(base).formation == .director ? base.float(.scenePressures) : 0
    }

    /// Whether section `index` offers a new form. One always does to a free look, which is no form to keep:
    /// held, it only runs its time out a little later.
    @inline(never) mutating func offersForm(section index: Int, _ base: TuningValues) -> Bool {
        let lever = offering(base)
        guard lever > 0, let plan, !Formation.free.contains(looks.look.formation) else {
            return true
        }
        let laid = pressures.sections(plan, seed: trackSeed)[index]
        let offered = pressures.offers(laid.turn, seed: trackSeed, number: index, lever: lever)
        note(
            String(
                format: "pressures: section %d turned %.2f, %@", index + 1, laid.turn,
                offered ? "a new form offered" : "the form stays"))
        return offered
    }

    /// Whether a new form is offered inside a section, or with no map, `after` seconds at least since
    /// this was last asked; nil before that. Always to a free look on screen, but where one goes home.
    @inline(never) mutating func offersForm(
        at position: Double?, after: Float, _ base: TuningValues, home: Bool = false
    ) -> Bool? {
        let lever = offering(base)
        guard lever > 0 else { return true }
        guard
            let turn = pressures.ask(
                heardNow(at: position), at: trackSeconds, after: after, seed: trackSeed)
        else { return nil }
        guard home || !Formation.free.contains(looks.look.formation) else { return true }
        return pressures.offers(
            turn, seed: trackSeed, number: 100 &+ Int(trackSeconds), lever: lever)
    }

    /// A turn of size `turn` in a form that stays: `returning`'s other axes where the section was heard
    /// before, else by chance, the likelier the larger the turn, one of them. Returns whether any changed.
    @inline(never) mutating func turnWithin(
        _ turn: Float, returning: Look? = nil, base: TuningValues, hidden: Bool,
        stream: SeededRandom
    ) -> Bool {
        var stream = stream
        guard returning != nil || stream.next() < turn else { return false }
        let bars =
            ScenePressures.axisBars.lowerBound
            + (ScenePressures.axisBars.upperBound - ScenePressures.axisBars.lowerBound) * gentle
        let seconds = bars * Float(Self.barBeats) * clock.beatSeconds
        var kept = returning
        kept?.formation = looks.look.formation
        return changeLook(
            kept == nil ? .cut : .recall, over: seconds, base: base, hidden: hidden,
            recalling: kept,
            stream: stream, quick: true)
    }

    /// A change of formation where no section starts, `after` seconds at least since one was last asked
    /// for, or the form that stays turned within. Returns whether the look changed.
    @inline(never) mutating func changeOrTurn(
        over seconds: Float, base: TuningValues, hidden: Bool, mingle: Bool = false,
        at position: Double? = nil, after: Float = 0
    ) -> Bool {
        guard !hidden, let offered = offersForm(at: position, after: after, base) else {
            return false
        }
        guard !offered else {
            return changeLook(.section, over: seconds, base: base, mingle: mingle)
        }
        return turnWithin(
            pressures.lastTurn, base: base, hidden: false,
            stream: SeededRandom(seed: trackSeed &+ UInt32(truncatingIfNeeded: clock.beats)))
    }

    /// The form on screen, or the one a free look came from, where the free flock's time asks for a change
    /// and no new form is offered: a relay's choice (`ShapeRelay.Choice`), so the director's own draws
    /// stay as they were, and so does a free look it picks.
    @inline(never) mutating func heldForm(
        _ reason: LookDirector.Reason, among: [Formation]?, base: TuningValues
    ) -> ShapeRelay.Choice? {
        guard reason == .share, among == nil, offering(base) > 0,
            let formed = pressures.formed, looks.isReady(formed, mingle: true),
            LookDirector.weight(formed, character.traits) > 0,
            castInUse(base)?.formations.contains(formed) != false
        else { return nil }
        guard offersForm(at: plan?.position, after: 0, base, home: true) == false else {
            return nil
        }
        return ShapeRelay.Choice(
            formation: formed, palette: nil, seconds: ShapeRelay.seconds(beat: clock.beatSeconds),
            cells: SeededRandom(seed: trackSeed))
    }
}
