import Analysis
import Foundation

/// A barrage of snare comets at a swell's peak (ADR 0501, plan entry 4d, round 9). The owner,
/// at Lightning Bolt's "2 Towers" 5:17: the snare "at the big swells ... should really push a
/// drastic and massive hit when appropriate ... sometimes ... consecutive comet hits ... the
/// snare is just smashing comets over and over the form, for a number of bars"; 5:32, the
/// climax.
///
/// A peak is a map section whose intensity is in the top quarter of the track's own range of
/// section intensities and above the section before it, so the music rises into it. From a
/// stream of the track's seed, highest peak first, about half of them draw a barrage of 2 to 8
/// bars, at most two per track, more where peaks are half the track's sections or more. In a
/// drawn section, from its first heard snare, every snare throws a comet at the top of the
/// director's comet range, for the drawn bars or until the section ends. Rule 8's cadence
/// (no comet but on a phrase, after a surge or an unclump) is waived for these comets alone:
/// the director's own comets, bursts and cuts keep theirs. The first two comets come in
/// smaller, so the barrage eases in. Each comet takes its own drawn place and way, never
/// within `unlike` of the last one's way. Without a map no section is a peak and no barrage
/// is drawn.
///
/// Snare Barrage scales the chance; at 0 none is drawn and the director is as before, bit for
/// bit. Values in, values out.
package struct SnareBarrage {
    /// What the renderer reads: the marker, and the place and way of a comet this step.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far a barrage runs now, eased, times the lever: the panel's marker.
        package var share: Float = 0
        /// Where this step's comet passes the center, in the unit ball, and its way, a unit
        /// vector; the way is zero on a step with no barrage comet.
        package var aim = SIMD3<Float>.zero
        package var way = SIMD3<Float>.zero

        package init() {}

        /// This step's comet's place and way, nil with none: the renderer draws its own then.
        package var path: (aim: SIMD3<Float>, way: SIMD3<Float>)? {
            way == .zero ? nil : (aim, way)
        }

        package var description: String {
            share == 0 && way == .zero ? "no barrage" : "\(share) aim \(aim) way \(way)"
        }
    }

    /// A running barrage: its section, the seconds it has left and the comets it has thrown.
    struct Running: Equatable {
        var section: Int
        var left: Float
        var hits: Int
    }

    /// The share of the track's section range under its top a peak must reach.
    static let top: Float = 0.75
    /// The chance a peak draws a barrage at Snare Barrage 1.
    static let chance: Float = 0.5
    /// The most barrages a track draws, unless its peaks are `allClimax` of its sections or
    /// more; then half its peaks.
    static let most = 2
    static let allClimax: Float = 0.5
    /// The bars a barrage lasts, drawn evenly.
    static let bars: ClosedRange<Int> = 2...8
    /// The share of the top size the first comets take, so the barrage eases in.
    static let easeIn: [Float] = [0.55, 0.8]
    /// The largest cosine between two consecutive comets' ways.
    static let unlike: Float = 0.3
    /// The beats the marker eases over.
    static let markerBeats: Float = 1
    /// The stream's salt, apart from the director's own and every other answer's draw.
    static let salt: UInt32 = 0x0501_BA77

    /// A comet's size at the top of the director's range (`Tune.directorComet`).
    static let size = Float(Tune.directorComet.range.upperBound)

    /// The bars drawn for each section that draws a barrage, by section index.
    private(set) var drawn: [Int: Int] = [:]
    private(set) var running: Running?
    /// This step's comet's size, 0 for none.
    private(set) var comet: Float = 0
    private(set) var frame = Frame()
    private var sections: [SongSection] = []
    private var drawnLever: Float = 0
    private var done: Set<Int> = []
    private var seed: UInt32?
    private var random = SeededRandom(seed: 1)
    private var sinceSnare = Float.infinity
    private var lastWay = SIMD3<Float>.zero
    private var marker: Float = 0

    var isRunning: Bool { running != nil }

    /// The sections of `sections` that are peaks: in the top `top` of the track's range of
    /// section intensities and above the section before.
    static func peaks(_ sections: [SongSection]) -> [Int] {
        let values = sections.map(\.intensity)
        guard let lowest = values.min(), let highest = values.max(), highest > lowest else {
            return []
        }
        let floor = lowest + top * (highest - lowest)
        return sections.indices.filter { index in
            index > 0 && values[index] >= floor && values[index] > values[index - 1]
        }
    }

    /// The bars of each barrage `seed` draws on `sections` under Snare Barrage `lever`, by
    /// section index. Two numbers each peak, the highest first, whatever it decides.
    static func draw(_ sections: [SongSection], seed: UInt32, lever: Float) -> [Int: Int] {
        var random = SeededRandom(seed: seed ^ salt ^ 0x0000_D4A7)
        let peaks = Self.peaks(sections).sorted {
            sections[$0].intensity > sections[$1].intensity
        }
        let climax = Float(peaks.count) >= allClimax * Float(sections.count)
        let cap = climax ? max(most, (peaks.count + 1) / 2) : most
        var drawn: [Int: Int] = [:]
        for index in peaks {
            let (pick, length) = (random.next(), random.next())
            guard drawn.count < cap, pick < chance * min(max(lever, 0), 1) else { continue }
            let count = bars.upperBound - bars.lowerBound + 1
            drawn[index] = bars.lowerBound + min(Int(length * Float(count)), count - 1)
        }
        return drawn
    }

    /// Steps `dt` at a beat `beat` long on the snares in `drums`, in map section `section` of
    /// `sections` (nil with no map), for the track of `seed`, under Snare Barrage `lever`. True
    /// on the step a barrage starts.
    @discardableResult mutating func step(
        drums: DrumReading, sections: [SongSection]?, section: Int?, seed: UInt32, lever: Float,
        beat: Float, dt: Float
    ) -> Bool {
        let lever = min(max(lever, 0), 1)
        guard lever > 0 else {
            self = Self()
            return false
        }
        if seed != self.seed {
            (self.seed, random) = (seed, SeededRandom(seed: seed ^ Self.salt))
            (done, running, self.sections, drawn) = ([], nil, [], [:])
        }
        let sections = sections ?? []
        if sections != self.sections || lever != drawnLever {
            (self.sections, drawnLever) = (sections, lever)
            drawn = Self.draw(sections, seed: seed, lever: lever)
        }
        if dt > 0 { sinceSnare += dt }
        let heard =
            drums.snare > 0 && drums.snareConfidence >= DrumReading.heard
            && sinceSnare >= HeardSnare.refractorySeconds
        if heard { sinceSnare = 0 }
        (comet, frame.aim, frame.way) = (0, .zero, .zero)
        if var run = running {
            run.left -= dt
            running = run.left > 0 && section == run.section ? run : nil
        }
        var started = false
        if running == nil, heard, let section, let bars = drawn[section], !done.contains(section) {
            done.insert(section)
            running = Running(
                section: section, left: Float(bars * Director.barBeats) * max(beat, 1e-3),
                hits: 0)
            started = true
        }
        if heard, var run = running {
            let ease = run.hits < Self.easeIn.count ? Self.easeIn[run.hits] : 1
            comet = Self.size * ease
            run.hits += 1
            running = run
            throwPath()
        }
        let target: Float = running == nil ? 0 : 1
        marker += (target - marker) * SongCues.share(dt, Self.markerBeats * max(beat, 1e-3))
        if running == nil, marker < 1e-4 { marker = 0 }
        frame.share = marker * lever
        return started
    }

    /// Draws this step's comet's place, in the unit ball, and its way, turned away from the
    /// last way where the draw lies within `unlike` of it.
    private mutating func throwPath() {
        func direction() -> SIMD3<Float> {
            let z = random.next() * 2 - 1
            let angle = random.next() * 2 * .pi
            let r = (1 - z * z).squareRoot()
            return SIMD3(r * cos(angle), r * sin(angle), z)
        }
        frame.aim = direction() * pow(random.next(), 1.0 / 3)
        var way = direction()
        let cosine = (way * lastWay).sum()
        if cosine > Self.unlike { way -= 2 * cosine * lastWay }
        (frame.way, lastWay) = (way, way)
    }
}

extension Director {
    /// Steps the snare's barrage (`SnareBarrage`) at the map's `position`, nil with none, on
    /// the drums `features` hears, and throws its comet on `direction` where the director threw
    /// none of its own this step; never while idle. Out of line, so `step`'s frame stays
    /// small.
    @inline(never) mutating func stepSnareBarrage(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let started = heardSnare.barrage.step(
            drums: features.isTapped ? features.drums : .none,
            sections: position == nil ? nil : plan?.map.sections,
            section: position.flatMap { at in plan?.map.section(at: at) }, seed: trackSeed,
            lever: base.float(.snareBarrage), beat: clock.beatSeconds, dt: dt)
        if started, let running = heardSnare.barrage.running {
            note("snare barrage: \(heardSnare.barrage.drawn[running.section] ?? 0) bars")
        }
        var frame = heardSnare.barrage.frame
        if heardSnare.barrage.comet > 0, direction.comet == 0, !isIdle {
            direction.comet = heardSnare.barrage.comet
        } else {
            (frame.aim, frame.way) = (.zero, .zero)
        }
        direction.snareBarrage = frame
    }
}
