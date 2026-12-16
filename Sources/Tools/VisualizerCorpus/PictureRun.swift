import Analysis
import Foundation

/// What a full render keeps of each frame for the picture's figures (ADR 0273): the flashes,
/// the motion curve, the lit, white and focus shares, the empty frames, the descriptors and fog
/// of a frame now and then, and the GPU's time. It holds a few numbers a frame, so a track of
/// any length fits.
struct PictureRun {
    let framesPerSecond: Double
    private(set) var flashes: FlashFinder
    private(set) var curve: MotionCurve
    private(set) var empty: EmptyFrames
    private(set) var descriptors: [PictureDescriptors] = []
    private(set) var fog: [Double] = []
    private(set) var gpuMilliseconds: [Double] = []
    private var lit = 0.0
    private var white = 0.0
    private var lumaWhite = 0.0
    private var focus = 0.0
    /// The focus figure's Gini index summed over the frames that have one, and their count.
    private var focusGini = 0.0
    private var focusFrames = 0
    private var frames = 0

    /// A run of a track mapped by `map`, whose sections' starts the empty frames count after.
    init(framesPerSecond: Double, map: SongMap? = nil) {
        self.framesPerSecond = framesPerSecond
        flashes = FlashFinder(framesPerSecond: framesPerSecond)
        curve = MotionCurve(framesPerSecond: framesPerSecond)
        empty = EmptyFrames(map: map)
    }

    mutating func add(_ grid: LightGrid, seconds: Double) {
        flashes.add(grid, seconds: seconds)
        curve.add(grid)
        empty.add(lit: grid.lit, seconds: seconds)
        lit += Double(grid.lit)
        white += Double(grid.white)
        lumaWhite += Double(grid.lumaWhite)
        focus += Double(grid.focus)
        if let figure = grid.focusFigure {
            focusGini += Double(figure.gini)
            focusFrames += 1
        }
        frames += 1
    }

    /// A reduced frame, RGBA `pixels` `width` by `height`: its descriptors and its fog.
    mutating func add(pixels: [Float], width: Int, height: Int) {
        descriptors.append(PictureDescriptors(pixels: pixels, width: width, height: height))
        fog.append(Fog.of(pixels: pixels, width: width, height: height))
    }
    mutating func add(gpuMilliseconds ms: Double) { gpuMilliseconds.append(ms) }

    /// What a finished run gives besides its row: the flicker test and the picture following the
    /// music, with its null.
    struct Result {
        var row: Scorecard.Row
        var flicker: FlickerTest.Result
        var follows: PictureFollowsMusic
        var null: PictureFollowsMusic?
        var jumps: [Double]
        var descriptors: PictureDescriptors?
        /// The per-hit figure of each kind the run was given hits of.
        var hits: [(HitResponse.Kind, HitResponse.Figure)] = []
    }

    /// The run's figures against its own director's `causes`, the onsets of the features it
    /// rendered, and another track's as the null; with the drums' `hits`, their per-hit figure.
    func finish(
        causes: [Cause], onsets: (curve: [Float], starts: [Int]),
        null: (curve: [Float], starts: [Int])?, hits: [HitResponse.Kind: [Double]] = [:]
    ) -> Result {
        let minutes = max(curve.seconds / 60, 1e-6)
        let flicker = FlickerTest.run(flashes.flashes(), causes: causes)
        let follows = PictureFollowsMusic.measure(
            motion: curve.motion, curve: onsets.curve, starts: onsets.starts,
            framesPerSecond: framesPerSecond)
        let nullFollows = null.map {
            PictureFollowsMusic.measure(
                motion: curve.motion, curve: $0.curve, starts: $0.starts,
                framesPerSecond: framesPerSecond)
        }
        let jumps = curve.jumps(causes: causes)
        let n = Double(max(frames, 1))
        var figures: [Scorecard.Figure: Double] = [
            .lit: lit / n, .white: white / n, .lumaWhite: lumaWhite / n, .focus: focus / n,
            .focusGini: focusGini / Double(max(focusFrames, 1)),
            .flashes: Double(flicker.matches.count) / minutes,
            .uncausedFlashes: Double(flicker.uncaused.count) / minutes,
            .uncausedRuns: Double(flicker.failures.count),
            .motion: Double(MotionCurve.median(curve.motion)), .stuck: curve.stuckShare,
            .jumps: Double(jumps.count) / minutes, .flicker: curve.flickerShare,
            .frameFlicker: LightFlicker.wholeFrame(curve.light, framesPerSecond: framesPerSecond),
            .followsPeak: follows.peak, .followsLag: follows.lag * 1000,
            .onsetsMoved: follows.onsetsMoved, .movesOnset: follows.movesOnset,
        ]
        if let nullFollows {
            figures[.followsMargin] = follows.peak - nullFollows.peak
            figures[.onsetsMovedMargin] = follows.onsetsMoved - nullFollows.onsetsMoved
        }
        let pumped = flicker.pumped
        figures[.pumpFlashes] = Double(pumped.count) / minutes
        figures[.timerFlashes] = Double(flicker.timers.count) / minutes
        if !pumped.isEmpty {
            figures[.pumpShare] = pumped.reduce(0) { $0 + $1.share } / Double(pumped.count)
        }
        let hitFigures = HitResponse.Kind.allCases.compactMap { kind in
            hits[kind].map {
                (
                    kind,
                    HitResponse.figure($0, motion: curve.motion, framesPerSecond: framesPerSecond)
                )
            }
        }
        for (kind, figure) in hitFigures where figure.hits > 0 {
            let (reads, margin): (Scorecard.Figure, Scorecard.Figure?) =
                switch kind {
                case .kick: (.kickReads, .kickReadsMargin)
                case .snare: (.snareReads, .snareReadsMargin)
                case .hat: (.hatReads, nil)
                }
            figures[reads] = figure.reads
            if let margin { figures[margin] = figure.reads - figure.nullReads }
        }
        if !fog.isEmpty { figures[.fog] = fog.reduce(0, +) / Double(fog.count) }
        figures.merge(empty.figures) { $1 }
        if !gpuMilliseconds.isEmpty {
            figures[.gpuMean] = gpuMilliseconds.reduce(0, +) / Double(gpuMilliseconds.count)
            figures[.gpuWorst] = gpuMilliseconds.max()
        }
        var row = Dictionary(uniqueKeysWithValues: figures.map { ($0.key.rawValue, $0.value) })
        let mean = PictureDescriptors.mean(descriptors)
        if let mean { row.merge(Scorecard.row(mean)) { $1 } }
        return Result(
            row: row, flicker: flicker, follows: follows, null: nullFollows, jumps: jumps,
            descriptors: mean, hits: hitFigures)
    }

    /// m(t) and the mean light, a line a frame, for the strips' charts and a reader.
    func motionText() -> String {
        (["seconds\tmotion\tlight"]
            + zip(curve.motion, curve.light).enumerated().map {
                String(format: "%.4f\t%.6f\t%.5f", Double($0 + 1) / framesPerSecond, $1.0, $1.1)
            }).joined(separator: "\n") + "\n"
    }
}
