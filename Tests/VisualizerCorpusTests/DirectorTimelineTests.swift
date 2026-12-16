import Foundation
import Testing

@testable import Analysis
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
        #expect(moments.allSatisfy { $0.leads == "hue:- shape:- orbs:- place:-" })
        #expect(try FlaggedMoments.parse(FlaggedMoments.text(moments)) == moments)
    }

    /// Each tick of the locked beat clock is a pump while the pump moves the light enough; not
    /// when the clock isn't locked and no low onset rises, nor when the kick's share is too
    /// small to pump.
    @Test func theBeatClocksTicksArePumpsWhileThePumpDrivesTheLight() {
        func pumps(locked: Bool, kick: Float) -> [Cause] {
            var causes = CauseRecorder(framesPerSecond: Self.framesPerSecond)
            for frame in 1...40 {
                var direction = Direction(base: TuningValues())
                direction.kick = kick
                direction.lowOnset = locked ? 0.5 : nil
                // Two beats a second, so a tick every fifth frame.
                let trace = DirectorTrace(
                    formation: .sphere, palette: .hues, lookProgress: 1, intensity: 0.8,
                    fast: 0, traits: .neutral, isBreakdown: false, bpm: 120, isLocked: locked,
                    mids: 0, spinRate: 0, keyPull: 0, beatPhase: Float(frame % 5) / 5)
                causes.record(
                    seconds: Double(frame) / Self.framesPerSecond, features: .untapped,
                    direction: direction, trace: trace, lookStarted: nil)
            }
            causes.finish(at: 4)
            return causes.causes.filter { $0.kind == .pump }
        }
        let pumped = pumps(locked: true, kick: 1)
        #expect(pumped.map(\.start) == stride(from: 0.5, through: 4, by: 0.5).map { $0 })
        // 0.3 × 1.5 × 1 × 1 = 0.45 unbounded, held to the director's most in a main part.
        #expect(pumped.first?.detail == "0.33")
        #expect(pumps(locked: false, kick: 1).isEmpty)
        #expect(pumps(locked: true, kick: 0.1).isEmpty)
    }

    /// With the clock not locked the pump follows the low onset, so each onset that rises is a
    /// pump (ADR 0402), and each sparkle the director starts is a sparkle.
    /// Mutation: logging pumps only on the locked clock's ticks, as before, logs none here.
    @Test func anUnlockedLowOnsetIsAPumpAndEachSparkleIsLogged() {
        var causes = CauseRecorder(framesPerSecond: Self.framesPerSecond)
        for frame in 1...40 {
            var direction = Direction(base: TuningValues())
            direction.kick = 1
            direction.hatSparkle = frame % 10 == 3 ? 0.5 : 0
            // A low onset every fifth frame, decaying between.
            let onset: Float = frame % 5 == 0 ? 1 : 0.1
            let features = LiveFeatures(
                bands: SIMD16(repeating: 0.5), level: 0.5, onsets: SIMD3(onset, 0, 0),
                isTapped: true)
            let trace = DirectorTrace(
                formation: .sphere, palette: .hues, lookProgress: 1, intensity: 0.8, fast: 0,
                traits: .neutral, isBreakdown: false, bpm: 0, isLocked: false, mids: 0,
                spinRate: 0, keyPull: 0)
            causes.record(
                seconds: Double(frame) / Self.framesPerSecond, features: features,
                direction: direction, trace: trace, lookStarted: nil)
        }
        causes.finish(at: 4)
        let pumps = causes.causes.filter { $0.kind == .pump }.map(\.start)
        #expect(pumps == stride(from: 0.5, through: 4, by: 0.5).map { $0 })
        let sparkles = causes.causes.filter { $0.kind == .sparkle }
        #expect(sparkles.map(\.start) == [0.3, 1.3, 2.3, 3.3])
        #expect(sparkles.first?.detail == "0.50")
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

    /// The timeline's rows carry the camera under its header's names: the frame's camera where
    /// the run reads one, `-` where it doesn't, and the director's values that move it.
    @Test func theRowsCarryTheCamera() throws {
        var recorder = TimelineRecorder(framesPerSecond: 2)
        var direction = Direction(base: TuningValues())
        (direction.release, direction.rise, direction.compression) = (0.7, 0.2, 0.4)
        direction.look.shape.takeover = 0.3
        direction.spread = 0.9
        let trace = DirectorTrace(
            formation: .sheets, palette: .hues, lookProgress: 1, intensity: 0.5, fast: 0,
            traits: .neutral, isBreakdown: false, bpm: 0, isLocked: false, mids: 0, spinRate: 0,
            keyPull: 0)
        _ = recorder.record(
            seconds: 0.5, direction: direction, trace: trace,
            camera: CameraReading(
                framed: 3, floored: 4.5, fieldOfView: 1, reach: 2, heldBack: 0.25, scatter: 0.5))
        _ = recorder.record(seconds: 1, direction: direction, trace: trace)
        let names = TimelineRecorder.rowHeader.split(separator: "\t").map(String.init)
        let rows = recorder.rows.dropFirst().map {
            Dictionary(
                uniqueKeysWithValues: zip(names, $0.split(separator: "\t").map(String.init)))
        }
        #expect(recorder.rows.allSatisfy { $0.split(separator: "\t").count == names.count })
        let read = try #require(rows.first)
        #expect(read["framed"] == "3.000" && read["floored"] == "4.500" && read["fov"] == "1.000")
        #expect(read["reach"] == "2.000" && read["held"] == "0.250" && read["scatter"] == "0.500")
        #expect(read["release"] == "0.700" && read["rise"] == "0.200")
        #expect(read["compress"] == "0.400" && read["takeover"] == "0.300")
        #expect(read["spread"] == "0.900")
        #expect(rows[1]["floored"] == "-" && rows[1]["release"] == "0.700")
    }
}
