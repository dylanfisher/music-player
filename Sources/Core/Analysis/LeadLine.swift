import Foundation

/// Where one melodic line leads for whole phrases, over the track (ADR 0557): a lead guitar, a
/// solo synth, a horn or a voice, by how it is played. What the melody's tracker hears a hop
/// can't say it, since a strummed band gives it notes too, as sure and as far over the rest. A
/// line that leads holds its notes and bends them, moves to near ones, and rests between
/// phrases; a band's top notes jump about and none is held or bent. Each second keeps a few
/// sums, and the course's value is what they say over the seconds around it. Values in, values
/// out.
package struct LeadLine {
    /// The confidence from which a hop sounds the line: under the one a voice must have to lead,
    /// since a note's start and a slide are never sure.
    package static let sounds: Float = 0.35
    /// How far the pitch may move from one reading to the next inside a note, and from which it
    /// jumped rather than stepped, in semitones.
    package static let slides: Float = 0.7
    static let jumps: Float = 9
    /// The gap that ends a note, and the ones that are a rest between phrases, in seconds.
    static let gapSeconds = 0.2
    static let restSeconds = 0.3...3.0
    /// How long a note sounds to be held, and how far it is from where it began to be bent.
    static let holdSeconds = 0.35
    static let bends: Float = 0.4
    /// The seconds each side of a second that its value is read over: a phrase or so.
    package static let around = 3
    /// From not at all to wholly: the share of the hops outside the rests that sound, the
    /// line's share of the salience, the jumps a second it sounds, and the shares of it held and
    /// bent.
    static let sure: ClosedRange<Float> = 0.35...0.7
    static let over: ClosedRange<Float> = 0.1...0.24
    static let wild: ClosedRange<Float> = 1.5...6
    static let held: ClosedRange<Float> = 0.12...0.42
    static let bent: ClosedRange<Float> = 0.05...0.4
    /// What is left of a line whose notes jump about, what holding and what bending its notes
    /// count for, and what a rest between phrases adds to the bends. A pad's top note is held
    /// too, so a line with no bends leads little.
    static let wildest: Float = 0.3
    static let holding: Float = 0.35
    static let bending: Float = 0.65
    static let resting: Float = 0.25
    /// The value from which a second is part of a stretch the line leads.
    static let least: Float = 0.15

    /// One second's sums, in hops but for `jumps` and `rests`, which count.
    private struct Second {
        var hops: Float = 0
        var resting: Float = 0
        var sounding: Float = 0
        var share: Float = 0
        var held: Float = 0
        var bent: Float = 0
        var jumps: Float = 0
        var rests: Float = 0

        static func += (sum: inout Second, more: Second) {
            sum.hops += more.hops
            sum.resting += more.resting
            sum.sounding += more.sounding
            sum.share += more.share
            sum.held += more.held
            sum.bent += more.bent
            sum.jumps += more.jumps
            sum.rests += more.rests
        }
    }

    private var seconds: [Second] = []
    private var last: Double?
    /// Where the note sounding began, its pitch at the last reading and for how long; and the
    /// silence so far, with the second each of its hops is in.
    private var began: Float = 0
    private var key: Float = 0
    private var noteSeconds = 0.0
    private var silence = LeadLine.restSeconds.upperBound
    private var silent: [Int] = []

    /// Hears one reading of the melody, whose window's middle is at `seconds`.
    mutating func add(_ melody: MelodyReading, at time: Double) {
        let dt = last.map { time - $0 } ?? 0
        last = time
        let second = max(0, Int(time))
        while seconds.count <= second { seconds.append(Second()) }
        seconds[second].hops += 1
        guard melody.confidence >= Self.sounds else {
            silence += dt
            if silence <= Self.restSeconds.upperBound { silent.append(second) }
            return
        }
        if Self.restSeconds ~= silence {
            seconds[second].rests += 1
            for silent in silent { seconds[silent].resting += 1 }
        }
        silent.removeAll(keepingCapacity: true)
        seconds[second].sounding += 1
        seconds[second].share += melody.share
        let moved = abs(melody.key - key)
        if silence > Self.gapSeconds || moved > Self.slides {
            if silence <= Self.gapSeconds, moved > Self.jumps { seconds[second].jumps += 1 }
            (began, noteSeconds) = (melody.key, 0)
        } else {
            noteSeconds += dt
            if noteSeconds > Self.holdSeconds { seconds[second].held += 1 }
            if abs(melody.key - began) > Self.bends { seconds[second].bent += 1 }
        }
        (key, silence) = (melody.key, 0)
    }

    /// How far a line leads over the sums `heard`, of `count` seconds, 0 to 1.
    private static func value(_ heard: Second, count: Int) -> Float {
        guard heard.sounding > 0 else { return 0 }
        func share(_ value: Float, _ range: ClosedRange<Float>) -> Float {
            smoothstep(range.lowerBound, range.upperBound, value)
        }
        let played = max(heard.hops - heard.resting, heard.sounding)
        let soundingSeconds = Float(count) * heard.sounding / heard.hops
        let sure = share(heard.sounding / played, sure)
        let over = share(heard.share / heard.sounding, over)
        let wild = share(heard.jumps / soundingSeconds, wild)
        let phrased =
            holding * share(heard.held / heard.sounding, held)
            + bending * share(heard.bent / heard.sounding, bent)
            * (1 + resting * min(heard.rests, 1))
        return min(sure * over * (1 - (1 - wildest) * wild) * phrased, 1)
    }

    /// The line's course over a track `durationSeconds` long; nil where none leads for long.
    func course(durationSeconds: Double) -> Course? {
        let count = SoundLayers.secondCount(durationSeconds: durationSeconds)
        let values = (0..<count).map { second -> Float in
            // A track may last longer than was heard of it, and none of it may have been.
            let near = (second - Self.around..<second + Self.around + 1)
                .clamped(to: seconds.indices)
            guard !near.isEmpty else { return 0 }
            var heard = Second()
            for index in near { heard += seconds[index] }
            return Self.value(heard, count: near.count)
        }
        return Course(
            values: values, heard: values.map { $0 >= Self.least },
            heldSeconds: CourseCollector.heldSeconds, durationSeconds: durationSeconds)
    }
}
