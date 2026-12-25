import Analysis
import Foundation
import simd

/// A part of the flock caught and let go (ADR 0547, plan entry 4y). The owner: "parts of the
/// simulation slow way down, almost to a pause, potentially very quickly, during parts of a song,
/// while other particles remain at speed". An uneven region nearly stops within a beat, holds, and
/// goes on at the speed it had when a hit lets it go; a share of its particles, drawn each time,
/// never stops, and the camera and the light go on. A moment the music leaves open may bring one:
/// the sound stopping, a bass note held long, the beat before the drums come in, and now and then a
/// snare, for less than a beat. Each has a chance the track leans its own way, a rest follows, and
/// the place, size, depth and length are drawn. None comes in a drop's build or stop, where a held
/// flock made the drop land small (`DropLeadIn`), or beside what holds the flock. Calm music
/// eases into one and out of it (rule 6). Values in, values out; `LocalTimeShaders` slows the
/// region's particles. At Catch and Release 0 nothing changes.
package struct CatchRelease {
    /// What may bring a catch.
    enum Cause: UInt32, CaseIterable {
        case stop, heldNote, entrance, snare
    }

    /// What each cause draws: its chance, the beats it holds at most, and the share of a beat it
    /// comes in over.
    struct Kind {
        var chance: Float
        var beats: ClosedRange<Float>
        var into: ClosedRange<Float>
    }
    static func kind(_ cause: Cause) -> Kind {
        switch cause {
        case .stop: Kind(chance: 0.6, beats: 1...5, into: 0.1...0.35)
        case .heldNote: Kind(chance: 0.35, beats: 1.5...5, into: 0.3...0.8)
        case .entrance: Kind(chance: 0.6, beats: 1.2...1.5, into: 0.25...0.5)
        case .snare: Kind(chance: 0.05, beats: 0.4...0.8, into: 0.06...0.15)
        }
    }

    /// Where the region's edge lies on its field, a wide region to a narrow; how fast a particle
    /// in it still goes, as a share of its speed; and the share of it that never stops.
    static let edges: ClosedRange<Float> = -0.1...0.35
    static let leasts: ClosedRange<Float> = 0.03...0.12
    static let movers: ClosedRange<Float> = 0.12...0.3
    /// The seconds between two, drawn, and the share of a track's lean on each cause.
    static let rests: ClosedRange<Float> = 7...32
    static let leaning: Float = 0.6
    /// The least of a beat a catch holds before a hit lets it go, and the seconds it comes in over
    /// at least and lets go over, on music that isn't calm and on calm.
    static let leastHold: Float = 0.3
    static let leastInto: (free: Float, calm: Float) = (0.05, 0.7)
    static let letsGo: (free: Float, calm: Float) = (0.07, 0.9)
    /// The level against its own last seconds from which the sound has stopped, the least it has
    /// stopped from, and the seconds of a held note.
    static let stopShare: Float = 0.45
    static let stopFrom: Float = 0.3
    static let levelSeconds: Float = 2.5
    static let noteSeconds: Float = 0.9
    /// How fast the region drifts, in radians of its noise a second.
    static let drift: Float = 0.35
    static let salt: UInt32 = 0x0547_CA7C

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the region is stopped, 0 to 1.
        package var amount: Float = 0
        /// The side of the body it lies on, a unit; its edge on its field; and its noise's seed
        /// and how far that has drifted.
        package var way = SIMD3<Float>(1, 0, 0)
        package var edge: Float = 0
        package var seed: Float = 0
        package var drifted: Float = 0
        /// The share of its speed a stopped particle keeps, and of the particles that never stop.
        package var least: Float = 0
        package var movers: Float = 0

        package init() {}
        package var description: String { amount > 0 ? "caught \(amount) \(way)" : "no catch" }
    }

    /// What a step reads of the music.
    struct Moment {
        var level: Float = 0
        /// Whether a bass note is sounding.
        var hasNote = false
        /// The beats until the drums come in, nil with none known.
        var toEntrance: Float?
        var kicked = false
        var snared = false
        var calm: Float = 0
        var beat: Float = 0.5
        /// Whether one may start, and what holds the flock, 0 to 1.
        var isFree = true
        var giveWay: Float = 0
    }

    private(set) var frame = Frame()
    private(set) var cause: Cause?
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    /// The seconds until another may start, since this one started, and it holds at most.
    private var rest: Float = 4
    private var since: Float = 0
    private var length: Float = 0
    private var into: Float = 0.1
    private var usual: Float = 0
    private var noted: Float = 0
    /// What has had its chance already, until it is over.
    private var isStopped = false
    private var isNoted = false
    private var isEntering = false

    /// The track of `seed`'s own chance for `cause`.
    static func chance(_ cause: Cause, seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ salt ^ cause.rawValue &* 0x9E37_79B9)
        return kind(cause).chance * (1 - leaning + 2 * leaning * random.next())
    }

    /// Steps `dt` at `moment` in the track of `seed`, and returns what starts one now.
    mutating func step(_ moment: Moment, seed: UInt32, dt: Float) -> Cause? {
        if seed != self.seed {
            let shown = frame
            self = CatchRelease()
            (frame, self.seed, random) = (shown, seed, SeededRandom(seed: seed ^ Self.salt))
        }
        guard dt > 0 else { return nil }
        var started: Cause?
        for cause in due(moment, dt: dt) where started == nil && self.cause == nil {
            guard rest <= 0, moment.isFree, frame.amount < 0.02 else { continue }
            if random.next() < Self.chance(cause, seed: seed) {
                start(cause, moment)
                started = cause
            }
        }
        rest -= dt
        since += dt
        let hit = moment.kicked || moment.snared
        if cause != nil,
            since >= length || moment.giveWay > 0.3
                || hit && since > Self.leastHold * moment.beat
        {
            cause = nil
            rest = Self.drawn(Self.rests, &random)
        }
        func paced(_ pair: (free: Float, calm: Float)) -> Float {
            pair.free + (pair.calm - pair.free) * moment.calm
        }
        let target: Float = cause == nil ? 0 : 1
        let seconds = cause == nil ? paced(Self.letsGo) : max(into, paced(Self.leastInto))
        frame.amount += (target - frame.amount) * SongCues.share(dt, seconds)
        frame.drifted += Self.drift * dt
        if cause == nil, frame.amount < 0.004 { frame = Frame() }
        return started
    }

    /// Lets the one going on hold so many times longer, `most` seconds at most.
    mutating func hold(longer: Float, most: Float) {
        length = min(length * longer, most)
    }

    /// The causes that begin this step.
    private mutating func due(_ moment: Moment, dt: Float) -> [Cause] {
        var due: [Cause] = []
        let stopped = moment.level < Self.stopShare * usual && usual > Self.stopFrom
        if stopped, !isStopped { due.append(.stop) }
        isStopped = stopped
        usual += (moment.level - usual) * SongCues.share(dt, Self.levelSeconds)
        noted = moment.hasNote ? noted + dt : 0
        if noted >= Self.noteSeconds, !isNoted { due.append(.heldNote) }
        isNoted = noted >= Self.noteSeconds
        let entering = moment.toEntrance.map { $0 <= 1 } ?? false
        if entering, !isEntering { due.append(.entrance) }
        isEntering = entering
        if moment.snared { due.append(.snare) }
        return due
    }

    private static func drawn(_ range: ClosedRange<Float>, _ random: inout SeededRandom) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    private mutating func start(_ cause: Cause, _ moment: Moment) {
        let kind = Self.kind(cause)
        self.cause = cause
        since = 0
        length = Self.drawn(kind.beats, &random) * moment.beat
        into = Self.drawn(kind.into, &random) * moment.beat
        let (z, turn) = (2 * random.next() - 1, 2 * Float.pi * random.next())
        let ring = (1 - z * z).squareRoot()
        frame = Frame()
        frame.way = SIMD3(ring * cos(turn), ring * sin(turn), z)
        frame.edge = Self.drawn(Self.edges, &random)
        frame.least = Self.drawn(Self.leasts, &random)
        frame.movers = Self.drawn(Self.movers, &random)
        frame.seed = 40 * random.next()
    }
}

extension Director {
    /// Steps what slows the flock's own time at the map's `position`, nil with none: a region
    /// caught and let go (`CatchRelease`) and the rest quiet music brings (`QuietRest`), after
    /// everything that may hold the flock. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepLocalTime(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        stepCatch(&direction, features, at: position, base, dt)
        stepQuietRest(&direction, at: position, base, dt)
    }

    private mutating func stepCatch(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let lever = min(base.float(.catchRelease), 1)
        guard lever > 0 else {
            if catching.frame != .init() { catching = CatchRelease() }
            (speedTrails, freezing) = (SpeedTrails(), SpreadingFreeze())
            return
        }
        let beat = clock.beatSeconds
        let held = min(max(heldShare(direction), direction.dropAct.amount), 1)
        let bar = Double(Float(Self.barBeats) * beat)
        let nearDrop = position.map { at in
            plan?.events.contains { $0.seconds > at && $0.seconds - at < 2 * bar } == true
        }
        let entrance = position.flatMap { at in
            plan?.entering.first { $0.seconds > at }.map { Float($0.seconds - at) / beat }
        }
        let heardDrums = features.isTapped ? features.drums : .none
        let moment = CatchRelease.Moment(
            level: features.isTapped ? features.level : 0,
            hasNote: bassNotes.heard.pitch != nil, toEntrance: entrance,
            kicked: heardDrums.isKick || direction.kickWave > 0,
            snared: heardDrums.snare > 0
                && heardDrums.snareConfidence >= DrumReading.heard,
            calm: shown.calm, beat: beat,
            isFree: !isIdle && held < 0.1 && nearDrop != true && direction.burst == 0
                && direction.comet == 0 && direction.detonation.amount == 0
                && !impacts.isRunning
                && max(leadIn.build.value, leadIn.stop.value, build.value) < 0.15
                && sinceBurst >= CameraCuts.afterBurstBeats * beat,
            giveWay: max(held, isIdle ? 1 : 0))
        let started = catching.step(moment, seed: trackSeed, dt: dt)
        if let started { note("caught: \(started)") }
        direction.catching = catching.frame
        direction.catching.amount *= lever
        stepFreeze(&direction, started, moment, base, dt)
        speedTrails.step(
            starting: started != nil,
            isCaught: catching.frame.amount > 0 || freezing.frame.amount > 0, seed: trackSeed,
            dt: dt)
        direction.speedTrails = speedTrails.frame
        direction.speedTrails.amount *= min(base.float(.speedTrails), 1)
    }

    /// Spreads the catch that has `started`, if it is one that does, in place of its region.
    private mutating func stepFreeze(
        _ direction: inout Direction, _ started: CatchRelease.Cause?,
        _ moment: CatchRelease.Moment, _ base: TuningValues, _ dt: Float
    ) {
        let hit = moment.kicked || moment.snared
        if let started,
            freezing.takes(
                started, catching.frame, seed: trackSeed, moment,
                chance: min(base.float(.spreadingFreeze), 1))
        {
            catching.hold(longer: SpreadingFreeze.holds, most: SpreadingFreeze.mostHold)
            note("the catch spreads")
        }
        freezing.step(isHeld: catching.cause != nil, isHit: hit, calm: moment.calm, dt: dt)
        guard freezing.frame.amount > 0 else { return }
        direction.freeze = freezing.frame
        direction.freeze.amount *= min(base.float(.catchRelease), 1)
        direction.catching = CatchRelease.Frame()
    }
}
