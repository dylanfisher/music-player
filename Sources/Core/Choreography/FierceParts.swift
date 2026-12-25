import Analysis

/// Loud parts the map's intensity reads as quiet (ADR 0555, plan entry 4af). The intensity mixes the
/// level, the low bands and the onsets, so a drum solo with no bass, or a fast distorted guitar whose
/// strokes the onsets miss, reads as a rest though it is as loud as the drop. How fierce a moment is
/// follows how near its level is to the track's loudest, further from it where the onsets are as thick
/// as the track's thickest, and less the calmer the track. A track that would be lifted for much of
/// its length is as loud all the time, and its level says little: there it counts for less. Values
/// in, values out.
struct FierceParts {
    /// How far under the track's loudest level a moment is as fierce as it gets, and not at all, on
    /// the level's scale (0.1 is 7 dB), and how much further with thick onsets.
    static let under: ClosedRange<Float> = 0.05...0.2
    static let thickReach: Float = 0.12
    static let thick: ClosedRange<Float> = 0.6...0.9
    static let calms: ClosedRange<Float> = 0.2...0.5
    /// How far the fiercest moment's intensity is lifted toward whole, which leaves its own rises
    /// and falls to show, and the lift that counts as one, for the share of the track over which
    /// they count for less.
    static let most: Float = 0.6
    static let counts: Float = 0.15
    /// The intensity under which a loud moment is only ringing out, from not fierce at all.
    static let rings: ClosedRange<Float> = 0.01...0.08
    static let commonShare: Float = 0.2
    /// The hardness from which a track that is loud throughout means it, and how far under the
    /// track's fullest lows a moment of one is as full: Chubrub's part after its drop, its loudest
    /// and deepest, read at 0.45 (ADR 0576).
    static let hards: ClosedRange<Float> = 0.6...0.85
    static let underLows: ClosedRange<Float> = 0.03...0.12
    static let smoothFrames = 10

    /// 1 for a track that isn't calm, 0 for a calm one, which has no fierce parts.
    private(set) var free: Float = 0
    /// 0 to 1 for each of the map's frames.
    private(set) var values: [Float] = []

    init(map: SongMap) {
        let frames = (0..<map.frameCount).map { map.frame($0) }
        let calm = 1 - TrackCharacter.smooth(map.character.calm, Self.calms)
        free = calm
        guard calm > 0, !frames.isEmpty else { return }
        let level = centeredMean(frames.map(\.level), radius: Self.smoothFrames)
        let loudest = level.sorted()[level.count * 19 / 20]
        let thickest = max(frames.map(\.onsetRate).sorted()[frames.count * 19 / 20], 1)
        values = frames.indices.map { index in
            guard frames[index].level >= IntensityMix.silentLevel else { return 0 }
            let thick = TrackCharacter.smooth(frames[index].onsetRate / thickest, Self.thick)
            let reach = Self.under.lowerBound...Self.under.upperBound + Self.thickReach * thick
            // What rings out toward nothing is no longer fierce, however loud its tail.
            return calm * (1 - TrackCharacter.smooth(loudest - level[index], reach))
                * TrackCharacter.smooth(frames[index].intensity, Self.rings)
        }
        let lifted = frames.indices.filter {
            Self.most * values[$0] * (1 - frames[$0].intensity) > Self.counts
        }
        let share = Float(lifted.count) / Float(frames.count)
        guard share > Self.commonShare else { return }
        let hard = TrackCharacter.smooth(map.character.hardness, Self.hards)
        let low = centeredMean(frames.map(\.low), radius: Self.smoothFrames)
        let fullest = low.sorted()[low.count * 19 / 20]
        let common = Self.commonShare / share
        values = values.indices.map { index in
            let full = 1 - TrackCharacter.smooth(fullest - low[index], Self.underLows)
            return values[index] * (common + (1 - common) * hard * full)
        }
    }

    /// How fierce `seconds` is, 0 to 1.
    func value(at seconds: Double) -> Float {
        guard !values.isEmpty else { return 0 }
        return values[Int(min(max(seconds * SongMap.framesPerSecond, 0), Double(values.count - 1)))]
    }

    /// How far the intensity at `seconds` is lifted toward whole, at Fierce Parts `lever`.
    func lift(at seconds: Double, lever: Float) -> Float {
        lever > 0 ? Self.most * value(at: seconds) * min(lever, 1) : 0
    }
}
