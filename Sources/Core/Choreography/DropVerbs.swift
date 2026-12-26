import Foundation
import simd

/// What a drop that keeps the look does to the shape besides a drop's four acts (ADR 0546, the
/// owner: "bursts into fragments, gets cut in two, explodes, compresses and then comes apart,
/// does a drastic color change, strobes"). Each is a thing the director already has, started by
/// the drop: a draw for each, weighed by its size, the shape and the track's own leanings, never
/// the same kind twice running. Doing little is one of them. Values in, values out.
struct DropVerbs {
    enum Verb: Int, CaseIterable {
        /// One of `DropActs`' own.
        case act
        /// The burst alone.
        case little
        /// Thrown into clumps that slam back (`MacroEvents.Kind.shatter`).
        case shatter
        /// Pressed into one mass that comes apart (`MacroEvents.Kind.sphere`).
        case squeeze
        /// Cut in two, which drift and close again (`CellSplit.cut`).
        case cut
        /// Dense pockets set off one after another (`Detonation`).
        case chain
        /// Another palette and hue, and the shape left alone.
        case recolor
        /// A few flashes of the flock's light, a dark spreading through its cells after each.
        case strobe

        /// What it looks like: both of a macro-event's gather the flock into one ball first.
        var kind: Verb { self == .shatter ? .squeeze : self }
    }

    /// What the weights read.
    struct Moment {
        var size: Float
        var isHeld = false
        /// Whether it comes on the turn of its cycle (`TurnHold.side`).
        var side: Float = 0
        /// How much of the look is one compact body, and how calm the part is.
        var body: Float = 0
        var calm: Float = 0
        /// How gentle the track is (`SlowChange.gentle`).
        var gentle: Float = 0
        /// How well the music's drums suit a chain (`DetonationCue.fits`).
        var drums: Float = 1
        /// The verbs that can't run now.
        var closed: Set<Verb> = []
    }

    /// The strobe: its flashes a second, at most the three that are safe for photosensitive
    /// viewers, how many, the light between them and at their height, and the seconds before
    /// another.
    static let strobeRate: Float = 2.8
    static let strobeFlashes: Float = 3
    static let strobeLight = (low: Float(0.3), high: Float(1.7))
    static let strobeRest: Float = 150
    static let strobeSize: Float = 0.7
    /// The share of a flash's turn at which its dark sets off (ADR 0607), as the light starts to
    /// fall, how deep the darks go, one of them the whole of it, and how far from the middle they
    /// start, in body radii.
    static let darkAt: Float = 0.25
    static let darkSizes: ClosedRange<Float> = 0.6...1
    static let darkPlaces: ClosedRange<Float> = 0.25...0.6
    /// How much likelier on the turn of a sure cycle a drop takes the shape apart, and less off it.
    static let turnLean: Float = 0.6
    /// The seconds a recolor eases over, and how far round the wheel it takes the hue.
    static let recolorSeconds: Float = 0.35
    static let recolorTurn: ClosedRange<Float> = 0.3...0.6
    private static let salt: UInt32 = 0x0546_5EE1

    private(set) var last: Verb?
    private var sinceStrobe = Float.infinity
    private var strobed: Float?
    /// Where each flash's dark starts and how deep it goes.
    private var darks: [SIMD4<Float>] = []
    private var single: (since: Float, size: Float)?

    var isStrobing: Bool { strobed != nil }
    var strobeRests: Bool { sinceStrobe < Self.strobeRest }

    static func weight(_ verb: Verb, _ moment: Moment) -> Float {
        let size = min(max(moment.size, 0), 1)
        if moment.closed.contains(verb) { return 0 }
        if moment.isHeld {
            // One that waits for its turn leaves the large ones to it.
            return [.act: 0.5, .little: 1, .recolor: 0.3][verb] ?? 0
        }
        // What takes the shape apart leans toward the turn, and away from a gentle track.
        let apart = (1 + turnLean * moment.side) * (1 - SlowChange.spares * moment.gentle)
        switch verb {
        case .act: return 1.8
        case .little: return 0.9 - 0.6 * size * (1 - moment.gentle)
        case .shatter: return 0.9 * size * apart
        case .squeeze: return (0.3 + 0.4 * size) * apart
        case .cut: return (0.35 + 0.65 * min(moment.body, 1)) * apart
        case .chain:
            return 0.8 * size * apart * TrackCharacter.smooth(moment.drums, DetonationCue.suited)
        case .recolor: return 0.6
        case .strobe: return size >= strobeSize ? 0.3 * (1 - moment.calm) * apart : 0
        }
    }

    /// The verb of `drop`, and the stream its own draws go on from.
    mutating func pick(
        _ drop: SongPlan.Event, _ moment: Moment, seed: UInt32
    ) -> (verb: Verb, random: SeededRandom) {
        var random = SeededRandom(
            seed: seed ^ Self.salt ^ (UInt32(truncatingIfNeeded: drop.key) &* 0x85EB_CA6B))
        let choices = Verb.allCases.filter { $0.kind != last?.kind || $0 == .act }.map {
            // Past the acts' and the views' own leanings.
            (
                $0,
                Self.weight($0, moment)
                    * DropActs.leaning(
                        DropActs.Act.allCases.count + DropActs.View.allCases.count + $0.rawValue,
                        seed: seed)
            )
        }
        var left = random.next() * choices.reduce(0) { $0 + $1.1 }
        var picked = Verb.act
        for (verb, weight) in choices where weight > 0 {
            picked = verb
            if left < weight { break }
            left -= weight
        }
        last = picked
        return (picked, random)
    }

    mutating func startTrack() { self = Self() }

    /// Starts the strobe, its darks drawn from `random`.
    mutating func flash(_ random: SeededRandom) {
        (strobed, sinceStrobe) = (0, 0)
        var random = random
        let count = Int(Self.strobeFlashes)
        let deepest = min(Int(random.next() * Float(count)), count - 1)
        var last = SIMD3<Float>.zero
        darks = (0..<count).map { index in
            var way = FormBody.unit(random.next(), random.next())
            // Each away from the one before it.
            if simd_dot(way, last) > 0 { way = -way }
            last = way
            let (sizes, places) = (Self.darkSizes, Self.darkPlaces)
            let away = places.lowerBound + (places.upperBound - places.lowerBound) * random.next()
            let size = sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * random.next()
            return SIMD4(way * away, index == deepest ? sizes.upperBound : size)
        }
    }

    /// One flash of the strobe's height times `size`, from the light there is and back to it, for a
    /// hit in a drop's run-up (`DropRunUp`). None within a flash of the last, and the strobe rests
    /// after it as after its own.
    mutating func flashOnce(_ size: Float) -> Bool {
        guard strobed == nil, single == nil else { return false }
        (single, sinceStrobe) = ((0, size), 0)
        return true
    }

    /// How far a flash has risen `into` its share of the strobe's turn, 0 to 1.
    private static func pulse(_ into: Float) -> Float {
        TrackCharacter.smooth(into, 0...0.12) * (1 - TrackCharacter.smooth(into, 0.25...0.7))
    }

    /// Steps the strobe on `direction`: each flash rises fast and falls slower, from the light
    /// there is and back to it. At `drain`, Light Drain's lever, 1 the dark between them is one
    /// that spreads from cell to cell (ADR 0607), at 0 the whole body's light goes down.
    mutating func step(_ direction: inout Direction, drain: Float, dt: Float) {
        sinceStrobe += dt
        if let (since, size) = single {
            let into = since * Self.strobeRate
            direction.light *= 1 + (Self.strobeLight.high - 1) * size * Self.pulse(into)
            single = into < 1 ? (since + dt, size) : nil
        }
        guard let since = strobed else { return }
        let phase = since * Self.strobeRate
        guard phase < Self.strobeFlashes else {
            strobed = nil
            return
        }
        let into = phase - phase.rounded(.down)
        let flash = Self.pulse(into)
        let ends =
            TrackCharacter.smooth(phase, 0...0.1)
            * (1 - TrackCharacter.smooth(phase, (Self.strobeFlashes - 0.5)...Self.strobeFlashes))
        let low = Self.strobeLight.low + (1 - Self.strobeLight.low) * drain
        let light = low + (Self.strobeLight.high - low) * flash
        direction.light *= 1 + (light - 1) * ends
        if into >= Self.darkAt, into - dt * Self.strobeRate < Self.darkAt {
            direction.strobeDrain = darks[Int(phase)]
            direction.strobeDrain.w *= drain
        }
        strobed = since + dt
    }
}

extension Director {
    /// Answers `drop`, which keeps the look, with one of `DropVerbs`, and returns whether that
    /// was in place of a drop's act.
    mutating func playVerb(_ drop: SongPlan.Event, base: TuningValues) -> Bool {
        let lever = base.float(.dropVerbs)
        guard lever > 0 else { return false }
        let beat = clock.beatSeconds
        let next = plan?.events.first { $0.seconds > drop.seconds }
        let room = next.map { Float($0.seconds - drop.seconds) } ?? .infinity
        var closed: Set<DropVerbs.Verb> = []
        if room < (MacroEvents.compressBeats + 2) * beat { closed.insert(.squeeze) }
        if room < (MacroEvents.shatterBeats + 2) * beat { closed.insert(.shatter) }
        if base.float(.macroEvents) <= 0 { closed.formUnion([.squeeze, .shatter]) }
        if base.float(.cellSplit) <= 0 || cellSplit.draw != nil { closed.insert(.cut) }
        if base.float(.chainDetonation) <= 0 || detonation.isBusy
            || shown.calm >= LookDirector.calmLooks
        {
            closed.insert(.chain)
        }
        if LookFrame.fixedLook(base).palette != .director { closed.insert(.recolor) }
        if dropMoves.verbs.strobeRests || base.float(.strobe) <= 0 { closed.insert(.strobe) }
        let body = max(Self.body(looks.look.formation), looks.shape.cells)
        var (verb, random) = dropMoves.verbs.pick(
            drop,
            DropVerbs.Moment(
                size: drop.size, isHeld: drop.isHeld, side: dropMoves.turns.side, body: body,
                calm: shown.calm, gentle: mildness(drop), drums: detonationCue.fits, closed: closed),
            seed: trackSeed)
        // Below 1 the lever leaves that share of drops their act.
        guard verb != .act, random.next() < lever else { return false }
        switch verb {
        case .act, .little: break
        case .strobe: dropMoves.verbs.flash(random)
        case .shatter, .squeeze:
            dropMoves.drawAim(for: drop)
            dropMoves.zoomOpens = false
            note(
                macro.compress(
                    verb == .shatter ? .shatter : .sphere, variant: dropMoves.variant))
        case .cut:
            cellSplit.cut(random: &random, axis: SIMD3(1, 0, 0), size: drop.size)
            dropMoves.shocking = true
        case .chain:
            detonation.fire()
            dropMoves.shocking = true
        case .recolor:
            let others = Palette.picks.filter {
                $0 != looks.look.palette
                    && (character.traits.hardness > LookDirector.hardLooks
                        || !Palette.hard.contains($0))
            }
            looks.usePalette(
                others[Int(random.next() * Float(others.count) * 0.999)],
                over: DropVerbs.recolorSeconds
                    + (SlowChange.recolorSeconds - DropVerbs.recolorSeconds) * gentle)
            let turn = DropVerbs.recolorTurn
            hueJump.target +=
                (random.next() < 0.5 ? -1 : 1) * hueLead.free
                * (turn.lowerBound + (turn.upperBound - turn.lowerBound) * random.next())
        }
        note("\(drop.description): keeps the look, \(verb)")
        dropMoves.acts.letGo(over: 4 * beat)
        dropMoves.acts.keepLook(drop, at: clock.beats, random: &random)
        return true
    }
}
