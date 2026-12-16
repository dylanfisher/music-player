import Choreography
import Foundation

/// The picture's side of the scorecard (ADR 0273), from a render: the full run's figures, and
/// the few the sheets run also reads from its stills, under `sheetsPrefix`. The bands are first
/// guesses against collapse, to be read against the noise floor and moved by the rounds.
extension Scorecard {
    static let sheetsPrefix = "sheets "
    /// The fog figure's band: the round-0 critics' good stills all fall in it (the highest,
    /// 0.18, a receding point grid), and 129 of their 133 fog stills above it.
    static let fogBand = 0.0...0.2
    /// The focus figure's band, on its Gini index: the one the director holds the live figure
    /// in (`FocusFigure.band`, ADR 0271).
    static let focusBand =
        Double(FocusFigure.band.lowerBound)...Double(FocusFigure.band.upperBound)

    /// The sharpness figure's band, against collapse only: the owner's 38 snapshots read 0.035
    /// to 0.32, and a frame blurred to haze or left black reads under it (ADR 0400).
    static let sharpnessBand = 0.02...0.6

    /// The picture's figures, the full run's then the sheets'.
    static let picture =
        fullRun + descriptors() + stills(prefix: sheetsPrefix)
        + descriptors(prefix: sheetsPrefix)

    static let fullRun: [Definition] = [
        Definition(figure: .lit, side: .picture, band: always(0.02...0.8)),
        Definition(figure: .white, side: .picture, band: calm(0...0.01, else: 0...0.05)),
        Definition(figure: .lumaWhite, side: .picture, band: calm(0...0.01, else: 0...0.05)),
        Definition(figure: .focus, side: .picture, band: always(0.2...0.95)),
        Definition(figure: .focusGini, side: .picture, band: always(focusBand)),
        Definition(figure: .fog, side: .picture, band: always(fogBand)),
        Definition(figure: .empty, side: .picture, band: always(0...0.01)),
        Definition(figure: .emptyAfterStart, side: .picture, band: always(0...0)),
        Definition(figure: .flashes, side: .picture, band: always(nil)),
        Definition(figure: .uncausedFlashes, side: .picture, band: always(0...1)),
        Definition(figure: .uncausedRuns, side: .picture, band: always(0...0)),
        Definition(figure: .pumpFlashes, side: .picture, band: always(nil)),
        // A main part's beat may move up to a quarter of the frame (round 1).
        Definition(figure: .pumpShare, side: .picture, band: always(0...0.25)),
        Definition(figure: .timerFlashes, side: .picture, band: always(0...0)),
        Definition(figure: .motion, side: .picture, band: always(nil)),
        Definition(figure: .stuck, side: .picture, band: calm(0...0.2, else: 0...0.05)),
        Definition(figure: .jumps, side: .picture, band: always(0...1)),
        Definition(figure: .flicker, side: .picture, band: calm(0...0.2, else: 0...0.5)),
        // Reported only until the owner's strobe moments give it a band (ADR 0402).
        Definition(figure: .frameFlicker, side: .picture, band: always(nil)),
        Definition(figure: .followsPeak, side: .picture, band: always(nil)),
        Definition(figure: .followsLag, side: .picture, band: always(-20...100)),
        Definition(figure: .onsetsMoved, side: .picture, band: always(nil)),
        Definition(figure: .movesOnset, side: .picture, band: always(nil)),
        Definition(figure: .followsMargin, side: .picture, band: always(0...1)),
        Definition(figure: .onsetsMovedMargin, side: .picture, band: always(nil)),
        // Plan item 10's per-hit figure, reported only until its bands are set on evidence.
        Definition(figure: .kickReads, side: .picture, band: always(nil)),
        Definition(figure: .snareReads, side: .picture, band: always(nil)),
        Definition(figure: .hatReads, side: .picture, band: always(nil)),
        Definition(figure: .kickReadsMargin, side: .picture, band: always(nil)),
        Definition(figure: .snareReadsMargin, side: .picture, band: always(nil)),
        Definition(figure: .gpuMean, side: .picture, band: always(0...8.33)),
        Definition(figure: .gpuWorst, side: .picture, band: always(nil)),
        Definition(figure: .secondsToForm, side: .picture, gap: "99u", band: always(nil)),
    ]

    /// The descriptors, banded only against collapse.
    static func descriptors(prefix: String = "") -> [Definition] {
        [
            Definition(
                figure: .colorfulness, side: .picture, band: always(3...200), prefix: prefix),
            Definition(figure: .entropy, side: .picture, band: always(1...8), prefix: prefix),
            Definition(figure: .edges, side: .picture, band: always(0.002...0.6), prefix: prefix),
            Definition(figure: .contrast, side: .picture, band: always(0.02...0.5), prefix: prefix),
            Definition(figure: .dark, side: .picture, band: always(0.05...0.995), prefix: prefix),
            Definition(figure: .mirror, side: .picture, band: always(-1...0.95), prefix: prefix),
            Definition(figure: .offset, side: .picture, band: always(0...0.4), prefix: prefix),
            Definition(
                figure: .sharpness, side: .picture, band: always(sharpnessBand), prefix: prefix),
            Definition(figure: .nearest, side: .picture, band: always(nil), prefix: prefix),
        ]
    }

    /// The figures a sheets run also reads from its stills, under `prefix`.
    static func stills(prefix: String) -> [Definition] {
        [
            Definition(figure: .lit, side: .picture, band: always(0.02...0.8), prefix: prefix),
            Definition(
                figure: .white, side: .picture, band: calm(0...0.01, else: 0...0.05), prefix: prefix
            ),
            Definition(
                figure: .lumaWhite, side: .picture, band: calm(0...0.01, else: 0...0.05),
                prefix: prefix),
            Definition(figure: .focus, side: .picture, band: always(0.2...0.95), prefix: prefix),
            Definition(
                figure: .focusGini, side: .picture, band: always(focusBand), prefix: prefix),
            Definition(figure: .fog, side: .picture, band: always(fogBand), prefix: prefix),
            Definition(figure: .empty, side: .picture, band: always(0...0.01), prefix: prefix),
            Definition(
                figure: .emptyAfterStart, side: .picture, band: always(0...0), prefix: prefix),
            // Over the frames drawn for each still, the mean of the stills' (ADR 0402).
            Definition(figure: .frameFlicker, side: .picture, band: always(nil), prefix: prefix),
            Definition(figure: .cellBlinks, side: .picture, band: always(nil), prefix: prefix),
        ]
    }

    /// Every figure, the director's then the picture's.
    static var all: [Definition] { director + picture }

    /// The descriptors' figures of `descriptors`, under `prefix`.
    static func row(_ descriptors: PictureDescriptors, prefix: String = "") -> Row {
        let figures: [Figure] = [
            .colorfulness, .entropy, .edges, .contrast, .dark, .mirror, .offset, .sharpness,
        ]
        return Dictionary(
            uniqueKeysWithValues: zip(figures, descriptors.values).map {
                (prefix + $0.rawValue, $1)
            })
    }

    /// Each track's distance to the nearest other, under `prefix`, and the least pair.
    static func nearest(_ tracks: [String: PictureDescriptors], prefix: String = "")
        -> (rows: [String: Row], least: (String, String, Double)?)
    {
        guard let pairs = PictureDescriptors.distances(tracks) else { return ([:], nil) }
        var rows: [String: Row] = [:]
        for (a, b, distance) in pairs {
            for id in [a, b] {
                let name = prefix + Figure.nearest.rawValue
                rows[id, default: [:]][name] = min(rows[id]?[name] ?? .infinity, distance)
            }
        }
        return (rows, pairs.min { $0.2 < $1.2 })
    }
}
