import Analysis

extension SongPlan {
    /// How sure the deep map must be of a letter heard again for its section to bring back the
    /// look of the letter's first section (99v-a, ADR 0249). A repeat's confidence is how far
    /// its match stands over `StructureFinder`'s threshold, on another scale than a new
    /// letter's margin, which `leastLetter` reads: at `leastLetter` three sections of the
    /// corpus returned.
    static let leastReturn: Float = 0.3
    /// The share of the deep map's sections past which a letter is the track's ground, which
    /// comes back all the time, not a part that returns: Delay Offset reads nearly all A′.
    static let groundShare: Float = 2.0 / 3

    /// Each section's root, the first earlier section of its letter in `deep`, read at `times`,
    /// each section's look time; nil where it returns to none. A section returns where its
    /// letter differs from the section's before, as an A′ straight after A is one part going
    /// on, and where the letter is sure from `leastReturn`, or `sections`' own `returnOf`
    /// names a section of the same letter: the first part's map and the deep map agree. With
    /// no deep map none does: `returnOf` alone stands for nothing.
    static func roots(of sections: [SongSection], at times: [Double], deep: DeepMap?) -> [Int?] {
        guard let deep, !deep.sections.isEmpty else { return sections.map { _ in nil } }
        let letters = times.map { deep.readings[place(of: $0, in: deep)] }
        let counts = Dictionary(deep.readings.map { ($0.letter, 1) }, uniquingKeysWith: +)
        return sections.indices.map { index in
            let reading = letters[index]
            guard index > 0, letters[index - 1].letter != reading.letter,
                Float(counts[reading.letter] ?? 0) <= groundShare * Float(deep.readings.count),
                let root = (0..<index).first(where: { letters[$0].letter == reading.letter })
            else { return nil }
            // `returnOf` names an earlier section, which the map's decoding holds it to; any
            // other is no return here rather than a trap on the render thread.
            let agrees = sections[index].returnOf.map {
                (0..<index).contains($0) && letters[$0].letter == reading.letter
            }
            return reading.letterConfidence >= leastReturn || agrees == true ? root : nil
        }
    }

    /// The size of a layer return whose part rose `LayerReturns.leastRise`, and of one that
    /// rose twice that: above a bass return's, as the part's strength is surer than the low
    /// band's step.
    static let layerReturnSizes: ClosedRange<Float> = 0.8...1
    /// A light burst comes with a layer return where the section's intensity reaches this.
    static let layerBurstIntensity: Float = 0.6

    /// The size of parts coming in together that rose `leastTogether` between them, and of
    /// ones that rose `mostTogether`, before the music's own intensity (`DropStature`): under
    /// a layer return's, as each part is small.
    static let togetherSizes: ClosedRange<Float> = 0.6...1
    static let togetherRises: ClosedRange<Float> = 0.2...0.6

    /// The returns the director answers: the drums' and the bass's layer returns, parts
    /// coming in together, and the deep map's bass returns a bar or more from them, in order.
    static func returns(of map: SongMap, events: [Event]) -> [BassReturn] {
        let layered = layerReturns(of: map, events: events)
        let bar = map.beat.barSeconds
        let bass = bassReturns(of: map, events: events).filter { back in
            !layered.contains { abs($0.seconds - back.seconds) <= bar }
        }
        return (layered + bass).sorted { $0.seconds < $1.seconds }
    }

    /// The drums' and the bass's layer returns and the parts coming in together
    /// (`LayerReturns`), on the grid's nearest beat:
    /// none within a bar of a planned event or a fake drop, with one inside its low stretch,
    /// which is the event's own, or with the music stopped over that stretch, a drop's rest;
    /// of two within a bar, the larger. Sized by the rise, with a light burst in an intense
    /// section.
    static func layerReturns(of map: SongMap, events: [Event]) -> [BassReturn] {
        guard let layers = map.layers else { return [] }
        let beat = map.beat
        let bar = beat.barSeconds
        let low = Double(LayerReturns.lowSeconds)
        let found =
            [(layers.drums, BassReturn.Part.drumsLayer), (layers.bass, .bassLayer)]
            .flatMap { layer, part in
                layer.map { LayerReturns.steps(of: $0).map { (step: $0, part: part) } } ?? []
            }
            + LayerReturns.together(in: map).map { (step: $0, part: BassReturn.Part.together) }
        var kept: [(step: LayerReturns.Step, part: BassReturn.Part, seconds: Double)] = []
        for (step, part) in found.sorted(by: { $0.step.seconds < $1.step.seconds }) {
            let seconds =
                beat.grid(at: step.seconds).map {
                    $0.seconds(ofBeat: $0.nearestBeat(to: step.seconds))
                }
                ?? step.seconds
            let levels = stride(from: step.seconds - low, to: step.seconds, by: 0.5).map {
                map.frame(at: $0).level
            }
            guard
                !events.contains(where: {
                    abs($0.seconds - seconds) <= bar
                        || ($0.seconds < seconds && $0.seconds >= seconds - low)
                }),
                levels.reduce(0, +) / Float(levels.count) >= IntensityMix.silentLevel
            else { continue }
            if let last = kept.last, seconds - last.seconds <= bar {
                if step.rise > last.step.rise { kept[kept.count - 1] = (step, part, seconds) }
                continue
            }
            kept.append((step, part, seconds))
        }
        let least = LayerReturns.leastRise
        return kept.map { step, part, seconds in
            let rises = part == .together ? togetherRises : least...(2 * least)
            let sizes = part == .together ? togetherSizes : layerReturnSizes
            let sure = min(
                max((step.rise - rises.lowerBound) / (rises.upperBound - rises.lowerBound), 0), 1)
            // A layer's step is large enough to say how big it is; small parts are sized by
            // the music they come into too, so quiet music gets a soft change.
            let own =
                part == .together
                ? DropStature.least + (1 - DropStature.least) * DropStature.of(map, at: seconds)
                : 1
            let section = map.sections[map.section(at: seconds)]
            return BassReturn(
                seconds: seconds,
                size: (sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * sure) * own,
                burst: section.intensity >= layerBurstIntensity, part: part)
        }
    }

    /// The sections of `map` that parts coming in together start, within a bar.
    static func entered(_ map: SongMap, returns: [BassReturn]) -> [Int] {
        let bar = map.beat.barSeconds
        return map.sections.indices.filter { index in
            returns.contains {
                $0.part == .together && abs($0.seconds - map.sections[index].startSeconds) <= bar
            }
        }
    }

    /// The deep map's section a plan's section is read in, which `seconds`, its look time,
    /// places it in: the one starting nearest it within `snapSeconds`, as a look time snaps to
    /// a change of letter, else the one it falls in. The deep map's sections are another list
    /// than the plan's, with more boundaries.
    static func place(of seconds: Double, in deep: DeepMap) -> Int {
        let starts = deep.sections.map(\.startSeconds)
        if let near = starts.indices.min(by: {
            abs(starts[$0] - seconds) < abs(starts[$1] - seconds)
        }),
            abs(starts[near] - seconds) <= snapSeconds
        {
            return near
        }
        return starts.lastIndex { $0 <= seconds } ?? 0
    }
}
