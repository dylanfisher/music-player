import Foundation

/// A hard edge held, then decaying (ADR 0484, plan entry 4b). The owner, round 8, at
/// Shackleton 1:12, a hard column view for about 6 s: "it should have stayed on the hard edged
/// longer ... and ease into the softening"; at Wormhole 5:15: "see it naturally decay over
/// time". The bound's softness is each showing's even draw (`FormBody.draw`), which the music
/// doesn't choose, eased in over 4 s, so a hard edge in a drop gave way to a drawn soft bound in
/// seconds. Here the edge's hardness is a state of the part: where the part turns hard, as the
/// camera's tier reads it (`PartReading`, `CameraTier`), the edge eases to the hard wall over
/// `riseSeconds`, holds a seeded number of bars, then softens back to the showing's draw over a
/// seeded, longer number of bars. A change of look in between redraws the showing, not this
/// state. A hold that ends, or a part that stops being hard, starts the decay; another hold
/// waits until the music has left the hard tier. Calm and medium music keep the showing's draw.
/// Edge Hold scales the share; at 0 the director is as before, bit for bit. Values in, values
/// out; the bars are drawn from a stream of the track's seed.
struct EdgeHold {
    /// The bars a hold lasts, and the bars its decay takes, drawn per hold.
    static let holdBars: ClosedRange<Float> = 8...16
    static let decayBars: ClosedRange<Float> = 16...32
    /// The seconds the edge takes to come to the hard wall as a hold starts.
    static let riseSeconds: Float = 2

    enum Phase: Equatable { case idle, holding, decaying }

    /// How far the edge is held hard now, 0 for the showing's own to 1 for the hard wall.
    private(set) var share: Float = 0
    private(set) var phase = Phase.idle
    /// The bars into the hold or the decay, and the drawn lengths of both.
    private(set) var bars: Float = 0
    private(set) var holdLength: Float = 0
    private(set) var decayLength: Float = 0
    /// The share the decay starts from: a hold cut short decays from where its rise got to.
    private var from: Float = 0
    /// Whether a hold may start: false from a hold's start until the music leaves hard.
    private var armed = true
    private var tier = CameraTier.medium
    private var lever: Float = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?

    /// Steps `dt` at a beat `beat` long, on the part's `hardness` and the music's `calm`, both
    /// 0 to 1, for the track of `seed`, under Edge Hold `lever`.
    mutating func step(
        hardness: Float, calm: Float, seed: UInt32, lever: Float, beat: Float, dt: Float
    ) {
        self.lever = lever
        guard lever > 0 || phase != .idle else { return }
        if seed != self.seed {
            random = SeededRandom(seed: seed ^ 0x0484_ED6E)
            // A new track's hold isn't the last track's: it starts to soften.
            if self.seed != nil, phase == .holding { decay() }
            self.seed = seed
        }
        tier = tier.next(hardness: hardness, calm: calm)
        let hard = tier == .hard
        if !hard { armed = true }
        let advance = dt / max(Float(Director.barBeats) * beat, 1e-3)
        switch phase {
        case .idle:
            guard hard, armed, lever > 0 else { return }
            armed = false
            (phase, bars) = (.holding, 0)
            holdLength = Self.draw(Self.holdBars, &random)
            decayLength = Self.draw(Self.decayBars, &random)
        case .holding:
            share = min(share + dt / Self.riseSeconds, 1)
            bars += advance
            if bars >= holdLength || !hard { decay() }
        case .decaying:
            bars += advance
            let x = min(bars / decayLength, 1)
            share = from * (1 - x * x * (3 - 2 * x))
            if x >= 1 { (phase, share) = (.idle, 0) }
        }
    }

    private mutating func decay() {
        (phase, bars, from) = (.decaying, 0, share)
    }

    private static func draw(_ range: ClosedRange<Float>, _ random: inout SeededRandom) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    /// `body` with its edge taken toward the hard wall by the share: its softness toward 0, its
    /// hardness toward 1, and the music's softening push (`FormBody.swing`) held back, so a
    /// quiet bar inside the hold doesn't soften it. The hardening push stays. `entrance` is the
    /// hold the drums coming in ask for (`DrumEntrance.edge`); the larger of the two holds.
    func apply(to body: inout FormBody.Frame, entrance: Float = 0) {
        let held = max(share * lever, entrance)
        guard held > 0 else { return }
        body.softness *= 1 - held
        body.hardness += (1 - body.hardness) * held
        if body.swing > 0 { body.swing *= 1 - held }
    }
}

extension Director {
    /// Steps the edge's hold (`EdgeHold`) on the part at the map's `position`, nil with none,
    /// and takes `direction`'s bound toward the hard wall by it. Out of line, so `step`'s frame
    /// stays small.
    @inline(never) mutating func stepEdgeHold(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        edgeHold.step(
            hardness: partHardness(at: position), calm: shown.calm, seed: trackSeed,
            lever: base.float(.edgeHold), beat: clock.beatSeconds, dt: dt)
        edgeHold.apply(
            to: &direction.body,
            entrance: max(entranceAnswer.kit.edge * base.float(.entranceAnswer), loud.edge))
        direction.edgeHold = edgeHold.share * base.float(.edgeHold)
    }
}
