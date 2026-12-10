import Foundation
import Testing

@testable import Choreography
@testable import VisualizerCorpus

/// The timeline's showings, moments and files (ADR 0273), from frames made by hand.
struct DirectorTimelineTests {
    static let framesPerSecond = 10.0

    /// Thirty seconds: sheets from the start, a burst at 5 s, ribbons at 12 s, rings at 15 s,
    /// the intensity rising throughout.
    static func recorded() -> (TimelineRecorder, CauseRecorder) {
        var recorder = TimelineRecorder(framesPerSecond: framesPerSecond)
        var causes = CauseRecorder(framesPerSecond: framesPerSecond)
        var progress: Float = 0
        var formation = Formation.sheets
        for frame in 1...300 {
            let seconds = Double(frame) / framesPerSecond
            var direction = Direction(base: TuningValues())
            if frame == 50 {
                direction.burst = 1
                direction.event = .burst(.drop)
            }
            if frame == 120 || frame == 150 {
                formation = frame == 120 ? .ribbons : .rings
                progress = 0
            }
            progress = min(progress + 0.1, 1)
            let trace = DirectorTrace(
                formation: formation, palette: .hues, lookProgress: progress,
                intensity: Float(frame) / 300, fast: 0, traits: .neutral, isBreakdown: false,
                bpm: 0, isLocked: false, mids: 0, spinRate: 0, keyPull: 0)
            let started = recorder.record(seconds: seconds, direction: direction, trace: trace)
            causes.record(
                seconds: seconds, features: .untapped, direction: direction, trace: trace,
                lookStarted: started)
        }
        recorder.finish(at: 30)
        causes.finish(at: 30)
        return (recorder, causes)
    }

    @Test func eachShowingHoldsUntilABurstOrTheNextLook() {
        let showings = Self.recorded().0.showings
        #expect(showings.map(\.formation) == [.sheets, .rings])
        #expect(abs(showings[0].held - 4.8) < 0.01)
        #expect(showings[0].end == 12)
        #expect(abs(showings[1].held - 15) < 0.01)
        #expect(showings.filter { !$0.counted }.isEmpty)
    }

    /// A showing is formed once its shape's weight reaches the formed weight, or when the
    /// GPU says its particles sit on it, and holds formed the rest of the time it is held.
    @Test func aShowingFormsOnceItsShapeIsUp() {
        func showing(gpu: Bool) -> TimelineRecorder.Showing? {
            var recorder = TimelineRecorder(framesPerSecond: Self.framesPerSecond)
            for frame in 1...100 {
                let seconds = Double(frame) / Self.framesPerSecond
                var direction = Direction(base: TuningValues())
                // The torus rises over 2 s.
                let weight = min(Float(seconds) / 2, 1)
                direction.look.shape.shapes = ShapeMix(
                    strongestOf: [ShapeMix.Entry(kind: .torus, variant: 0, weight: weight)])
                let trace = DirectorTrace(
                    formation: .torus, palette: .hues, lookProgress: weight, intensity: 0.5,
                    fast: 0, traits: .neutral, isBreakdown: false, bpm: 0, isLocked: false,
                    mids: 0, spinRate: 0, keyPull: 0)
                _ = recorder.record(
                    seconds: seconds, direction: direction, trace: trace,
                    formed: gpu ? seconds >= 3 : nil)
            }
            recorder.finish(at: 10)
            return recorder.showings.first
        }
        let byWeight = showing(gpu: false)
        #expect(abs((byWeight?.toForm ?? 0) - 1.7) < 0.01, "\(String(describing: byWeight))")
        #expect(abs((byWeight?.formed ?? 0) - 8.2) < 0.01)
        let measured = showing(gpu: true)
        #expect(abs((measured?.toForm ?? 0) - 2.9) < 0.01, "\(String(describing: measured))")
    }

    @Test func theMomentsHaveEachLookShapeAndBurst() throws {
        let (recorder, _) = Self.recorded()
        let window = CorpusManifest.Window(startSeconds: 20, seconds: 8, why: "the rings")
        let moments = DirectorTimeline.moments(recorder, map: nil, windows: [window])
        func times(_ kind: FlaggedMoment.Kind) -> [Double] {
            moments.filter { $0.kind == kind }.map(\.seconds)
        }
        #expect(times(.look) == [0.1, 12, 15])
        #expect(times(.shape) == [0.1, 15])
        #expect(times(.burst) == [5])
        #expect(times(.window) == [20])
        #expect(times(.quiet) == [14])
        #expect(times(.loud).map { abs($0 - 26.1) < 0.01 } == [true])
        #expect(moments.allSatisfy { $0.leads.hasPrefix("hue:look") })
        #expect(try FlaggedMoments.parse(FlaggedMoments.text(moments)) == moments)
    }

    @Test func theCausesNameTheBurstAndEachLook() throws {
        let causes = Self.recorded().1.causes
        #expect(causes.filter { $0.kind == .burst }.map(\.start) == [5])
        let looks = causes.filter { $0.kind == .look }
        #expect(looks.map(\.detail) == ["sheets/hues", "ribbons/hues", "rings/hues"])
        #expect(looks.allSatisfy { $0.end > $0.start })
        let parsed = try CauseLog.parse(CauseLog.text(causes))
        #expect(CauseLog.text(parsed) == CauseLog.text(causes))
    }
}
