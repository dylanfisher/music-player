import Foundation
import simd

/// A body that divides (ADR 0509, plan entries 4e and 4l). The owner, round 9, on peakgabber at
/// 2:57: a large cell that could "split up slowly/naturally into multiple cells ... potentially
/// subdividing back into the small swimmers"; on Eastman at 2:29, liked: "one form decaying and
/// turning into another slowly and in patches". In some showings of the cells or another
/// compact dense body, drawn per change of look from the track's seed, the body is pinched
/// across its long axis over many bars and its pieces pinched again, two to four cuts
/// begun one after another, none through a middle. The renderer pushes the particles beside a
/// cut away from it and holds each piece to its own density (`CellSplitShaders`); a cut opens
/// place by place, as a mingle in patches does. The last pieces cut are the smallest: they
/// gather the particles that swim next, and the swimmers' share then rises through
/// `SwimmerShowing`, so those pieces go as swimmers. Then some splits gather the pieces back
/// and call the swimmers home; the rest let the forces go and leave the swimmers out until the
/// look changes. Values in, values out.
package struct CellSplit {
    /// The most cuts a split makes, so five pieces.
    package static let mostCuts = 4
    /// The chance a showing that has a body to split splits it, from the part that suits it
    /// least to the one that suits it most.
    static let chances: ClosedRange<Float> = 0.2...0.7
    /// The bars a split takes from its first pinch to its last piece on the slowest and the
    /// fastest music, the draw's reach either way, and the most and least it may come to.
    static let paceBars: ClosedRange<Float> = 10...26
    static let barsReach: Float = 0.25
    static let bars: ClosedRange<Float> = 8...32
    /// How long the pieces stay apart after it, and how long they take to gather or to let go,
    /// as shares of the split's length.
    static let holds: ClosedRange<Float> = 0.2...0.6
    static let backShare: Float = 0.6
    /// The chance of each further cut after the second, and of the pieces gathering back.
    static let nextCut: Float = 0.6
    static let gathers: Float = 0.5
    /// How far off the body's centre a cut lies, in body radii.
    static let offsets: ClosedRange<Float> = 0.08...0.25
    /// How wide a cut opens, in body radii.
    static let widths: ClosedRange<Float> = 0.16...0.3
    /// How far the first cut's way leans off the body's long axis, at most.
    static let lean: Float = 0.5
    /// The share of the cloud's particles the smallest pieces hand to the swimmers.
    static let handed: ClosedRange<Float> = 0.2...0.45
    /// How fast the split comes in and out with the body it is of, a second.
    static let easePace: Float = 0.25
    /// How fast it gives way to a big hit, which it is told of `Impacts.clearsSeconds` before.
    static let yieldPace: Float = 0.8
    /// The most of the flock handed to the swimmers, or taken back, in a second.
    static let releasePace: Float = 0.05
    /// A section this long, in seconds, reads as repeating: none under it, wholly over it.
    static let longSection: ClosedRange<Float> = 25...75
    /// A change of look over this many seconds is a long mingle.
    static let longMingle: ClosedRange<Float> = 8...45
    private static let salt: UInt32 = 0x0509_CE11

    /// One cut as the renderer reads it.
    package struct Cut: Equatable, Sendable {
        /// The way across it, a unit way, toward its smaller piece, and how far along it from
        /// the body's centre it lies, in body radii.
        package var way = SIMD3<Float>(1, 0, 0)
        package var offset: Float = 0
        /// The phases of the waves that bend it, in radians.
        package var phases = SIMD3<Float>.zero
        package var width: Float = 0
        /// The cut it starts from, by its place in the frame, -1 for none, and which of that
        /// cut's pieces it divides, 1 the way side and -1 the other.
        package var parent = -1
        package var side: Float = 0
        /// Whether its smaller piece goes as swimmers.
        package var dissolves = false
        /// How far it has opened, 0 to 1.
        package var open: Float = 0
        /// When it starts and how long it takes, as shares of the split's length.
        var start: Float = 0
        var span: Float = 1
    }

    /// The split now.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How hard the split's forces act, 0 for none, which runs nothing.
        package var amount: Float = 0
        package var cuts: [Cut] = []
        /// How far the pieces are drawn back to each other, 0 to 1.
        package var gather: Float = 0
        /// The share of the cloud's particles handed to the swimmers now, eased.
        var released: Float = 0
        /// The share of the flock, by the swimmers' order (`Swimmers.pick`), that gathers in
        /// the pieces that go as swimmers.
        package var sorted: Float = 0
        /// The place noise's seed, under 2^16 so the shader's float holds it exactly.
        package var seed: Float = 0
        /// For a drop's cut, how much harder its forces act now, and 0 for any other split. Its
        /// cuts' ways are as seen, right, up and toward the eye, and their offsets from the mass's
        /// middle, which the renderer knows (`CutView`).
        package var strike: Float = 0

        package var description: String {
            amount > 0 || released > 0
                ? "amount \(amount) cuts \(cuts) gather \(gather) released \(released) "
                    + "sorted \(sorted) seed \(seed)" + (strike > 0 ? " strike \(strike)" : "")
                : "no split"
        }
    }

    /// A split as drawn.
    struct Draw: Equatable {
        var cuts: [Cut] = []
        /// The split's length, the pieces' hold after it and the way back, in seconds.
        var seconds: Float = 0
        var hold: Float = 0
        var back: Float = 0
        var gathers = false
        var handed: Float = 0
        var seed: Float = 0
        /// Whether a drop cut it, which goes through any look and comes in fast.
        var isStruck = false
    }

    /// How a drop's cut runs (`cut`): the seconds it opens over, stands open and closes over, how
    /// fast its forces come in and out, a second, and how wide it is, in body radii.
    static let struck = (
        opens: Float(0.45), holds: 1.2...2.6 as ClosedRange<Float>, back: Float(2.5)
    )
    static let struckPace: Float = 15
    static let struckWidths: ClosedRange<Float> = 0.25...0.4
    /// How much harder than a slow split's its forces act as it lands and while it stands open, and
    /// the seconds the first falls to the second over: the flock's own flow closes a softer one.
    static let strikes = (lands: Float(7), holds: Float(1.2), over: Float(0.35))
    /// How far off the mass's middle it lies, in body radii, so its pieces are uneven, and how far
    /// it leans out of the picture's plane, either way.
    static let struckOffsets: ClosedRange<Float> = 0.06...0.2
    static let struckLean: Float = 0.3

    private(set) var frame = Frame()
    /// The split running, nil for none, and its seconds so far.
    private(set) var draw: Draw?
    private(set) var elapsed: Float = 0
    private var changes = 0
    private var seed: UInt32?
    /// Set by a test or a measure to split any body at the next change of look.
    var always = false
    /// The share handed over that stays with the swimmers after a split that didn't gather,
    /// until the look changes.
    private var staysOut: Float = 0

    /// What a step reads of the music and the look.
    struct Moment {
        var changes: Int
        var seed: UInt32
        /// How much of the look is a compact dense body, 0 to 1, and how much of it is free
        /// of what holds the whole flock: a takeover, a macro-event or a rest.
        var body: Float
        var free: Float
        /// How well the part suits a split, 0 to 1 (`suit`), its pace and its beat's seconds.
        var suit: Float
        var pace: Float
        var beat: Float
        /// The body's long axis.
        var axis: SIMD3<Float>
        var lever: Float
        /// What the chance is multiplied by.
        var rare: Float = 1
        /// How far it gives way to a big hit (`Impacts.claim`), after which it goes on.
        var yields: Float = 0
    }

    /// How well the part suits a split: played soft, repeating, and in a long mingle.
    static func suit(partHardness: Float, sectionSeconds: Float, mingleSeconds: Float) -> Float {
        0.4 * (1 - min(max(partHardness, 0), 1))
            + 0.3 * TrackCharacter.smooth(sectionSeconds, longSection)
            + 0.3 * TrackCharacter.smooth(mingleSeconds, longMingle)
    }

    static func chance(suit: Float, lever: Float) -> Float {
        min(max(lever, 0), 1) * within(chances, min(max(suit, 0), 1))
    }

    private static func within(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    private static func eased(_ x: Float) -> Float {
        let x = min(max(x, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// The split a change of look draws for `moment`, or nil for none. From the seed and the
    /// count of changes alone, so it moves no other draw.
    static func drawn(_ moment: Moment, always: Bool = false) -> Draw? {
        var random = SeededRandom(
            seed: moment.seed ^ salt
                ^ (UInt32(truncatingIfNeeded: moment.changes) &* 0x9E37_79B9))
        let roll = random.next()
        guard moment.lever > 0, moment.body > 0 else { return nil }
        guard
            always
                || roll < chance(suit: moment.suit, lever: moment.lever) * moment.body
                    * moment.rare
        else { return nil }
        let reach = 1 + barsReach * (2 * random.next() - 1)
        let bars = within(paceBars, min(max(moment.pace, 0), 1)) * reach
        let length =
            min(max(bars, Self.bars.lowerBound), Self.bars.upperBound)
            * Float(Director.barBeats) * moment.beat
        var made = Draw(seconds: length)
        made.hold = length * within(holds, random.next())
        made.back = length * backShare
        made.gathers = random.next() < gathers
        made.handed = within(handed, random.next())
        made.seed = Float(Int(random.next() * 65_535))
        made.cuts = cuts(&random, axis: moment.axis)
        return made
    }

    /// The cuts: the first across the long `axis`, leaning a little; each later one across a
    /// piece already cut, the larger one twice in three, at a way of its own turned well off
    /// its parent's. A later one starts before the one before it is done, and runs its own
    /// time; the last one ends the split.
    private static func cuts(_ random: inout SeededRandom, axis: SIMD3<Float>) -> [Cut] {
        var made: [Cut] = []
        var count = 2
        while count < mostCuts, random.next() < nextCut { count += 1 }
        var start: Float = 0
        for index in 0..<count {
            var cut = Cut()
            let turn = FormBody.unit(random.next(), random.next())
            if index == 0 {
                let sense: Float = random.next() < 0.5 ? -1 : 1
                cut.way = simd_normalize(sense * axis + lean * random.next() * turn)
                cut.offset = within(offsets, random.next())
            } else {
                // The way side is the smaller piece, so the other one is cut more often; the
                // second cut always takes the larger half.
                cut.parent = index == 1 ? 0 : min(Int(random.next() * Float(index)), index - 1)
                cut.side = index == 1 || random.next() < 0.67 ? -1 : 1
                let parent = made[cut.parent]
                let across = turn - 0.8 * simd_dot(turn, parent.way) * parent.way
                cut.way =
                    simd_length(across) > 1e-3
                    ? simd_normalize(across) : FormBody.square(to: parent.way)
                // From the middle of the piece it divides, not of the whole body.
                let middle = parent.way * (parent.offset + cut.side * 0.55)
                cut.offset = simd_dot(middle, cut.way) + 0.5 * within(offsets, random.next())
            }
            cut.phases =
                2 * Float.pi * SIMD3(random.next(), random.next(), random.next())
            cut.width = within(widths, random.next())
            cut.start = start
            cut.span = within(0.4...0.6, random.next())
            cut.dissolves = index > 0 && index >= count - 2
            start += within(0.14...0.24, random.next())
            made.append(cut)
        }
        // Fitted to the split's length: the last to open ends it.
        let end = made.map { $0.start + $0.span }.max() ?? 1
        for index in made.indices {
            made[index].start /= end
            made[index].span /= end
        }
        return made
    }

    /// Follows the director: a new count of changes of look with no split running may draw
    /// one; a running one goes on through later changes while the look still has a body, and
    /// eases away, never steps, where it hasn't.
    mutating func step(_ moment: Moment, dt: Float) {
        guard moment.lever > 0 else {
            (draw, frame, changes, seed) = (nil, Frame(), moment.changes, moment.seed)
            return
        }
        let isNew = moment.changes != changes || (seed != nil && seed != moment.seed)
        (changes, seed) = (moment.changes, moment.seed)
        if isNew {
            staysOut = 0
            if draw == nil, let made = Self.drawn(moment, always: always) {
                (draw, elapsed) = (made, 0)
                (frame.cuts, frame.seed) = (made.cuts, made.seed)
            }
        }
        if dt > 0 { elapsed += dt }
        let free = min(max(moment.lever, 0), 1) * min(max(moment.free, 0), 1)
        var out = staysOut
        if let draw {
            let after = elapsed - draw.seconds - draw.hold
            let back = Self.eased(after / draw.back)
            let pace = draw.isStruck ? Self.struckPace : Self.easePace
            let body = draw.isStruck ? 1 : moment.body
            let aim = after < draw.back ? free * min(body, 1) * (1 - moment.yields) : 0
            let gives = moment.yields > 0 && aim < frame.amount
            let most = (gives ? max(pace, Self.yieldPace) : pace) * max(dt, 0)
            frame.amount += min(max(aim - frame.amount, -most), most)
            for index in frame.cuts.indices {
                let cut = draw.cuts[index]
                frame.cuts[index].open =
                    Self.eased((elapsed / draw.seconds - cut.start) / cut.span) * (1 - back)
            }
            frame.gather = draw.gathers ? back : 0
            if draw.isStruck {
                let strikes = Self.strikes
                frame.strike =
                    strikes.holds + (strikes.lands - strikes.holds) * exp(-elapsed / strikes.over)
            }
            // The swimmers leave as the last cuts open, and come home as the pieces gather.
            out =
                draw.handed * Self.eased((elapsed / draw.seconds - 0.55) / 0.6)
                * (draw.gathers ? 1 - back : 1)
            if frame.amount <= 0, after >= draw.back || body <= 0 {
                // A look with no body left takes the swimmers home with it.
                staysOut = moment.body > 0 ? out : 0
                self.draw = nil
                (frame.amount, frame.cuts, frame.gather, frame.seed) = (0, [], 0, 0)
                frame.strike = 0
            }
        }
        let most = Self.releasePace * max(dt, 0)
        frame.released += min(max(out * free - frame.released, -most), most)
    }

    /// A drop of `size` cuts the body in two, or by chance the larger half again, at once and
    /// through its mass, and the pieces close after a while. Nothing while a split runs.
    mutating func cut(random: inout SeededRandom, size: Float) {
        guard draw == nil else { return }
        let angle = 2 * Float.pi * random.next()
        // Across the picture, so the pieces come apart as seen, not one behind the other.
        let axis = simd_normalize(
            SIMD3(cos(angle), sin(angle), Self.struckLean * (2 * random.next() - 1)))
        var made = Draw(
            seconds: Self.struck.opens * (0.7 + 0.6 * random.next()),
            hold: Self.within(Self.struck.holds, random.next()), back: Self.struck.back)
        (made.gathers, made.isStruck) = (true, true)
        made.seed = Float(Int(random.next() * 65_535))
        let count = random.next() < 0.35 * size ? 2 : 1
        made.cuts = Array(Self.cuts(&random, axis: axis).prefix(count))
        for index in made.cuts.indices {
            made.cuts[index].way = index == 0 ? axis : SIMD3(-axis.y, axis.x, 0)
            made.cuts[index].offset = Self.within(Self.struckOffsets, random.next())
            made.cuts[index].width = Self.within(Self.struckWidths, random.next())
            made.cuts[index].dissolves = false
            (made.cuts[index].start, made.cuts[index].span) = (0.35 * Float(index), 0.65)
        }
        (draw, elapsed) = (made, 0)
        (frame.cuts, frame.seed, frame.strike) = (made.cuts, made.seed, Self.strikes.lands)
    }

    /// The swimmers' order up to which particles gather in the pieces that go as swimmers,
    /// while `share` of the flock swims: those the split will hand over next.
    mutating func sort(swimming share: Float) {
        frame.sorted = draw.map { share + (1 - share) * $0.handed } ?? 0
    }
}

extension Director {
    /// How much of a look of `formation` is one compact dense body.
    static func body(_ formation: Formation) -> Float {
        switch formation {
        case .cells, .sphere: 1
        case .shells: 0.7
        default: 0
        }
    }

    /// Steps the split (`CellSplit`) on the part at the map's `position`, before the swimmer
    /// showing, which hands the particles it releases to the swimmers. A look that mingles
    /// out of a body still has as much of one as its share holds.
    @inline(never) mutating func stepCellSplit(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        let section = position.flatMap { at in
            plan.map { $0.map.sections[$0.map.section(at: at)] }
        }
        let shape = direction.look.shape
        let before = cellSplit.draw?.seed
        cellSplit.step(
            CellSplit.Moment(
                changes: looks.changes, seed: trackSeed,
                body: max(Self.body(looks.look.formation), shape.cells),
                free: (1 - min(heldShare(direction), 1)) * (1 - sleep.depth),
                suit: CellSplit.suit(
                    partHardness: part.hardness(of: shown.hardness),
                    sectionSeconds: section.map { Float($0.endSeconds - $0.startSeconds) } ?? 0,
                    mingleSeconds: mingleState?.length ?? 0),
                pace: shown.pace, beat: clock.beatSeconds, axis: direction.body.outline.axis,
                lever: base.float(.cellSplit), rare: answerBudget.quiet.rare,
                yields: impacts.claim),
            dt: dt)
        cellSplit.sort(swimming: direction.swimmers.share)
        if let draw = cellSplit.draw, draw.seed != before {
            note(
                "the body splits into \(draw.cuts.count + 1) over \(Int(draw.seconds)) s"
                    + (draw.gathers ? ", then gathers" : ""))
        }
        direction.cellSplit = cellSplit.frame
    }
}
