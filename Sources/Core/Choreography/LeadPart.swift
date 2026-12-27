import Analysis
import Foundation
import simd

/// A part of the flock for the line that leads (ADR 0557, plan entry 4ag). The owner, on a lead
/// guitar with "kind of a "Vocal Phrasing"": "the director should understand and pick that up. its
/// kind of like an acid tb303 bass line, where it's a very distinct type of sound".
///
/// Where the map says one line leads (`DeepMap.lead`), the body reaches out on one side, in
/// uneven strands, and that reach is the line's alone: it rises and falls with the pitch, each part
/// of it a little behind the one nearer the body, so a bend runs out along it; it lengthens on a
/// held note; and in the rest between phrases it lets go and its particles come home. How far, by how
/// much the line leads there; less while the drums lead, a voice's own figure is out
/// (`VoiceFigure`, which it must not double) or something else holds the flock. The others leave it
/// room as far (rule 12): the budget holds their answers back, and the note no longer moves the
/// form's aim, its lean or the melody's path. The strands' places stay the line's
/// (`LineStrands`), a channel this part doesn't move.
///
/// Which side it leaves by, where from, how long, thick and strong it is are drawn from the
/// track's seed, and may be drawn again in a rest, so some phrases hardly show and the next may
/// come from elsewhere. With no map nothing says a line leads for phrases, and there is none. Under
/// Lead Line; at 0 nothing changes. Values in, values out.
package struct LeadPart: Equatable, Sendable {
    /// How many places along the limb follow the pitch, each a step behind the last.
    package static let places = 8

    /// What the renderer takes, in the frame's right, up and toward the eye, in body radii.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How hard it is drawn out now, 0 to 1; how hard at each step behind, which its later
        /// strands take; and the most of any of those, or of `homes`, a step before. 0 for none.
        package var hold: Float = 0
        package var holds = SIMD8<Float>.zero
        package var before: Float = 0
        /// How far what strayed past the body is called home in a rest, at each step behind.
        package var homes = SIMD8<Float>.zero
        /// Where it leaves the body from the body's middle, the unit way it goes, and how long and
        /// wide its base is.
        package var root = SIMD3<Float>.zero
        package var way = SIMD3<Float>(1, 0, 0)
        package var length: Float = 0
        package var width: Float = 0
        /// How fine its strands are: about how many the base has.
        package var strands = 0
        /// The share of the particles there that it takes.
        package var share: Float = 0
        /// How high the pitch lifts it at each place, from the body out, -1 to 1 or a little past.
        package var lifts = SIMD8<Float>.zero
        /// How fast each of those moves, a second.
        package var speeds = SIMD8<Float>.zero
        /// The seed of its own bends, under 2^10 so the shader's float holds it.
        package var seed: Float = 0

        package init() {}

        package var description: String {
            hold == 0
                ? "no lead"
                : "lead \(hold) root \(root) way \(way) length \(length) lifts \(lifts)"
        }
    }

    /// The confidence from which the live melody sounds the line, as the map's course reads it.
    static let sounds = LeadLine.sounds
    /// How long a gap may be and the note still sound; how far a pitch may jump and be taken at
    /// once, in semitones, and how long a further one must last, since the tracker slips an octave
    /// for a hop or two.
    static let gapSeconds: Float = 0.15
    static let jump: Float = 7
    static let jumpSeconds: Float = 0.06
    /// The seconds the limb takes to follow a note, in calm music and not, and to let go in a rest;
    /// and those over which how far a line leads is eased.
    static let riseSeconds: ClosedRange<Float> = 0.15...0.6
    static let fallSeconds: Float = 0.25
    static let leadSeconds: Float = 1.5
    /// How far behind the first strands the last are, about.
    static let lateSeconds: Float = 0.45
    /// How long into a rest it calls its particles home, and the seconds it takes to.
    static let homeSeconds: Float = 1.5
    static let callSeconds: Float = 0.15
    /// The seconds the pitch is eased over, and each place follows the one before.
    static let pitchSeconds: Float = 0.05
    static let lagSeconds: Float = 0.06
    /// How much longer both are in soft music: on a piano's runs the limb jerked from note to note.
    static let softer: Float = 3
    /// How far the pitch's place in the track's own range lifts the limb, the fewest semitones either
    /// side of the middle that range is; how far each semitone off the phrase's own middle, the
    /// pitch over `phraseSeconds`, does; and off where the pitch was `slideSeconds` ago, so that a
    /// bend, small in the range, is seen.
    static let ranged: Float = 0.35
    static let leastHalfRange: Float = 6
    static let phrased: Float = 0.11
    static let phraseSeconds: Float = 2.5
    static let slid: Float = 0.12
    static let slideSeconds: Float = 0.3
    static let highest: Float = 1.2
    /// How long the limb is on a short note, against a held one; the seconds a note takes to draw
    /// it out, and it to follow.
    static let short: Float = 0.55
    static let holdSeconds: Float = 0.7
    static let stretchSeconds: Float = 0.2
    /// The course's values over which a line comes to count whole, and the least it then leads by to
    /// lead at all: a pad's top note reads near the low end.
    static let counts: ClosedRange<Float> = 0.1...0.5
    static let leastCounted: Float = 0.02

    /// How far a line leads where its course is `heard`.
    static func counted(_ heard: Float) -> Float {
        let counted = heard * TrackCharacter.smooth(heard, counts)
        return counted < leastCounted ? 0 : counted
    }

    /// How far calm music takes from it, and drums that lead the part, those the less the further
    /// the line leads: the drums' lead is over the voice and the bass, and says nothing of a guitar.
    static let calmCut: Float = 0.5
    static let drumsCut: Float = 0.7
    /// How much of its hold on the flock a field's figure keeps from the part, which may stand out
    /// of one.
    static let fieldShare: Float = 0.5
    /// How far a line must lead to be the one answer the budget keeps whole.
    static let leastLead: Float = 0.25
    /// How far the voice's cloud (`VoiceFigure`) gives way to a voice's part, how much of a voice's
    /// lead the budget holds the others back by, the drums' hits among them, and the key a voice
    /// starts from before its pitch is heard.
    static let cloudGiven: Float = 0.7
    static let voiceBudget: Float = 0.4
    /// How much narrower and longer a voice's part is than a line's, so that it stands out.
    static let sungNarrow: Float = 0.3
    static let sungLonger: Float = 0.25
    static let sungSeconds: Float = 0.3
    static let middleKey: Float = 60
    /// The seconds a draw lasts, about: the longer since the last, the likelier a rest draws again.
    static let drawSeconds: Float = 20
    static let salt: UInt32 = 0x0557_1EAD
    /// The hold under which the limb has let go.
    static let letGo: Float = 0.05

    /// What a draw may give.
    static let strengths: ClosedRange<Float> = 0.55...1
    static let tilts: ClosedRange<Float> = -0.7...0.7
    static let outs: ClosedRange<Float> = 0.05...0.3
    static let depths: ClosedRange<Float> = -0.3...0.4
    static let lengths: ClosedRange<Float> = 0.9...1.5
    static let widths: ClosedRange<Float> = 0.6...0.95
    static let strands: ClosedRange<Float> = 3...9
    static let shares: ClosedRange<Float> = 0.7...1.1

    /// What a step reads of the music.
    struct Moment {
        /// How far the map says a line leads now, 0 to 1.
        var lead: Float
        /// The range of the line's register over the track, in keys; nil with none.
        var keys: ClosedRange<Float>?
        var melody: MelodyReading
        /// The share nothing else holds the flock.
        var open: Float
        var calm: Float
        /// How soft the music is, 0 to 1, where the limb follows a run of notes more slowly.
        var soft: Float = 0
        /// How far a voice has the part, 0 to 1, which makes it one strong, narrow reach.
        var sung: Float = 0
        /// Whether it has it now.
        var sings = false
        var seed: UInt32
    }

    private(set) var frame = Frame()
    /// Whether what the next phrase draws is drawn as soon as the limb has let go, so a voice's rest makes
    /// room where it will leave (`VoiceManner`); and whether it was, and how many draws there have been.
    var drawsAhead = false
    private var isDrawn = false
    /// How far a line leads now, 0 to 1, eased, times the lever: what the others give way by.
    private(set) var leading: Float = 0
    /// The pitch taken, eased, where it was lately and over the phrase; nil before a line's first.
    private var key: Float?
    private(set) var heard: Float?
    private var lately: Float = 0
    private var middle: Float = 0
    private var jumped: Float = 0
    private var gap: Float = .infinity
    private var held: Float = 0
    /// How many phrases began with the limb let go, and whether the line sounded a step ago.
    private var rests: UInt32 = 0
    private var seed: UInt32?
    private var wasSounding = false
    private var sinceDraw: Float = .infinity
    private var strength: Float = 0
    private var calling: Float = 0
    private var fullLength: Float = 0
    private var fullWidth: Float = 0

    /// The number, 0 to 1, that says whether the `count`th phrase draws again.
    private func roll(_ seed: UInt32, _ count: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ ~Self.salt ^ (count &* 0x9E37_79B9))
        return random.next()
    }

    private mutating func draw(_ seed: UInt32) {
        var random = SeededRandom(seed: seed ^ Self.salt ^ (rests &* 0x9E37_79B9))
        sinceDraw = 0
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        let side: Float = random.next() < 0.5 ? -1 : 1
        let tilt = drawn(Self.tilts)
        let way = SIMD3(side * cos(tilt), sin(tilt), drawn(Self.depths))
        frame.way = simd_normalize(way)
        frame.root = drawn(Self.outs) * SIMD3(side * cos(tilt), sin(tilt), 0)
        fullLength = drawn(Self.lengths)
        fullWidth = drawn(Self.widths)
        frame.share = drawn(Self.shares)
        strength = drawn(Self.strengths)
        frame.strands = Int(drawn(Self.strands))
        frame.seed = Float(Int(random.next() * 1024) % 1024)
    }

    /// Hears the melody for `dt`: whether the line sounds, and its pitch.
    private mutating func hear(_ melody: MelodyReading, dt: Float) {
        guard melody.confidence >= Self.sounds, melody.key > 0, melody.key.isFinite else {
            gap += dt
            return
        }
        let isNew = gap > Self.gapSeconds
        gap = 0
        guard let from = heard, !isNew else {
            (heard, held, jumped) = (melody.key, 0, 0)
            if key == nil { (key, lately, middle) = (melody.key, melody.key, melody.key) }
            return
        }
        let moved = abs(melody.key - from)
        jumped = moved > Self.jump ? jumped + dt : 0
        guard jumped == 0 || jumped >= Self.jumpSeconds else { return }
        jumped = 0
        heard = melody.key
        held = moved > LeadLine.slides ? 0 : held + dt
    }

    /// Steps `dt` at `moment` under Lead Line `lever`.
    mutating func step(_ moment: Moment, lever: Float, dt: Float) {
        guard lever > 0 else {
            self = LeadPart()
            return
        }
        // The map knows a voice's first word; a line is only sure once it has led for a while.
        let lead = lever * moment.lead
        leading +=
            (lead - leading)
            * SongCues.share(
                dt, moment.sings && lead > leading ? Self.sungSeconds : Self.leadSeconds)
        if leading < 1e-3, moment.lead == 0 { leading = 0 }
        sinceDraw += dt
        // A new track's draws are its own, whatever played before.
        if moment.seed != seed { (seed, rests, sinceDraw) = (moment.seed, 0, .infinity) }
        hear(moment.melody, dt: dt)
        let sounding = gap <= Self.gapSeconds && leading > 0
        // Once let go, a phrase that begins may draw again; one still going keeps its limb.
        let begins = sounding && !wasSounding
        if begins || (drawsAhead && !sounding), frame.holds.max() < Self.letGo {
            if !isDrawn {
                rests &+= 1
                if roll(moment.seed, rests) > exp(-sinceDraw / Self.drawSeconds) {
                    draw(moment.seed)
                }
            }
            isDrawn = !begins
        }
        wasSounding = sounding
        frame.width = fullWidth * (1 - Self.sungNarrow * moment.sung)
        frame.before = max(frame.hold, frame.holds.max(), frame.homes.max())
        let strength = self.strength + (1 - self.strength) * moment.sung
        let aim = sounding ? leading * strength * moment.open : 0
        let rise =
            Self.riseSeconds.lowerBound
            + (Self.riseSeconds.upperBound - Self.riseSeconds.lowerBound) * moment.calm
        frame.hold +=
            (aim - frame.hold) * SongCues.share(dt, aim > frame.hold ? rise : Self.fallSeconds)
        if aim == 0, frame.hold < 1e-3 { frame.hold = 0 }
        let calls = !sounding && gap < Self.homeSeconds ? min(leading * strength * 1.5, 1) : 0
        calling += (calls - calling) * SongCues.share(dt, Self.callSeconds)
        if calls == 0, calling < 1e-3 { calling = 0 }
        var ahead = frame.hold
        var called = calling
        let late = SongCues.share(dt, Self.lateSeconds / Float(Self.places))
        for index in 0..<Self.places {
            frame.holds[index] += (ahead - frame.holds[index]) * late
            if ahead == 0, frame.holds[index] < 1e-3 { frame.holds[index] = 0 }
            ahead = frame.holds[index]
            frame.homes[index] += (called - frame.homes[index]) * late
            if called == 0, frame.homes[index] < 1e-3 { frame.homes[index] = 0 }
            called = frame.homes[index]
        }
        guard frame.hold > 0 || frame.before > 0, let heard, var key else { return }
        let slower = 1 + Self.softer * moment.soft
        key += (heard - key) * SongCues.share(dt, Self.pitchSeconds * slower)
        lately += (key - lately) * SongCues.share(dt, Self.slideSeconds)
        self.key = key
        let keys = moment.keys ?? NoteCourses.keys
        let ranged = (keys.lowerBound + keys.upperBound) / 2
        let half = max((keys.upperBound - keys.lowerBound) / 2, Self.leastHalfRange)
        let place = min(max((key - ranged) / half, -1), 1)
        middle += (key - middle) * SongCues.share(dt, Self.phraseSeconds)
        let lift =
            Self.ranged * place + Self.phrased * (key - middle) + Self.slid * (key - lately)
        var next = min(max(lift, -Self.highest), Self.highest)
        let lag = SongCues.share(dt, Self.lagSeconds * slower)
        for index in 0..<Self.places {
            let moved = (next - frame.lifts[index]) * lag
            frame.lifts[index] += moved
            frame.speeds[index] = moved / max(dt, 1e-4)
            next = frame.lifts[index]
        }
        let drawnOut = Self.short + (1 - Self.short) * (1 - exp(-held / Self.holdSeconds))
        frame.length +=
            (fullLength * (1 + Self.sungLonger * moment.sung) * drawnOut - frame.length)
            * SongCues.share(dt, Self.stretchSeconds)
    }
}

extension Director {
    /// Steps the lead's part (`LeadPart`) at the map's `position`, nil with none, and takes the
    /// melody's path from the note by as much. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepLeadPart(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let deep = position == nil ? nil : plan?.map.deep
        let course = LeadPart.counted(deep?.lead?.value(at: position ?? 0) ?? 0)
        let voiced = min(max(base.float(.voiceFigure) * voice.weight, 0), 1)
        let held = max(
            heldShare(direction, field: LeadPart.fieldShare), leadIn.build.value)
        let holds = direction.burst > 0 || direction.comet != 0
        let range = deep?.register?.range
        let keys = NoteCourses.keys
        func key(_ share: Float) -> Float {
            keys.lowerBound + (keys.upperBound - keys.lowerBound) * share
        }
        let line =
            isIdle
            ? 0
            : course * (1 - voiced) * (1 - LeadPart.calmCut * shown.calm)
                * (1 - LeadPart.drumsCut * (1 - course) * answerBudget.drumsLead)
        // A voice takes the part from the line, so that the two are never out for one tune.
        let out = self.voice.isOn ? min(base.float(.voiceFigure), 1) : voiced
        let voice = isIdle ? 0 : out * sung.strength * spoken.left
        let lever = min(base.float(.leadLine), 1)
        let sings = voice > lever * line
        voiceLeads +=
            ((sings ? voice : 0) - voiceLeads)
            * SongCues.share(dt, sings ? LeadPart.sungSeconds : LeadPart.leadSeconds)
        if !sings, voiceLeads < 1e-3 { voiceLeads = 0 }
        leadPart.step(
            LeadPart.Moment(
                lead: sings ? voice : line,
                keys: range.map { key($0.low)...key($0.high) },
                melody: !features.isTapped ? .none : sings ? sungMelody(features) : features.melody,
                open: holds ? 0 : 1 - min(max(held, 0), 1),
                calm: shown.calm,
                soft: 1 - TrackCharacter.smooth(shown.hardness, BassNotes.driven),
                sung: min(voiceLeads, 1), sings: sings,
                seed: trackSeed),
            lever: sings || voiceLeads > 0 ? 1 : lever, dt: dt)
        direction.leadPart = leadPart.frame
        // The voice's own cloud goes into the part that reaches out, and the rest dims round it.
        direction.voiceLead = min(voiceLeads, leadPart.leading) * leadPart.frame.hold
        direction.voice.w *= 1 - LeadPart.cloudGiven * min(voiceLeads, leadPart.leading)
        direction.melodyPath.w *= 1 - leadPart.leading
        let vocal = features.vocal.open
        voicePuffs.step(
            VoicePuffs.Moment(
                voice: holds ? 0 : voice * (1 - min(max(held, 0), 1)),
                isSinging: features.isTapped && sung.isSinging,
                syllable: features.isTapped ? vocal.syllable : 0, band: vocal.band,
                loudness: vocal.band / max(sung.loudest, 1e-4), calm: shown.calm,
                beatSeconds: clock.beatSeconds, seed: trackSeed),
            lever: base.float(.voiceFigure), dt: dt)
        direction.voicePuffs = voicePuffs
    }

    /// The voice's tune: the melody heard, or where that is unsure the pitch in the voice's band, or
    /// the last with neither, while a line sounds; none in the rests between.
    private func sungMelody(_ features: LiveFeatures) -> MelodyReading {
        guard sung.isSinging else { return .none }
        if features.melody.confidence >= LeadPart.sounds { return features.melody }
        let hertz = features.vocal.open.pitchHz
        let key =
            hertz > 0 ? PitchMap.key(ofFrequency: hertz) : leadPart.heard ?? LeadPart.middleKey
        return MelodyReading(key: key, confidence: LeadPart.sounds)
    }
}
