import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import VisualizerCorpus

/// The picture's figures from light grids and frames: the motion curve, the picture following
/// the music, the descriptors, the sheets and strips (ADR 0273).
struct PictureFiguresTests {
    static let fps = 60.0

    static func curve(_ frames: Int, _ at: (Int) -> Float) -> MotionCurve {
        var curve = MotionCurve(framesPerSecond: fps)
        for frame in 0..<frames {
            curve.add(
                LightGrid(
                    luminance: [Float](repeating: at(frame), count: LightGrid.cells), lit: 0,
                    white: 0))
        }
        return curve
    }

    /// A full run reports the luma white share beside the white share, each the mean of its
    /// frames': a saturated hue counts in the first only (quality round 1).
    @Test func aRunReportsTheLumaWhiteBesideTheWhite() {
        var run = PictureRun(framesPerSecond: Self.fps)
        for frame in 0..<120 {
            run.add(
                LightGrid(
                    luminance: [Float](repeating: 0.1, count: LightGrid.cells), lit: 0.5,
                    white: 0.08, lumaWhite: frame < 60 ? 0.02 : 0),
                seconds: Double(frame) / Self.fps)
        }
        let row = run.finish(causes: [], onsets: ([], []), null: nil).row
        #expect(abs((row[Scorecard.Figure.white.rawValue] ?? -1) - 0.08) < 1e-6)
        let luma = row[Scorecard.Figure.lumaWhite.rawValue] ?? -1
        #expect(abs(luma - 0.01) < 1e-6)
    }

    @Test func aStillPictureIsStuckAndAMovingOneIsNot() {
        #expect(Self.curve(600) { _ in 0.1 }.stuckShare > 0.99)
        #expect(Self.curve(600) { Float($0 % 2) * 0.01 + 0.1 }.stuckShare == 0)
        // Two seconds still is under the stretch that counts.
        #expect(Self.curve(600) { $0 < 120 ? 0.1 : Float($0 % 2) * 0.01 }.stuckShare == 0)
    }

    @Test func aJumpWithNoCauseIsFound() {
        let curve = Self.curve(600) { frame in
            (frame % 2 == 0 ? 0.1 : 0.101) + (frame >= 300 ? 0.2 : 0)
        }
        #expect(curve.jumps(causes: []).count == 1)
        let cut = Cause(start: 5.0, end: 5.0, kind: .camera, detail: "cut")
        #expect(curve.jumps(causes: [cut]).isEmpty)
    }

    @Test func flickerIsTheLightsPowerFrom3To30Hertz() {
        let flicker = Self.curve(1200) {
            0.2 + 0.05 * Float(sin(2 * .pi * 10 * Double($0) / Self.fps))
        }
        #expect(flicker.flickerShare > 0.9)
        let swell = Self.curve(1200) {
            0.2 + 0.05 * Float(sin(2 * .pi * 0.5 * Double($0) / Self.fps))
        }
        #expect(swell.flickerShare < 0.1)
    }

    /// Onsets twice a second, and a motion curve that peaks `delay` frames after each.
    static func pulses(delay: Int, frames: Int = 1200) -> (
        motion: [Float], curve: [Float], starts: [Int]
    ) {
        var features = [LiveFeatures](
            repeating: LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true),
            count: frames)
        var motion = [Float](repeating: 0.001, count: frames)
        for frame in stride(from: 30, to: frames - 10, by: 30) {
            features[frame].onsets = SIMD3(1, 0, 0)
            features[frame + 1].onsets = SIMD3(0.5, 0, 0)
            motion[frame + delay] = 0.02
        }
        let onsets = PictureFollowsMusic.onsets(features)
        return (motion, onsets.curve, onsets.starts)
    }

    @Test func aPictureThatMovesOnTheOnsetsFollowsAndBeatsTheNull() {
        let p = Self.pulses(delay: 2)
        let follows = PictureFollowsMusic.measure(
            motion: p.motion, curve: p.curve, starts: p.starts, framesPerSecond: Self.fps)
        #expect(follows.peak > 0.8)
        #expect(abs(follows.lag - 2 / Self.fps) < 1e-9)
        #expect(follows.onsetsMoved > 0.95)
        #expect(follows.movesOnset > 0.95)
        // Another track's onsets, at another rate, as the null.
        var other = [LiveFeatures](
            repeating: LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true),
            count: 1200)
        for frame in stride(from: 7, to: 1190, by: 47) { other[frame].onsets = SIMD3(0, 1, 0) }
        let nullOnsets = PictureFollowsMusic.onsets(other)
        let null = PictureFollowsMusic.measure(
            motion: p.motion, curve: nullOnsets.curve, starts: nullOnsets.starts,
            framesPerSecond: Self.fps)
        #expect(follows.peak - null.peak > 0.5)
    }

    /// A curve of 0.01 with one peak of 0.05 at `seconds`.
    static func peaked(at seconds: Double, frames: Int = 240) -> [Float] {
        var motion = [Float](repeating: 0.01, count: frames)
        motion[Int((seconds * fps).rounded()) - 1] = 0.05
        return motion
    }

    /// A hit reads if m peaks 50 ms after it, not 110 ms after it (in the search, past the
    /// budget) or 200 ms after it, and not on a flat curve. Fails with the `onTime` check taken
    /// out of `HitResponse.answer`'s `reads`.
    @Test func aHitReadsWhenThePictureAnswersItInTime() throws {
        let hit = 2.0
        let read = try #require(
            HitResponse.answer(
                at: hit, motion: Self.peaked(at: hit + 3 / Self.fps), framesPerSecond: Self.fps))
        #expect(read.reads)
        #expect(abs(read.response - 5) < 1e-4)
        #expect(abs(read.lag - 3 / Self.fps) < 1e-9)
        for late in [0.11, 0.2] {
            let answer = try #require(
                HitResponse.answer(
                    at: hit, motion: Self.peaked(at: hit + late), framesPerSecond: Self.fps))
            #expect(!answer.reads)
        }
        let flat = [Float](repeating: 0.01, count: 240)
        #expect(
            HitResponse.answer(at: hit, motion: flat, framesPerSecond: Self.fps)?.reads == false)
        #expect(HitResponse.answer(at: 0.2, motion: flat, framesPerSecond: Self.fps) == nil)
    }

    /// Hits that m answers every time read in full; as many random times read far less. Fails
    /// with the null drawn at the hits' own times.
    @Test func theNullOfRandomTimesReadsLessThanTheHits() {
        let p = Self.pulses(delay: 3)
        let hits = stride(from: 30, to: 1190, by: 30).map { Double($0 + 1) / Self.fps }
        let figure = HitResponse.figure(hits, motion: p.motion, framesPerSecond: Self.fps)
        #expect(figure.reads == 1)
        #expect(figure.nullReads < 0.4)
        #expect(abs((figure.medianLag ?? 0) - 3 / Self.fps) < 1e-9)
    }

    /// A hit reads as its own (ADR 0328) when its peak, even 200 ms late, stands over the same
    /// frames of the run with its answer off; a peak both runs have, as a snare's sweep after
    /// a hat would be, does not, though it reads on the old measure's wide window. Fails with
    /// the peak measured against the quiet's median in place of `without`.
    @Test func aHitReadsAsItsOwnOnlyOverTheRunWithoutItsAnswer() throws {
        let hit = 2.0
        let late = Self.peaked(at: hit + 0.2)
        let flat = [Float](repeating: 0.01, count: 240)
        let own = try #require(
            HitResponse.ownAnswer(
                at: hit, motion: late, without: flat, framesPerSecond: Self.fps))
        #expect(own.reads && abs(own.response - 5) < 1e-4)
        let shared = try #require(
            HitResponse.ownAnswer(
                at: hit, motion: late, without: late, framesPerSecond: Self.fps))
        #expect(!shared.reads)
        let wide = try #require(
            HitResponse.answer(
                at: hit, motion: late, framesPerSecond: Self.fps, onTime: -0.03...0.25))
        #expect(wide.reads)
        #expect(
            HitResponse.ownAnswer(at: 0.01, motion: late, without: flat, framesPerSecond: Self.fps)
                == nil)
    }

    /// The trackers' hits are the readings at `DrumReading.heard` or more, at their sound: the
    /// snare's lateness taken off. Fails with the snare's `snareLateSeconds` left on.
    @Test func theTrackersHitsAreTheHeardOnesAtTheirSound() {
        func hop(_ seconds: Double, _ drums: DrumReading) -> TrackerHop {
            TrackerHop(seconds: seconds, melody: .none, sweep: .none, drums: drums)
        }
        var kick = DrumReading.none
        kick.kickConfidence = 0.3
        var faint = DrumReading.none
        faint.kickConfidence = 0.2
        var snare = DrumReading.none
        snare.snareConfidence = 0.4
        snare.snareLateSeconds = 0.025
        let hits = HitResponse.hits(
            [hop(1, kick), hop(1.5, faint), hop(2, snare)], lagSeconds: 0.005)
        #expect(hits[.kick] == [0.995])
        #expect(abs((hits[.snare]?.first ?? 0) - 1.97) < 1e-6)
        #expect(hits[.hat] == nil)
    }

    /// RGBA floats, `width` by `height`, from `color(x, y)`.
    static func pixels(_ width: Int, _ height: Int, _ color: (Int, Int) -> SIMD3<Float>) -> [Float]
    {
        var pixels = [Float](repeating: 1, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = color(x, y)
                pixels.replaceSubrange(
                    (4 * (y * width + x))..<(4 * (y * width + x) + 3), with: [c.x, c.y, c.z])
            }
        }
        return pixels
    }

    @Test func theDescriptorsTellAFlatGrayFromALitColoredSpot() {
        let gray = PictureDescriptors(
            pixels: Self.pixels(96, 54) { _, _ in SIMD3(repeating: 0.2) }, width: 96, height: 54)
        #expect(gray.colorfulness < 1)
        #expect(gray.entropy == 0)
        #expect(gray.edges == 0)
        #expect(gray.contrast < 1e-6)
        #expect(gray.dark == 0)
        #expect(gray.offset == 0)
        let spot = PictureDescriptors(
            pixels: Self.pixels(96, 54) { x, y in
                x > 60 && x < 80 && y > 10 && y < 30 ? SIMD3(0.9, 0.1, 0.05) : .zero
            }, width: 96, height: 54)
        #expect(spot.colorfulness > 20)
        #expect(spot.edges > 0)
        #expect(spot.dark > 0.8)
        #expect(spot.mirror < 0.5)
        #expect(spot.offset > 0.3)
    }

    /// A short thin bright line on black reads sharp and a soft Gaussian blob reads soft, each
    /// on its side of the owner's snapshots' split at about 0.1 and inside the band (ADR 0400).
    /// Fails with the lit filter taken out of the sharpness: the line's edges are under a
    /// hundredth of the frame, so the 99th percentile over every pixel is 0.
    @Test func aThinBrightLineReadsSharpAndASoftBlobDoesNot() {
        let (width, height) = (160, 90)
        let line = PictureDescriptors(
            pixels: Self.pixels(width, height) { x, y in
                x >= 70 && x < 90 && (y == 44 || y == 45) ? SIMD3(repeating: 0.3) : .zero
            }, width: width, height: height)
        let blob = PictureDescriptors(
            pixels: Self.pixels(width, height) { x, y in
                let (dx, dy) = (Float(x - 80), Float(y - 45))
                return SIMD3(repeating: 0.6 * exp(-(dx * dx + dy * dy) / (2 * 18 * 18)))
            }, width: width, height: height)
        #expect(line.sharpness > 0.3)
        #expect(blob.sharpness < 0.05)
        #expect(Scorecard.sharpnessBand.contains(line.sharpness))
        #expect(blob.sharpness > 0)
    }

    /// Haze from edge to edge is fog, dim or bright; a form on black, a lattice of points on
    /// black and a black frame are not, and grain with black between its strokes is less.
    @Test func fogIsEvenLightWithNoBlack() {
        func fog(_ at: (Int, Int) -> SIMD3<Float>) -> Double {
            Fog.of(pixels: Self.pixels(160, 90, at), width: 160, height: 90)
        }
        let haze = fog { x, y in SIMD3(repeating: 0.15 + 0.05 * Float((x * 7 + y * 13) % 3)) }
        #expect(haze > 0.8)
        #expect(fog { _, _ in SIMD3(0.012, 0.004, 0.002) } > 0.8)  // dim brown felt
        #expect(fog { _, _ in .zero } == 0)
        let disc = fog { x, y in
            let (dx, dy) = (Float(x - 80), Float(y - 45))
            return dx * dx + dy * dy < 900 ? SIMD3(repeating: 0.5) : .zero
        }
        #expect(Scorecard.fogBand.contains(disc))
        let lattice = fog { x, y in x % 10 == 0 && y % 10 == 0 ? SIMD3(repeating: 0.8) : .zero }
        #expect(Scorecard.fogBand.contains(lattice))
        let grain = fog { x, y in (x + y) % 2 == 0 ? SIMD3(repeating: 0.2) : .zero }
        #expect(grain > Scorecard.fogBand.upperBound && grain < haze)
    }

    /// A frame under the lit floor is empty; those within 2 s after a section starts are
    /// counted apart, and the track's own start isn't a section's.
    @Test func emptyFramesAreCountedAndApartAfterASectionStarts() {
        let seconds = 40.0
        let map = SongMap(
            durationSeconds: seconds,
            frames: Array(
                repeating: SongMap.Frame(intensity: 0.9, level: 0.9, low: 0.8, onsetRate: 10),
                count: SongMap.frameCount(durationSeconds: seconds)),
            beats: nil,
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: 20, kind: .intro, intensity: 0.3, rise: 0.5,
                    dropRank: nil, arrivalRank: nil),
                SongSection(
                    startSeconds: 20, endSeconds: seconds, kind: .drop, intensity: 0.9, rise: 0.5,
                    dropRank: 1, arrivalRank: nil),
            ],
            character: SongCharacter(calm: 0, hardness: 1, drops: 1, pace: 0.7))
        var empty = EmptyFrames(map: map)
        // A second black at the track's start, one just after the drop, one later.
        for frame in 0..<Int(seconds * Self.fps) {
            let at = Double(frame) / Self.fps
            let black = at < 1 || (at >= 20.5 && at < 21) || (at >= 30 && at < 31)
            empty.add(lit: black ? EmptyFrames.floor / 2 : 0.3, seconds: at)
        }
        #expect(abs(empty.figures[.empty]! - 2.5 / seconds) < 1e-9)
        #expect(abs(empty.figures[.emptyAfterStart]! - 0.25) < 1e-9)
        #expect(EmptyFrames(map: nil).figures.isEmpty)
    }

    @Test func theNearestDistanceFindsTheTwoTracksThatLookAlike() {
        let a = PictureDescriptors(values: [10, 5, 0.1, 0.2, 0.5, 0.6, 0.1, 0.1])
        let b = PictureDescriptors(values: [10.5, 5, 0.1, 0.2, 0.5, 0.6, 0.1, 0.1])
        let c = PictureDescriptors(values: [40, 2, 0.3, 0.05, 0.9, 0.1, 0.3, 0.3])
        let nearest = Scorecard.nearest(["a": a, "b": b, "c": c])
        #expect(nearest.least?.0 == "a")
        #expect(nearest.least?.1 == "b")
        #expect((nearest.rows["c"]?["nearest track distance"] ?? 0) > nearest.least!.2)
    }

    @Test func aStripsFramesAreConsecutiveAndAnEighthApart() {
        let consecutive = StripPlan.consecutive(from: 10, framesPerSecond: Self.fps)
        #expect(consecutive == Array(600..<608))
        let spaced = StripPlan.spaced(from: 10, framesPerSecond: Self.fps)
        #expect(spaced == (0..<8).map { Int(((10 + Double($0) / 8) * Self.fps).rounded()) })
        #expect(spaced.first == consecutive.first)
        let drawn = StripPlan.drawn(from: 10, framesPerSecond: Self.fps)
        #expect(drawn.contains(spaced.last!) && drawn.lowerBound == 480)
    }

    @Test func theSheetHasAStillForEachMoment() throws {
        let image = try StillImage.image(
            Self.pixels(64, 36) { x, _ in SIMD3(repeating: Float(x) / 64) }, width: 64, height: 36)
        let moments = (0..<33).map {
            FlaggedMoment(
                seconds: Double($0), kind: .look, label: "look \($0)", look: "rings/tracer",
                section: "main", leads: "hue:look")
        }
        let pages = try ContactSheet.pages(
            moments.map { ContactSheet.Still(moment: $0, seconds: $0.seconds, image: image) },
            title: "test")
        #expect(pages.count == 2)
        // A full page holds `perPage` stills in rows of `columns`.
        let rows = ContactSheet.perPage / ContactSheet.columns
        #expect(
            pages[0].height
                == ContactSheet.titleHeight + rows
                * (ContactSheet.thumbHeight + ContactSheet.labelHeight))
        #expect(
            pages[1].height
                == ContactSheet.titleHeight + (ContactSheet.thumbHeight + ContactSheet.labelHeight))
    }

    @Test func aPlantedPictureFigureOutsideItsBandIsFlagged() {
        let findings = ScorecardReport.findings(
            ["t": ["uncaused flash runs": 2, "lit share": 0.3]], characters: ["t": .hard],
            definitions: Scorecard.picture.filter { $0.prefix.isEmpty }, baseline: nil)
        #expect(findings.map(\.figure) == ["uncaused flash runs"])
    }

    @Test func aDepthsBaselineKeepsTheOtherFigures() {
        var stored = ScorecardBaseline(
            recorded: "", commit: "",
            tracks: ["t": .init(figures: ["looks a minute": 2], rerun: [:], seeds: [:])])
        stored.record(
            "t", figures: ["lit share": 0.3], rerun: ["lit share": 0], seeds: ["lit share": 0.01],
            replacing: ["lit share"])
        #expect(stored.tracks["t"]?.figures == ["looks a minute": 2, "lit share": 0.3])
    }
}
