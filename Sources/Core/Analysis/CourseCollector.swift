/// What the map's pass keeps of the live trackers for the readings' courses (ADR 0496, ADR
/// 0504): the acid line's openness and the hats' rate as means a second, and each drum hit,
/// kept in the map as it is (ADR 0632), which the beat grid, known only once the pass is over,
/// turns into hits a bar and a break's density. A hop costs a few sums.
struct CourseCollector {
    /// A second of the acid line is heard where the resonance's mean share of heard over it is
    /// at least this.
    static let acidHeardSecond: Float = 0.5
    /// A drum is heard in a second whose bar holds this many of its hits: once a bar, less
    /// what the grid's rounding takes.
    static let leastHits: Float = 0.75
    /// The break's density from which a second is part of one.
    static let leastDensity: Float = 0.1
    /// The seconds a reading must hold to be present, and a gap must last to be one.
    static let heldSeconds = 4
    /// The beat with no grid, at 120 BPM, as the live clock counts unlocked.
    static let ungriddedBeat = 0.5

    /// Means over each second of the track, each value by its weight.
    struct Means {
        private var sums: [Float] = []
        private var weights: [Float] = []

        mutating func add(_ value: Float, at seconds: Double, weight: Float = 1) {
            let second = max(0, Int(seconds))
            while weights.count <= second {
                sums.append(0)
                weights.append(0)
            }
            sums[second] += weight * value
            weights[second] += weight
        }

        /// The first `count` seconds' means, 0 where nothing fell.
        func means(_ count: Int) -> [Float] {
            (0..<count).map { second in
                second < weights.count && weights[second] > 0
                    ? sums[second] / weights[second] : 0
            }
        }
    }

    private let hopSeconds: Double
    private var acidLine = Means()
    private var acidHeard = Means()
    private var hats = Means()
    /// The hops a drum hit was reported at, with each hop's reading; how many hops were heard,
    /// and the seconds the first one's drums struck at.
    private var hits: [(hop: Int, drums: DrumReading)] = []
    private var hops = 0
    private var firstSeconds = 0.0

    init(hopSeconds: Double) {
        self.hopSeconds = hopSeconds
    }

    /// Hears one hop's `features`, whose window's middle is at `center` and whose drums struck
    /// at `struck`, in seconds into the track.
    mutating func add(_ features: LiveFeatures, center: Double, struck: Double) {
        acidLine.add(features.synth.acidLine, at: center)
        acidHeard.add(features.synth.acidHeardShare, at: center)
        // The rate counts the hits of the seconds before, so it describes their middle.
        hats.add(features.accents.hatShare, at: center - AccentTracker.rateWindowSeconds / 2)
        let drums = features.drums
        if hops == 0 { firstSeconds = struck }
        if max(drums.kick, drums.snare, drums.tom, drums.clap, drums.hat) > 0 {
            hits.append((hops, drums))
        }
        hops += 1
    }

    /// Stores each reading's course in `deep`, over a track `durationSeconds` long whose
    /// felt beat is `track`: nil for one not heard, and for the drums where the trackers didn't
    /// run.
    func store(in deep: inout DeepMap, beat track: TrackBeat, durationSeconds: Double) {
        let count = SoundLayers.secondCount(durationSeconds: durationSeconds)
        func course(_ values: [Float], _ isHeard: (Int) -> Bool) -> Course? {
            Course(
                values: values, heard: values.indices.map(isHeard),
                heldSeconds: Self.heldSeconds, durationSeconds: durationSeconds)
        }
        let acidShares = acidHeard.means(count)
        deep.acid = course(acidLine.means(count)) { acidShares[$0] >= Self.acidHeardSecond }
        let rates = hats.means(count)
        deep.hats = course(rates) {
            rates[$0] * AccentFeatures.fullHatRate >= AccentFeatures.layerHatRate
        }
        guard !hits.isEmpty else { return }
        deep.hits = struckHits(durationSeconds: durationSeconds)
        let beat = track.beatSeconds ?? Self.ungriddedBeat
        let bar =
            track.bars.map { $0.grid.beatSeconds * Double($0.beatsPerBar) }
            ?? Double(track.beatsPerBar) * beat
        func pattern(_ late: (DrumReading) -> Double?) -> Course? {
            let times = hits.compactMap { hit in
                late(hit.drums).map { firstSeconds + Double(hit.hop) * hopSeconds - $0 }
            }
            let rates = Self.hitsABar(times, barSeconds: bar, count: count)
            return course(rates.map { $0 / DrumReading.fullHits }) { rates[$0] >= Self.leastHits }
        }
        deep.kick = pattern { $0.isKick ? 0 : nil }
        deep.snare = pattern { $0.isSnare ? Double($0.snareLateSeconds) : nil }
        deep.tomClap = pattern {
            $0.clap > 0 ? 0 : $0.tom > 0 ? Double(TomClapTracker.judgeSeconds) : nil
        }
        let densities = density(beat: Float(beat)).means(count)
        deep.breaks = course(densities) { densities[$0] >= Self.leastDensity }
    }

    /// Every hit the trackers told, placed when it struck.
    private func struckHits(durationSeconds: Double) -> DeepMap.Hits {
        var struck: [DeepMap.Hits.Hit] = []
        for hit in hits {
            let (told, drums) = (firstSeconds + Double(hit.hop) * hopSeconds, hit.drums)
            func add(
                _ drum: DeepMap.Hits.Drum, _ strength: Float, _ confidence: Float, late: Float = 0
            ) {
                let seconds = max(told - Double(late), 0)
                guard strength > 0, seconds <= durationSeconds else { return }
                struck.append(
                    DeepMap.Hits.Hit(
                        seconds: seconds, drum: drum, strength: strength, confidence: confidence))
            }
            add(.kick, drums.kick, drums.kickConfidence)
            add(.snare, drums.snare, drums.snareConfidence, late: drums.snareLateSeconds)
            add(.tom, drums.tom, DrumReading.heard, late: drums.tomLateSeconds)
            add(.clap, drums.clap, DrumReading.heard, late: drums.clapLateSeconds)
            add(.hat, drums.hat, drums.hatConfidence, late: drums.hatLateSeconds)
        }
        return DeepMap.Hits(struck)
    }

    /// Each second's mean of how many of `times` fall in the bar of `barSeconds` around a
    /// moment in it: a steady pattern reads steady wherever the second falls in the bar.
    static func hitsABar(_ times: [Double], barSeconds: Double, count: Int) -> [Float] {
        var rates = [Float](repeating: 0, count: count)
        for time in times {
            let (from, to) = (time - barSeconds / 2, time + barSeconds / 2)
            for second in max(0, Int(from))..<max(0, min(count, Int(to) + 1)) {
                let share = min(to, Double(second + 1)) - max(from, Double(second))
                if share > 0 { rates[second] += Float(share) }
            }
        }
        return rates
    }

    /// The break's density over the pass, stepped a hop at a time on a beat of `beat` seconds
    /// as the director steps it a frame at a time.
    private func density(beat: Float) -> Means {
        var density = BreakDensity()
        var means = Means()
        var next = 0
        for hop in 0..<hops {
            var drums = DrumReading.none
            if next < hits.count, hits[next].hop == hop {
                drums = hits[next].drums
                next += 1
            }
            density.step(drums, beat: beat, dt: Float(hopSeconds))
            means.add(density.density, at: firstSeconds + Double(hop) * hopSeconds)
        }
        return means
    }
}
