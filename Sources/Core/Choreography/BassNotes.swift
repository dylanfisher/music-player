import Analysis
import Foundation
import simd

/// Each bass note moves one part of the body (ADR 0542, plan entry 4w). The owner, round 13, on
/// The Voodoo Curse at 1:28: in dub of "mostly simple drums and bass, the drums and bass should be
/// modeled and reflected in the visualization more obviously and consistently"; the line only
/// bent the flow's strength and speed by up to a quarter (`BassWeight`). While a note sounds
/// (`HeardBass`) a torn lump of the body on one side of it heaves outward and curls, and sinks
/// back when it ends, so a long note goes further than a short one. The pitch says where: low
/// notes low on the body and high ones high, along one side, on the camera's frame, and a part
/// keeps its side, its curl and its reach, so the same note moves the same place each time.
/// The kicks that enter at the body's edge enter on the other side (`HitTravel.keepClear`). Whole
/// where the part is mostly drums and bass. The notes of a quick line, as a rock song's, are one
/// gesture (`Gesture`): its place goes round the body's front and back again, its way turns with it
/// at a limited rate, each note strengthens it, and the shader has it take the dense places and
/// some of the particles, not the whole lump (round 23). It eases in and out, slower in calm music (rule 6),
/// and gives way to what holds the flock. Under Bass Notes; at 0 nothing changes. Values in,
/// values out; its places are in body radii on the camera's frame, which the renderer turns into
/// the world (`BassNoteShaders`).
package struct BassNotes {
    /// The notes that move the body at once: one sounding, and those letting go.
    package static let slots = 3
    /// How far from the body's middle a lump is, how far toward the eye, and its radius, at the
    /// line's lowest and highest notes, in body radii.
    static let outs: ClosedRange<Float> = 0.42...0.6
    static let depths: ClosedRange<Float> = 0.1...0.35
    static let radii: (low: Float, high: Float) = (0.52, 0.36)
    /// The turn round the frame from the line's lowest note to its highest, and how far a part's
    /// side is turned off the level.
    static let arc: Float = 2.4
    static let tilt: Float = 0.35
    /// How far the heave leans round the body, against 1 out of it, and toward the eye.
    static let curl: Float = 0.55
    static let toward: Float = 0.25
    /// The narrowest range of pitch the arc is spread over, on `HeardBass`'s scale: about seven
    /// semitones; and the seconds a range with no map narrows over.
    static let leastRange: Float = 0.2
    static let rangeSeconds: Float = 20
    /// The seconds a push rises and falls over, and rises over in calm music; and what a long
    /// note's push falls to, and over how long.
    static let riseSeconds: Float = 0.1
    static let calmRise: Float = 0.45
    static let fallSeconds: Float = 0.32
    /// A lump still out this far, of its size, when the next note comes goes on to that note's
    /// place over `slides`, in soft music and in hard, and no second one starts beside it: two side
    /// by side, one going each way, read as strange and jerky (the owner, Scarlatti K. 212 at 0:13).
    static let carries: Float = 0.2
    static let slides: (soft: Float, hard: Float) = (0.6, 0.2)
    /// The drums' usual strength from which the lows are a bass line's and not a piano's left
    /// hand, or the hardness.
    static let drummed: ClosedRange<Float> = 0.04...0.2
    static let driven: ClosedRange<Float> = 0.08...0.3
    static let heldShare: Float = 0.6
    static let heldSeconds: Float = 0.5
    /// In a quick line: the seconds the place takes to a note's, those a push rises and falls over,
    /// what is left of a held note's and how soon, so each note still shows as a swell; how much of
    /// a note's own height is left against the line's, and the seconds the line's follows them over;
    /// and the seconds the place takes round the front and back.
    static let quickSlide: Float = 0.8
    static let quickRise: Float = 0.13
    static let quickFall: Float = 0.5
    static let quickHeld: (share: Float, seconds: Float) = (0.45, 0.25)
    static let quickOwn: Float = 0.45
    static let lineSeconds: Float = 1.5
    static let quickCarries: Float = 0.03
    static let roundSeconds: Float = 13
    /// A note's size where the voice stands over the bass, and how far the bass stands over the
    /// voice for a whole one; and with no map to tell.
    static let least: Float = 0.6
    static let leads: ClosedRange<Float> = -0.1...0.2
    static let unmapped: Float = 0.85
    /// The bass's strength, as a share of its usual, from which what the lows do is the bass's.
    static let present: ClosedRange<Float> = 0.15...0.4
    /// The share calm music, a slow build held whole and a chain of detonations take away.
    static let calmCut: Float = 0.35
    static let buildCut: Float = 0.5
    static let chainCut: Float = 0.6
    static let salt: UInt32 = 0x0542_BA55

    /// One note's push, as the renderer reads it.
    package struct Lump: Equatable, Sendable {
        /// Its middle and the way it heaves, a unit: across the frame, up it, toward the eye.
        package var place = SIMD3<Float>.zero
        package var way = SIMD3<Float>(1, 0, 0)
        package var radius: Float = 0
        /// Its push now and a step before, 0 to 1.
        package var push: Float = 0
        package var before: Float = 0
        /// The seed of its torn edge, the same for the same note.
        package var seed: Float = 0
        /// How far it is a quick line's gesture, which takes only some of its particles, 0 to 1.
        package var quick: Float = 0
        var size: Float = 0
        package var seconds: Float = 0
    }

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var lumps = [Lump](repeating: Lump(), count: BassNotes.slots)

        package init() {}

        /// The largest push, for the panel.
        package var amount: Float { lumps.map(\.push).max() ?? 0 }
        package var description: String {
            let on = lumps.filter { $0.push > 0 }
            return on.isEmpty
                ? "no bass notes" : on.map { "\($0.place) \($0.push)" }.joined(separator: " ")
        }
    }

    /// What a step reads of the music.
    struct Moment {
        /// The part's number, for its side: the map section's root, 0 with no map.
        var part = 0
        var seed: UInt32
        /// The line's range over the track, on `HeardBass`'s scale, nil with no map's course.
        var range: ClosedRange<Float>?
        /// A new note's size, 0 to 1: the lever, the part and what gives it way.
        var size: Float
        var calm: Float
        var hardness: Float = 1
        /// Whether a note may start.
        var isFree: Bool
    }

    private(set) var frame = Frame()
    private(set) var heard = HeardBass()
    private var live: ClosedRange<Float>?
    /// The slot of the note sounding.
    private var sounding: Int?
    /// Where that note's lump goes: its place, its way and its radius.
    private var goal: Lump?
    /// How quick the line is, its height now, and how far its place has gone round, in turns.
    private(set) var gesture = Gesture()
    private var line: Float?
    private var round: Float = 0
    /// The last note's height and what its part drew.
    private var last: (height: Float, draw: Draw)?
    /// The side the last note's part draws: the way from the body's middle its lumps lie round.
    private(set) var side: SIMD2<Float>?

    /// What a part draws: its side and tilt, how far out and toward the eye, and its curl.
    private struct Draw {
        var left: Bool
        var tilt, out, depth, curl: Float

        init(part: Int, seed: UInt32) {
            var random = SeededRandom(
                seed: seed ^ salt ^ UInt32(truncatingIfNeeded: part &* 0x9E37_79B9))
            func drawn(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
            }
            left = random.next() < 0.5
            tilt = drawn(-BassNotes.tilt...BassNotes.tilt)
            out = drawn(outs)
            depth = drawn(depths)
            curl = random.next() < 0.5 ? -BassNotes.curl : BassNotes.curl
        }

        func angle(_ height: Float) -> Float {
            let up = (height - 0.5) * arc + tilt
            return left ? .pi - up : up
        }
    }

    /// Steps `dt` on `features` at `moment`.
    mutating func step(_ features: LiveFeatures, _ moment: Moment, dt: Float) {
        let started = heard.step(features, dt: dt)
        gesture.step(dt: dt)
        if let pitch = started { widen(to: pitch) }
        if let range = live, dt > 0 {
            let narrow = 0.5 * (range.upperBound - range.lowerBound) * dt / Self.rangeSeconds
            live = range.lowerBound + narrow...range.upperBound - narrow
        }
        if let pitch = started, moment.isFree, moment.size > 0 {
            start(pitch, moment)
        } else if heard.pitch == nil {
            sounding = nil
        }
        guard dt > 0 else { return }
        let soft = max(moment.calm, 1 - TrackCharacter.smooth(moment.hardness, Self.driven))
        let quick = gesture.quick
        func mixed(_ slow: Float, _ fast: Float) -> Float { slow + (fast - slow) * quick }
        let slow = Self.riseSeconds + (Self.calmRise - Self.riseSeconds) * soft
        let rise = mixed(slow, max(Self.quickRise, slow))
        if quick > 0 { goRound(dt: dt) }
        if let sounding, let goal {
            let share = SongCues.share(
                dt,
                mixed(
                    Self.slides.hard + (Self.slides.soft - Self.slides.hard) * soft, Self.quickSlide
                ))
            var lump = frame.lumps[sounding]
            lump.place += (goal.place - lump.place) * share
            let way = lump.way + (goal.way - lump.way) * share
            let toward = simd_length(way) > 0.1 ? simd_normalize(way) : lump.way
            lump.way =
                quick > 0
                ? Gesture.turned(lump.way, toward: toward, by: Gesture.rate(quick) * dt) : toward
            lump.radius += (goal.radius - lump.radius) * share
            lump.quick += (quick - lump.quick) * share
            frame.lumps[sounding] = lump
        }
        let held = (
            share: mixed(Self.heldShare, Self.quickHeld.share),
            seconds: mixed(Self.heldSeconds, Self.quickHeld.seconds)
        )
        for index in frame.lumps.indices where frame.lumps[index].size > 0 {
            var lump = frame.lumps[index]
            lump.before = lump.push
            lump.seconds += dt
            let left = held.share + (1 - held.share) * exp(-lump.seconds / held.seconds)
            // What takes the flock from it takes it at once from the note sounding too.
            let target = index == sounding ? min(lump.size, moment.size) * left : 0
            lump.push +=
                (target - lump.push)
                * SongCues.share(
                    dt, target > lump.push ? rise : mixed(Self.fallSeconds, Self.quickFall))
            if index != sounding, lump.push < 1e-3 { lump = Lump() }
            frame.lumps[index] = lump
        }
    }

    /// Takes a quick line's place on round the body's front, and its goal with it.
    private mutating func goRound(dt: Float) {
        guard let last, var goal, frame.lumps.contains(where: { $0.push > 0 }) else { return }
        round += gesture.quick * dt / Self.roundSeconds
        round -= round.rounded(.down)
        let height = line ?? last.height
        line = height + (last.height - height) * SongCues.share(dt, Self.lineSeconds)
        aim(&goal, last.draw)
        self.goal = goal
    }

    /// Sets a lump's place, way and radius for the last note, on the side `draw` has for its part.
    private mutating func aim(_ lump: inout Lump, _ draw: Draw) {
        let quick = gesture.quick
        let own = last?.height ?? 0.5
        let height = own + ((line ?? own) - own) * quick * (1 - Self.quickOwn)
        let angle = draw.angle(height)
        let out = SIMD3<Float>(cos(angle), sin(angle), 0)
        let place = draw.out * out + SIMD3(0, 0, draw.depth)
        let way = simd_normalize(
            out + draw.curl * SIMD3(-sin(angle), cos(angle), 0) + SIMD3(0, 0, Self.toward))
        // Half a turn about the frame's upright, past the side toward the eye, and back.
        let turn = quick * .pi * (0.5 - 0.5 * cos(2 * .pi * round)) * (draw.left ? 1 : -1)
        func turned(_ at: SIMD3<Float>) -> SIMD3<Float> {
            SIMD3(cos(turn) * at.x + sin(turn) * at.z, at.y, cos(turn) * at.z - sin(turn) * at.x)
        }
        (lump.place, lump.way) = quick > 0 ? (turned(place), turned(way)) : (place, way)
        lump.radius = Self.radii.low + (Self.radii.high - Self.radii.low) * height
        let middle = draw.angle(0.5)
        side = SIMD2(cos(middle) * cos(turn), sin(middle))
    }

    private mutating func widen(to pitch: Float) {
        live = min(live?.lowerBound ?? pitch, pitch)...max(live?.upperBound ?? pitch, pitch)
    }

    /// How high `pitch` is in `range`, 0 to 1, spread over at least `leastRange`.
    static func height(_ pitch: Float, in range: ClosedRange<Float>) -> Float {
        let middle = (range.lowerBound + range.upperBound) / 2
        let half = max(range.upperBound - range.lowerBound, leastRange) / 2
        return min(max((pitch - middle) / (2 * half) + 0.5, 0), 1)
    }

    private mutating func start(_ pitch: Float, _ moment: Moment) {
        let draw = Draw(part: moment.part, seed: moment.seed)
        let height = Self.height(pitch, in: moment.range ?? live ?? pitch...pitch)
        gesture.start()
        last = (height, draw)
        if gesture.quick <= 0 { (line, round) = (nil, 0) }
        var lump = Lump()
        aim(&lump, draw)
        lump.quick = gesture.quick
        lump.size = moment.size
        // The note to a semitone or so, under 2^10 so the shader's float holds it.
        lump.seed = Float(moment.part % 16) * 40 + (pitch * 36).rounded()
        goal = lump
        let carries =
            Self.carries + (Self.quickCarries - Self.carries) * gesture.quick
        // The largest lump out goes on to this note's place, keeping its torn edge; with none, a
        // new one starts there.
        let largest = frame.lumps.indices.max { frame.lumps[$0].push < frame.lumps[$1].push }!
        if frame.lumps[largest].push > carries * moment.size {
            (frame.lumps[largest].size, frame.lumps[largest].seconds) = (lump.size, 0)
            sounding = largest
        } else {
            let slot = frame.lumps.indices.min { frame.lumps[$0].push < frame.lumps[$1].push }!
            frame.lumps[slot] = lump
            sounding = slot
        }
    }
}

extension HitTravel {
    /// Turns the last way drawn to the other side of the frame where it lies on `side`, where
    /// the bass's notes move the body.
    mutating func keepClear(of side: SIMD2<Float>) {
        guard way.x * side.x + way.y * side.y > 0 else { return }
        way = SIMD3(-way.x, -way.y, way.z)
    }
}

extension Director {
    /// Steps the bass's notes (`BassNotes`) at the map's `position`, nil with none, and gives
    /// `direction` their pushes. None starts beside a burst or a comet (rule 8). At Bass Notes 0
    /// nothing steps. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepBassNotes(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.bassNotes)
        guard lever > 0 else {
            bassNotes = BassNotes()
            return
        }
        let map = position == nil ? nil : plan?.map
        var size =
            BassNotes.unmapped * TrackCharacter.smooth(shown.hardness, BassNotes.driven)
        if let position, let map, let plan, let bass = map.layers?.bass {
            let strength = bass.strength(at: position)
            let voice = map.layers?.voice?.strength(at: position) ?? 0
            // A map that hears no bass line over the track, as in a solo piano, says there is
            // none, and one with neither drums nor drive that its low notes are no bass line's.
            let line = max(
                TrackCharacter.smooth(plan.usualDrums ?? 0, BassNotes.drummed),
                TrackCharacter.smooth(map.character.hardness, BassNotes.driven))
            size =
                (plan.usualBass > 0
                    ? TrackCharacter.smooth(strength / plan.usualBass, BassNotes.present) : 0)
                * line
                * (BassNotes.least
                    + (1 - BassNotes.least)
                        * max(
                            TrackCharacter.smooth(strength - voice, BassNotes.leads),
                            bassLead.leading))
        }
        size *= bassLead.kept(answerBudget.share(.bass))
        let open =
            (1 - min(max(heldShare(direction), 0), 1))
            * (1 - BassNotes.chainCut * min(max(direction.detonation.amount, impacts.amount), 1))
        let part = position.flatMap { at in plan.map { $0.map.section(at: at) } } ?? 0
        let range = map?.deep?.bassPitch?.range
        bassNotes.step(
            features,
            BassNotes.Moment(
                part: plan?.roots.indices.contains(part) == true ? plan!.roots[part] ?? part : part,
                seed: trackSeed, range: range.map { $0.low...max($0.high, $0.low) },
                size: isIdle
                    ? 0
                    : min(lever, 1) * size * open * (1 - BassNotes.calmCut * shown.calm)
                        * (1 - BassNotes.buildCut * answerBudget.quiet.hold),
                calm: shown.calm, hardness: shown.hardness,
                isFree: direction.burst == 0 && direction.comet == 0
                    && sinceBurst >= CameraCuts.afterBurstBeats * clock.beatSeconds), dt: dt)
        direction.bassNotes = bassNotes.frame
    }
}
