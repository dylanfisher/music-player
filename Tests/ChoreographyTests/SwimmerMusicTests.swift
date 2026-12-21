import Testing

@testable import Choreography

/// Swimmers in music as the director directs it (ADR 0497): a strength drawn per look from a
/// stream of its own, eased with the swimmers' own ease, and nothing at the lever's 0.
@Suite struct SwimmerMusicTests {
    /// The frames of `Swimmers` stepped at 60 fps for 100 s with Swimmers in music at
    /// `lever`, a change of look every 5 s, past the longest ease.
    static func frames(lever: Float) -> [Swimmers.Frame] {
        var swimmers = Swimmers()
        var made: [Swimmers.Frame] = []
        for index in 0..<6000 {
            let moment = Swimmers.Moment(
                changes: 1 + index / 300, seed: 7, calm: 0.9, pace: 0.2, hardness: 0.1,
                drive: 0.2, beat: 0.5, lever: 1, feel: 1, join: 1, music: lever)
            swimmers.step(moment, dt: 1.0 / 60)
            made.append(swimmers.frame)
        }
        return made
    }

    /// At the lever's 0 the flow's share and the drums' are 0 on every frame, and every other
    /// value the swimmers show is what it is at 1: the strength's stream is apart from the
    /// draw's. Mutation: drawing the strength from the swimmers' own stream moves their draws.
    @Test func atZeroTheSwimmersAreAsBefore() {
        let off = Self.frames(lever: 0)
        let on = Self.frames(lever: 1)
        #expect(off.allSatisfy { $0.music == 0 && $0.musicDrums == 0 })
        for (a, b) in zip(off, on) {
            var b = b
            (b.music, b.musicDrums) = (0, 0)
            #expect(a == b)
        }
    }

    /// The strength is drawn in its range from the first frame, differs from look to look, and
    /// eases from one to the next: no step moves it by more than `SwimmerMusic.easeSpans` a
    /// second. Mutation: setting the strength at the change, not easing it, makes a step of the
    /// gap between two draws.
    @Test func theDirectedStrengthEases() {
        let frames = Self.frames(lever: 1)
        let settled = stride(from: 299, to: frames.count, by: 300).map { frames[$0].music }
        #expect(settled.allSatisfy { SwimmerMusic.strengths.contains($0) }, "\(settled)")
        #expect(settled.max()! - settled.min()! > 0.2, "\(settled)")
        #expect(frames.allSatisfy { $0.musicDrums == 1 })
        let most = SwimmerMusic.easeSpans / 60 * 1.0001
        for (before, after) in zip(frames, frames.dropFirst()) {
            #expect(abs(after.music - before.music) <= most, "\(before.music) to \(after.music)")
        }
    }
}
