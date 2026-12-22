import Analysis

/// Where a track's kick thins to half time or drops out, and comes back, read from the map's
/// course of its hits a bar (`DeepMap.kick`, ADR 0504), so the director knows each a bar
/// ahead. The kick's usual is the course's middle; a spell is where it falls under
/// `thinShare` of that, half time or out by what is left, at least `leastBars` long, from bar
/// line to bar line. Read when a plan is laid. Values in, values out.
struct KickPattern: Equatable {
    enum Kind: Equatable { case half, out }

    struct Spell: Equatable {
        var kind: Kind
        /// The bar's start it begins on, and the one the kick is back on: the track's start
        /// where it begins with it, the track's end where the kick doesn't come back.
        var start: Double
        var end: Double
        /// Its length in bars.
        var bars: Int
        /// Whether the kick plays before it, and after.
        var isBetween: Bool
        var comesBack: Bool
    }

    /// The share of the usual hits a bar under which the kick is thin: between the whole and
    /// a half, so a spell's edges fall on the bar the pattern changes in.
    static let thinShare: Float = 0.7
    /// The share of the usual, over a spell's inner seconds, under which the kick is out.
    static let outShare: Float = 0.25
    /// The bars a spell must last, under which it is a fill.
    static let leastBars = 2
    /// The most a drop-out lasts between two stretches of the kick for the pulse to go with
    /// it: longer, and it is a part of its own, whose rhythm the deep map reads.
    static let longestOut = 8
    /// The bars the kick must have been gone or at half time for its return to be an entrance.
    static let returnBars = 4

    /// In order, apart.
    let spells: [Spell]

    /// The spells of `map`'s kick; none with no course of it or no bars.
    init(map: SongMap) {
        let bars = SectionTurns.bars(of: map)
        guard let course = map.deep?.kick, bars.count > Self.leastBars else {
            spells = []
            return
        }
        let bar = (bars.last! - bars.first!) / Double(bars.count - 1)
        let count = SoundLayers.secondCount(durationSeconds: map.durationSeconds)
        let line = Self.thinShare * course.middle
        let values = (0..<count).map { course.value(at: Double($0)) }
        /// Where the hits cross the line between the second before `second` and it.
        func crossing(_ second: Int) -> Double {
            let (before, after) = (values[second - 1], values[second])
            return Double(second) - 0.5 + Double((before - line) / (before - after))
        }
        func nearest(_ seconds: Double) -> Int {
            bars.indices.min { abs(bars[$0] - seconds) < abs(bars[$1] - seconds) }!
        }
        var spells: [Spell] = []
        var from: Int?
        for second in 0...count {
            let thin = second < count && values[second] < line
            if thin, from == nil { from = second }
            guard !thin, let start = from else { continue }
            from = nil
            let first = start == 0 ? 0 : nearest(crossing(start))
            let last = second == count ? bars.count : nearest(crossing(second))
            guard last - first >= Self.leastBars else { continue }
            // The inner seconds, past the bar the count takes to fall and before the one it
            // takes to rise.
            let edge = bar / 2
            let left = course.mean(
                from: start == 0 ? 0 : bars[first] + edge,
                to: second == count ? map.durationSeconds : bars[last] - edge)
            spells.append(
                Spell(
                    kind: left < Self.outShare * course.middle ? .out : .half,
                    start: start == 0 ? 0 : bars[first],
                    end: second == count ? map.durationSeconds : bars[last],
                    bars: last - first, isBetween: start > 0 && second < count,
                    comesBack: second < count))
        }
        self.spells = spells
    }

    /// What the kick does at `seconds`: at half time, or dropped out for no longer than
    /// `longestOut` between two stretches of it; nil where it plays as usual.
    func kind(at seconds: Double) -> Kind? {
        guard let spell = spells.first(where: { $0.start <= seconds && seconds < $0.end }) else {
            return nil
        }
        return spell.kind == .half || spell.isBetween && spell.bars <= Self.longestOut
            ? spell.kind : nil
    }

    /// The bars the kick comes back on, or first comes in on, after `returnBars` without it.
    var returns: [Double] {
        spells.filter { $0.comesBack && $0.bars >= Self.returnBars }.map(\.end)
    }

    /// Whether the kick comes back, from any spell, within `span` seconds after `seconds`.
    func returns(after seconds: Double, within span: Double) -> Bool {
        spells.contains { $0.comesBack && $0.end > seconds && $0.end - seconds <= span }
    }
}
