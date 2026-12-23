import Analysis

/// Where the voice comes in and goes, and where the drums and the bass drop out and come back,
/// over a track, from its map's sound layers (ADR 0279). A change counts only once the new
/// state has held for the part's `hold`, so a breath in a vocal line or a fill's gap in the
/// drums isn't one; a layer the map doesn't have gives none. Where the deep map has bars, a
/// change moves to the nearest bar line within half a bar. Values in, values out: nothing
/// here reads a clock or the player.
package struct LayerEvents: Equatable {
    enum Part: CaseIterable, Sendable {
        case voice, drums, bass
    }

    package enum Kind: String, CaseIterable, Sendable {
        case voiceEnters = "voice enters"
        case voiceLeaves = "voice leaves"
        case drumsOut = "drums out"
        case drumsBack = "drums back"
        case bassOut = "bass out"
        case bassBack = "bass back"
    }

    package struct Event: Equatable, Sendable {
        package var kind: Kind
        package var seconds: Double
        /// How long the new state lasts: to the part's next change, or the track's end.
        package var holdSeconds: Double
        /// Whether `seconds` is the bar line nearest the reader's time.
        package var snapped: Bool
    }

    /// Whether each part is present at a time; nil for a part the map has no layer of.
    struct Presence: Equatable, Sendable {
        var voice: Bool?
        var drums: Bool?
        var bass: Bool?
    }

    /// How long a part's new state must hold to count (ADR 0279). A sung line has gaps of 4 to
    /// 5 s between lines that Music Understanding reads as the voice gone, so the voice takes
    /// 6 s; the drums and the bass are steadier, and a break of 2 s in them is already heard
    /// as one.
    static let voiceHoldSeconds = 6.0
    static let drumsHoldSeconds = 2.0
    static let bassHoldSeconds = 2.0
    /// How long the drums must have played before they can drop out, so a few seconds of drums
    /// in an intro, then none until the beat starts, aren't a dropout.
    static let drumsBeforeOutSeconds = 8.0

    /// In time order; at one time, in `Kind`'s order.
    package let events: [Event]
    /// Each part's stretches present, as the events see them: joined over gaps shorter than
    /// its hold, without those shorter than it, and moved to the bar lines its events moved
    /// to. A part with no layer has no entry.
    private let present: [Part: [Span]]

    private struct Span: Equatable {
        var start: Double
        var end: Double
    }

    /// The events of `map`'s layers, none where it has no layers yet.
    init(map: SongMap) {
        self.init(
            layers: map.layers, bars: map.beat.bars(at:), durationSeconds: map.durationSeconds)
    }

    /// The events of `layers` over a track `durationSeconds` long, on the `bars` that
    /// play at each place, where there are some.
    init(
        layers: SoundLayers?, bars: (Double) -> DeepMap.Bars?, durationSeconds: Double
    ) {
        var events: [Event] = []
        var present: [Part: [Span]] = [:]
        for part in Part.allCases {
            guard let layer = layers.flatMap({ Self.layer(part, of: $0) }) else { continue }
            let raw = Self.cleaned(
                layer.present, hold: Self.hold(part), durationSeconds: durationSeconds)
            let (spans, snapped) = Self.snapped(raw, bars: bars, durationSeconds: durationSeconds)
            present[part] = spans
            events += Self.events(
                part, raw: raw, spans: spans, snapped: snapped, durationSeconds: durationSeconds)
        }
        let order = Kind.allCases
        self.events = events.sorted {
            ($0.seconds, order.firstIndex(of: $0.kind)!)
                < ($1.seconds, order.firstIndex(of: $1.kind)!)
        }
        self.present = present
    }

    /// The events after `from` and at or before `to`.
    func events(from: Double, to: Double) -> [Event] {
        events.filter { $0.seconds > from && $0.seconds <= to }
    }

    /// Which parts are present `seconds` into the track.
    func presence(at seconds: Double) -> Presence {
        func of(_ part: Part) -> Bool? {
            present[part].map { spans in spans.contains { $0.start <= seconds && seconds < $0.end }
            }
        }
        return Presence(voice: of(.voice), drums: of(.drums), bass: of(.bass))
    }

    private static func layer(_ part: Part, of layers: SoundLayers) -> SoundLayers.Layer? {
        switch part {
        case .voice: layers.voice
        case .drums: layers.drums
        case .bass: layers.bass
        }
    }

    static func hold(_ part: Part) -> Double {
        switch part {
        case .voice: voiceHoldSeconds
        case .drums: drumsHoldSeconds
        case .bass: bassHoldSeconds
        }
    }

    /// `stretches` joined over gaps shorter than `hold`, then without those shorter than it;
    /// an absence shorter than it at the track's start or end joins the stretch beside it.
    private static func cleaned(
        _ stretches: [SoundLayers.Stretch], hold: Double, durationSeconds: Double
    ) -> [Span] {
        var spans: [Span] = []
        for stretch in stretches {
            if let last = spans.last, stretch.startSeconds - last.end < hold {
                spans[spans.count - 1].end = stretch.endSeconds
            } else {
                spans.append(Span(start: stretch.startSeconds, end: stretch.endSeconds))
            }
        }
        spans.removeAll { $0.end - $0.start < hold }
        if let first = spans.first, first.start < hold { spans[0].start = 0 }
        if let last = spans.last, durationSeconds - last.end < hold {
            spans[spans.count - 1].end = durationSeconds
        }
        return spans
    }

    /// `spans` with each start and end inside the track moved to the nearest bar line of
    /// `bars` within half a bar, unless that would pass the change before or after it; and for
    /// each span whether its start and its end moved.
    private static func snapped(
        _ spans: [Span], bars: (Double) -> DeepMap.Bars?, durationSeconds: Double
    ) -> ([Span], [(start: Bool, end: Bool)]) {
        var times = spans.flatMap { [$0.start, $0.end] }
        var moved = [Bool](repeating: false, count: times.count)
        for index in times.indices where times[index] > 0 && times[index] < durationSeconds {
            guard let line = barLine(near: times[index], bars: bars(times[index])) else { continue }
            let earlier = index > 0 ? times[index - 1] : 0
            let later = index + 1 < times.count ? times[index + 1] : durationSeconds
            guard line > earlier, line < later else { continue }
            times[index] = line
            moved[index] = true
        }
        return (
            spans.indices.map { Span(start: times[2 * $0], end: times[2 * $0 + 1]) },
            spans.indices.map { (moved[2 * $0], moved[2 * $0 + 1]) }
        )
    }

    /// The bar line of `bars` nearest `seconds`, if one on its grid is within half a bar.
    private static func barLine(near seconds: Double, bars: DeepMap.Bars?) -> Double? {
        guard let bars else { return nil }
        let grid = bars.grid
        let barSeconds = grid.beatSeconds * Double(bars.beatsPerBar)
        let lastBar = (grid.count - 1 - bars.firstDownbeat) / bars.beatsPerBar
        guard lastBar >= 0 else { return nil }
        let bar = ((seconds - grid.seconds(ofBeat: bars.firstDownbeat)) / barSeconds).rounded()
        let line = grid.seconds(
            ofBeat: bars.beat(ofBar: Int(min(max(bar, 0), Double(lastBar)))))
        return abs(line - seconds) <= barSeconds / 2 ? line : nil
    }

    /// `part`'s events: the voice enters at each span's start and leaves at its end; the drums
    /// and the bass drop out at a span's end and come back at the next one's start, the drums
    /// only after they've played `drumsBeforeOutSeconds`, judged on `raw`, the spans before
    /// they moved to bar lines. Neither the track's start nor its end is a change.
    private static func events(
        _ part: Part, raw: [Span], spans: [Span], snapped: [(start: Bool, end: Bool)],
        durationSeconds: Double
    ) -> [Event] {
        var events: [Event] = []
        for index in spans.indices {
            let span = spans[index]
            let next = index + 1 < spans.count ? spans[index + 1] : nil
            switch part {
            case .voice:
                if span.start > 0 {
                    events.append(
                        Event(
                            kind: .voiceEnters, seconds: span.start,
                            holdSeconds: span.end - span.start, snapped: snapped[index].start))
                }
                if span.end < durationSeconds {
                    events.append(
                        Event(
                            kind: .voiceLeaves, seconds: span.end,
                            holdSeconds: (next?.start ?? durationSeconds) - span.end,
                            snapped: snapped[index].end))
                }
            case .drums, .bass:
                guard span.end < durationSeconds,
                    part == .bass || raw[index].end - raw[index].start >= drumsBeforeOutSeconds
                else { continue }
                events.append(
                    Event(
                        kind: part == .drums ? .drumsOut : .bassOut, seconds: span.end,
                        holdSeconds: (next?.start ?? durationSeconds) - span.end,
                        snapped: snapped[index].end))
                if let next {
                    events.append(
                        Event(
                            kind: part == .drums ? .drumsBack : .bassBack, seconds: next.start,
                            holdSeconds: next.end - next.start, snapped: snapped[index + 1].start
                        ))
                }
            }
        }
        return events
    }
}
