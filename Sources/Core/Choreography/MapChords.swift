import Analysis
import simd

/// The chords the song's map holds (plan entry 38 B, ADR 0641), so the hue turns as a chord does and
/// not once the live ear has averaged its way to it. Each beat of the map has its pitch classes; a
/// path through the 24 triads that pays for each change says where one chord ends and the next
/// begins, and a chord's own beats say how sure it is. Worked out once, as the plan is laid. Values
/// in, values out.
struct MapChords: Equatable {
    /// What the map says of the chord sounding.
    struct Heard: Equatable {
        /// Its pitch classes, summing to 1, the mean over its beats.
        var classes: SIMD16<Float>
        /// How sure it is, 0 to 1.
        var sure: Float
        /// How much of the hue no other part's notes lead, 0 to 1 (rule 12).
        var free: Float = 1
    }

    /// What a change costs the path, as a share of the beat's pitch classes. At this the chords
    /// change about as often as the live ear hears them change; twice it halves them.
    static let changeCost: Float = 0.1

    private let starts: [Double]
    private let chords: [Heard]

    /// Those of `deep`; nil without its beats or their pitch classes.
    init?(_ deep: DeepMap?) {
        guard let deep, let grid = deep.bars?.grid, !deep.chroma.isEmpty else { return nil }
        let codes = [UInt8](deep.chroma)
        let beats = stride(from: 0, to: codes.count, by: 12).map { first in
            var classes = SIMD16<Float>.zero
            for index in 0..<12 { classes[index] = Float(codes[first + index]) }
            return classes / max(classes.sum(), 1)
        }
        let trust = TrackCharacter.smooth(deep.chordConfidence, ArcAnswer.chordsSure)
        let path = Self.path(beats.map(Self.triads))
        var (starts, chords): ([Double], [Heard]) = ([], [])
        var first = 0
        while first < path.count {
            let end = path[first...].firstIndex { $0 != path[first] } ?? path.count
            let span = beats[first..<end]
            let classes = span.reduce(.zero, +) / Float(span.count)
            // A beat bears the chord out where it would give the same hue by itself.
            let hue = Self.hue(classes)
            let agree = span.count { hue != nil && Self.hue($0) == hue }
            starts.append(grid.seconds(ofBeat: first))
            chords.append(
                Heard(classes: classes, sure: trust * Float(agree) / Float(span.count)))
            first = end
        }
        (self.starts, self.chords) = (starts, chords)
    }

    private static func hue(_ classes: SIMD16<Float>) -> Float? {
        KeyHue.chord(of: classes).map { KeyHue.hue(tonic: $0.root, isMinor: $0.isMinor) }
    }

    /// How much of `classes` each triad holds, the 12 major ones first, by their roots.
    private static func triads(_ classes: SIMD16<Float>) -> [Float] {
        (0..<24).map { triad in
            let third = triad < 12 ? 4 : 3
            return classes[triad % 12] + classes[(triad + 7) % 12] + classes[(triad + third) % 12]
        }
    }

    /// The triads, one a beat, that hold the most of `beats` less `changeCost` a change.
    private static func path(_ beats: [[Float]]) -> [Int] {
        var totals = [Float](repeating: 0, count: 24)
        var from: [[Int]] = []
        for beat in beats {
            let best = totals.indices.max { totals[$0] < totals[$1] }!
            let moved = totals[best] - changeCost
            from.append(totals.indices.map { totals[$0] >= moved ? $0 : best })
            for triad in totals.indices {
                totals[triad] = max(totals[triad], moved) + beat[triad]
            }
        }
        var triad = totals.indices.max { totals[$0] < totals[$1] }!
        var path = [Int](repeating: 0, count: beats.count)
        for beat in beats.indices.reversed() {
            path[beat] = triad
            triad = from[beat][triad]
        }
        return path
    }

    /// The chord sounding `seconds` into the song; nil before the first.
    func chord(at seconds: Double) -> Heard? {
        guard let first = starts.first, seconds >= first else { return nil }
        // Bisected: this is read on the draw path.
        var (low, high) = (0, starts.count)
        while high - low > 1 {
            let middle = (low + high) / 2
            if starts[middle] <= seconds { low = middle } else { high = middle }
        }
        return chords[low]
    }
}

extension Director {
    /// Gives the hue the chord the map holds for what sounds now, at the song's `position`, nil with
    /// none, by Chords Ahead. The position runs ahead of the sound, so before the hits have said by
    /// how much it is taken to be by the usual lead: no hue turns before its chord sounds.
    mutating func hearChord(at position: Double?, _ base: TuningValues) {
        colorist.key.mapped = nil
        let lever = min(base.float(.chordsAhead), 1)
        guard lever > 0, base.isOn(.planFromMap), let position, let plan, plan.covers(position)
        else { return }
        let sound = onTime.heard ?? position - HitsOnTime.usualLead
        colorist.key.mapped = plan.chords?.chord(at: sound)
        colorist.key.mapped?.sure *= lever
        let others = leadVoice.owned(.hue) - leadVoice.share(of: .key, in: .hue)
        colorist.key.mapped?.free = 1 - hueLead.strength * min(max(others, 0), 1)
    }
}
