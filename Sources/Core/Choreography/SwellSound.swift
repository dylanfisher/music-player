import Analysis
import Foundation

/// What a swell sounds like as it plays, read from the live bands and no map (ADR 0550): how
/// fast its noise changes pitch, and the slow wobble its loudness or its brightness keeps to
/// after it. The noise stirs the flock, finer and quicker the faster it moves; the wobble rocks
/// the shape at its own rate and dies away as the sound does. Values in, values out.
struct SwellSound {
    /// The rates a wobble is looked for at, in cycles a second, each `step` over the last.
    static let slowest: Float = 0.6
    static let step: Float = 1.148_698
    static let count = 16
    static let rates: [Float] = (0..<count).map { slowest * pow(step, Float($0)) }
    /// The cycles each rate is averaged over, and how many a wobble has gone on for when the
    /// rocking starts and is whole: a single jump of the sound rings for fewer.
    static let cycles: Float = 1.3
    static let goesOn: ClosedRange<Float> = 0.8...2
    /// The most a signal counts for either side of its course, so an attack doesn't drown what
    /// follows it.
    static let most: Float = 0.05
    /// The seconds the sound's slow course, which isn't a wobble, is followed over.
    static let courseSeconds: Float = 0.9
    /// How much of a wobble the bands' slow fall (`LiveAnalyzer.releaseSeconds`) hides, for each
    /// radian a second of its rate.
    static let hidden: Float = 0.1
    /// How far one rate stands over the mean of all, or over that of those within `near` steps,
    /// to be a wobble: an attack moves neighboring rates about alike, but the slow ones more. And its depth, half its swing on the bands' scale: from about 1 dB, whole at 4.
    static let near = 4
    static let stands: ClosedRange<Float> = 3...5
    static let standsNear: ClosedRange<Float> = 2.3...3.2
    static let depths: ClosedRange<Float> = 0.016...0.055
    /// How much more another rate or signal must show before the rocking goes over to it.
    static let holds: Float = 1.3
    /// How near a whole share of the beat a rate is the beat's own, which other answers have.
    static let beatNear: Float = 0.07
    static let beatShares: [Float] = [0.5, 1, 1.5, 2, 3, 4]
    /// The seconds the rocking comes in over, and those it settles over, drawn for each.
    static let inSeconds: Float = 0.3
    static let settles: ClosedRange<Float> = 0.7...1.9
    /// How far under the loudest of the last seconds the sound is for the rocking to be gone,
    /// and whole; and the seconds the loudest is remembered over.
    static let fades: ClosedRange<Float> = 0.12...0.45
    static let loudestSeconds: Float = 12
    /// How much of the last seconds is hits, by the mean of the onsets' pulses, for a regular
    /// change of the sound to be the drums' and no wobble, and for the level to stand on them and
    /// not on a swell; the seconds that is; and what a swell over whole drums still stirs.
    static let drummed: ClosedRange<Float> = 0.08...0.32
    static let drumSeconds: Float = 2.5
    static let overDrums: Float = 0.12
    /// What a hit adds to the rocking after it, over how long.
    static let struckSeconds: Float = 5

    /// The octaves a band spans, the pitch's speed in octaves a second that is slow and fast,
    /// and the seconds it is followed over.
    static let octaves: Float = 0.566
    static let speeds: ClosedRange<Float> = 0.4...5
    static let speedSeconds: Float = 0.3
    /// How far the level stands over the quietest of the last seconds in a swell, and how
    /// evenly the bands are filled in noise.
    static let swells: ClosedRange<Float> = 0.05...0.16
    static let noise: ClosedRange<Float> = 0.35...0.62
    static let quietestSeconds: Float = 9
    /// What a swell of noise whose pitch holds still stirs, of one that moves fast.
    static let steady: Float = 0.3
    /// How fast the stirring turns over at a still pitch and at a fast one, in radians a second.
    static let turns = (slow: Float(0.5), fast: Float(5))
    private static let salt: UInt32 = 0x0550_50CD

    /// One signal of the sound: what it is less its slow course, and its part at each rate, as
    /// a pair turning with that rate.
    private struct Voice {
        var course: Float?
        var cosines = SIMD16<Float>.zero
        var sines = SIMD16<Float>.zero
        /// Each rate's depth, squared.
        var squares = SIMD16<Float>.zero

        mutating func step(_ value: Float, phases: SIMD16<Float>, dt: Float) {
            let last = course ?? value
            course = last + (value - last) * SongCues.share(dt, SwellSound.courseSeconds)
            let moves = min(max(value - course!, -SwellSound.most), SwellSound.most)
            for index in 0..<SwellSound.count {
                let share = SongCues.share(dt, SwellSound.cycles / SwellSound.rates[index])
                cosines[index] += (2 * moves * cos(phases[index]) - cosines[index]) * share
                sines[index] += (2 * moves * sin(phases[index]) - sines[index]) * share
            }
            squares = cosines * cosines + sines * sines
        }

        /// How far it wobbles at a rate, half its swing, and how sure it is that it does.
        func wobble(_ index: Int) -> (depth: Float, sure: Float) {
            let (first, last) = (
                max(index - SwellSound.near, 0), min(index + SwellSound.near, SwellSound.count - 1)
            )
            var sum: Float = 0
            for other in first...last { sum += squares[other] }
            let mean = sum / Float(last - first + 1)
            let whole = squares.sum() / Float(SwellSound.count)
            return (
                squares[index].squareRoot(),
                max(
                    TrackCharacter.smooth(squares[index] / max(whole, 1e-8), SwellSound.stands),
                    TrackCharacter.smooth(squares[index] / max(mean, 1e-8), SwellSound.standsNear))
            )
        }
    }

    private(set) var frame = SwellSoundFrame()
    /// The lows, the mids and highs, and the brightness.
    private var voices = [Voice](repeating: Voice(), count: 3)
    private var phases = SIMD16<Float>.zero
    private var found: (voice: Int, rate: Int)?
    /// The cycles there has been a wobble for.
    private var gone: Float = 0
    /// The rocking's rate now, in cycles a second.
    private(set) var rate: Float = 0
    private var phase: Float = 0
    private var amount: Float = 0
    private var settle: Float = 1
    private var struck: Float = 0
    private var loudest: Float = 0
    /// The means of the low and the high onsets' pulses.
    private var hits = SIMD2<Float>.zero
    private var quietest: Float = 1
    /// Nil before any sound, so sound already going isn't a swell out of silence.
    private var level: Float?
    private var pitch: Float?
    /// How fast the noise changes pitch, 0 to 1.
    private(set) var speed: Float = 0
    private var turned: Float = 0
    private var random = SeededRandom(seed: salt)

    mutating func startTrack(seed: UInt32) {
        self = Self()
        random = SeededRandom(seed: seed ^ Self.salt)
    }

    /// What a step reads besides the sound.
    struct Moment {
        /// The levers, each 0 to 1.
        var stirs: Float = 1
        var rocks: Float = 1
        /// A hit's size now, 0 for none, and the beat's seconds while one is sure.
        var hit: Float = 0
        var beat: Float?
        var calm: Float = 0
        /// How far the map says the drums lead the part, 0 with no map.
        var drums: Float = 0
        /// How free the flock is, 0 where something else holds it.
        var open: Float = 1
    }

    mutating func step(_ features: LiveFeatures, _ moment: Moment, dt: Float) {
        guard dt > 0 else { return }
        let bands = features.isTapped ? features.bands : .zero
        var (low, high, sum, middle, peak): (Float, Float, Float, Float, Float) = (0, 0, 0, 0, 0)
        for band in 0..<16 {
            let value = bands[band]
            if band < 5 { low += value / 5 } else { high += value / 11 }
            // Squared, so the pitch is the loudest bands' and not the floor's.
            sum += value * value
            middle += value * value * Float(band)
            peak = max(peak, value)
        }
        let now = sum > 1e-3 ? middle / sum * Self.octaves : pitch ?? 0
        let heard = features.isTapped ? features.level : 0
        let onsets = features.isTapped ? SIMD2(features.onsets.x, features.onsets.z) : .zero
        hits += (onsets - hits) * SongCues.share(dt, Self.drumSeconds)
        if level != nil || heard > 0 {
            let last = level ?? heard
            level = last + (heard - last) * SongCues.share(dt, 0.35)
        }
        rock([low, high, now / 9], moment, heard: heard, dt: dt)
        stir(now, moment, noise: peak > 0 ? (5 * low + 11 * high) / 16 / peak : 0, dt: dt)
    }

    /// The wobble that shows most, how much, 0 to 1, and its angle now.
    private func strongest(_ beat: Float?) -> (at: (voice: Int, rate: Int), size: Float)? {
        var best: (at: (voice: Int, rate: Int), size: Float)?
        for voice in voices.indices {
            for index in 0..<Self.count {
                let rate = Self.rates[index]
                let (depth, sure) = voices[voice].wobble(index)
                let whole = depth * (1 + Self.hidden * 2 * .pi * rate)
                let size = sure * TrackCharacter.smooth(whole, Self.depths)
                let isHeld = found.map { $0.voice == voice && $0.rate == index } == true
                if size > 0, size * (isHeld ? Self.holds : 1) > best?.size ?? 0 {
                    best = ((voice, index), size)
                }
            }
        }
        // What the beat moves is for its own answers.
        if let beat, let rate = best.map({ Self.rates[$0.at.rate] }),
            Self.beatShares.contains(where: {
                abs(rate * beat / $0 - 1) < Self.beatNear + 0.5 * (Self.step - 1)
            })
        {
            return nil
        }
        return best
    }

    private mutating func rock(_ signals: [Float], _ moment: Moment, heard: Float, dt: Float) {
        for index in 0..<Self.count {
            phases[index] = Self.wrapped(phases[index] + 2 * .pi * Self.rates[index] * dt)
        }
        for index in voices.indices { voices[index].step(signals[index], phases: phases, dt: dt) }
        loudest = max(heard, loudest - loudest * SongCues.share(dt, Self.loudestSeconds))
        struck = max(struck - struck * SongCues.share(dt, Self.struckSeconds), min(moment.hit, 1))
        let best = strongest(moment.beat)
        if best != nil, amount < 0.02 {
            frame.seed = Float(Int(random.next() * 4095) + 1)
            settle =
                Self.settles.lowerBound
                + (Self.settles.upperBound - Self.settles.lowerBound) * random.next()
            frame.apart = 0
        }
        found = best?.at
        gone =
            best.map { min(gone + Self.rates[$0.at.rate] * dt, Self.goesOn.upperBound) }
            ?? max(gone - 2 * rate * dt, 0)
        if let (voice, index) = found {
            let own = Self.rates[index]
            rate = amount < 0.02 ? own : rate + (own - rate) * SongCues.share(dt, 0.4)
            let heard = voices[voice]
            let aim = phases[index] - atan2(heard.sines[index], heard.cosines[index])
            phase += Self.wrapped(aim - phase) * (amount < 0.02 ? 1 : SongCues.share(dt, 0.35))
        }
        phase = Self.wrapped(phase + 2 * .pi * rate * dt)
        let aim =
            (best?.size ?? 0) * TrackCharacter.smooth(gone, Self.goesOn) * (0.7 + 0.5 * struck)
            * (1 - TrackCharacter.smooth(loudest - heard, Self.fades))
            * (1 - max(TrackCharacter.smooth(hits.max(), Self.drummed), moment.drums))
        amount +=
            (min(aim, 1) - amount) * SongCues.share(dt, aim > amount ? Self.inSeconds : settle)
        if best == nil, amount < 1e-3 { amount = 0 }
        frame.rocked = frame.rock
        frame.rock =
            amount * moment.rocks * min(max(moment.open, 0), 1) * (1 - 0.45 * moment.calm)
        (frame.rate, frame.phase) = (rate, phase)
        // The parts fall out of step as it goes on.
        frame.apart = min(frame.apart + 0.22 * rate * dt, 1)
    }

    private mutating func stir(_ now: Float, _ moment: Moment, noise: Float, dt: Float) {
        let level = level ?? 0
        if level == 0, quietest == 1 { return }
        let last = pitch ?? now
        let next = last + (now - last) * SongCues.share(dt, 0.06)
        pitch = next
        let moves = TrackCharacter.smooth(
            log2(max(abs(next - last) / dt, 1e-3)),
            log2(Self.speeds.lowerBound)...log2(Self.speeds.upperBound))
        speed += (moves - speed) * SongCues.share(dt, Self.speedSeconds)
        quietest = min(
            level, quietest + (level - quietest) * SongCues.share(dt, Self.quietestSeconds))
        // Noise itself sets off the low onsets, never the high ones.
        let drums = max(TrackCharacter.smooth(hits.y, Self.drummed), moment.drums)
        let aim =
            TrackCharacter.smooth(level - quietest, Self.swells)
            * TrackCharacter.smooth(noise, Self.noise)
            * (Self.steady + (1 - Self.steady) * speed)
            * (1 - (1 - Self.overDrums) * drums) * moment.stirs * min(max(moment.open, 0), 1)
            * (1 - 0.5 * moment.calm)
        frame.stirred = frame.stir
        frame.stir += (aim - frame.stir) * SongCues.share(dt, aim > frame.stir ? 0.25 : 0.8)
        if aim == 0, frame.stir < 1e-3 { frame.stir = 0 }
        frame.fine += (speed - frame.fine) * SongCues.share(dt, 0.5)
        turned = Self.wrapped(
            turned + (Self.turns.slow + (Self.turns.fast - Self.turns.slow) * speed) * dt)
        frame.turned = turned
    }

    /// `angle` within half a turn of 0.
    private static func wrapped(_ angle: Float) -> Float {
        angle - 2 * .pi * (angle / (2 * .pi)).rounded()
    }
}

/// What the renderer takes of a swell's sound each frame.
package struct SwellSoundFrame: Equatable, Sendable, CustomStringConvertible {
    /// How far the wobble rocks the shape now and a step before, its rate in cycles a
    /// second and its angle.
    package var rock: Float = 0
    package var rocked: Float = 0
    package var rate: Float = 0
    package var phase: Float = 0
    /// How far the parts have fallen out of step, 0 to 1, and which way each goes.
    package var apart: Float = 0
    package var seed: Float = 0
    /// How hard the noise stirs now and a step before, how fine, 0 to 1, and how far its
    /// eddies have turned, in radians.
    package var stir: Float = 0
    package var stirred: Float = 0
    package var fine: Float = 0
    package var turned: Float = 0

    package init() {}

    package var runs: Bool { max(rock, rocked, stir, stirred) > 0.004 }
    package var description: String {
        runs ? "rock \(rock) at \(rate) Hz, stir \(stir) fine \(fine)" : "no swell's sound"
    }
}

extension Director {
    /// Steps what the swell sounds like (`SwellSound`) on the `live` features.
    @inline(never) mutating func stepSwellSound(
        _ direction: inout Direction, _ live: LiveFeatures, _ base: TuningValues, _ dt: Float
    ) {
        let (stirs, rocks) = (base.float(.swellStir), base.float(.wobbleRock))
        guard stirs > 0 || rocks > 0 else {
            if dropMoves.sound.frame != SwellSoundFrame() { dropMoves.sound = SwellSound() }
            return
        }
        dropMoves.sound.step(
            live,
            SwellSound.Moment(
                stirs: min(stirs, 1), rocks: min(rocks, 1),
                hit: direction.burst / max(base.float(.directorBurst), 0.1),
                beat: clock.isLocked ? clock.beatSeconds : nil, calm: shown.calm,
                drums: answerBudget.drumsLead,
                open: isIdle ? 0 : 1 - heldShare(direction)), dt: dt)
        let frame = dropMoves.sound.frame
        direction.swellSound = frame.runs ? frame : SwellSoundFrame()
    }
}
