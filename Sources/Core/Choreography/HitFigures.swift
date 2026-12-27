import Analysis
import Foundation

/// How far each of the map's hits is out of the figure it falls in (plan entry 35 D, ADR 0637): how
/// seldom the bars its bar repeats have that drum at that place, 0 to 1, a value a hit in the map's
/// order. A hit those bars have is at 0, however often it comes, so nothing gets weaker by repeating.
///
/// A bar is held against those 1, 2, 4 and 8 bars back and the same again before them, each round
/// back counting for half of the next, and the lag that has the hit most often is the one it
/// repeats by. So a fill that comes every fourth bar belongs. It counts by how strongly the music
/// loops there and by how long it has: with no loop nothing is out of a figure. Worked out once, as
/// the plan is laid. Values in, values out.
struct HitFigures: Equatable {
    typealias Hit = DeepMap.Hits.Hit

    static let lags = [1, 2, 4, 8]
    /// What a round counts for against the one after it, and the least that is looked at.
    static let fades: Float = 0.5
    static let least: Float = 0.02
    /// How far another drum at the same place is the same hit: the tracker takes one for another.
    /// A hat is never another drum.
    static let otherDrum: Float = 0.5
    /// The bars of a whole loop after which two thirds of a hit's strangeness counts.
    static let heldBars: Float = 12
    /// The bars before one that say how strange a drum's hits are there anyway, since a tracker
    /// misses some: only what is past that stands out.
    static let usualBars = 8
    /// A bar this many times the usual length has a gap in it, and is as long as the usual one.
    static let gapShare = 1.5

    /// How far each hit is out of its figure.
    let surprises: [Float]

    /// A hit in its bar: its number in the map, its drum and its place, in 16ths.
    private struct Placed {
        var index: Int
        var drum: DeepMap.Hits.Drum
        var at: Double
    }

    /// Those of `hits`, by the bars of `loops`; nil without both.
    init?(_ hits: DeepMap.Hits?, loops: DeepMap.Loops?) {
        guard let hits, let loops else { return nil }
        let all = hits.from(0, to: .infinity)
        let bars = Self.bars(all, loops)
        var strange = [Float](repeating: 0, count: all.count)
        var surprises = strange
        var held: Float = 0
        for (bar, placed) in bars.enumerated() {
            // The first bar has none before it to be held against.
            for hit in placed where bar > 0 {
                let shares = Self.lags.map { Self.share(of: hit, by: $0, before: bar, in: bars) }
                strange[hit.index] = 1 - (shares.max() ?? 0)
            }
            let hold = TrackCharacter.smooth(loops.strengths[bar], LoopDraw.strengths)
            held = hold * (held + 1)
            let trust = hold * (1 - exp(-held / Self.heldBars))
            guard trust > 0 else { continue }
            let near = bars[max(bar - Self.usualBars, 0)..<bar].joined()
            for hit in placed where all[hit.index].isHeard {
                let before = near.filter { $0.drum == hit.drum }.map { strange[$0.index] }
                let usual = before.isEmpty ? 0 : before.reduce(0, +) / Float(before.count)
                surprises[hit.index] =
                    trust * max(strange[hit.index] - usual, 0) / max(1 - usual, 0.1)
            }
        }
        self.surprises = surprises
    }

    /// The hits of each bar of `loops`, one struck just before a bar's start being the bar's.
    private static func bars(_ hits: ArraySlice<Hit>, _ loops: DeepMap.Loops) -> [[Placed]] {
        let ends = loops.starts.dropFirst() + [loops.endSeconds]
        let lengths = zip(loops.starts, ends).map { $1 - $0 }
        let usual = lengths.sorted()[lengths.count / 2]
        var bars = [[Placed]](repeating: [], count: lengths.count)
        let places = Double(LoopHit.places)
        for (index, hit) in zip(hits.indices, hits) {
            let lead = LoopHit.placeLead / places * usual
            guard let bar = loops.bar(at: hit.seconds + lead) else { continue }
            let length = lengths[bar] > gapShare * usual ? usual : lengths[bar]
            let at = (hit.seconds - loops.starts[bar]) / length * places
            if at < places { bars[bar].append(Placed(index: index, drum: hit.drum, at: at)) }
        }
        return bars
    }

    /// The share of the rounds of `lag` bars before bar `bar` that have `hit`, the last counting most;
    /// 0 with none.
    private static func share(
        of hit: Placed, by lag: Int, before bar: Int, in bars: [[Placed]]
    ) -> Float {
        var (weight, sum, has): (Float, Float, Float) = (1, 0, 0)
        var earlier = bar - lag
        while earlier >= 0, weight > least {
            let same = bars[earlier].lazy.filter { abs($0.at - hit.at) < LoopHit.reach }.map {
                $0.drum == hit.drum
                    ? 1 : $0.drum == .hat || hit.drum == .hat ? 0 : otherDrum
            }.max()
            sum += weight
            has += weight * (same ?? 0)
            weight *= fades
            earlier -= lag
        }
        return sum > 0 ? has / sum : 0
    }
}

/// The hits sounding now by what the map says of them (ADR 0637): each drum heard is found among the
/// kept ones, and stands out by how far it is out of its figure and in a run, for a hit's length. One the map lacks, and any
/// while it isn't known where in the song the sound is (`HitsOnTime.heard`), doesn't. Values in,
/// values out.
struct FigureAnswer {
    typealias Drum = DeepMap.Hits.Drum

    /// How much larger the hit that stands out most is answered.
    static let larger: Float = 0.8
    /// How far a hit of a whole run stands out, in its figure or not.
    static let inRun: Float = 0.5
    /// The seconds the run rises over, and the beats it falls over once its hits are past.
    static let riseSeconds: Float = 0.08
    static let fallBeats: Float = 1
    /// How far back a hit told now may have struck, with the seconds a live one takes to be told,
    /// and how far ahead of where the sound is read to be.
    static let back = 0.07
    static let ahead = 0.01

    private var values = [Float](repeating: 0, count: Drum.allCases.count)
    private var since = [Float](repeating: .infinity, count: Drum.allCases.count)
    /// How far what sounds now is in a run (`HitRuns`), 0 to 1, eased.
    private(set) var run: Float = 0
    /// What the kick's and the snare's own sizes had no room for, 1 for nothing.
    private var kickOver: Float = 1
    private var snareOver: Float = 1

    /// Hears `drums` with the sound at `heard` seconds into the song, among `hits`, each out of its
    /// figure by its `surprises`, nil with no bars, and in a run by its `runs`, under `lever`.
    mutating func step(
        _ drums: DrumReading, hits: DeepMap.Hits?, surprises: [Float]?, runs: [Float]?,
        at heard: Double?, lever: Float, beat: Float, dt: Float
    ) {
        for index in since.indices { since[index] += dt }
        guard lever > 0, let hits, let runs, let heard else {
            for index in values.indices { values[index] = 0 }
            run = lever > 0 ? eased(toward: 0, beat, dt) : 0
            return
        }
        let last = hits.from(heard - Double(Self.fallBeats * beat), to: heard).indices.last
        run = eased(toward: last.map { min(lever, 1) * runs[$0] } ?? 0, beat, dt)
        let near = hits.from(heard - Self.back - Double(dt), to: heard + Self.ahead)
        for drum in Drum.allCases where drums.late(drum) != nil {
            let index = Int(drum.rawValue)
            since[index] = 0
            values[index] = 0
            if let hit = near.lastIndex(where: { $0.drum == drum }) {
                let surprise = surprises?[hit] ?? 0
                values[index] =
                    min(lever, 1) * (surprise + (1 - surprise) * Self.inRun * runs[hit])
            }
        }
    }

    private func eased(toward target: Float, _ beat: Float, _ dt: Float) -> Float {
        let seconds = target > run ? Self.riseSeconds : Self.fallBeats * beat
        let next = run + (target - run) * SongCues.share(dt, seconds)
        return target == 0 && next < 1e-3 ? 0 : next
    }

    /// How far `drum`'s hit stands out, while it lasts, 0 to 1.
    func value(_ drum: Drum) -> Float {
        let index = Int(drum.rawValue)
        return since[index] <= BigHits.holdSeconds ? values[index] : 0
    }

    /// The most a drum but the hat stands out by.
    var most: Float { Drum.allCases.filter { $0 != .hat }.map(value).max() ?? 0 }

    /// Answers the hits of this step on `direction` larger by how far each stands out, the snare's
    /// throw being `thrown`'s. A size has a most, so what it has no room for goes to how hard the kick
    /// and the snare push, for the hit's length.
    mutating func apply(to direction: inout Direction, thrown: Drum, dt: Float) {
        let (kick, snare) = (1 + Self.larger * value(.kick), 1 + Self.larger * value(thrown))
        if direction.kickWave > 0 { kickOver = Self.grow(&direction.kickWave, by: kick) }
        if direction.snareTwist != 0 {
            var size = abs(direction.snareTwist)
            snareOver = Self.grow(&size, by: snare)
            direction.snareTwist = direction.snareTwist < 0 ? -size : size
        }
        if direction.flash.size > 0 {
            _ = Self.grow(&direction.flash.size, by: direction.flash.fromSnare ? snare : kick)
        }
        _ = Self.grow(&direction.hatSparkle, by: 1 + Self.larger * value(.hat))
        if kickOver > 1 { direction.kickThrowLift *= kickOver }
        if snareOver > 1 {
            direction.orchestrated[.snareTwistPush] = MomentAnswer.scaled(
                direction.orchestrated[.snareTwistPush], snareOver, in: .snareTwistPush)
        }
        kickOver = Self.eased(kickOver, since[Int(Drum.kick.rawValue)], dt)
        snareOver = Self.eased(snareOver, since[Int(thrown.rawValue)], dt)
    }

    /// Makes `size` `factor` times as large, at most 1, and returns what is left of the factor.
    private static func grow(_ size: inout Float, by factor: Float) -> Float {
        guard factor > 1, size > 0 else { return 1 }
        let grown = max(min(size * factor, 1), size)
        defer { size = grown }
        return size * factor / grown
    }

    /// `over` held for a hit's length, `since` it, and then falling.
    private static func eased(_ over: Float, _ since: Float, _ dt: Float) -> Float {
        guard since > BigHits.holdSeconds else { return over }
        return over > 1.001 ? 1 + (over - 1) * exp(-dt / BigHits.fallSeconds) : 1
    }
}

extension Director {
    /// Finds what the drums heard in `features` are in their figures, under Hits by Figure.
    mutating func hearFigure(_ features: LiveFeatures, _ base: TuningValues, _ dt: Float) {
        heardSnare.figure.step(
            features.isTapped ? features.drums : .none,
            hits: base.isOn(.planFromMap) ? plan?.map.deep?.hits : nil,
            surprises: plan?.hitFigures?.surprises, runs: plan?.hitRuns?.values,
            at: onTime.heard, lever: base.float(.hitFigures), beat: clock.beatSeconds, dt: dt)
    }

    /// Whether the map holds a drum but a hat within half a beat of what sounds now, under Hits by
    /// Figure: it answers for itself, so nothing need stand in for it.
    func hasOwnHit(_ base: TuningValues, beat: Double) -> Bool {
        guard base.float(.hitFigures) > 0, let heard = onTime.heard, let hits = plan?.map.deep?.hits
        else { return false }
        let reach = OwnRhythm.reach * beat
        return hits.from(heard - reach, to: heard + reach).contains {
            OwnRhythm.drums.contains($0.drum) && $0.isHeard
        }
    }

    /// Answers the drums larger by how far each is out of its figure, once their sizes are decided.
    @inline(never) mutating func stepFigure(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        guard base.float(.hitFigures) > 0 else { return }
        let hits = heardSnare.verbs.hits
        heardSnare.figure.apply(
            to: &direction, thrown: hits.tom > 0 ? .tom : hits.clap > 0 ? .clap : .snare, dt: dt)
    }
}
