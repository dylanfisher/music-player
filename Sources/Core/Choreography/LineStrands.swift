import Foundation
import simd

/// Strands that follow a line (ADR 0554). The owner, on Untitled60 at 2:05, of the rings under a
/// high synth: "i really like how the movement of the swelling/changing/adjusting of these strands
/// ... seems to follow the higher pitched synth sound". What moved them was the swell alone
/// (`SwellAnswer`): the orbs' pull and the alignment, over the whole body at once, with no part in
/// it for the note. Where one line leads the shape (`LeadChannels`) and the drums don't, the line's
/// swell and its height in its own range also move the strands' resting places: a sheet's, a
/// line's, a column's, a ring's, each by its own share, its own way and its own time behind the
/// line (`FlockOneBodyShaders.lined`). The strands' springs carry the flock there, so only
/// forces move it, and never as one body. A look with such strands is likelier meanwhile. Under
/// Strands Follow a Line; at 0 nothing changes. Values in, values out.
package struct LineStrands: Equatable, Sendable {
    /// What the renderer takes: the line now and 0.4, 0.8 and 1.2 s or so behind, each -1 to 1 as
    /// a share of the furthest a strand moves; all 0 for none.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var late = SIMD4<Float>.zero

        package var amount: Float { simd_abs(late).max() }
        package var description: String { late == .zero ? "no line" : "line \(late)" }
    }

    /// How hard the line's swell and how high its note is each push the strands, before the two
    /// together bend over toward 1: an ordinary swell alone moves them most of the way.
    static let swells: Float = 1.8
    static let pitches: Float = 1.2
    /// The seconds the first strands follow the line over, and each later step behind it; and how
    /// long who leads takes to ease.
    static let followSeconds: Float = 0.2
    static let lagSeconds: Float = 0.4
    static let leadSeconds: Float = 4
    /// How much likelier a look with strands is where one line leads whole.
    static let lift: Float = 1.5
    /// The looks whose dense strands a line shows on: those with elements of their own, and the
    /// ribbons, whose streams the swell orders.
    static let looks: Set<Formation> = [.rings, .columns, .lattice, .sheets, .ribbons]

    private(set) var frame = Frame()
    /// How far one line leads now, 0 to 1, eased, times the lever.
    private(set) var leading: Float = 0

    /// Steps `dt` where a line leads by `lead`, 0 to 1, its swell at `swell` and its note at
    /// `height`, each -1 to 1; `open` is the share nothing else holds the flock.
    mutating func step(
        lead: Float, swell: Float, height: Float, open: Float, lever: Float, dt: Float
    ) {
        guard lever > 0 else {
            self = LineStrands()
            return
        }
        leading += (lever * lead - leading) * SongCues.share(dt, Self.leadSeconds)
        if leading < 1e-4, lead == 0 { leading = 0 }
        let line = leading * open * tanh(Self.swells * swell + Self.pitches * height)
        var late = frame.late
        late.x += (line - late.x) * SongCues.share(dt, Self.followSeconds)
        for index in 1..<4 {
            late[index] += (late[index - 1] - late[index]) * SongCues.share(dt, Self.lagSeconds)
        }
        frame.late = leading == 0 && simd_abs(late).max() < 1e-4 ? .zero : late
    }

    /// What `formation`'s weight is multiplied by where a line leads by `leading`.
    static func weight(_ formation: Formation, leading: Float) -> Float {
        looks.contains(formation) ? 1 + lift * leading : 1
    }
}

extension Director {
    /// Moves the strands by the line that leads the shape, after the swell's own answer, which it
    /// reads; less the more the drums lead the part, the line has a part of its own (`LeadPart`) or
    /// a build or a takeover holds the flock.
    @inline(never) mutating func stepLineStrands(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let shape = leadChannels.shape
        let isLine = leadVoice.lead(of: .shape)?.isFast == true
        lineStrands.step(
            lead: isLine
                ? shape.pull * (1 - answerBudget.drumsLead) * (1 - leadPart.leading) : 0,
            swell: synthSwell.order, height: leadChannels.side(of: shape.value),
            open: 1 - min(max(heldShare(direction), leadIn.build.value, 0), 1),
            lever: base.float(.lineStrands), dt: dt)
        direction.lineStrands = lineStrands.frame
    }
}
