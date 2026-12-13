/// What the director keeps of following the score (99v0e, ADR 0340): the wind-down as shown,
/// eased.
struct ScoreFollow {
    /// How far into the ending the picture has wound down, eased over a beat, so a plan made
    /// again with an earlier fade, or a seek into the ending, moves nothing at once.
    var wind = Director.Eased(0)
}

extension Director {
    /// The wind-down shown this frame, eased over `beat` toward `target`, the plan's.
    @inline(never) mutating func stepWind(_ target: Float, dt: Float, beat: Float) -> Float {
        scoreFollow.wind.target = target
        scoreFollow.wind.step(SongCues.share(dt, beat))
        return scoreFollow.wind.value
    }

}
