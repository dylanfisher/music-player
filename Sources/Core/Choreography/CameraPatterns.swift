/// The camera's patterns as data (99v2c, ADR 0319, ADR 0342): a hard sequence's steps, one a
/// beat, in a form of bars laid over the phrase, which `CameraCuts` reads on each beat the
/// sequence counts, and the share of sequences that draw each. A pattern makes no claim about
/// which beat is the bar's first: it counts from the bar line the sequence started on. Its
/// form follows the clock's phrase, and a clock that counts fast is folded (`Count.stride`).
struct CameraPattern: Equatable {
    /// What a beat of the bar does, while a shape shows and without one: `lead` jumps to a
    /// view, or takes a small step; `nudge` is a jump cut from there, or a small step; `flip`
    /// jumps to the shape's other side, or to the orbit's; `jump` jumps to a view, or to a free
    /// turn and elevation; `ease` is an arrival (`ShotMove.Kind.arrival`) to a view, or a turn of
    /// the gentle tween's size, over its beats; `stutter` closes the distance in the stutter
    /// move's steps (`ShotMove.Kind.stutter`) on the 8ths after it, keeping the trails; `snap`
    /// jumps back to the distance before the stutter; `rest` does nothing.
    enum Step: Equatable {
        case rest, lead, nudge, flip, jump, ease, stutter, snap
    }

    var pattern: CameraCuts.Pattern
    /// The form: a bar of steps each, laid over the phrase so its first bar opens the phrase
    /// and its last ends it (`Count.formBar`). One bar repeats on every bar.
    var bars: [[Step]]
    /// The share of the sequences drawn that take it.
    var odds: Float

    /// The rows. The first two are the patterns the camera had (ADR 0250), with their old
    /// share between them; a draw under 0.75 takes the rows it took before the last three.
    static let table = [
        CameraPattern(
            pattern: .nudgeAndFlip, bars: [[.lead, .nudge, .nudge, .flip]], odds: 0.55),
        CameraPattern(pattern: .everyFourBeats, bars: [[.jump, .rest, .rest, .rest]], odds: 0.2),
        CameraPattern(pattern: .jumpEase, bars: [[.jump, .rest, .ease, .rest]], odds: 0.1),
        // Jumps on the bar that rotations creep into until they replace them.
        CameraPattern(
            pattern: .creep,
            bars: [
                [.jump, .rest, .rest, .rest], [.jump, .rest, .ease, .rest],
                [.ease, .rest, .ease, .rest], [.ease, .rest, .rest, .rest],
            ], odds: 0.05),
        // A jump on the bar, and in the phrase's second half a stutter from the second beat
        // and its snap back on the fourth.
        CameraPattern(
            pattern: .stutterSnap,
            bars: [[.jump, .rest, .rest, .rest], [.jump, .stutter, .rest, .snap]], odds: 0.05),
        // Three bars of a jump on the bar and a fourth, the phrase's last, that jumps on each
        // beat.
        CameraPattern(
            pattern: .fill,
            bars: [
                [.jump, .rest, .rest, .rest], [.jump, .rest, .rest, .rest],
                [.jump, .rest, .rest, .rest], [.jump, .jump, .jump, .jump],
            ], odds: 0.05),
    ]

    /// The shortest beat a pattern steps on, in seconds: a clock that counts faster (150
    /// beats a minute and up, as one that hears open hats' 8ths at 76 to 90 does) is folded
    /// by twos until a pattern's beat is at least this long.
    static let shortestBeat: Float = 0.4

    /// Where a sequence's beats fall in the phrase, in the clock's beats.
    struct Count: Equatable {
        /// The beat of the phrase the sequence's first beat falls on, counted from 0.
        var start = 0
        /// The phrase's length in the clock's beats.
        var phraseBeats = 16
        /// The clock's beats to one of the pattern's: 1, or a power of two on a clock that
        /// counts fast.
        var stride = 1

        /// The count of a sequence starting on the clock's beat `beat`, in phrases of
        /// `phraseBeats`, the clock's beat `beatSeconds` long.
        init(beat: Int = 0, phraseBeats: Int = 16, beatSeconds: Float = 0.5) {
            self.phraseBeats = max(phraseBeats, 1)
            start = beat % self.phraseBeats
            stride = Self.stride(beatSeconds)
        }

        /// The clock's beats to one of a pattern's for a beat of `beatSeconds`.
        static func stride(_ beatSeconds: Float) -> Int {
            var stride = 1
            while Float(stride) * beatSeconds < shortestBeat, stride < 8 { stride *= 2 }
            return stride
        }

        /// The bar of a form of `form` bars that the pattern's beat `index` is in: the phrase
        /// cut into `form` equal parts, the first part's bars the form's first and the last
        /// bar the form's last, whatever the phrase's length.
        func formBar(_ index: Int, form: Int) -> Int {
            let barBeats = Director.barBeats * stride
            let bars = max(phraseBeats / barBeats, 1)
            let bar = min((start + index * stride) % phraseBeats / barBeats, bars - 1)
            return min(((bar + 1) * form + bars - 1) / bars - 1, form - 1)
        }
    }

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

    /// The step on the sequence's beat `index`, counted by `count`.
    func step(_ index: Int, count: Count = Count()) -> Step {
        bars[count.formBar(index, form: bars.count)][index % Director.barBeats]
    }

    /// The pattern's beats from the step on beat `index` to the next step that isn't a rest,
    /// at most two bars.
    func beatsToNext(after index: Int, count: Count = Count()) -> Int {
        var beats = 1
        while beats < 2 * Director.barBeats, step(index + beats, count: count) == .rest {
            beats += 1
        }
        return beats
    }
}

/// A stutter zoom (`ShotMove.Kind.stutter`) under way: the distance closes by `close` in the
/// move's even steps, each in one frame on the 8ths after the beat it started on, keeping the
/// trails; the snap back jumps to the distance it started from.
struct CameraStutter: Equatable {
    /// The share of the distance the steps close, together. Each step stays under a tenth of
    /// the distance, the most a frame that doesn't cut moves the eye by.
    static let close: Float = 0.2

    /// The distance it started from, and the steps taken of `count`.
    var from: Float
    var taken = 0
    var count: Int
    /// The seconds between steps, and to the next.
    var interval: Float
    var untilStep: Float

    /// A stutter from `distance` on a beat `lead` seconds ahead (0 for one heard), each of
    /// the pattern's beats `beatSeconds` long.
    init(from distance: Float, lead: Float, beatSeconds: Float) {
        let move = ShotMove.row(.stutter)
        guard case .steps(let steps) = move.curve else {
            preconditionFailure("the stutter's row steps")
        }
        from = distance
        count = steps
        interval = move.beats / Float(steps) * beatSeconds
        untilStep = lead + interval
    }

    /// The distance after a frame of `dt`: a step's, in the frame that contains it; nil when
    /// none falls in it.
    mutating func step(dt: Float) -> Float? {
        defer { untilStep -= dt }
        guard taken < count, untilStep < dt else { return nil }
        taken += 1
        untilStep += interval
        return from * (1 - Self.close * Float(taken) / Float(count))
    }
}
