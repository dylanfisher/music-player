import Analysis
import Foundation

/// How far each part of the music asks to lead, by one measure for all of them, and which one
/// does (ADR 0635, plan entry 36). The owner, on the bass: "i want to make sure it doesn't
/// overwhelm or take over leading where it shouldn't. director should be smart - is this a bass
/// riff, or appropriate time for bass to lead, etc".
///
/// A part's claim over a bar is a product of three quantities, each 0 to 1:
/// - its presence: its strength against its own usual one, times against the strongest part's there;
/// - its motion: how many turns a second it takes, a turn being an event unlike the part's last. A
///   held note and a note struck again with a drum take none, so a loud sub claims next to
///   nothing;
/// - how new that is: how much more unlike the bars 1, 2, 4 and 8 before it the bar is than the
///   part's bars usually are, or how far the part rose, fading over `newBars`. A figure that has
///   gone round for long keeps `oldShare`.
///
/// The lead is the highest claim where a section starts, the earlier in `Part`'s order of those
/// about level. It holds to the section's end or until another's claim is well over its own, and at
/// least `leastBars`. Worked out once when a plan is laid, so a seek finds the same leads and a frame
/// only looks them up. Values in, values out.
struct PartClaims: Equatable {
    /// The parts, the first leading where two claim about as much: a voice or a line over the
    /// bass, and the bass over the drums, whose floor keeps them seen either way.
    enum Part: Int, CaseIterable {
        case voice, line, piano, synth, bass, drums

        static let count = allCases.count
    }

    /// What is heard of the parts over one bar.
    struct Heard {
        var start: Double
        var end: Double
        /// Each part's strength by `Part`'s order, 0 to 1, and its turns a second.
        var strengths = [Float](repeating: 0, count: Part.count)
        var turns = [Float](repeating: 0, count: Part.count)
        /// How unlike each part's bar is to the likest of those before it, 0 to 1; nil where
        /// there is too little to tell.
        var unlike = [Float?](repeating: nil, count: Part.count)
        /// The share of the bar the bass's pitch is sure over.
        var sure: Float = 0
        /// Whether a section starts with it.
        var opens = false

        subscript(part: Part) -> (strength: Float, turns: Float) {
            get { (strengths[part.rawValue], turns[part.rawValue]) }
            set {
                strengths[part.rawValue] = min(max(newValue.strength, 0), 1)
                turns[part.rawValue] = newValue.turns
            }
        }
    }

    /// The turns a second at which a part's motion is about two thirds of whole.
    static let turnRate: Float = 1
    /// What a figure that has long repeated keeps, and the bars something new fades over.
    static let oldShare: Float = 0.6
    static let newBars: Float = 8
    /// The bars before one that its part's strength is taken against to say it rose.
    static let riseBars = 4
    /// The least a part's usual strength counts as, and the least the strongest part's does, so
    /// that a whisper in a rest leads nothing.
    static let leastUsual: Float = 0.1
    static let leastTop: Float = 0.3
    /// The claim under which nothing leads.
    static let leastClaim: Float = 0.08
    /// The share of the highest claim within which a part is level with it, and under which one
    /// that leads gives way.
    static let level: Float = 0.85
    static let gives: Float = 0.7
    /// The bars a lead holds at least, but for a new section.
    static let leastBars = 4

    let starts: [Double]
    let claims: [[Float]]
    /// Each part's strength over each bar, by `Part`'s order.
    let strengths: [[Float]]
    let leads: [Part?]
    /// The share of each bar the bass has a pitch to follow over.
    let sure: [Float]

    init(_ bars: [Heard]) {
        (starts, sure) = (bars.map(\.start), bars.map(\.sure))
        strengths = bars.map(\.strengths)
        let usual = Part.allCases.map { part in
            max(
                Self.quantile(PartReading.usualShare, of: bars.map { $0.strengths[part.rawValue] }),
                Self.leastUsual)
        }
        let news = Part.allCases.map {
            Self.news(of: $0.rawValue, in: bars, usual: usual[$0.rawValue])
        }
        let raw = bars.indices.map { bar -> [Float] in
            let heard = bars[bar]
            let top = max(heard.strengths.max() ?? 0, Self.leastTop)
            return Part.allCases.map { part in
                let strength = heard.strengths[part.rawValue]
                let presence = min(strength / usual[part.rawValue], 1) * strength / top
                let motion = 1 - exp(-heard.turns[part.rawValue] / Self.turnRate)
                let new = news[part.rawValue][bar]
                return presence * motion * (Self.oldShare + (1 - Self.oldShare) * new)
            }
        }
        // Over the bar and those beside it in its section, so one odd bar changes no lead.
        let claims = bars.indices.map { bar -> [Float] in
            let first = bar > 0 && !bars[bar].opens ? bar - 1 : bar
            let last = bar + 1 < bars.count && !bars[bar + 1].opens ? bar + 1 : bar
            return Part.allCases.map { part in
                raw[first...last].reduce(0) { $0 + $1[part.rawValue] } / Float(last - first + 1)
            }
        }
        self.claims = claims
        leads = Self.leads(claims, opens: bars.map(\.opens))
    }

    /// The bar `seconds` into the track falls in, the first or last outside them; nil with none.
    func bar(at seconds: Double) -> Int? {
        guard !starts.isEmpty else { return nil }
        // Bisected: this is read on the draw path.
        var (low, high) = (0, starts.count)
        while high - low > 1 {
            let middle = (low + high) / 2
            if starts[middle] <= seconds { low = middle } else { high = middle }
        }
        return low
    }

    static func quantile(_ share: Double, of values: [Float]) -> Float {
        guard !values.isEmpty else { return 0 }
        return values.sorted()[min(Int(Double(values.count) * share), values.count - 1)]
    }

    /// How new what `part` does is in each bar.
    private static func news(of part: Int, in bars: [Heard], usual: Float) -> [Float] {
        // Trackers misread, so no two bars are quite alike: only what is past the part's own
        // middling unlikeness is new.
        let middling = quantile(0.5, of: bars.compactMap { $0.unlike[part] })
        var new: Float = 0
        return bars.indices.map { bar in
            let changed = max((bars[bar].unlike[part] ?? 0) - middling, 0) / max(1 - middling, 0.1)
            let before = bars[max(bar - riseBars, 0)..<bar].map { $0.strengths[part] }
            let lately = before.isEmpty ? 0 : before.reduce(0, +) / Float(before.count)
            let rose = max(bars[bar].strengths[part] - lately, 0) / max(usual, leastTop)
            new = max(new * exp(-1 / newBars), min(max(changed, rose), 1))
            return new
        }
    }

    /// The part that leads each bar by its `claims`, a section starting where it `opens`.
    static func leads(_ claims: [[Float]], opens: [Bool]) -> [Part?] {
        var lead: Part?
        var held = 0
        return claims.indices.map { bar in
            let claims = claims[bar]
            let highest = claims.max() ?? 0
            let chosen =
                highest < leastClaim
                ? nil : Part.allCases.first { claims[$0.rawValue] >= level * highest }
            let gives: Bool
            if let lead, !opens[bar] {
                // A bass that leads yields to a voice or a line as soon as it is level.
                let yields = lead == .bass && chosen.map { $0.rawValue < lead.rawValue } == true
                gives =
                    held >= leastBars
                    && (yields || claims[lead.rawValue] < Self.gives * highest || chosen == nil)
            } else {
                gives = true
            }
            if gives, chosen != lead { (lead, held) = (chosen, 0) }
            held += 1
            return lead
        }
    }
}
