import Foundation

/// Values that drift together (plan entry 4aa B, ADR 0585). The orchestrator gives each value a
/// clock of its own, so few stand near an end of their ranges at once, and the flock keeps to
/// the middle of what it can do. Here a track draws a few slow drifts from its seed, and most
/// of the values in `tunes` follow one of them for a part of their way, some rising as it
/// rises and some falling, so several come to the ends of their ranges together, a different
/// few each track. The ranges, the easing and the leads' holds stay the orchestrator's. No
/// combination is named or listed. At Shared Drift 0 each value keeps its own clock alone.
struct SharedDrift {
    /// The values that may move together, here and in the evolving style (`StyleHeading`): what
    /// shapes the body and its flow. A value not listed keeps to its own clock: a hit's or an
    /// event's size, speed and odds, how crowded the flock settles, the light, the white, the
    /// streaks and the trails, since those together could dim a kick against the picture
    /// around it; and the camera's ceilings and the mingle's timing, which aren't a state of
    /// the flock.
    static let tunes: Set<Tune> = [
        .alignment, .cohesion, .separation, .centerPull, .flowStrength, .flowSpeed, .flowScale,
        .speedSpread, .swarmJitter, .slimeTrails, .cellEscape, .cellBranch, .selfStir,
        .orbRepulsion, .orbShell, .orbReach, .idleStrength, .orbRadius, .pathRadius,
        .spreadDensity, .spreadSeparation, .spreadFlowScale, .spreadFlowSpeed,
        .formationPull, .shapeShare, .formAndField, .edgeBand, .edgeSwing, .latticeBend,
        .calmStructure, .coilFamily, .cymaticsBands, .shapeProportions, .filaments, .focalShell,
        .fineStructure, .strandLength, .ringSpread, .depthHue, .mingleLoose,
        .mingleEdge,
    ]
    /// The ones that make the flock faster or wilder as they rise. Calm music doesn't raise
    /// them together (rule 6).
    static let quick: Set<Tune> = [
        .flowStrength, .flowSpeed, .speedSpread, .swarmJitter, .cellEscape, .cellBranch,
        .selfStir, .idleStrength, .spreadFlowSpeed,
    ]
    /// The drifts a track has.
    static let count = 3
    /// The chance a value follows one of them this track.
    static let joins: Float = 0.75
    /// The share of its way a value that joins takes from the drift, the rest its own clock's: most
    /// of it, since a clock of about the drift's length may run against it all track.
    static let follows: ClosedRange<Float> = 0.75...0.95
    /// The seconds a drift takes to come round: slower than most values' own.
    static let seconds: ClosedRange<Float> = 150...280

    /// One value's part in the drifts: which it follows, and the share of its way it takes
    /// from it, under 0 for one that falls as the drift rises; 0 for none.
    private struct Part {
        var drift = 0
        var share: Float = 0
        var isQuick = false
    }

    private var parts: [Part]
    private var rates = SIMD3<Float>.zero
    private var phases = SIMD3<Float>.zero
    private var slowPhases = SIMD3<Float>.zero
    /// Where each drift stands now, 0 to 1.
    private(set) var places = SIMD3<Float>(repeating: 0.5)

    /// The drifts of the track of `seed`, for the values `tunes` in order.
    init(seed: UInt32, tunes: [Tune]) {
        // A stream of its own, so the orchestrator's phases are the same with it or without.
        var random = SeededRandom(seed: seed ^ 0x5D21_F70B)
        for index in 0..<Self.count {
            let span = Self.seconds.upperBound - Self.seconds.lowerBound
            rates[index] = 2 * .pi / (Self.seconds.lowerBound + span * random.next())
            phases[index] = 2 * .pi * random.next()
            slowPhases[index] = 2 * .pi * random.next()
        }
        parts = tunes.map { tune in
            guard Self.tunes.contains(tune), random.next() < Self.joins else { return Part() }
            let drift = min(Int(random.next() * Float(Self.count)), Self.count - 1)
            let span = Self.follows.upperBound - Self.follows.lowerBound
            let share = Self.follows.lowerBound + span * random.next()
            return Part(
                drift: drift, share: random.next() < 0.5 ? -share : share,
                isQuick: Self.quick.contains(tune))
        }
    }

    /// Moves the drifts to the orchestrator's `elapsed` seconds. Each is a sine that lingers
    /// near its ends, with a slower one under it, so two rounds aren't alike.
    mutating func step(elapsed: Float) {
        for index in 0..<Self.count {
            let wave =
                0.8 * sin(elapsed * rates[index] + phases[index])
                + 0.35 * sin(elapsed * rates[index] * 0.618 + slowPhases[index])
            let place = min(max(0.5 + 0.5 * wave, 0), 1)
            places[index] = place * place * (3 - 2 * place)
        }
    }

    /// `own`, where the value at `index` stands between `ends` by its own clock, taken toward
    /// its drift's place there by `lever` of its share; `calm` is the calm music's weight.
    func place(
        _ own: Float, at index: Int, over ends: ClosedRange<Float> = 0...1, lever: Float,
        calm: Float
    ) -> Float {
        let part = parts[index]
        guard lever > 0, part.share != 0 else { return own }
        let drift = part.share > 0 ? places[part.drift] : 1 - places[part.drift]
        let open = part.isQuick ? min(drift, 1 - 0.5 * calm) : drift
        let aim = ends.lowerBound + (ends.upperBound - ends.lowerBound) * open
        return own + (aim - own) * abs(part.share) * min(lever, 1)
    }
}
