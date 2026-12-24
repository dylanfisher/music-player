import Analysis
import Foundation
import simd

/// Strands that walk with a line (ADRs 0554 and 0575). The owner, on Untitled60 at 2:05: one of
/// the shapes with dense columns "kind of walked and shifted to the music as it morphed into another
/// shape". Where a synth line leads, its notes and swells set whole strands of the body going, a
/// few at a time: each column, lattice bar or strand of a loop glides to another place beside its
/// own, arrives and stays, so after some bars they stand otherwise than they did. The strands are
/// in eight groups scattered over the body (`FlockOneBodyShaders.walk`), so no bulge and no sheet
/// moves, and each has its own way, share and start. The arrangement belongs to no look, so it
/// goes on through a change of one. Only a strand's resting place moves, and its springs take the
/// flock there. A piano or a voice is no synth line (`synthLead`). A look with such strands is
/// likelier meanwhile. Under Strands Follow a Line; at 0 nothing changes. Values in, values out.
package struct LineStrands: Equatable, Sendable {
    /// What the renderer takes.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// Per group, how many steps its strands have taken, the one under way as a part of 1.
        package var steps = SIMD8<Float>.zero

        /// How much of the strands is under way, 0 to 1.
        package var amount: Float {
            let part = steps - steps.rounded(.down)
            return (4 * part * (1 - part)).sum() / 8
        }
        package var description: String { steps == .zero ? "no line" : "line \(steps)" }
    }

    /// What a step reads of the music.
    struct Moment {
        /// How far a synth line leads, 0 to 1.
        var lead: Float
        var melody: MelodyReading
        /// The swell, -1 to 1 (`SwellAnswer.order`).
        var swell: Float
        /// The share nothing else holds the flock.
        var open: Float
        /// How calm and slow the music is, 0 to 1.
        var slow: Float
        var seed: UInt32
    }

    /// How far a new note and a whole swell go toward setting a group off, against a need of its
    /// own drawn from `needs`, so no count of notes does.
    static let noted: Float = 0.8
    static let swelled: Float = 3
    static let needs: ClosedRange<Float> = 0.4...1.2
    /// The most groups under way at once, so most of the body always stands.
    static let most = 3
    /// The seconds a strand's glide takes, in quick music and in slow, and each glide's own share.
    static let glides: (quick: Float, slow: Float) = (0.4, 1)
    static let shares: ClosedRange<Float> = 0.8...1.2
    /// The share of a group's step its last strand waits before it starts.
    package static let late: Float = 0.4
    /// How far a pitch moves to be a new note, in semitones, and how long a rest makes one.
    static let moved: Float = 0.8
    static let restSeconds: Float = 0.25
    /// How long who leads takes to ease.
    static let leadSeconds: Float = 2
    /// How much likelier a look with strands is where one line leads whole.
    static let lift: Float = 1.5
    /// The looks whose strands walk.
    static let looks: Set<Formation> = [.rings, .columns, .lattice]
    static let salt: UInt32 = 0x0575_57A1

    private(set) var frame = Frame()
    /// How far one line leads now, 0 to 1, eased, times the lever.
    private(set) var leading: Float = 0
    /// How fast each group goes, in steps a second; 0 for one at rest.
    private var paces = SIMD8<Float>.zero
    private var charge: Float = 0
    private var need: Float = 0.6
    private var key: Float?
    private var gap: Float = 0
    private var swell: Float = 0
    private var draws: UInt32 = 0

    /// Whether `melody` starts a new note.
    private mutating func hearsNote(_ melody: MelodyReading, dt: Float) -> Bool {
        guard melody.confidence >= LeadPart.sounds, melody.key > 0, melody.key.isFinite else {
            gap += dt
            return false
        }
        defer { gap = 0 }
        if let key, gap < Self.restSeconds, abs(melody.key - key) < Self.moved { return false }
        key = melody.key
        return true
    }

    /// Steps `dt` at `moment` under Strands Follow a Line `lever`.
    mutating func step(_ moment: Moment, lever: Float, dt: Float) {
        guard lever > 0 else {
            self = LineStrands()
            return
        }
        leading += (lever * moment.lead - leading) * SongCues.share(dt, Self.leadSeconds)
        if leading < 1e-3, moment.lead == 0 { leading = 0 }
        let turned = abs(moment.swell - swell)
        swell = moment.swell
        let push = leading * moment.open
        if hearsNote(moment.melody, dt: dt) { charge += Self.noted * push }
        charge += Self.swelled * turned * push
        if charge >= need, let group = resting(moment.seed) {
            let seconds =
                (Self.glides.quick + (Self.glides.slow - Self.glides.quick) * moment.slow)
                * roll(Self.shares, moment.seed) / (1 - Self.late)
            paces[group] = 1 / seconds
            (charge, need) = (0, roll(Self.needs, moment.seed))
        }
        charge = min(charge, Self.needs.upperBound)
        for group in 0..<8 where paces[group] > 0 {
            let from = frame.steps[group].rounded(.down)
            frame.steps[group] = min(frame.steps[group] + paces[group] * dt, from + 1)
            if frame.steps[group] == from + 1 { paces[group] = 0 }
        }
    }

    /// A group at rest, or nil where `most` are under way.
    private mutating func resting(_ seed: UInt32) -> Int? {
        let still = (0..<8).filter { paces[$0] == 0 }
        guard still.count > 8 - Self.most else { return nil }
        return still[min(Int(roll(0...1, seed) * Float(still.count)), still.count - 1)]
    }

    private mutating func roll(_ range: ClosedRange<Float>, _ seed: UInt32) -> Float {
        draws &+= 1
        var random = SeededRandom(seed: seed ^ Self.salt ^ (draws &* 0x9E37_79B9))
        return range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    /// What `formation`'s weight is multiplied by where a line leads by `leading`.
    static func weight(_ formation: Formation, leading: Float) -> Float {
        looks.contains(formation) ? 1 + lift * leading : 1
    }
}

extension LineStrands {
    /// The synthesizer's score over which it is heard, the voice's strength over which the line is
    /// the voice's, and how far a piano's score over the synthesizer's makes it the piano's.
    static let synths: ClosedRange<Float> = 0.4...0.7
    static let voices: ClosedRange<Float> = 0.15...0.45
    static let pianos: ClosedRange<Float> = -0.15...0.1
    /// How far a melody with no map to say what plays it counts, and one the map finds no line in.
    static let unmapped: Float = 0.5
    static let unled: Float = 0.7

    /// How far what sings at `position` of `map` is a synth, 0 to 1.
    static func synth(_ map: SongMap, at position: Double) -> Float {
        guard let sounds = map.sounds else { return unmapped }
        func most(_ labels: [String]) -> Float {
            labels.reduce(0) { max($0, sounds.score($1, at: position)) }
        }
        let synth = most(SoundLabels.synthesizer)
        let voice = map.layers?.voice?.strength(at: position) ?? most(SoundLabels.voice)
        return TrackCharacter.smooth(synth, synths)
            * (1 - TrackCharacter.smooth(voice, voices))
            * (1 - TrackCharacter.smooth(most(SoundLabels.piano) - synth, pianos))
    }
}

extension Director {
    /// Walks the strands by the synth line at the map's `position`, nil with none, after the
    /// swell's own answer, which it reads; more where the map says one line leads, less the more
    /// the drums lead the part. The strands' places are its alone: the lead's part (`LeadPart`)
    /// draws particles out of the body, and the bass's lumps (`BassNotes`) heave a region of it.
    @inline(never) mutating func stepLineStrands(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let map = position == nil ? nil : plan?.map
        let course = LeadPart.counted(map?.deep?.lead?.value(at: position ?? 0) ?? 0)
        let driver = leadVoice.lead(of: .shape)
        let sung = driver?.isFast == true && driver != .piano ? leadChannels.shape.pull : 0
        let synth = map.map { LineStrands.synth($0, at: position ?? 0) } ?? LineStrands.unmapped
        lineStrands.step(
            LineStrands.Moment(
                lead: isIdle
                    ? 0
                    : synth * max(LineStrands.unled * sung, course)
                        * (1 - (1 - course) * answerBudget.drumsLead),
                melody: features.isTapped ? features.melody : .none, swell: synthSwell.order,
                open: 1 - min(max(heldShare(direction), leadIn.build.value, 0), 1),
                slow: max(shown.calm, 1 - shown.pace), seed: trackSeed),
            lever: base.float(.lineStrands), dt: dt)
        direction.lineStrands = lineStrands.frame
    }
}
