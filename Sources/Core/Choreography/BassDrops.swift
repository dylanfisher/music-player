import Analysis

/// The drops made by the bass alone (ADR 0576): the bass line gone for some bars while the drums go
/// on, then back whole on a beat with the low bands. The map's intensity counts the onsets, and a
/// bass that comes back under thinner drums reads as the music getting quieter: on Ed Rush &
/// Optical's Chubrub at 0:49 the intensity falls from 0.7 to 0.3 over it. The owner there: "missed
/// this drop". Values in, values out.
extension FoundDrops {
    /// The least usual strength of a bass line that can make one, the share of that it is under
    /// while gone and over once back, and the least seconds it is gone.
    static let leastBassLine: Float = 0.35
    static let bassGone: Float = 0.45
    static let bassBack: Float = 0.8
    static let bassGoneSeconds = 6
    /// How much of the drums' usual strength plays once it is back.
    static let bassDrums: Float = 0.75
    /// How far the low bands rise over it, from the least that counts to a whole one. A bass that
    /// comes in under a kick as loud as it, 0.13 on Hardcore Raver, is a shift and no drop.
    static let bassLows: ClosedRange<Float> = 0.17...0.35
    /// The longest it is built up to: a longer one gathered open strands into a fogged ball (ADR
    /// 0437).
    static let bassBuildSeconds = 2.0

    /// Each moment the bass comes back as a drop does, and how far the low bands rise there.
    func bassDrops() -> [(seconds: Double, rise: Float)] {
        guard map.character.calm < LookDirector.calmLooks, let layers = map.layers,
            let bass = layers.bass, let drums = layers.drums
        else { return [] }
        let usual = PartReading.usual(bass, over: map.durationSeconds)
        let usualDrums = PartReading.usual(drums, over: map.durationSeconds)
        guard usual >= Self.leastBassLine else { return [] }
        let count = SoundLayers.secondCount(durationSeconds: map.durationSeconds)
        func mean(_ layer: SoundLayers.Layer, _ range: Range<Int>) -> Float {
            let kept = range.clamped(to: 0..<count)
            return kept.reduce(0) { $0 + layer.strength(at: Double($1)) }
                / Float(max(kept.count, 1))
        }
        var found: [(seconds: Double, rise: Float)] = []
        // From the first second it plays: a line that enters for the first time is an arrival.
        var second = (0..<count).first { bass.strength(at: Double($0)) >= Self.bassBack * usual }
        while let from = second.flatMap({ second in
            (second..<count).first { bass.strength(at: Double($0)) < Self.bassGone * usual }
        }) {
            guard
                let back = (from..<count).first(where: {
                    bass.strength(at: Double($0)) >= Self.bassBack * usual
                })
            else { break }
            second = back
            guard back - from >= Self.bassGoneSeconds,
                mean(bass, back + 1..<back + 5) >= Self.bassBack * usual,
                mean(drums, back + 1..<back + 5) >= Self.bassDrums * usualDrums
            else { continue }
            let (at, rise) = lowStep(near: Double(back))
            if rise >= Self.bassLows.lowerBound {
                found.append((map.beat.nearest(to: at) ?? at, rise))
            }
        }
        return found
    }

    /// Where the low bands step up hardest round `seconds`, and how far they rise over it, from the
    /// mean of the seconds before to that of those after.
    private func lowStep(near seconds: Double) -> (seconds: Double, rise: Float) {
        func mean(_ from: Int, _ to: Int) -> Float {
            let kept = (from..<to).clamped(to: 0..<low.count)
            return kept.isEmpty ? 0 : kept.reduce(0) { $0 + low[$1] } / Float(kept.count)
        }
        let near = max(frames(seconds - 2.5), 0)...max(min(frames(seconds + 1.5), low.count - 1), 0)
        func step(_ frame: Int) -> Float {
            mean(frame, frame + Self.half) - mean(frame - Self.half, frame)
        }
        let at = near.max { step($0) < step($1) }!
        let held = frames(Self.heldSeconds)
        return (self.seconds(at), mean(at + Self.half, at + held) - mean(at - held, at))
    }

    /// `bassDrops` as events, but none within `apartBeats` of a drop of `planned`.
    func bassEvents(beside planned: [SongPlan.Event]) -> [SongPlan.Event] {
        let apart = Self.apartBeats * (map.beat.beatSeconds ?? 0.5)
        let ranks = planned.filter(\.isDrop).count
        var kept: [(seconds: Double, rise: Float)] = []
        for drop in bassDrops().sorted(by: { $0.rise > $1.rise }) where kept.count < Self.most {
            let near = planned.filter(\.isDrop).map(\.seconds) + kept.map(\.seconds)
            if !near.contains(where: { abs($0 - drop.seconds) < apart }) { kept.append(drop) }
        }
        return kept.enumerated().map { index, drop in
            let whole = TrackCharacter.smooth(drop.rise, Self.bassLows)
            return event(
                found: .bass, at: drop.seconds, rank: ranks + index + 1,
                size: (Self.sizes.lowerBound
                    + (Self.sizes.upperBound - Self.sizes.lowerBound) * whole)
                    * (ranks > 0 ? Self.besideDrops : 1),
                from: max(drop.seconds - Self.bassBuildSeconds, 0))
        }
    }
}
