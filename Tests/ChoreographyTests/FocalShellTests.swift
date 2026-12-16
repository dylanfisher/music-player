import Testing

@testable import Choreography

/// The focal shell (ADR 0417): its strength by the music and the look, and the move that
/// brings it into focus on a phrase, or on sharp music a bar.
struct FocalShellTests {
    /// A moment at 120 BPM, 60 frames a second, Focal Shell 1, a shape's depth.
    static func moment(
        hardness: Float, calm: Float, onsets: Float = 1, depth: Float = 1, beats: Int = 0,
        phraseAt: Float = 0
    ) -> FocalShell.Moment {
        FocalShell.Moment(
            lever: 1, hardness: hardness, calm: calm, onsets: onsets, depth: depth, beats: beats,
            phraseAt: phraseAt, beat: 0.5, dt: 1.0 / 60)
    }

    /// Hard, sparse music on a shape gets the most; dense music less, a free look less, calm
    /// music little and Focal Shell 0 none. Mutation: the calm's cut taken out fails.
    @Test func theStrengthFollowsTheMusicAndTheLook() {
        let hard = FocalShell.strength(Self.moment(hardness: 1, calm: 0, onsets: 1))
        let dense = FocalShell.strength(Self.moment(hardness: 1, calm: 0, onsets: 3))
        let free = FocalShell.strength(Self.moment(hardness: 1, calm: 0, depth: 0.6))
        let calm = FocalShell.strength(Self.moment(hardness: 0.2, calm: 1))
        var off = Self.moment(hardness: 1, calm: 0)
        off.lever = 0
        #expect(abs(hard - 1) < 1e-5, "\(hard)")
        #expect(dense < hard && dense > 0.7)
        #expect(free < hard)
        #expect(calm < 0.1, "\(calm)")
        #expect(FocalShell.strength(off) == 0)
    }

    /// Steps `shell` for `seconds` of `moment`, its beat count moving with the time from
    /// `start` seconds; the frames.
    static func run(
        _ shell: inout FocalShell, _ moment: FocalShell.Moment, from start: Float,
        seconds: Float
    ) -> [FocalShell.Frame] {
        var frames: [FocalShell.Frame] = []
        var moment = moment
        for index in 0..<Int((seconds / moment.dt).rounded()) {
            let time = start + Float(index + 1) * moment.dt
            moment.beats = Int(time / moment.beat)
            frames.append(shell.step(moment))
        }
        return frames
    }

    /// On music that isn't sharp, bars pass and the band stays out of focus; a phrase's
    /// downbeat brings it through the body to the centre of light, narrowing, within the
    /// move's beats, and it lands sharp. Mutation: the phrase not read fails.
    @Test func aPhraseBringsTheBandIntoFocus() {
        var shell = FocalShell()
        let soft = Self.moment(hardness: 0.3, calm: 0.2)
        let waited = Self.run(&shell, soft, from: 0, seconds: 8)
        #expect(waited.allSatisfy { $0.width == FocalShell.softWidth })
        var phrase = soft
        phrase.phraseAt = 8
        let moving = Self.run(
            &shell, phrase, from: 8, seconds: FocalShell.moveBeats * 0.5 + 0.1)
        let middle = moving[moving.count / 2]
        #expect(middle.width < FocalShell.softWidth && middle.width > FocalShell.sharpWidth)
        #expect(abs(middle.place) < abs(waited.last!.place))
        #expect(moving.last!.width == FocalShell.sharpWidth, "\(moving.last!)")
        #expect(moving.last!.place == 0)
    }

    /// On sharp music, once the band has drifted out of focus, a bar's downbeat brings it
    /// back, with no phrase: it lands sharp again within a few bars of the last landing.
    /// Mutation: the bar's move given only to a phrase fails.
    @Test func onSharpMusicABarBringsItBack() {
        var shell = FocalShell()
        let sharp = Self.moment(hardness: 1, calm: 0)
        var landing = sharp
        landing.phraseAt = 1
        _ = Self.run(&shell, landing, from: 0, seconds: 2)
        let after = Self.run(&shell, landing, from: 2, seconds: 16)
        let landed = after.indices.filter {
            $0 > 0 && after[$0].width == FocalShell.sharpWidth
                && after[$0 - 1].width > FocalShell.sharpWidth
        }
        let half = (FocalShell.sharpWidth + FocalShell.softWidth) / 2
        #expect(after.contains { $0.width >= half }, "it never left focus")
        #expect(!landed.isEmpty, "no landing in 8 bars")
    }
}
