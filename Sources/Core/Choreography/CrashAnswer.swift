import Analysis
import Foundation

/// A crash and a cymbal swell, read from the live bands alone (ADR 0471). A crash is a
/// broadband onset, the highs (`highBands`, 3.3 kHz up) and the mids (`midBands`) rising
/// together over where they were, whose highs still hold `heldShare` of their rise at
/// `judgeSeconds`, even at their lowest between later hits: a hat's or a snare's highs fall
/// back with the analyzer's release well before then, and a hat raises no mids. Where the
/// map names a cymbal at that second (`SoundNames`) less need hold, where it names none more.
/// Once judged, the crash rings while its highs stay over `endShare` of their rise, and its
/// level follows them down, so its answer lasts as long as the crash does. A cymbal swell is
/// the highs' floor, which skips the hits, climbing steadily for `swellSeconds`: a reversed
/// cymbal or a ride's roll into a boundary. Values in, values out.
struct CymbalReading {
    static let highBands = 12..<16
    static let midBands = 7..<11
    /// The seconds the highs' and mids' resting level rises over while nothing rings; it
    /// falls over `floorFall`, so it sits under the hits.
    static let restSeconds: Float = 1
    /// How far the highs and the mids must rise over their resting level for a crash.
    static let leastRise: Float = 0.25
    static let leastBroad: Float = 0.1
    /// The seconds the onset's peak is taken over, and the age a crash is judged at.
    static let peakSeconds: Float = 0.1
    static let judgeSeconds: Float = 0.35
    /// How far over the peak a later hit must reach to be judged in its place.
    static let higherHit: Float = 0.05
    /// The share of its rise the highs' lowest since the peak must hold, and how far a sure
    /// cymbal or none in the map moves it.
    static let heldShare: Float = 0.6
    static let priorShift: Float = 0.15
    /// The share of its rise under which a crash has ended, and its longest.
    static let endShare: Float = 0.1
    static let longestSeconds: Float = 8
    /// The rise of a whole crash, over its resting level, from the least.
    static let wholeRise: Float = 0.6
    /// The highs' floor falls over `floorFall` and rises over `floorRise`, so it sits under
    /// the hits; its climb a second, followed over `climbSeconds`, is a swell's between
    /// `swellClimb`'s bounds, and a whole swell has climbed for `swellSeconds`.
    static let floorFall: Float = 0.05
    static let floorRise: Float = 0.5
    static let climbSeconds: Float = 0.5
    static let swellClimb: ClosedRange<Float> = 0.04...0.5
    static let swellSeconds: ClosedRange<Float> = 1...3
    /// The seconds a swell eases out over once its climb stops.
    static let swellFade: Float = 0.5

    enum State: Equatable {
        case resting
        /// An onset not yet judged: its age, the highs' and mids' resting levels before it,
        /// the highs' peak and lowest since the peak, and the mids' most.
        case heard(
            age: Float, before: Float, midBefore: Float, peak: Float, low: Float,
            mid: Float)
        case ringing(age: Float, before: Float, peak: Float, size: Float)
    }

    private(set) var state = State.resting
    private var rest: (high: Float, mid: Float)?
    private var floor: Float?
    private var climb: Float = 0
    private var climbing: Float = 0
    /// The crash's level now, 0 to 1: its size times how much of its rise rings on.
    private(set) var crash: Float = 0
    /// The crashes judged so far.
    private(set) var crashes = 0
    /// The swell now, 0 to 1.
    private(set) var swell: Float = 0

    static func mean(_ bands: SIMD16<Float>, _ range: Range<Int>) -> Float {
        range.reduce(0) { $0 + bands[$1] } / Float(range.count)
    }

    /// Steps `dt` on `features`, with the map's cymbal score at this second, `prior`, nil
    /// with no map.
    mutating func step(_ features: LiveFeatures, prior: Float?, dt: Float) {
        guard dt > 0 else { return }
        guard features.isTapped else {
            (state, crash) = (.resting, 0)
            swell -= swell * SongCues.share(dt, Self.swellFade)
            return
        }
        let high = Self.mean(features.bands, Self.highBands)
        let mid = Self.mean(features.bands, Self.midBands)
        stepCrash(high: high, mid: mid, prior: prior, dt: dt)
        stepSwell(high: high, dt: dt)
    }

    private mutating func stepCrash(high: Float, mid: Float, prior: Float?, dt: Float) {
        let rested = rest ?? (high, mid)
        switch state {
        case .resting:
            crash = 0
            if high - rested.high >= Self.leastRise {
                state = .heard(
                    age: 0, before: rested.high, midBefore: rested.mid, peak: high, low: high,
                    mid: mid)
                return
            }
            func follow(_ rest: Float, _ now: Float) -> Float {
                rest + (now - rest)
                    * SongCues.share(dt, now < rest ? Self.floorFall : Self.restSeconds)
            }
            rest = (follow(rested.high, high), follow(rested.mid, mid))
        case .heard(let age, let before, let midBefore, var peak, var low, var most):
            let now = age + dt
            // A higher hit after the peak, a crash over a hat, starts the judging again.
            if now > Self.peakSeconds, high > peak + Self.higherHit {
                state = .heard(
                    age: 0, before: before, midBefore: midBefore, peak: high, low: high, mid: mid)
                return
            }
            if now <= Self.peakSeconds {
                peak = max(peak, high)
                low = high
                most = max(most, mid)
            } else {
                low = min(low, high)
            }
            guard now >= Self.judgeSeconds else {
                state = .heard(
                    age: now, before: before, midBefore: midBefore, peak: peak, low: low,
                    mid: most)
                return
            }
            let rise = peak - before
            let need = Self.heldShare - Self.priorShift * (prior.map { 2 * $0 - 1 } ?? 0)
            if most - midBefore >= Self.leastBroad, (low - before) / rise >= need {
                let size = min(rise / Self.wholeRise, 1)
                state = .ringing(age: now, before: before, peak: peak, size: size)
                crashes += 1
                crash = size * min(max((high - before) / rise, 0), 1)
            } else {
                (state, rest) = (.resting, (high, mid))
            }
        case .ringing(let age, let before, let peak, let size):
            let rings = min(max((high - before) / (peak - before), 0), 1)
            if rings < Self.endShare || age + dt > Self.longestSeconds {
                (state, rest, crash) = (.resting, (high, mid), 0)
            } else {
                state = .ringing(age: age + dt, before: before, peak: peak, size: size)
                crash = size * rings
            }
        }
    }

    private mutating func stepSwell(high: Float, dt: Float) {
        guard let last = floor else {
            floor = high
            return
        }
        let now =
            last + (high - last) * SongCues.share(dt, high < last ? Self.floorFall : Self.floorRise)
        floor = now
        climb += ((now - last) / dt - climb) * SongCues.share(dt, Self.climbSeconds)
        let resting = state == .resting
        climbing = resting && Self.swellClimb.contains(climb) ? climbing + dt : 0
        if climbing > 0 {
            swell = max(swell, TrackCharacter.smooth(climbing, Self.swellSeconds))
        } else {
            swell -= swell * SongCues.share(dt, Self.swellFade)
            if swell < 1e-4 { swell = 0 }
        }
    }
}

/// Crash Answer (ADR 0471): a crash's bright release washes through the body's light, and the
/// body is let out, each particle its own way and strength through the build's release throw
/// (`BuildRise.release`, rule 17), never as one sheet; both follow the crash's own decay
/// (`CymbalReading.crash`). A cymbal swell winds the body up as it climbs into the boundary:
/// the orbs turn it faster, each particle by its distance from them, and its streaks grow, with
/// a little of the hats' sparkle and of white; it unwinds as the climb stops. A crash on a
/// section's first beat marks an arrival, so its release is fuller, `arrivalRelease`, with no
/// more light or white. No camera move.
/// At Crash Answer 0 nothing changes.
struct CrashAnswer {
    /// At a whole crash: the light's gain, the whiteness added and the release's throw, a
    /// share of a drop's whole.
    static let light: Float = 0.6
    static let whiteness: Float = 0.25
    static let release: Float = 0.25
    /// The release's throw on a section's first beat, and the seconds it comes in over from the
    /// usual one, so the body isn't let out in one frame.
    static let arrivalRelease: Float = 0.5
    static let arrivalSeconds: Float = 0.1
    /// At a whole swell: the orbs' spin's gain and the streaks', and the hats' sparkle's
    /// light's gain and the whiteness added.
    static let winding: Float = 0.8
    static let trailing: Float = 0.6
    static let sparkle: Float = 0.75
    static let swellWhiteness: Float = 0.05

    private(set) var reading = CymbalReading()
    /// The crash's and the swell's answers now, Crash Answer times each.
    private(set) var crash: Float = 0
    private(set) var swell: Float = 0
    /// Whether the crash ringing struck on a section's first beat, and that eased.
    private var arrives = false
    private(set) var arrival: Float = 0

    /// Steps `dt` on `features`; `opens`, whether a crash judged this step struck on a
    /// section's first beat.
    mutating func step(
        _ features: LiveFeatures, prior: Float?, opens: Bool = false, lever: Float, dt: Float
    ) {
        guard lever > 0 || reading.crash > 0 || reading.swell > 0 else {
            (crash, swell) = (0, 0)
            return
        }
        let judged = reading.crashes
        reading.step(features, prior: prior, dt: dt)
        if reading.crashes > judged { (arrives, arrival) = (opens, 0) }
        if arrives { arrival += (1 - arrival) * SongCues.share(dt, Self.arrivalSeconds) }
        (crash, swell) = (lever * reading.crash, lever * reading.swell)
    }

    /// Answers on `direction`, the crash's light and whiteness by `light`, the share a crash
    /// on another verb keeps (`DrumVerbs`), and the swell's streaks given way by `build`, which
    /// lengthens them itself (`DropLeadIn`); sets the marker, the larger of the two.
    func apply(to direction: inout Direction, light: Float = 1, build: Float = 0) {
        direction.crash = max(crash, swell)
        guard crash > 0 || swell > 0 else { return }
        direction.light *= 1 + Self.light * crash * light
        direction.whiteness = min(
            direction.whiteness + Self.whiteness * crash * light + Self.swellWhiteness * swell, 1)
        let thrown = Self.release + (Self.arrivalRelease - Self.release) * arrival
        direction.release = max(direction.release, thrown * crash)
        direction.hatSparkleLight *= 1 + Self.sparkle * swell
        direction.orbSpin = MomentAnswer.scaled(
            direction.orbSpin, 1 + Self.winding * swell, in: .orbSpin)
        direction.streakFrames = MomentAnswer.scaled(
            direction.streakFrames, 1 + Self.trailing * swell * (1 - min(max(build, 0), 1)),
            in: .streakFrames)
    }
}
