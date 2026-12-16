import Foundation

/// One row a track of figures, each with the band it should stay in (ADR 0273). The director's
/// figures come from a timeline run; the picture's join the same row from a render, as more
/// cases of `Figure` with definitions of their own. A figure that waits on a later part is a
/// gap, named with the part, never a made-up value.
enum Scorecard {
    /// Each figure's name, as the row and the baseline key it.
    enum Figure: String, CaseIterable {
        case looks = "looks a minute"
        case longestWithoutLook = "longest without a look (s)"
        case bursts = "bursts a minute"
        case comets = "comets a minute"
        case hardBeat = "hard-beat share"
        case pumps = "pumps a second"
        case shocks = "mid and high shocks a second"
        case sparkles = "hat sparkles a second"
        case cuts = "cuts a minute"
        case planned = "planned a minute"
        case onShape = "on shape share"
        case showings
        case countedShowings = "showings counted share"
        case weightToForm = "seconds to form by weight"
        case weightFormed = "seconds formed by weight"
        case hueMelody = "hue melody share"
        case hueKey = "hue key share"
        case hueLook = "hue look share"
        case spinFollowsMids = "rule 13 spin~mids r"
        case formations = "formations shown"
        case palettes = "palettes shown"
        case shapeLead = "shape lead"
        case orbsLead = "orbs lead"
        case placeLead = "place lead"
        case cast
        case secondsToForm = "seconds to form"
        case lit = "lit share"
        case white = "white share"
        case lumaWhite = "luma white share"
        case focus = "focus share"
        case focusGini = "focus gini"
        case fog
        case empty = "empty share"
        case emptyAfterStart = "empty after a start share"
        case flashes = "flashes a minute"
        case uncausedFlashes = "uncaused flashes a minute"
        case uncausedRuns = "uncaused flash runs"
        case pumpFlashes = "pump flashes a minute"
        case pumpShare = "pump flash share"
        case timerFlashes = "timer flashes a minute"
        case motion = "motion median"
        case stuck = "stuck share"
        case jumps = "jumps a minute"
        case flicker = "flicker share"
        case frameFlicker = "frame flicker"
        case cellBlinks = "cell blinks a second"
        case followsPeak = "follows r"
        case followsLag = "follows lag (ms)"
        case onsetsMoved = "onsets moved share"
        case movesOnset = "moves on onset share"
        case followsMargin = "follows r over null"
        case onsetsMovedMargin = "onsets moved over null"
        case kickReads = "kicks read share"
        case snareReads = "snares read share"
        case hatReads = "hats read share"
        case kickReadsMargin = "kicks read over null"
        case snareReadsMargin = "snares read over null"
        case colorfulness
        case entropy = "entropy (bits)"
        case edges = "edge share"
        case contrast = "rms contrast"
        case dark = "dark share"
        case mirror = "mirror r"
        case offset = "light offset"
        case sharpness = "lit edge p99"
        case nearest = "nearest track distance"
        case gpuMean = "gpu ms mean"
        case gpuWorst = "gpu ms worst"
    }

    /// Which run gives a figure.
    enum Side: String, Codable {
        case director, picture
    }

    struct Definition: Sendable {
        var figure: Figure
        var side: Side
        /// The part that adds it, for a figure not measured yet.
        var gap: String?
        /// The band for a track of a character; nil for a figure that is reported only.
        var band: @Sendable (CorpusManifest.Character) -> ClosedRange<Double>?
        /// Put before the figure's name for a figure a lighter depth of run also measures, so
        /// its values and baseline stay apart from the full run's.
        var prefix = ""

        var name: String { prefix + figure.rawValue }
    }

    /// A track's figures by name. A gap has no entry.
    typealias Row = [String: Double]

    static func calm(_ calm: ClosedRange<Double>, else other: ClosedRange<Double>)
        -> @Sendable (CorpusManifest.Character) -> ClosedRange<Double>?
    {
        { $0 == .calm ? calm : other }
    }

    static func always(_ band: ClosedRange<Double>?)
        -> @Sendable (CorpusManifest.Character) -> ClosedRange<Double>?
    {
        { _ in band }
    }

    /// The director's figures, in the scorecard's order. The bands are first guesses, to be
    /// read against the noise floor and moved by the rounds.
    static let director: [Definition] = [
        Definition(figure: .looks, side: .director, band: always(0.3...6)),
        Definition(
            figure: .longestWithoutLook, side: .director, band: calm(0...300, else: 0...180)),
        Definition(figure: .bursts, side: .director, band: calm(0...0.1, else: 0...1.5)),
        Definition(figure: .comets, side: .director, band: calm(0...0.5, else: 0...2)),
        // The share of the track the look asks for the hard beat's strobe, which follows the
        // track's hardness; it measures no flicker (ADR 0402), so it has no band.
        Definition(figure: .hardBeat, side: .director, band: always(nil)),
        // What lights single particles or the frame on the beat, without the GPU: the
        // picture's `frameFlicker` and `cellBlinks` measure what they do (ADR 0402).
        Definition(figure: .pumps, side: .director, band: always(nil)),
        Definition(figure: .shocks, side: .director, band: always(nil)),
        Definition(figure: .sparkles, side: .director, band: always(nil)),
        Definition(figure: .cuts, side: .director, band: calm(0...3, else: 0...30)),
        Definition(figure: .planned, side: .director, band: always(nil)),
        Definition(figure: .onShape, side: .director, band: always(0.15...0.9)),
        Definition(figure: .showings, side: .director, band: always(nil)),
        Definition(figure: .countedShowings, side: .director, band: always(0.6...1)),
        // The median showing's seconds to form and formed, by the shape's weight: the timeline
        // runs no particles (the picture's own seconds to form waits on a render's measure).
        Definition(figure: .weightToForm, side: .director, band: always(nil)),
        Definition(figure: .weightFormed, side: .director, band: always(nil)),
        Definition(figure: .hueMelody, side: .director, band: always(nil)),
        Definition(figure: .hueKey, side: .director, band: always(nil)),
        Definition(figure: .hueLook, side: .director, band: always(nil)),
        Definition(figure: .spinFollowsMids, side: .director, band: always(0.5...1)),
        Definition(figure: .formations, side: .director, band: always(nil)),
        Definition(figure: .palettes, side: .director, band: always(nil)),
        Definition(figure: .shapeLead, side: .director, gap: "99u2", band: always(nil)),
        Definition(figure: .orbsLead, side: .director, gap: "99u2", band: always(nil)),
        Definition(figure: .placeLead, side: .director, gap: "99u2", band: always(nil)),
        Definition(figure: .cast, side: .director, gap: "99u2", band: always(nil)),
    ]

    /// The director's figures of `run`.
    static func row(_ run: DirectorTimeline.Run) -> Row {
        let minutes = max(run.seconds / 60, 1e-6)
        let recorder = run.recorder
        func count(_ kind: Cause.Kind) -> Double {
            Double(run.causes.filter { $0.kind == kind }.count)
        }
        let starts = recorder.looks.map(\.seconds) + [run.seconds]
        let longest = zip(starts, starts.dropFirst()).map { $1 - $0 }.max() ?? run.seconds
        let hardBeat = run.causes.filter { $0.kind == .strobe }.reduce(0) {
            $0 + $1.end - $1.start
        }
        let seconds = max(run.seconds, 1e-6)
        let held = recorder.showings.reduce(0) { $0 + $1.held }
        let hue = recorder.hueSeconds.values.reduce(0, +)
        var figures: [Figure: Double] = [
            .looks: Double(max(recorder.looks.count - 1, 0)) / minutes,
            .longestWithoutLook: longest,
            .bursts: count(.burst) / minutes,
            .comets: count(.comet) / minutes,
            .hardBeat: hardBeat / seconds,
            .pumps: count(.pump) / seconds,
            .shocks: count(.shock) / seconds,
            .sparkles: count(.sparkle) / seconds,
            .cuts: count(.camera) / minutes,
            .planned: count(.planned) / minutes,
            .onShape: held / max(run.seconds, 1e-6),
            .showings: Double(recorder.showings.count),
            .formations: Double(recorder.formations.count),
            .palettes: Double(recorder.palettes.count),
        ]
        if !recorder.showings.isEmpty {
            figures[.countedShowings] =
                Double(recorder.showings.filter(\.counted).count) / Double(recorder.showings.count)
        }
        // Only the shape library's shapes have a weight to form by.
        let library = recorder.showings.filter { $0.formation.isLibraryShape }
        let forming = library.compactMap(\.toForm).sorted()
        if !forming.isEmpty {
            figures[.weightToForm] = forming[forming.count / 2]
            let formed = library.map(\.formed).sorted()
            figures[.weightFormed] = formed[formed.count / 2]
        }
        let hueFigures: [TimelineRecorder.HueLead: Figure] = [
            .melody: .hueMelody, .key: .hueKey, .look: .hueLook,
        ]
        for (lead, figure) in hueFigures {
            figures[figure] = (recorder.hueSeconds[lead] ?? 0) / max(hue, 1e-6)
        }
        let shaped = recorder.points.filter { $0.shapeWeight > 0.5 }
        if shaped.count >= minimumPoints {
            figures[.spinFollowsMids] = correlation(
                shaped.map { Double($0.spinRate) }, shaped.map { Double($0.mids) })
        }
        return Dictionary(uniqueKeysWithValues: figures.map { ($0.key.rawValue, $0.value) })
    }

    /// The points a correlation needs, ten seconds of them.
    static let minimumPoints = 100

    /// Pearson's r; 0 for a series that doesn't move.
    static func correlation(_ x: [Double], _ y: [Double]) -> Double {
        let n = Double(x.count)
        let mx = x.reduce(0, +) / n
        let my = y.reduce(0, +) / n
        var sxy = 0.0
        var sxx = 0.0
        var syy = 0.0
        for (a, b) in zip(x, y) {
            sxy += (a - mx) * (b - my)
            sxx += (a - mx) * (a - mx)
            syy += (b - my) * (b - my)
        }
        return sxx > 0 && syy > 0 ? sxy / (sxx * syy).squareRoot() : 0
    }
}
