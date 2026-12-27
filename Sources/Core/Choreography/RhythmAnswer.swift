import Analysis
import Foundation

/// Rhythm Answer (ADR 0474, plan item 32): the rhythm the deep map reads under the section
/// playing (`DeepMap.SectionReading.rhythm`) shapes the background pulse (ADR 0429): the
/// director's low pulse on the grid, which the light pump, the low orb's onset and the thump
/// follow, and the breath. Four on the floor and a straight beat are the reference and keep
/// it as it is. Half time pulses every second beat, or every second period, as deep as the
/// period's own pulse and fading slower, and breathes over twice the period, larger. A
/// breakbeat, a two-step and a tresillo pulse on the section's own hits (`OwnRhythm`), and where
/// there are none on their pattern's kick and snare places in the bar, the off-grid ones at
/// `offGridShare`, the tresillo's 3+3+2 weighted; an off-beat place lands late by the section's
/// swing. With no pulse the low pulse and the breath fade out and
/// the body drifts on its slow forces. Where the map has the kick's course (ADR 0504), a kick
/// at half time inside a four on the floor or a straight section pulses as half time does,
/// and one that drops out for a few bars takes the pulse with it, each read `easeBars` ahead,
/// so the pulse has changed when the kick does and is back on the beat the kick is. A rhythm the
/// map isn't sure of takes the pulse only as far as it is (`sureness`). Where the drums tracker
/// hears kicks the heard kicks lead the low pulse, as before. Forces and light only (rule 17);
/// the camera's pattern per rhythm is left. The answer eases over a bar, out and in again at a
/// change of rhythm. At Rhythm Answer 0 nothing changes. Values in, values out.
struct RhythmAnswer {
    /// A pattern's off-grid places' pulse, a share of an on-beat one's.
    static let offGridShare: Float = 0.6
    /// How much larger half time's breath is than the period's.
    static let halfTimeSize: Float = 1.25
    /// The bars the answer eases in and out over.
    static let easeBars: Float = 1
    /// A step of the position longer than this is a seek, which fires nothing.
    static let seekSeconds = 0.5
    /// The reading's confidence from which its rhythm answers whole: what a break is read at with
    /// two of its three signs.
    static let sure: Float = 0.5

    /// What of a section's reading shapes the pulse.
    struct Feel: Equatable {
        var rhythm: DeepMap.SectionReading.Rhythm
        /// 0 straight to 1 a full triplet.
        var swing: Float
    }

    /// The share answering now, Rhythm Answer times how sure the lead is, eased toward the lead.
    private(set) var share: Float = 0
    /// How far half time has the breath, whatever its share: Rhythm Answer eased as the share is.
    private var handed: Float = 0
    /// The feel leading, kept while its answer eases out.
    private(set) var lead: Feel?
    /// The pattern's low pulse, set on its places and fading between them.
    private(set) var pulse: Float = 0
    private var fadeSeconds = Director.beatKickSeconds
    /// The beats since the grid's first downbeat at the last step.
    private var last: Double?
    /// The hits the pulse falls on in the pattern's stead (ADR 0634).
    private var own = OwnRhythm()

    /// The places in a bar of 4 beats `rhythm` pulses on, in beats from its downbeat, with
    /// each one's weight; nil for a rhythm that keeps the pulse as it is, empty for none.
    /// Half time's are its every second beat (`crossed`).
    static func places(_ rhythm: DeepMap.SectionReading.Rhythm) -> [(beat: Double, weight: Float)]?
    {
        switch rhythm {
        case .fourOnTheFloor, .straight: nil
        case .halfTime: [(0, 1), (2, 1)]
        // Kicks on the one and the and of three, the and of one, snares on two and four.
        case .breakbeat: [(0, 1), (0.5, offGridShare), (1, 1), (2.5, offGridShare), (3, 1)]
        // A kick on the one that skips two and four, kicks after them, snares on two and four.
        case .twoStep: [(0, 1), (1, 1), (1.75, offGridShare), (2.5, offGridShare), (3, 1)]
        // 3+3+2 eighths: the one, the and of two, four.
        case .tresillo: [(0, 1), (1.5, 0.8), (3, 0.9)]
        case .noPulse: []
        }
    }

    /// `beat`, a place in the bar, moved late by `swing`: an eighth's off-beat toward the
    /// triplet's two thirds, a sixteenth's toward its third of the half beat.
    static func swung(_ beat: Double, swing: Float) -> Double {
        let part = beat - beat.rounded(.down)
        if abs(part - 0.5) < 1e-6 { return beat + Double(swing) / 6 }
        if abs(part - 0.25) < 1e-6 || abs(part - 0.75) < 1e-6 { return beat + Double(swing) / 12 }
        return beat
    }

    /// The largest weight of `feel`'s places in beats after `from` up to `to`, counted from the
    /// grid's first downbeat, with the pulse's `period` in beats; nil for none. Half time
    /// pulses every second period; a pattern in each bar that starts a period over a bar.
    static func crossed(_ feel: Feel, period: Int, from: Double, to: Double) -> Float? {
        if feel.rhythm == .halfTime {
            let every = Double(2 * max(period, 1))
            return ((from / every).rounded(.down) + 1) * every <= to ? 1 : nil
        }
        guard let places = places(feel.rhythm), !places.isEmpty else { return nil }
        let barBeats = Double(Director.barBeats)
        let bars = max(period / Director.barBeats, 1)
        var best: Float?
        var bar = Int((from / barBeats).rounded(.down)) - 1
        while Double(bar) * barBeats <= to {
            if (bar % bars + bars) % bars == 0 {
                for place in places {
                    let at = Double(bar) * barBeats + swung(place.beat, swing: feel.swing)
                    if from < at, at <= to { best = max(best ?? 0, place.weight) }
                }
            }
            bar += 1
        }
        return best
    }

    /// The reading of `deep`'s section at `position`.
    static func reading(_ deep: DeepMap, at position: Double) -> DeepMap.SectionReading? {
        guard
            let index = deep.sections.firstIndex(where: {
                $0.startSeconds <= position && position < $0.endSeconds
            }), deep.readings.indices.contains(index)
        else { return nil }
        return deep.readings[index]
    }

    /// The feel of `deep`'s section at `position`.
    static func feel(_ deep: DeepMap, at position: Double) -> Feel? {
        reading(deep, at: position).map { Feel(rhythm: $0.rhythm, swing: $0.swing) }
    }

    /// How far a rhythm read at `confidence` answers, 0 to 1: a half time whose snare is hardly
    /// more on the third beat than on the second and fourth, or a part with nearly enough hits for
    /// a beat, leaves most of the pulse as it was.
    static func sureness(_ confidence: Float) -> Float { min(confidence / sure, 1) }

    /// `feel`, or where its rhythm keeps the pulse as it is, the one the `kick`'s spell gives.
    static func feel(_ feel: Feel?, kick: KickPattern.Kind?) -> Feel? {
        guard let feel, let kick, places(feel.rhythm) == nil else { return feel }
        return Feel(rhythm: kick == .half ? .halfTime : .noPulse, swing: feel.swing)
    }

    /// Steps `dt` at the map's `position`, nil with none, with what the `kick` does
    /// `easeBars` ahead of it, under Rhythm Answer `lever`, with the
    /// pulse's `period` in beats and a beat of `beat` seconds. The map's hits take the pattern's
    /// places under Own Rhythm `ownLever`, as the sound `heard` reaches each, nil while where it is
    /// in the song isn't known.
    mutating func step(
        _ deep: DeepMap?, bars: DeepMap.Bars?, at position: Double?, kick: KickPattern.Kind? = nil,
        lever: Float, ownLever: Float = 0, heard: Double? = nil,
        period: Int, beat: Float, dt: Float
    ) {
        let reading = position.flatMap { at in deep.flatMap { Self.reading($0, at: at) } }
        let feel = position.flatMap { at in deep.flatMap { Self.feel($0, at: at) } }
        let now = Self.feel(feel, kick: kick)
            .flatMap { Self.places($0.rhythm) == nil ? nil : $0 }
        if share == 0 { lead = now }
        // What the kick's own spell gives is sure.
        let sureness = now == feel ? reading.map { Self.sureness($0.rhythmConfidence) } ?? 1 : 1
        let whole: Float = now != nil && now == lead ? lever : 0
        let target = whole * sureness
        let step = SongCues.share(dt, Self.easeBars * Float(Director.barBeats) * beat)
        share += (target - share) * step
        handed += (whole - handed) * step
        if share < 1e-4 && target == 0 { (share, handed) = (0, 0) }
        if dt > 0 { pulse *= exp(-dt / fadeSeconds) }
        guard share > 0, let lead, let position, let bars else {
            (last, own) = (nil, OwnRhythm())
            return
        }
        let grid = bars.grid
        let beats = (position - grid.seconds(ofBeat: bars.firstDownbeat)) / grid.beatSeconds
        defer { last = beats }
        let place = last.flatMap { last in
            beats > last && (beats - last) * grid.beatSeconds <= Self.seekSeconds
                ? Self.crossed(lead, period: period, from: last, to: beats) : nil
        }
        let moment = OwnRhythm.Moment(
            feel: lead, period: period, bars: bars, hits: deep?.hits, heard: heard)
        guard let weight = own.weight(place: place, moment, lever: ownLever) else { return }
        pulse = max(pulse, weight * PulsePeriod.depth(period))
        let slower = lead.rhythm == .halfTime ? 2 * period : period
        fadeSeconds = Director.beatKickSeconds * PulsePeriod.fade(slower)
    }

    /// Answers on `direction`: the low pulse on the grid moved toward the pattern's unless
    /// kicks are `hearing`, and the breath, half time's over twice `period` on `clock` at
    /// Breath on the Beat `onBeat`, handed over at rest; and the share for the panel's marker.
    func apply(
        to direction: inout Direction, clock: BeatClock, period: Int, onBeat: Float,
        hearing: Bool
    ) {
        direction.rhythm = share
        guard share > 0, let lead else { return }
        if !hearing, let low = direction.lowOnset {
            direction.lowOnset = low + (pulse - low) * share
        }
        switch lead.rhythm {
        case .noPulse:
            direction.breath.x *= 1 - share
        case .halfTime:
            // The period's breath shrinks to nothing over the first half of the ease, and the
            // slower one grows from nothing over the second, larger the surer the half time is.
            if handed < 0.5 {
                direction.breath.x *= 1 - 2 * handed
            } else {
                let larger = 1 + (Self.halfTimeSize - 1) * share / handed
                let size = (2 * handed - 1) * larger * direction.breath.x
                let slower = min(2 * period, PulsePeriod.beats[PulsePeriod.beats.count - 1])
                direction.breath = Director.breath(size, clock, period: slower, onBeat: onBeat)
            }
        default: break
        }
    }
}

extension Director {
    /// The section's rhythm's shape of the pulse on `direction` at the map's `position`, nil
    /// with none (`RhythmAnswer`). Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepRhythm(
        _ direction: inout Direction, at position: Double?, base: TuningValues, dt: Float
    ) {
        let period = pulsePeriod.period
        let (beat, hearing) = (clock.beatSeconds, heardKick.hearing)
        let ahead = Double(RhythmAnswer.easeBars * Float(Director.barBeats) * beat)
        pulsePeriod.rhythm.step(
            plan?.map.deep, bars: position.flatMap { plan?.beat.bars(at: $0) }, at: position,
            kick: position.flatMap { plan?.kick.kind(at: $0 + ahead) },
            lever: base.float(.rhythmAnswer), ownLever: base.float(.ownRhythm),
            heard: onTime.heard, period: period,
            beat: beat, dt: dt)
        pulsePeriod.rhythm.apply(
            to: &direction, clock: clock, period: period, onBeat: base.float(.breathOnBeat),
            hearing: hearing)
    }
}
