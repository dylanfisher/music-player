import Analysis
import Foundation
import simd

/// The part of the music that what roams outside the body follows (ADR 0602). The owner, on "Lab
/// Rat 3" at 1:34: "the background particles could also be interacting with the beat subtly, maybe
/// via color, or subtle shift in direction" and "maybe we use just some parts of the song like a
/// drum, or synth or voice, to differentiate it".
///
/// It follows the one the body shows least of the hats, the snares and claps, a synth's line, a
/// voice and a held pad, by how clearly each is heard, how far the answers show it already
/// (`AnswerBudget`) and the track's own taste. It stays with one for bars, lets go before it takes
/// another, and shows it softly in ways that the track leans to and that come and go over bars: a
/// turn of its heading, a hue that crosses it from one side, a gathering and letting go. Under
/// Background Part; at 0 nothing changes. Values in, values out.
package struct BackgroundPart {
    enum Part: Int, CaseIterable { case hats, claps, line, voice, pad }
    enum Way: Int, CaseIterable { case turn, hue, gather }

    /// What the renderer gives the particles that roam outside the body, 0 for none.
    package struct Frame: Equatable, Sendable {
        /// How fast their headings turn, radians a second, round `axis`, a unit way.
        package var turn: Float = 0
        package var axis = SIMD3<Float>(0, 0, 1)
        /// Where the hue's front is along `axis`, -1 to 1 across the world, how much of it colors
        /// them, and the hue itself, 0 to 1 round the wheel.
        package var front: Float = 1
        package var tint: Float = 0
        package var hue: Float = 0
        /// How hard they gather, or under 0 let go.
        package var gather: Float = 0

        package var isNone: Bool { turn == 0 && tint == 0 && gather == 0 }
    }

    /// How far the body shows each part in itself, whatever the answers' budget says.
    static let shown: [Float] = [0.35, 0.6, 0.45, 0.55, 0.15]
    /// The seconds how clearly a part is heard is read over, and the bars one is stayed with at the
    /// least. Another must be this many times as fitting to be taken then.
    static let readSeconds: Float = 4
    static let leastBars: Float = 8
    static let better: Float = 1.35
    /// The clearness from which a part may be followed, and at which it wholly is.
    static let heard: ClosedRange<Float> = 0.1...0.35
    /// The seconds the following comes and goes in.
    static let easeSeconds: Float = 1.5
    /// How soon a hit of each part falls by e, in beats.
    static let falls: [Float] = [0.35, 0.8, 0.5, 0.6, 1]
    static let turnRate: Float = 3
    static let tint: Float = 0.9
    static let gather: Float = 1.6
    /// The bars over which how far each way shows comes and goes.
    static let bars: ClosedRange<Float> = 8...20
    /// The beats a hue's front takes across the world.
    static let crossing: ClosedRange<Float> = 1.5...4
    private static let salt: UInt32 = 0x0602_FA57

    /// What a step hears of a part: how clearly, a hit of it now, and where its pitch, filter or
    /// level is, each 0 to 1.
    struct Hearing: Equatable {
        var presence: Float = 0
        var hit: Float = 0
        var tone: Float = 0
    }

    private(set) var frame = Frame()
    /// The part followed, nil before any was heard, and how far.
    private(set) var part: Part?
    private(set) var weight: Float = 0
    /// What the part does now, 0 to 1: its hits, softened, and its tone.
    private(set) var pulse: Float = 0
    private(set) var tone: Float = 0
    private var presence = [Float](repeating: 0, count: Part.allCases.count)
    private var tastes = [Float](repeating: 1, count: Part.allCases.count)
    private var rates = [Float](repeating: 0, count: Way.allCases.count)
    private var phases = [Float](repeating: 0, count: Way.allCases.count)
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var barsWith: Float = 0
    private var passed: Float = 0
    private var struck: Float = 0
    private var side: Float = 1
    private var crossBeats: Float = 2

    private mutating func follow(_ seed: UInt32) {
        self = Self()
        self.seed = seed
        random = SeededRandom(seed: seed ^ Self.salt)
        func between(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        for index in tastes.indices { tastes[index] = between(0.7...1.3) }
        for index in rates.indices {
            rates[index] = 2 * .pi / between(Self.bars)
            phases[index] = 2 * .pi * random.next()
        }
        crossBeats = between(Self.crossing)
        side = random.next() < 0.5 ? -1 : 1
        turnAxis()
    }

    /// Draws the way the hue crosses by and the heading turns round.
    private mutating func turnAxis() {
        let angle = 2 * .pi * random.next()
        let depth = 0.8 * (random.next() - 0.5)
        frame.axis = simd_normalize(SIMD3(cos(angle), sin(angle), depth))
    }

    /// How far `way` shows now, 0 to 1.
    func leaning(_ way: Way) -> Float {
        let at = passed * rates[way.rawValue] + phases[way.rawValue]
        return TrackCharacter.smooth(0.5 + 0.5 * sin(at), 0.2...0.7)
    }

    /// How fitting `part` is to follow, `shares` being how far the answers show each.
    func fit(_ part: Part, shares: [Float]) -> Float {
        let index = part.rawValue
        return TrackCharacter.smooth(presence[index], Self.heard)
            * (1 - Self.shown[index] * shares[index]) * tastes[index]
    }

    /// One step: what is heard of each part and how far the answers `shares` show it, `hue` the
    /// one the body wears, `room` as far as nothing comes first.
    mutating func step(
        _ hearings: [Hearing], shares: [Float], lever: Float, room: Float, calm: Float,
        hue: Float, seed: UInt32, beat: Float, dt: Float
    ) {
        if seed != self.seed { follow(seed) }
        guard lever > 0 else {
            if weight > 0 { follow(seed) }
            return
        }
        guard dt > 0 else { return }
        let beat = max(beat, 0.1)
        let bars = dt / (Float(Director.barBeats) * beat)
        passed += bars
        barsWith += bars
        for (index, hearing) in hearings.enumerated() {
            presence[index] +=
                (hearing.presence - presence[index]) * SongCues.share(dt, Self.readSeconds)
        }
        let best = Part.allCases.max { fit($0, shares: shares) < fit($1, shares: shares) }!
        let now = part.map { fit($0, shares: shares) } ?? 0
        let wants =
            best != part && fit(best, shares: shares) > max(Self.better * now, 0.05)
            && (part == nil || now < 0.05 || barsWith >= Self.leastBars)
        // It lets go of one before it takes the next, which crosses from another side.
        if wants, weight < 0.05 {
            (part, barsWith, pulse) = (best, 0, 0)
            turnAxis()
        }
        let target = wants || part == nil ? 0 : lever * room * TrackCharacter.smooth(now, 0...0.4)
        weight += (target - weight) * SongCues.share(dt, Self.easeSeconds)
        if weight < 1e-3, target == 0 { weight = 0 }
        guard let part, weight > 0 else {
            let axis = frame.axis
            frame = Frame()
            frame.axis = axis
            return
        }
        let hearing = hearings[part.rawValue]
        struck = max(struck * exp(-dt / (Self.falls[part.rawValue] * beat)), hearing.hit)
        // Softened: it swells in over a tenth of a second, however sharp the hit.
        pulse += (struck - pulse) * SongCues.share(dt, 0.1)
        let before = tone
        tone += (hearing.tone - tone) * SongCues.share(dt, 0.3)
        let soft = 1 - 0.5 * calm
        let moved = min(max((tone - before) / dt, -1), 1)
        frame.turn =
            Self.turnRate * weight * soft * leaning(.turn) * side
            * (pulse + 0.8 * moved)
        // The next front sets out with a hit once the last has crossed.
        frame.front = min(frame.front + 2.6 * dt / (crossBeats * beat), 1.3)
        if hearing.hit > 0.2, frame.front >= 1.3 { frame.front = -1.3 }
        frame.tint =
            Self.tint * weight * leaning(.hue) * (0.35 + 0.65 * max(min(1.8 * pulse, 1), tone))
        // Near enough to the body's not to add up to white with it where their lines cross.
        let wanted = hue + 0.2 + 0.15 * tone
        frame.hue = wanted - wanted.rounded(.down)
        frame.gather =
            Self.gather * weight * soft * leaning(.gather) * (pulse + 0.6 * tone - 0.45)
    }
}

extension Director {
    /// Steps what the background follows, after the kick that may come before it (ADR 0601).
    @inline(never) mutating func stepBackgroundPart(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.backgroundPart) * min(direction.largerWorld.weight, 1)
        let live = features.isTapped ? features : .untapped
        let deep = position.flatMap { _ in plan?.map.deep }
        let drums = live.drums
        func heard(_ course: Float?, _ range: ClosedRange<Float>) -> Float {
            TrackCharacter.smooth(course ?? 0, range)
        }
        let mids = (4..<10).reduce(Float(0)) { $0 + live.bands[$1] } / 6
        let hat = drums.hatConfidence >= DrumReading.heard ? drums.hat : 0
        let snare = max(
            drums.snareConfidence >= DrumReading.heard ? drums.snare : 0, drums.clap)
        let acid = live.synth.acidHeardShare
        let motif = live.synth.motifConfidence
        let voiced = position.flatMap { plan?.map.layers?.voice?.strength(at: $0) }
        let hearings = [
            BackgroundPart.Hearing(
                presence: heard(live.accents.hatShare, 0.1...0.35),
                hit: max(live.accents.hiHatPulse * 0.6, min(hat, 1)), tone: 0),
            BackgroundPart.Hearing(
                presence: heard(position.flatMap { deep?.snare?.value(at: $0) }, 0.05...0.3),
                hit: min(snare, 1), tone: 0),
            BackgroundPart.Hearing(
                presence: max(acid, heard(motif, 0.3...0.7)),
                hit: max(live.synth.motifChanged, min(live.onsets.y, 1) * max(acid, motif)),
                tone: acid >= motif ? live.synth.acidOpening : live.synth.motifFrequency),
            BackgroundPart.Hearing(
                presence: heard(voiced, 0.1...0.35), hit: live.vocal.syllable,
                tone: live.vocal.confidence),
            BackgroundPart.Hearing(
                presence: heard(mids, 0.35...0.65) * (1 - 0.6 * live.accents.hatShare),
                hit: 0, tone: heard(mids, 0.35...0.8)),
        ]
        let shares = [
            answerBudget.share(.hats), answerBudget.share(.snare),
            max(answerBudget.share(.acid), answerBudget.share(.line)), answerBudget.share(.voice),
            answerBudget.share(.swell),
        ]
        largerWorld.follows.step(
            hearings, shares: shares, lever: lever,
            room: 1 - TrackCharacter.smooth(heardKick.brutal.lead, 0.1...0.5), calm: shown.calm,
            hue: direction.baseHue, seed: trackSeed, beat: clock.beatSeconds, dt: dt)
        direction.largerWorld.part = largerWorld.follows.frame
        // Something to follow with, where the view has room for it.
        let share = 0.3 * largerWorld.follows.weight
        if share > direction.largerWorld.space.share { direction.largerWorld.space.share = share }
    }
}
