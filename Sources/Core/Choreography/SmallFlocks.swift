import Analysis
import Foundation
import simd

/// Flocks of their own in the world past the old edge (ADR 0603). The owner: "multiple flocks being
/// controlled/directed like the main flock, but each one has different particle counts, and slightly
/// different parameters/forces, so that as a view you can understand they are part of the same
/// system".
///
/// One gathers where what is out there is dense already, lives as long as it holds enough, and
/// trades particles with the others and the body; all of that is on the GPU (`SmallFlockShaders`).
/// This gives each its temper, drawn by the track's seed, says how likely they are now, and turns
/// one music into an answer for each: its own share of the kick, the bass and the line, each as late
/// as its temper has it. No count, order or timer. Values in, values out.
package struct SmallFlocks {
    /// What makes one flock unlike the next.
    package struct Temper: Equatable, Sendable {
        /// Its size at a given count: small for tight.
        package var size: Float = 0
        /// How fast it turns on itself and how fast it goes round the body, a second, signed.
        package var spin: Float = 0
        package var pace: Float = 0
        /// How far from the body's middle it keeps, in body radii.
        package var far: Float = 0
        /// How much longer than wide it is, and how loose its edges are.
        package var stretch: Float = 1
        package var loose: Float = 0
        /// How hard it is drawn to the others: under 0 it keeps away.
        package var drawn: Float = 0
        /// How strongly it answers the kick, the bass and the line, and how late, in seconds.
        var kick: Float = 0
        var bass: Float = 0
        var line: Float = 0
        var late: Float = 0
    }

    /// What one flock's answer is now: x how hard some of its particles are thrown, 0 to about 1,
    /// y how far it swells, z how much faster it turns, w the kicks it has heard.
    package typealias Answer = SIMD4<Float>

    package struct Frame: Equatable, Sendable {
        /// How far they are let be, 0 to 1; 0 for none, the picture without them.
        package var weight: Float = 0
        /// How likely one gathers now, 0 to 1.
        package var open: Float = 0
        /// How many more of the flock may be out for them, as a share of the flock.
        package var extra: Float = 0
        /// How far the body and what is round it mingle, 0 to 1: by how small the body is on the
        /// screen (ADR 0604).
        package var mingle: Float = 0
        /// How quiet the music is, 0 to 1, where their light keeps under the dim body's.
        package var quiet: Float = 0
        package var tempers: [Temper] = []
        package var answers: [Answer] = []
    }

    /// The most that live at once; how many do comes from the crowd out there.
    package static let most = 24
    /// How many more of the flock than `LargerWorld.most` may be out.
    package static let mostExtra: Float = 0.08
    /// The sum of the track's, the look's and the part's leanings where none gathers and where all
    /// that can do.
    static let opens: ClosedRange<Float> = 0.36...0.72
    static let farLeaning: Float = 0.15
    static let sizes: ClosedRange<Float> = 0.2...0.48
    static let spins: ClosedRange<Float> = 0.12...0.85
    static let paces: ClosedRange<Float> = 0.02...0.14
    static let fars: ClosedRange<Float> = 1.25...2.7
    static let stretches: ClosedRange<Float> = 1...2.3
    static let lates: ClosedRange<Float> = 0.02...0.34
    /// How long the leanings take to follow, the lever to open or close them, a kick's throw to rise
    /// and to fall, and the bass and the line to be heard.
    static let easeSeconds: Float = 5
    static let openSeconds: Float = 5
    static let riseSeconds: Float = 0.03
    static let fallSeconds: Float = 0.13
    static let hearSeconds: Float = 0.12
    static let meanSeconds: Float = 4
    static let salt: UInt32 = 0x0603_F10C

    private(set) var frame = Frame()
    private var seed: UInt32?
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    private var likes: Float = 0
    private var look: Float = 0
    /// The kick's push as it rises and falls, the bass and the line and what each has been lately.
    private var struck: Float = 0
    private var kick: Float = 0
    private var kicks: Float = 0
    private var heard = SIMD2<Float>.zero
    private var mean = SIMD2<Float>.zero
    /// What was heard, the latest last, each with its seconds.
    private var before: [(dt: Float, heard: SIMD4<Float>)] = []

    private mutating func within(_ range: ClosedRange<Float>, _ power: Float = 1) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * pow(random.next(), power)
    }

    private mutating func temper() -> Temper {
        Temper(
            // Most of them small, a few large.
            size: within(Self.sizes, 1.5),
            spin: within(Self.spins) * (random.next() < 0.5 ? -1 : 1),
            pace: within(Self.paces) * (random.next() < 0.4 ? -1 : 1),
            far: within(Self.fars), stretch: within(Self.stretches),
            loose: random.next(), drawn: within(-0.5...1),
            // Each leans to one or two of the three.
            kick: within(0.1...1.2), bass: within(0.1...1.2), line: within(0...1.6),
            late: within(Self.lates))
    }

    /// Follows the director: a new seed draws the track's tempers and leaning, a new count of
    /// changes of look leans it again. `kickSize` is the kick starting now, 0 for none, and `bands`
    /// how loud the bass and the line are; none of them throws on `calm` music. `smallness` is how
    /// small the body is on the screen, where they are likelier.
    mutating func step(
        changes: Int, seed: UInt32, energy: Float, calm: Float, intensity: Float = 1,
        kickSize: Float,
        bands: SIMD2<Float>, smallness: Float = 0, lever: Float, dt: Float
    ) {
        let lever = min(max(lever, 0), 1)
        guard lever > 0 || frame.weight > 0 else {
            if self.seed != nil { self = SmallFlocks() }
            return
        }
        let dt = max(dt, 0)
        let isNew = seed != self.seed
        if isNew {
            random = SeededRandom(seed: seed ^ Self.salt)
            likes = random.next()
            frame.tempers = (0..<Self.most).map { _ in temper() }
        }
        if isNew || changes != self.changes { look = random.next() }
        let quiet = max(min(max(calm, 0), 1), 1 - TrackCharacter.smooth(intensity, Self.loudens))
        if isNew { frame.quiet = quiet }
        (self.seed, self.changes) = (seed, changes)

        let step = dt / Self.openSeconds
        frame.weight = min(max(lever > 0 ? 1 : 0, frame.weight - step), frame.weight + step)
        let leaning =
            0.55 * likes + 0.45 * look + 0.15 * (min(max(energy, 0), 1) - 0.5)
            + Self.farLeaning * smallness
        frame.mingle = smallness * lever * frame.weight
        let open = lever * TrackCharacter.smooth(leaning, Self.opens)
        frame.open += SongCues.share(dt, Self.easeSeconds) * (open - frame.open)
        frame.extra = Self.mostExtra * frame.open * frame.weight
        frame.quiet += SongCues.share(dt, Self.easeSeconds) * (quiet - frame.quiet)
        hear(kick: kickSize * (1 - min(max(calm, 0), 1)), bands: bands, dt: dt)
        frame.answers = frame.tempers.map { answer($0) }
    }

    private mutating func hear(kick size: Float, bands: SIMD2<Float>, dt: Float) {
        if size > 0 {
            struck = min(max(struck, size), 1.5)
            kicks += 1
        }
        struck *= exp(-dt / Self.fallSeconds)
        kick += SongCues.share(dt, Self.riseSeconds) * (struck - kick)
        heard += SongCues.share(dt, Self.hearSeconds) * (bands - heard)
        mean += SongCues.share(dt, Self.meanSeconds) * (bands - mean)
        // Over what it has been lately, so a steady drone holds them still.
        let over = simd_clamp((heard - mean) * 4 + 0.35, .zero, .one)
        before.append((dt, SIMD4(kick, over.x, over.y, kicks)))
        // A few at a time go: what is older than the latest any flock hears.
        if before.count > 256 { before.removeFirst(128) }
    }

    private func answer(_ temper: Temper) -> Answer {
        var since: Float = 0
        var then = before.first?.heard ?? .zero
        for entry in before.reversed() {
            then = entry.heard
            since += entry.dt
            if since > temper.late { break }
        }
        return Answer(
            temper.kick * then.x, temper.bass * then.y, 1 + temper.line * (then.z - 0.35), then.w)
            * SIMD4(frame.weight, frame.weight, 1, 1)
    }
}

extension Director {
    /// Steps the flocks of their own into `direction`'s larger world, on the kick as it goes out.
    /// Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepSmallFlocks(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        var low: Float = 0
        for band in Orbs.lowBands { low += features.bands[band] }
        var line: Float = 0
        for band in SmallFlocks.lineBands { line += features.bands[band] }
        largerWorld.flocks.step(
            changes: looks.changes, seed: trackSeed,
            energy: PartReading(plan: plan, position: position, live: intensity.value).energy,
            calm: TrackCharacter.smooth(shown.calm, Ambience.calmRange),
            intensity: intensity.value, kickSize: direction.kickWave,
            bands: SIMD2(
                low / Float(Orbs.lowBands.count), line / Float(SmallFlocks.lineBands.count)),
            smallness: farView.smallness,
            lever: base.float(.largerWorld) > 0 ? base.float(.smallFlocks) : 0, dt: dt)
        direction.largerWorld.flocks = largerWorld.flocks.frame
    }
}

extension SmallFlocks {
    /// The intensity over which music is no longer quiet.
    static let loudens: ClosedRange<Float> = 0.45...0.85
    /// The bands a line plays in, about 300 Hz to 3 kHz.
    static let lineBands = 6...11
}
