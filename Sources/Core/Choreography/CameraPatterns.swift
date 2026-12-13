/// The camera's patterns as data (99v2c, ADR 0319): a hard sequence's steps over a bar, one a
/// beat, which `CameraCuts` reads on each beat the sequence counts, and the share of sequences
/// that draw each. A pattern makes no claim about which beat is the bar's first: it counts from
/// the bar line the sequence started on.
struct CameraPattern: Equatable {
    /// What a beat of the bar does, while a shape shows and without one: `lead` jumps to a
    /// view, or takes a small step; `nudge` is a jump cut from there, or a small step; `flip`
    /// jumps to the shape's other side, or to the orbit's; `jump` jumps to a view, or to a free
    /// turn and elevation; `ease` is an arrival (`ShotMove.Kind.arrival`) to a view, or a turn of
    /// the gentle tween's size, over its beats; `rest` does nothing.
    enum Step: Equatable {
        case rest, lead, nudge, flip, jump, ease
    }

    var pattern: CameraCuts.Pattern
    var bar: [Step]
    /// The share of the sequences drawn that take it.
    var odds: Float

    /// The rows. The first two are the patterns the camera had (ADR 0250), with their old
    /// share between them.
    static let table = [
        CameraPattern(pattern: .nudgeAndFlip, bar: [.lead, .nudge, .nudge, .flip], odds: 0.55),
        CameraPattern(pattern: .everyFourBeats, bar: [.jump, .rest, .rest, .rest], odds: 0.3),
        CameraPattern(pattern: .jumpEase, bar: [.jump, .rest, .ease, .rest], odds: 0.15),
    ]

    /// The row of `pattern`.
    static func row(_ pattern: CameraCuts.Pattern) -> CameraPattern {
        table.first { $0.pattern == pattern }!
    }

    /// The pattern a draw of `chance`, 0 to 1, takes: the rows by their odds, in order.
    static func drawn(_ chance: Float) -> CameraCuts.Pattern {
        var below: Float = 0
        for row in table {
            below += row.odds
            if chance < below { return row.pattern }
        }
        return table[table.count - 1].pattern
    }

    /// The step on the sequence's beat `index`.
    func step(_ index: Int) -> Step {
        bar[index % bar.count]
    }

    /// The beats from the step on beat `index` to the bar's next step that isn't a rest.
    func beatsToNext(after index: Int) -> Int {
        var beats = 1
        while beats < bar.count, step(index + beats) == .rest { beats += 1 }
        return beats
    }
}
