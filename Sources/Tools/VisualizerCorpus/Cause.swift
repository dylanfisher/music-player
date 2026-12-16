import Foundation

/// Something the director meant at a moment that can change the light or the picture at once,
/// named, so a flash or a jump in a render can be matched to it without guessing (ADR 0273).
/// An instant's start and end are the same; a state's run from when it came on to when it
/// went off. What a flash may follow, and for how long after, is the matcher's to say.
struct Cause: Equatable {
    enum Kind: String, CaseIterable {
        /// The look asks for the beat strobe (Beat strobe, hard music): a hard beat, not a
        /// measure of flicker (`LightFlicker` measures that).
        case strobe
        /// A low onset the flock follows, with the kick's weight.
        case hit
        /// A mid or high onset, with the shocks' scale.
        case shock
        /// A bar's downbeat accent on the light.
        case accent
        /// A beat the pump lights while it moves the picture's brightness by
        /// `CauseRecorder.pumpOver` or more, with its depth: the most the pump multiplies the
        /// brightness by, less 1. A tick of the beat clock while it is locked, a low onset
        /// while it isn't.
        case pump
        /// A hat's sparkle the director starts, with its size.
        case sparkle
        /// The director's light moved by more than `CauseRecorder.lightStops` in an eighth of a
        /// second: a surge, a swell, a build's dimming.
        case light
        case burst, comet
        /// A camera cut.
        case camera
        /// A drop, a surge or an entrance the cues found or the plan placed, or a calm swell.
        case planned
        /// A phrase's event: a hue jump, a flip, a spread, an unclump.
        case phrase
        /// A macro-event or a field takeover, while it weighs anything.
        case macro, takeover
        /// A look easing in.
        case look
    }

    var start: Double
    var end: Double
    var kind: Kind
    var detail: String
}

/// The causes as a tab-separated file: a header line, then one cause a line, in seconds.
enum CauseLog {
    static let header = "start\tend\tcause\tdetail"

    static func text(_ causes: [Cause]) -> String {
        ([header]
            + causes.map {
                String(format: "%.3f\t%.3f\t", $0.start, $0.end)
                    + "\($0.kind.rawValue)\t\($0.detail)"
            }).joined(separator: "\n") + "\n"
    }

    static func parse(_ text: String) throws -> [Cause] {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.first.map(String.init) == header else {
            throw CorpusError.badCache("a cause log without its header")
        }
        lines.removeFirst()
        return try lines.map { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 4, let start = Double(fields[0]), let end = Double(fields[1]),
                let kind = Cause.Kind(rawValue: String(fields[2]))
            else { throw CorpusError.badCache("a cause log line: \(line)") }
            return Cause(start: start, end: end, kind: kind, detail: String(fields[3]))
        }
    }
}
