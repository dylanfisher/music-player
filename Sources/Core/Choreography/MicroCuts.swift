import Analysis
import Foundation
import simd

/// Small quick cuts on a run of hits (plan entry 26 C, ADR 0633). The owner: "we can also play more with
/// multiple quick, and super quick, cuts that jump only slightly".
///
/// Every hit heats a `run`, more the closer it follows the last one, and the run cools within a beat.
/// How far it stands over what the part usually has is the `urge`: a fill, a roll or a riff's stabs
/// raise it, and one that goes on becomes the usual and lets it go. Each hit of a run may shift the view
/// by a few degrees and a little of its distance, less the closer the hits come, and leans the way the last
/// shift went. A hard hit on a bar's first beat with a run behind it may be a full cut. Nothing says how
/// many there are or where they go. The trails are kept. Values in, values out.
struct MicroCuts {
    /// A hit: how hard, 0 to 1, how long ago it struck, and whether it is a drum's.
    struct Hit {
        var strength: Float
        var late: Float
        var isDrum = true
    }

    /// The share of a beat over which a hit's heat falls with its distance from the last, and the beats
    /// over which the run cools by e.
    static let closeBeats: Float = 0.35
    static let coolBeats: Float = 1
    /// Two hits nearer than this are one, struck together and told apart by what heard them.
    static let apart: Float = 0.06
    /// The beats the usual heat is eased over, what is added to it, and how many times that the run's
    /// heat is as the urge starts and as it is whole.
    static let usualBeats: Float = 24
    static let bare: Float = 0.12
    static let over: ClosedRange<Float> = 1.15...1.9
    /// The drums' hits a beat, or where the tracker misses them the usual heat, and the part's energy
    /// over which there comes to be a beat to move on.
    static let beating: ClosedRange<Float> = 0.3...0.65
    static let heats: ClosedRange<Float> = 0.12...0.3
    static let energies: ClosedRange<Float> = 0.15...0.45
    /// A shift's turn, in radians, from hits an eighth of a beat apart to those three quarters apart,
    /// and how much of that the distance changes by at the most, as a share.
    static let turns: ClosedRange<Float> = 0.07...0.2
    static let gaps: ClosedRange<Float> = 0.125...0.75
    static let nears: Float = 0.45
    /// How far a shift's way may bend from the last one's, in radians, and the beats with no shift after
    /// which the next goes its own way.
    static let bend: Float = 0.7
    static let forgetBeats: Float = 2
    /// How much likelier a shift is within these beats of the last one: a run holds together.
    static let goesOn: Float = 4
    static let goesOnBeats: Float = 1.5
    /// The shifts that take the wish for more down by e, and the seconds they are forgotten over.
    static let spends: Float = 7
    static let fades: Float = 16
    /// How far each track leans to them, drawn once.
    static let leanings: ClosedRange<Float> = 0.5...1
    /// The hardest hits, which may be a full cut, how likely they are to, and how near the bar's first
    /// beat they strike, in beats.
    static let hard: Float = 0.6
    static let cuts: Float = 0.6
    static let onBeat: Float = 0.15
    static let salt: UInt32 = 0x26C0_CC75
    /// The log's words for a run's first shift.
    static let note = "camera micro-cuts"

    let seed: UInt32
    /// How far they are played (Micro-cuts), 0 to 1.
    var share: Float = 0
    private var random: SeededRandom
    private let lean: Float
    /// The onsets' pulse as last heard, which tells a new one.
    var onset: Float = 0
    /// The hits heard since the last step.
    private var heard: [Hit] = []
    private(set) var run: Float = 0
    /// How far the drums are in a run by the map (`HitRuns`), 0 with none.
    var known: Float = 0
    private(set) var usual: Float = 0
    /// The drums' hits a beat, eased as the usual is.
    private(set) var pulse: Float = 0
    private var since: Float = .infinity
    private var sinceShift: Float = .infinity
    /// The shifts made lately, fading.
    private(set) var spent: Float = 0
    private var way: Float = 0
    private var toward: Float = 0
    /// Whether the last shift began a run of them, for the log.
    private(set) var began = false

    init(seed: UInt32, share: Float = 0) {
        (self.seed, self.share) = (seed, share)
        random = SeededRandom(seed: seed ^ Self.salt)
        lean = BoundOutline.within(Self.leanings, random.next())
    }

    /// How far the hits come thicker than the part's usual, 0 to 1.
    var urge: Float {
        max(TrackCharacter.smooth(run / (usual + Self.bare), Self.over), known)
    }

    /// How much of a beat there is to move on in a part of `energy`, 0 to 1: none in calm music, whose
    /// hits come too seldom to add up.
    func grounds(_ energy: Float) -> Float {
        max(TrackCharacter.smooth(pulse, Self.beating), TrackCharacter.smooth(usual, Self.heats))
            * TrackCharacter.smooth(energy, Self.energies)
    }

    /// Hears a hit, which the next step takes.
    mutating func hear(_ hit: Hit) { heard.append(hit) }

    /// What a hit comes to.
    enum Shift: Equatable {
        case turn(SIMD2<Float>, near: Float)
        case cut
    }

    /// Steps `dt` at a beat `beat` long, on the hits heard: the shift the last of them brings, at
    /// `share` of its chance, nil with none. `onBar` with a bar's first beat no farther than `onBeat`.
    mutating func step(dt: Float, beat: Float, share: Float, onBar: Bool) -> Shift? {
        began = false
        let cool = exp(-dt / (Self.coolBeats * beat))
        run *= cool
        usual += (run - usual) * SongCues.share(dt, Self.usualBeats * beat)
        pulse *= exp(-dt / (Self.usualBeats * beat))
        (since, sinceShift) = (since + dt, sinceShift + dt)
        spent *= exp(-dt / Self.fades)
        var shift: Shift?
        for hit in heard {
            let gap = since - hit.late
            guard gap >= Self.apart else { continue }
            since = hit.late
            pulse += hit.isDrum ? 1 / Self.usualBeats : 0
            run += (0.4 + 0.6 * hit.strength) * exp(-gap / (Self.closeBeats * beat))
            shift = self.shift(hit, gap: gap / beat, beat: beat, share: share, onBar: onBar)
        }
        heard = []
        return shift
    }

    /// The same count of numbers each time, whatever it decides.
    private mutating func shift(
        _ hit: Hit, gap: Float, beat: Float, share: Float, onBar: Bool
    ) -> Shift? {
        let (any, bent, size, new) = (random.next(), random.next(), random.next(), random.next())
        let on = sinceShift < Self.goesOnBeats * beat ? Self.goesOn : 1
        let wish = lean * urge * exp(-spent / Self.spends)
        guard any < share * wish * on * (0.4 + 0.6 * hit.strength) else { return nil }
        if onBar, hit.strength >= Self.hard, size < Self.cuts { return .cut }
        if sinceShift > Self.forgetBeats * beat {
            (way, toward, began) = (2 * .pi * new, 2 * bent - 1, true)
        } else {
            way += Self.bend * (2 * bent - 1)
        }
        sinceShift = 0
        spent += 1
        let close = TrackCharacter.smooth(gap, Self.gaps)
        let turn = BoundOutline.within(Self.turns, close) * (0.85 + 0.3 * size)
        return .turn(turn * SIMD2(cos(way), sin(way)), near: 1 - Self.nears * turn * toward)
    }
}

extension CameraCuts {
    /// Hears the drums, the onsets of the middle of the sound and the riff's notes for the micro-cuts,
    /// the drums in a `run` by the map.
    mutating func hear(_ features: LiveFeatures, riff: RiffReading, run: Float = 0) {
        micro.known = run
        let drums = features.drums
        if drums.isKick {
            micro.hear(.init(strength: Self.hardness(drums.kick), late: 0))
        }
        if drums.snare > 0, drums.snareConfidence >= DrumReading.heard {
            micro.hear(.init(strength: Self.hardness(drums.snare), late: drums.snareLateSeconds))
        }
        // Each is told once judged, or as it sounds where the map holds it (`HitsOnTime`).
        let (other, late) =
            drums.tom >= drums.clap
            ? (drums.tom, drums.tomLateSeconds) : (drums.clap, drums.clapLateSeconds)
        if other > 0 { micro.hear(.init(strength: Self.hardness(other), late: late)) }
        if FlockEvents.isOnset(features.onsets.y, after: micro.onset) {
            micro.hear(.init(strength: 0.4, late: 0, isDrum: false))
        }
        micro.onset = features.onsets.y
        if riff.onset, !riff.inSeconds, riff.figureConfidence >= TrackerRun.leading {
            micro.hear(.init(strength: 0.4, late: 0, isDrum: false))
        }
    }

    private static func hardness(_ strength: Float) -> Float {
        TrackCharacter.smooth(strength, LoneKick.heavy)
    }

    /// Steps what is laid over the camera's way. `rate` is how readily the camera cuts at all, and `free`
    /// says that nothing else holds it.
    mutating func stepLaid(_ moment: Moment, dt: Float, rate: Float, free: Bool, barDue: Bool) {
        if micro.seed != seed { micro = MicroCuts(seed: seed, share: micro.share) }
        if frame.cut { laid.level() }
        let away =
            tween != nil || tier == .calm || explore.holding || max(micro.share, arcs.share) <= 0
            || CameraRare.holdsStill(moment.formation)
        let free =
            free && !stay.isOn && moment.swings && activeSequence == nil && moment.opening == nil
            && moment.timeToBeat != nil
        let chained = arcs.isOn
        stepArcs(moment, dt: dt, rate: rate, free: free, away: away, barDue: barDue)
        if away, !rare.holds { laid.home() }
        laid.step(dt: dt)
        let still =
            free && !moment.holding && !away && !frame.cut && !laid.goesHome && !chained
            && !arcs.isOn
        let share =
            min(micro.share, 1) * min(2 * rate, 1) * course.energy * course.wild
            * micro.grounds(course.energy)
        let shift = micro.step(
            dt: dt, beat: moment.beatSeconds, share: still ? share : 0, onBar: onBar(moment))
        switch shift {
        case .turn(let angles, let near):
            laid.move(by: angles, near: moment.formation.shapeKind.organicWhole ? 1 : near)
        case .cut where tier == .hard && !loop.isOn:
            jump(moment)
            laid.level()
        case .cut, nil: break
        }
        frame.laid = laid.frame
    }

    /// Whether a bar's first beat is near.
    private func onBar(_ moment: Moment) -> Bool {
        guard let left = moment.timeToBeat else { return false }
        let (before, after) = (left / moment.beatSeconds, 1 - left / moment.beatSeconds)
        return before < MicroCuts.onBeat && (moment.beats + 1) % Director.barBeats == 0
            || after < MicroCuts.onBeat && moment.beats % Director.barBeats == 0
    }
}
