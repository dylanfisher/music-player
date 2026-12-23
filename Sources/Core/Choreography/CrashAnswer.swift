import Analysis
import Foundation

/// A crash and a cymbal swell, read from the live bands alone (ADR 0471). A crash is a
/// broadband onset, the highs (`highBands`, 3.3 kHz up) and the mids (`midBands`) rising
/// together over where they were, whose highs still hold `heldShare` of their rise at
/// `judgeSeconds`, even at their lowest between later hits: a hat's or a snare's highs fall
/// back with the analyzer's release well before then, and a hat raises no mids. Where the
/// map names a cymbal at that second (`SoundNames`) less need hold, where it names none more.
/// Once judged, the crash rings while its highs stay over `endShare` of their rise, and its
/// level follows them down, so its answer lasts as long as the crash does, and no hat over it
/// lifts it again. A crash struck while one rings is judged the same way against the ringing
/// level, and must also reach `strikeShare` of the ringing one's rise: a ride's or a hat's hits
/// over a crash stay under that, fall back too soon or raise no mids. A cymbal swell is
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
    /// The level of the highs and the mids both under which the music was silent or nearly, and
    /// the age a crash struck out of silence fades out between: it may be the mix starting at once, whose
    /// highs stay up and are no cymbal's.
    static let silence: Float = 0.1
    static let openingSeconds: ClosedRange<Float> = 0.5...1.5
    /// How far the highs must rise over a ringing crash for a new strike, less than at rest as
    /// the ringing one has them up, and the share of its rise the strike's peak must reach.
    static let strikeRise: Float = 0.12
    static let strikeShare: Float = 0.7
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

    /// An onset not yet judged: the highs' and mids' level before it, its age, the highs' peak
    /// and lowest since the peak, and the mids' most.
    struct Onset: Equatable {
        var before: Float
        var midBefore: Float
        var age: Float = 0
        var peak: Float
        var low: Float
        var mid: Float

        init(before: Float, midBefore: Float, high: Float, mid: Float) {
            (self.before, self.midBefore) = (before, midBefore)
            (peak, low, self.mid) = (high, high, mid)
        }

        /// Steps `dt` on the highs and mids now; whether the onset is old enough to judge.
        mutating func step(high: Float, mid: Float, dt: Float) -> Bool {
            let now = age + dt
            // A higher hit after the peak, a crash over a hat, starts the judging again.
            if now > CymbalReading.peakSeconds, high > peak + CymbalReading.higherHit {
                self = Onset(before: before, midBefore: midBefore, high: high, mid: mid)
                return false
            }
            age = now
            if now <= CymbalReading.peakSeconds {
                (peak, low, self.mid) = (max(peak, high), high, max(self.mid, mid))
            } else {
                low = min(low, high)
            }
            return now >= CymbalReading.judgeSeconds
        }

        /// Whether the onset is a crash's, with the map's cymbal score `prior`, nil with none.
        func isCrash(prior: Float?) -> Bool {
            let need =
                CymbalReading.heldShare
                - CymbalReading.priorShift * (prior.map { 2 * $0 - 1 } ?? 0)
            return mid - midBefore >= CymbalReading.leastBroad
                && (low - before) / (peak - before) >= need
        }
    }

    enum State: Equatable {
        case resting
        case heard(Onset)
        /// A crash's age, the highs' resting level before it, their peak and its size.
        case ringing(age: Float, before: Float, peak: Float, size: Float)
    }

    private(set) var state = State.resting
    /// The highs' and mids' level under the hits, the ringing crash's own while one rings.
    private var rest: (high: Float, mid: Float)?
    /// Whether the crash ringing was struck out of silence.
    private var opened = false
    /// The onset over a ringing crash not yet judged.
    private var strike: Onset?
    private var floor: Float?
    private var climb: Float = 0
    private var climbing: Float = 0
    /// The crash's level now, 0 to 1: its size times how much of its rise rings on.
    private(set) var crash: Float = 0
    /// The crashes judged so far, and the level the last was struck over, 0 at rest.
    private(set) var crashes = 0
    private(set) var struckOver: Float = 0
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
            (state, strike, crash) = (.resting, nil, 0)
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
                    Onset(before: rested.high, midBefore: rested.mid, high: high, mid: mid))
                return
            }
            followRest(from: rested, high: high, mid: mid, dt: dt)
        case .heard(var onset):
            guard onset.step(high: high, mid: mid, dt: dt) else {
                state = .heard(onset)
                return
            }
            rest = (high, mid)
            if onset.isCrash(prior: prior) {
                struckOver = 0
                opened = max(onset.before, onset.midBefore) < Self.silence
                ring(onset, before: onset.before, high: high)
            } else {
                state = .resting
            }
        case .ringing(let age, let before, let peak, let size):
            let rings = min(max((high - before) / (peak - before), 0), 1)
            if rings < Self.endShare || age + dt > Self.longestSeconds {
                (state, strike, rest, crash) = (.resting, nil, (high, mid), 0)
                return
            }
            state = .ringing(age: age + dt, before: before, peak: peak, size: size)
            let fade =
                opened ? 1 - TrackCharacter.smooth(age + dt, Self.openingSeconds) : 1
            crash = min(crash, size * rings * fade)
            guard var onset = strike else {
                if high - rested.high >= Self.strikeRise {
                    strike = Onset(
                        before: rested.high, midBefore: rested.mid, high: high, mid: mid)
                } else {
                    followRest(from: rested, high: high, mid: mid, dt: dt)
                }
                return
            }
            let judged = onset.step(high: high, mid: mid, dt: dt)
            strike = judged ? nil : onset
            guard judged else { return }
            rest = (high, mid)
            if onset.isCrash(prior: prior),
                onset.peak - before >= Self.strikeShare * (peak - before)
            {
                struckOver = crash
                opened = false
                ring(onset, before: before, high: high)
            }
        }
    }

    /// A crash judged from `onset` rings on over the highs' resting level `before`.
    private mutating func ring(_ onset: Onset, before: Float, high: Float) {
        let rise = onset.peak - before
        let size = min(rise / Self.wholeRise, 1)
        state = .ringing(age: onset.age, before: before, peak: onset.peak, size: size)
        crashes += 1
        crash = size * min(max((high - before) / rise, 0), 1)
    }

    /// The resting level follows the highs and mids from `rested`, fast down and slowly up.
    private mutating func followRest(
        from rested: (high: Float, mid: Float), high: Float, mid: Float, dt: Float
    ) {
        func follow(_ rest: Float, _ now: Float) -> Float {
            rest + (now - rest)
                * SongCues.share(dt, now < rest ? Self.floorFall : Self.restSeconds)
        }
        rest = (follow(rested.high, high), follow(rested.mid, mid))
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
/// (`BuildRise.release`, rule 17), never as one sheet: its outer shell alone, `reach` deep, so
/// the skin comes off as a loose spray and the core stays whole; both follow the crash's own decay
/// (`CymbalReading.crash`). A cymbal swell winds the body up as it climbs into the boundary:
/// the orbs turn it faster, each particle by its distance from them, and its streaks grow, with
/// a little of the hats' sparkle and of white; it unwinds as the climb stops. A crash on a
/// section's first beat marks an arrival, so its release is fuller, `arrivalRelease`, with no
/// more light or white. A crash struck while one still rings throws the body as any does, but
/// with `overLight` of the light and white, or as much as the ringing one still had, so a run
/// of crashes is no run of flashes. No camera move.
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
    /// How deep the release goes, a share of the body's radius from its edge in, and the
    /// seconds it comes in over; it falls with the crash.
    static let reach: Float = 0.2
    static let throwSeconds: Float = 0.05
    /// The least share of its light and white a crash struck over a ringing one takes.
    static let overLight: Float = 0.5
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
    /// The release's throw now.
    private(set) var thrown: Float = 0
    /// The share of its light and white the crash ringing takes.
    private(set) var lit: Float = 1

    /// Steps `dt` on `features`; `opens`, whether a crash judged this step struck on a
    /// section's first beat.
    mutating func step(
        _ features: LiveFeatures, prior: Float?, opens: Bool = false, lever: Float, dt: Float
    ) {
        guard lever > 0 || reading.crash > 0 || reading.swell > 0 else {
            (crash, swell, thrown) = (0, 0, 0)
            return
        }
        let judged = reading.crashes
        reading.step(features, prior: prior, dt: dt)
        if reading.crashes > judged {
            arrives = opens
            let over = reading.struckOver
            if over == 0 { arrival = 0 }
            // The light goes on from the ringing one's, itself a share of its level.
            lit = over == 0 ? 1 : min(max(Self.overLight, lit * over / reading.crash), 1)
        }
        arrival += ((arrives ? 1 : 0) - arrival) * SongCues.share(dt, Self.arrivalSeconds)
        (crash, swell) = (lever * reading.crash, lever * reading.swell)
        let full = (Self.release + (Self.arrivalRelease - Self.release) * arrival) * crash
        thrown = min(full, thrown + (full - thrown) * SongCues.share(dt, Self.throwSeconds))
    }

    /// Answers on `direction`, the crash's light and whiteness by `light`, the share a crash
    /// on another verb keeps (`DrumVerbs`), and the swell's streaks given way by `build`, which
    /// lengthens them itself (`DropLeadIn`); sets the marker, the larger of the two.
    func apply(to direction: inout Direction, light: Float = 1, build: Float = 0) {
        direction.crash = max(crash, swell)
        guard crash > 0 || swell > 0 else { return }
        let light = light * lit
        direction.light *= 1 + Self.light * crash * light
        direction.whiteness = min(
            direction.whiteness + Self.whiteness * crash * light + Self.swellWhiteness * swell, 1)
        if thrown > 0 { direction.letOut(thrown, reach: Self.reach) }
        direction.hatSparkleLight *= 1 + Self.sparkle * swell
        direction.orbSpin = MomentAnswer.scaled(
            direction.orbSpin, 1 + Self.winding * swell, in: .orbSpin)
        direction.streakFrames = MomentAnswer.scaled(
            direction.streakFrames, 1 + Self.trailing * swell * (1 - min(max(build, 0), 1)),
            in: .streakFrames)
    }
}
