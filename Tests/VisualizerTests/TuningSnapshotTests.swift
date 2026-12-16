import AppKit
import ImageIO
import TestSupport
import Testing

@testable import Choreography
@testable import Visualizer

/// A snapshot from the tuning panel (ADR 0377): K in the window pauses the song, keeps the next
/// frame drawn and asks for a note; Save writes the frame and its JSON into a temporary folder,
/// Cancel writes nothing.
@MainActor @Suite(.largeStack) struct TuningSnapshotTests {
    /// How long a snapshot may take to reach the note and to save, on a busy Mac.
    static let waitSeconds = 10.0

    /// A visualizer whose window is open, drawing on a link the test ticks, saving snapshots
    /// to a new temporary folder, that answers the note with `note`; and the pauses it asked for
    /// and the frames the note was asked for with.
    @MainActor private final class Harness {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-snapshots-\(UUID().uuidString)", isDirectory: true)
        let displays = StandInDisplays()
        let pauses = Count()
        var asked: [Data] = []
        var problems: [String] = []
        let visualizer: Visualizer

        init(note: String?) {
            let pauses = pauses
            visualizer = Visualizer(
                playedAudio: { nil },
                track: {
                    VisualizedTrack(title: "One", artist: "A", genre: nil, path: "/m/a.flac")
                },
                snapshots: VisualizerSnapshots(folder: folder, commit: "0123abc"),
                pausePlayback: { pauses.add() }, savedTuning: SavedTuning(),
                saveTuning: { _ in }, settings: nil)
            displays.isActive = true
            visualizer.displayLinks = displays.make
            visualizer.askNote = { [unowned self] _, png, done in
                asked.append(png)
                done(note)
            }
            visualizer.showProblem = { [unowned self] _, text in problems.append(text) }
        }

        /// Shows the window, and the view once its flock is attached and drawing.
        func shown() async throws -> VisualizerView {
            visualizer.show()
            let window = try #require(visualizer.window)
            await (window.windowController as? VisualizerWindow)?.opening?.value
            let view = try #require(window.contentView as? VisualizerView)
            view.update(open: true, visible: true, miniaturized: false)
            if displays.link == nil {
                NotificationCenter.default.post(
                    name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
            }
            return view
        }

        /// Ticks `frames` frames, each given time to draw.
        func tick(_ frames: Int) async throws {
            for _ in 0..<frames {
                let tick = try #require(displays.link?.tick)
                tick()
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }

        /// Presses K in `view`, then ticks a frame until the note is asked for.
        func pressK(in view: VisualizerView) async throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, characters: "k",
                    charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 0))
            view.keyDown(with: event)
            let deadline = Date().addingTimeInterval(TuningSnapshotTests.waitSeconds)
            while asked.isEmpty, problems.isEmpty, Date() < deadline {
                let tick = try #require(displays.link?.tick)
                tick()
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }
    }

    /// Fails if K doesn't pause the song, if no frame reaches the note, or if a Save doesn't
    /// leave the PNG and the JSON with the note, the track and the camera.
    @Test func kPausesTheSongAndASaveLeavesTheFrameAndItsJSON() async throws {
        let harness = Harness(note: "the rings read well")
        let view = try await harness.shown()
        defer { harness.visualizer.window?.close() }
        // Frames before the one kept, for its pacing and the frame before's CPU time.
        try await harness.tick(4)
        try await harness.pressK(in: view)
        #expect(harness.problems.isEmpty)
        #expect(harness.pauses.value == 1)
        let png = try #require(harness.asked.first)
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let deadline = Date().addingTimeInterval(Self.waitSeconds)
        var folders: [URL] = []
        while Date() < deadline {
            folders =
                (try? FileManager.default.contentsOfDirectory(
                    at: harness.folder, includingPropertiesForKeys: nil)) ?? []
            // Not there yet: the save runs on its own queue.
            if !folders.isEmpty { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        let folder = try #require(folders.first)
        #expect(
            try Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.pngName))
                == png)
        let snapshot = try VisualizerSnapshot.decoded(
            Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.jsonName)))
        #expect(snapshot.note == "the rings read well")
        #expect(snapshot.commit == "0123abc")
        #expect(snapshot.track?.path == "/m/a.flac")
        #expect(snapshot.frame.camera["pose.fieldOfView"] != nil)
        // How the frame was drawn (ADR 0406): the PNG's own size, the renderer's count, the
        // window's headroom and the frames' thinning.
        let drawn = try #require(snapshot.frame.drawn)
        let image = try #require(
            CGImageSourceCreateWithData(png as CFData, nil).flatMap {
                CGImageSourceCreateImageAtIndex($0, 0, nil)
            })
        #expect(drawn.width == image.width && drawn.height == image.height)
        #expect(drawn.particles == view.model.particles)
        #expect(drawn.headroom == Float(view.headroom))
        #expect(drawn.splatThinning >= 1)
        // What the flock measured and how the frames ran (ADR 0410): the flock has stepped
        // as long as the track, frames were timed before the one kept, and its step is
        // clamped.
        let measured = try #require(snapshot.frame.measured)
        #expect(measured.flockSeconds > 0)
        #expect(measured.trackSeconds > 0 && measured.trackSeconds <= measured.flockSeconds)
        #expect(measured.occupancyLight > 0)
        #expect(measured.floor["drive"] != nil)
        let pacing = try #require(snapshot.frame.pacing)
        #expect(pacing.frames > 0 && pacing.dropped <= pacing.frames)
        #expect(pacing.step > 0 && pacing.step <= Float(VisualizerModel.maxStepSeconds))
        #expect((pacing.worstSeconds ?? 0) >= (pacing.averageSeconds ?? .infinity))
        // What the frames, the Mac and main knew (ADR 0410): frames ran before the one kept,
        // on a kernel the pipelines have ready; the window is open; with no song followed,
        // no pause is known.
        let conditions = try #require(snapshot.frame.conditions)
        #expect(conditions.framesPerSecond == view.preferredFramesPerSecond)
        #expect(conditions.cpuMilliseconds.map { $0 > 0 } == true)
        #expect(conditions.drawableWaitMilliseconds.map { $0 >= 0 } == true)
        #expect(conditions.steerKernel != "no step yet" && conditions.readyKernels >= 1)
        #expect(conditions.particlesSet == false)
        #expect(conditions.loadAverage.count == 3)
        #expect(conditions.paused == nil)
        #expect(conditions.screenChanges.map { $0 >= 1 } == true)
        #expect(conditions.windowSeconds.map { $0 > 0 } == true)
    }

    /// Fails if Cancel writes anything, or K doesn't pause the song.
    @Test func cancelWritesNothing() async throws {
        let harness = Harness(note: nil)
        let view = try await harness.shown()
        defer { harness.visualizer.window?.close() }
        try await harness.pressK(in: view)
        #expect(harness.problems.isEmpty)
        #expect(harness.asked.count == 1)
        #expect(harness.pauses.value == 1)
        #expect(!FileManager.default.fileExists(atPath: harness.folder.path))
    }
}
