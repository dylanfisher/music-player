import Analysis
import Foundation
import simd

/// Parts of the body for parts of the music (ADR 0640, plan entry 37). The owner: "explore using
/// various different areas/part of the particle shape to simulate different things, [and] the bass can
/// be simulated accordingly".
///
/// Each particle carries how far it hears the bass, the drums, a line and the voice, and hands it on to
/// its neighbors on the GPU (`ListeningField`), so areas form, drift and meet. What it hears is what it
/// is made of: how heavy, how stiff and how damped it is, and how fast and far a push goes through it
/// (`Stuff`). So one push swells a bass area late and deep and makes a drums area flinch.
///
/// This gives what feeds that: how much of the body each part asks for, by its claim (`PartClaims`),
/// and the pushes, a kick, a snare, a bass note, a line's note and a syllable, each a force where it
/// lands for as long as it sounds. It says nothing of which area is where. Under Listening Areas, at 0
/// of which there is none. Values in, values out.
package struct Listening {
    /// What a particle may hear, in the order of the shader's lanes.
    package enum Part: Int, CaseIterable, Sendable { case bass, drums, line, voice }

    /// What a particle that hears one part alone is made of. The rest lie between.
    struct Stuff {
        /// How fast it swings by itself, in radians a second: the root of its stiffness over its mass.
        var swing: Float
        /// How soon a swing dies: 1 comes home without passing its place.
        var damping: Float
        var mass: Float
        /// How fast a push goes through it, in body radii a second, and how far.
        var speed: Float
        var reach: Float
        /// The force of a whole push of its own part, in body radii a second a second.
        var force: Float
    }

    static let stuffs: [Stuff] = [
        Stuff(swing: 4, damping: 0.55, mass: 2.4, speed: 5, reach: 1.5, force: 64),
        Stuff(swing: 26, damping: 0.55, mass: 1, speed: 22, reach: 1.3, force: 330),
        Stuff(swing: 9, damping: 0.45, mass: 1.3, speed: 6, reach: 1.2, force: 70),
        Stuff(swing: 5, damping: 0.95, mass: 1.6, speed: 4, reach: 1.4, force: 40),
    ]
    /// How long a drum's blow lasts.
    static let blow: Float = 0.03
    /// How long a push of each part may sound, and how long after it has let go it is over.
    static let longest = SIMD4<Float>(1.2, blow, 0.5, 0.6)
    static let settles = SIMD4<Float>(1.9, 0.6, 0.9, 1)
    /// How far those that hear another part take each part's push: a drum's crosses the whole body, and
    /// the rest go little further than their own.
    static let others = SIMD4<Float>(0.1, 0.35, 0.05, 0.05)
    /// How far a bass that leads moves what doesn't hear it.
    static let leadingBass: Float = 0.3
    static let snare: Float = 0.75
    static let note: Float = 0.8
    /// The share of the body at which a bass's, a line's or a voice's note has its whole force: the same
    /// note moves a small area farther than a large one, within these.
    static let wholeAt: Float = 0.3
    static let spread: ClosedRange<Float> = 0.4...1.4
    /// The pushes at once; past it the oldest makes room.
    package static let most = 8
    /// What a part asks for by its strength alone, so one that sounds and leads nothing has an area too,
    /// and how much more of the body the part that leads asks for than its claim does.
    static let present: Float = 0.3
    static let leadMore: Float = 2
    /// The seconds the shares asked for take to follow the claims, and the chances a second a particle
    /// takes on what those round it hear, in calm music and hard.
    static let easeSeconds: Float = 3
    static let rates: ClosedRange<Float> = 0.5...1.4
    /// The shares with no map to claim anything.
    static let unmapped = SIMD4<Float>(0.25, 0.5, 0.15, 0.1)

    /// The parts' stuffs as the shader takes them: the logarithms of their swing, mass and speed, which
    /// mix evenly, and their damping and reach.
    package static let lanes: [SIMD4<Float>] = {
        func lane(_ value: (Stuff) -> Float) -> SIMD4<Float> { SIMD4(stuffs.map(value)) }
        return [
            lane { log($0.swing) }, lane(\.damping), lane { log($0.mass) }, lane { log($0.speed) },
            lane(\.reach),
        ]
    }()

    package struct Push: Equatable, Sendable {
        package var part: Part
        /// Where it lands, from the body's middle in body radii: across the frame, up it, toward the eye.
        package var place: SIMD3<Float>
        package var force: Float
        /// How far it is felt by one that hears each part alone.
        package var felt: SIMD4<Float>
        /// The seconds since it landed, and for how long it has pushed.
        package var since: Float = 0
        package var pushed: Float = 0
        /// Its number, by which the renderer keeps the view it landed in, and its size, 0 to 1.
        package var number: Int
        package var size: Float
        var sounds = true

        init(
            _ part: Part, at place: SIMD3<Float>, size: Float, others: Float? = nil, number: Int = 0
        ) {
            (self.part, self.place, self.size, self.number) = (part, place, size, number)
            force = size * Listening.stuffs[part.rawValue].force
            felt = SIMD4(repeating: others ?? Listening.others[part.rawValue])
            felt[part.rawValue] = 1
        }
    }

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the areas answer, 0 to 1; 0 for none.
        package var weight: Float = 0
        /// The share of the body each part asks for, by `Part`'s order, 1 in all.
        package var shares = Listening.unmapped
        package var rate: Float = 0
        package var pushes: [Push] = []
        /// Where the first areas lie, new for each track: a small whole number.
        package var seed: Float = 0

        package init() {}

        package var description: String {
            weight == 0
                ? "no listening" : "listening \(weight) shares \(shares) pushes \(pushes.count)"
        }
    }

    private(set) var frame = Frame()
    private var count = 0
    private var key: Float?
    private var puff: UInt32 = 0

    /// The shares for a bar's `claims` and `strengths`, by `PartClaims.Part`'s order, while `leading` says
    /// how far each leads. A piano and a synth are lines. Nil where nothing sounds.
    static func shares(
        _ claims: [Float], strengths: [Float], leading: (PartClaims.Part) -> Float
    ) -> SIMD4<Float>? {
        func asked(_ part: PartClaims.Part) -> Float {
            present * strengths[part.rawValue]
                + claims[part.rawValue] * (1 + leadMore * min(max(leading(part), 0), 1))
        }
        let shares = SIMD4(
            asked(.bass), asked(.drums), max(asked(.line), asked(.piano), asked(.synth)),
            asked(.voice))
        return shares.sum() > 0.02 ? shares / shares.sum() : nil
    }

    /// Steps `dt` toward `shares`, nil to keep those it has, with the pushes that land in this step.
    mutating func step(
        shares: SIMD4<Float>?, landing: [Push], bassSounds: Bool, calm: Float, lever: Float,
        seed: UInt32 = 0, dt: Float
    ) {
        guard lever > 0 else {
            if frame.weight > 0 { self = Listening() }
            return
        }
        guard dt > 0 else { return }
        let isNew = frame.weight == 0
        (frame.weight, frame.seed) = (min(lever, 1), Float(seed % 61))
        if let shares {
            frame.shares +=
                (shares - frame.shares) * (isNew ? 1 : SongCues.share(dt, Self.easeSeconds))
        }
        frame.rate =
            Self.rates.upperBound
            + (Self.rates.lowerBound - Self.rates.upperBound) * min(max(calm, 0), 1)
        for index in frame.pushes.indices {
            var push = frame.pushes[index]
            push.since += dt
            if push.part == .bass, !bassSounds || landing.contains(where: { $0.part == .bass }) {
                push.sounds = false
            }
            if push.sounds {
                push.pushed = min(push.since, Self.longest[push.part.rawValue])
            }
            frame.pushes[index] = push
        }
        frame.pushes.removeAll { $0.since - $0.pushed > Self.settles[$0.part.rawValue] }
        for var push in landing where push.size > 0 {
            count += 1
            push.number = count
            if push.part != .drums {
                let share = max(frame.shares[push.part.rawValue], 0.01)
                push.force *= min(
                    max(Self.wholeAt / share, Self.spread.lowerBound),
                    Self.spread.upperBound)
            }
            (push.since, push.pushed) = (dt, min(dt, Self.longest[push.part.rawValue]))
            if frame.pushes.count == Self.most { frame.pushes.removeFirst() }
            frame.pushes.append(push)
        }
    }

    /// Whether the line's `key`, nil for none sure, is another note than the last.
    mutating func isNewNote(_ key: Float?) -> Bool {
        defer { self.key = key }
        guard let key else { return false }
        return self.key.map { abs(key - $0) >= 0.7 } ?? true
    }

    /// The newest of `puffs`, where it wasn't there before.
    mutating func newPuff(_ puffs: [VoicePuffs.Puff]) -> VoicePuffs.Puff? {
        guard let last = puffs.last, last.number != puff else { return nil }
        puff = last.number
        return last
    }
}

extension Director {
    /// Steps what the particles hear into `direction`, on the hits as they go out. Out of line, so
    /// `step`'s frame stays small.
    @inline(never) mutating func stepListening(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.listeningAreas)
        let claims = position == nil || isIdle ? nil : plan?.partClaims
        let shares = position.flatMap { claims?.bar(at: $0) }.flatMap { bar in
            Listening.shares(claims!.claims[bar], strengths: claims!.strengths[bar]) { part in
                part == .bass ? bassLead.leading : partLeads[part]
            }
        }
        var landing: [Listening.Push] = []
        if lever > 0, !isIdle {
            let way = direction.hitTravel.way
            let kick = min(direction.kickWave, 1)
            if kick > 0 {
                landing.append(
                    Listening.Push(.drums, at: 0.7 * direction.hitTravel.out * way, size: kick))
            }
            if direction.snareTwist != 0 {
                let size = Listening.snare * min(abs(direction.snareTwist), 1)
                landing.append(Listening.Push(.drums, at: -0.5 * way, size: size))
            }
            for lump in bassNotes.frame.lumps where lump.size > 0 && lump.seconds <= dt {
                landing.append(
                    Listening.Push(
                        .bass, at: lump.place, size: lump.size,
                        others: Listening.others[Listening.Part.bass.rawValue]
                            + (Listening.leadingBass
                                - Listening.others[Listening.Part.bass.rawValue])
                            * min(bassLead.leading, 1)))
            }
            let isSure = melody.confidence >= Melody.clear
            if listening.isNewNote(isSure ? melody.key : nil), let key = melody.key {
                let side = PitchMap.side(of: key)
                landing.append(
                    Listening.Push(
                        .line, at: SIMD3(0.5 * way.y, 0.6 * side, 0.3),
                        size: Listening.note * melody.confidence))
            }
            if let puff = listening.newPuff(direction.voicePuffs.puffs) {
                landing.append(
                    Listening.Push(
                        .voice, at: SIMD3(-0.4 * way.y, 0.3 * way.x, 0.4),
                        size: min(2 * puff.size, 1)
                    ))
            }
            // Beside a burst or a comet nothing new answers (rule 8).
            if direction.burst > 0 || direction.comet > 0 { landing = [] }
        }
        listening.step(
            shares: shares, landing: landing, bassSounds: bassNotes.heard.pitch != nil,
            calm: shown.calm, lever: lever, seed: trackSeed, dt: dt)
        direction.listening = listening.frame
    }
}
