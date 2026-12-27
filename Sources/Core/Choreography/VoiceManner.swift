import Analysis
import Foundation
import simd

/// How a voice sings shapes what it touches, and its rests leave room (ADR 0660, plan entry 31). The
/// owner: "voice and vocals aren't really represented very well yet".
///
/// Two readings of the voice's band (`VoiceSound`), how open it is and how noisy, run out along the part
/// that reaches out for it (`LeadPart`), each place a little after the one before, so a line is written
/// along its strands: an open note, the more the longer it lasts, draws them smooth and even, and a noisy
/// sound frays them. What it sang builds up, and now and then goes to the particles at the part's end
/// as a temper of their own (`Tempers`), tight for open and loose for noisy, which they carry off and
/// hand on. As the voice rests the body gives way where the next line will leave it, the more the longer
/// the rest, and closes round the line as it comes.
///
/// All of it by how far the map says someone sings and the voice has the part, so an instrument in the
/// same band does none of it. Under Sung Shape; at 0 there is none. Values in, values out.
package struct VoiceManner: Equatable, Sendable {
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How smooth and how frayed the part is at each place, from the body out, 0 to 1.
        package var smooth = SIMD8<Float>.zero
        package var noisy = SIMD8<Float>.zero
        /// How much room the rest has made where the next line leaves the body, 0 to 1.
        package var room: Float = 0

        package init() {}

        package var isNone: Bool { self == Frame() }

        package var description: String {
            isNone ? "no manner" : "manner smooth \(smooth) noisy \(noisy) room \(room)"
        }
    }

    /// What a step hears.
    struct Moment {
        /// How far a voice sings and has the part, 0 to 1, and whether it sounds.
        var voice: Float
        var isSinging: Bool
        var openness: Float
        var noise: Float
        var seed: UInt32
    }

    /// The seconds an open sound takes to draw the strands smooth, and to lose them again; a noisy one's
    /// are short, since a hiss lasts a tenth of a second. Both hang on longer in a rest.
    static let smoothSeconds = (up: Float(0.35), down: Float(0.18))
    static let noisySeconds = (up: Float(0.02), down: Float(0.12))
    static let hangSeconds: Float = 0.8
    /// How much a noise that goes on frays less, and over how long: a hiss stands out against what was
    /// sung before it, and a rough voice or a bright mix isn't one long haze.
    static let tires: Float = 0.7
    static let tiredSeconds: Float = 2.5
    /// How far each place is behind the one before.
    static let lagSeconds: Float = 0.05
    /// How much longer a part all smooth is.
    static let longer: Float = 0.3
    /// The seconds of a rest in which most of the room is made, and those it takes to close.
    static let roomSeconds: Float = 1.6
    static let closeSeconds: Float = 0.5
    /// How long a voice that stopped still holds its room: the body fills it again in a long break.
    static let keepsSeconds: Float = 8
    /// The seconds of a wholly open or noisy sound that give a temper, about.
    static let giftSeconds: Float = 1.2
    /// How far a gift reaches, in body radii, by how much was sung for it.
    static let reaches: ClosedRange<Float> = 0.25...0.6
    static let salt: UInt32 = 0x0660_5C1A

    private(set) var frame = Frame()
    private var smooth: Float = 0
    private var noisy: Float = 0
    private var tired: Float = 0
    /// How long the voice has rested.
    private(set) var rested: Float = 0
    /// How far the voice had the part as it stopped, falling since.
    private var kept: Float = 0
    /// What was sung since the last temper, open and noisy, and how much of both gives the next.
    private var sung = SIMD2<Float>.zero
    private var need: Float = 1
    /// The tempers drawn so far.
    private var draws: UInt32 = 0
    private var seed: UInt32?
    /// The way this voice's tempers turn, drawn for the track.
    private var turn: Float = 0

    /// Steps `dt` and gives the temper for what is at the part's end now, if one is due.
    mutating func step(_ moment: Moment, lever: Float, dt: Float) -> Tempers.Gift? {
        guard lever > 0 else {
            if self != VoiceManner() { self = VoiceManner() }
            return nil
        }
        if moment.seed != seed {
            self = VoiceManner()
            seed = moment.seed
            var random = SeededRandom(seed: moment.seed ^ ~Self.salt)
            turn = 0.7 * (2 * random.next() - 1)
            draw(moment.seed)
        }
        guard dt > 0 else { return nil }
        let voice = min(max(moment.voice, 0), 1) * min(lever, 1)
        let noise = min(max(moment.noise, 0), 1)
        let open = min(max(moment.openness, 0), 1) * (1 - noise)
        let sounds = moment.isSinging && voice > 0
        func follow(_ value: inout Float, _ goal: Float, _ seconds: (up: Float, down: Float)) {
            let down = sounds ? seconds.down : Self.hangSeconds
            value += (goal - value) * SongCues.share(dt, goal > value ? seconds.up : down)
            if goal == 0, value < 1e-3 { value = 0 }
        }
        follow(&smooth, sounds ? voice * open : 0, Self.smoothSeconds)
        if sounds { tired += (noise - tired) * SongCues.share(dt, Self.tiredSeconds) }
        follow(
            &noisy, sounds ? voice * noise * (1 - Self.tires * tired) : 0, Self.noisySeconds)
        var ahead = SIMD2(smooth, noisy)
        let lag = SongCues.share(dt, Self.lagSeconds)
        for index in 0..<LeadPart.places {
            var here = SIMD2(frame.smooth[index], frame.noisy[index])
            here += (ahead - here) * lag
            here.replace(with: 0, where: ahead .== 0 .& here .< 1e-3)
            (frame.smooth[index], frame.noisy[index]) = (here.x, here.y)
            ahead = here
        }
        rested = sounds ? 0 : rested + dt
        // By how long it has rested so far, so a breath leaves a dent and a long rest a bay.
        kept = sounds ? voice : kept * exp(-dt / Self.keepsSeconds)
        let goal = sounds ? 0 : kept * (1 - exp(-rested / Self.roomSeconds))
        frame.room =
            goal > frame.room
            ? min(goal, frame.room + dt)
            : frame.room
                + (goal - frame.room) * SongCues.share(dt, Self.closeSeconds)
        if goal == 0, frame.room < 1e-3 { frame.room = 0 }
        guard sounds else { return nil }
        sung += dt / Self.giftSeconds * SIMD2(smooth, noisy)
        return sung.sum() >= need ? gift(moment.seed) : nil
    }

    /// The next temper comes after an amount drawn as for things that happen by chance.
    private mutating func draw(_ seed: UInt32) {
        draws &+= 1
        var random = SeededRandom(seed: seed ^ Self.salt ^ (draws &* 0x9E37_79B9))
        sung = .zero
        need = 0.35 - log(max(random.next(), 0.05))
    }

    private mutating func gift(_ seed: UInt32) -> Tempers.Gift {
        let all = sung.sum()
        // From tight, slow and even to loose and quick.
        let tight = (sung.x - sung.y) / max(all, 1e-3)
        let share = min(all / 2, 1)
        defer { draw(seed) }
        return Tempers.Gift(
            reach: Self.reaches.lowerBound
                + (Self.reaches.upperBound - Self.reaches.lowerBound) * share,
            temper: simd_normalize(SIMD3(tight, -0.3 * tight, turn * (1 - 0.6 * abs(tight)))),
            isSung: true)
    }
}

extension Director {
    /// Steps how the voice sings (`VoiceManner`) into `direction`, after the part and the tempers. Out
    /// of line, so `step`'s frame stays small.
    @inline(never) mutating func stepVoiceManner(
        _ direction: inout Direction, _ features: LiveFeatures, _ base: TuningValues, _ dt: Float
    ) {
        let holds = direction.burst > 0 || direction.comet != 0
        let lever = isIdle ? 0 : base.float(.sungShape)
        let vocal = features.vocal.open
        let given = voiceManner.step(
            VoiceManner.Moment(
                voice: min(voiceLeads, leadPart.leading),
                isSinging: features.isTapped && sung.isSinging,
                openness: vocal.openness, noise: vocal.noise, seed: trackSeed),
            lever: lever, dt: dt)
        direction.voiceManner = voiceManner.frame
        leadPart.drawsAhead = lever > 0 && voiceLeads > 0
        let smooth = voiceManner.frame.smooth.sum() / Float(LeadPart.places)
        direction.leadPart.length *= 1 + VoiceManner.longer * smooth
        // Beside a burst or a comet nothing new answers (rule 8), nor on top of another's temper.
        guard let given, !holds, direction.tempers.weight > 0, direction.tempers.gift == nil
        else { return }
        tempers.give(given)
        direction.tempers = tempers.frame
    }
}
