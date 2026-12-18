import Analysis

/// When the body is slow (plan item 29, slice 3): how much of Slow Body's share the part of
/// the track takes, so the share isn't flat over a track. A main part, an intro or an outro
/// takes it whole and a breakdown `breakdownTakes`; a build lets it go as the flock gathers
/// toward its drop (the director's build, the map's preparation or, live, a breakdown held
/// long enough on heavy music); a drop's burst takes it away, so the drop hits at the pace it
/// has without Slow Body, and it comes back from `AfterDrop.holdBeats` over `returnBeats`.
/// Eased, toward less over `fallBeats` and toward more over a bar, so no frame steps.
struct BodyWhen: Equatable {
    /// What a breakdown takes: a quiet part can carry more of calm's slow body.
    static let breakdownTakes: Float = 1.25
    /// The beats after a drop's hold over which the share comes back.
    static let returnBeats: Float = 16
    /// The beats the share takes to fall: about a beat to nearly none at a drop.
    static let fallBeats: Float = 0.25

    /// The share taken now, 0 to `breakdownTakes`; 1 before the first step.
    private(set) var share: Float = 1

    /// The share a part takes: `kind` from the map, or with none (the live director)
    /// `isBreakdown` from the cues; `build` the gathering toward a drop, 0 to 1;
    /// `beatsSinceDrop` the beats since the last drop's burst.
    static func target(
        kind: SongSection.Kind?, isBreakdown: Bool, build: Float, beatsSinceDrop: Float
    ) -> Float {
        let breakdown = kind.map { $0 == .breakdown } ?? isBreakdown
        let back = TrackCharacter.smooth(
            beatsSinceDrop, AfterDrop.holdBeats...(AfterDrop.holdBeats + Self.returnBeats))
        return (breakdown ? Self.breakdownTakes : 1) * (1 - min(max(build, 0), 1)) * back
    }

    mutating func step(toward target: Float, dt: Float, beat: Float) {
        let beats = target < share ? Self.fallBeats : Float(Director.barBeats)
        share += (target - share) * SongCues.share(dt, beats * beat)
    }
}

extension Director {
    /// Steps how much of Slow Body's share the part takes (`BodyWhen`), on the map's section
    /// `kind` or the cues' reading, and gives the body's paces for the frame
    /// (`BodyPace.paces`). Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepBody(
        _ kind: SongSection.Kind?, base: TuningValues, dt: Float, beat: Float
    ) -> (drift: Float, body: Float, calm: Float) {
        bodyWhen.step(
            toward: BodyWhen.target(
                kind: kind, isBreakdown: cues.isBreakdown, build: build.value,
                beatsSinceDrop: afterDrop.beatsSince),
            dt: dt, beat: beat)
        return BodyPace(base, shown, bodyWhen.share).paces(character, ambience.frame)
    }
}
