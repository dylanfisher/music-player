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
        /// In a folder of its own, so the keeps' folder beside it is too.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-\(UUID().uuidString)/visualizer-snapshots", isDirectory: true)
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

        /// Ticks frames until `done` holds, at most `frames` of them. A frame's report reaches
        /// the window on main after the frame draws, so a fixed number of frames can end
        /// before it arrives on a busy Mac, and a wall-clock deadline can end before the
        /// frames the Mac is slow to draw: the bound is the test's own ticks, which are its
        /// work, and is far above the few a quiet Mac needs.
        func tickUntil(frames: Int = 500, _ done: () -> Bool) async throws {
            var ticked = 0
            while !done(), ticked < frames {
                try await tick(1)
                ticked += 1
            }
        }

        /// Ticks frames until the audition mark of `view` is shown or hidden as `shown`.
        func tickUntilAuditionMark(_ shown: Bool, in view: VisualizerView) async throws {
            try await tickUntil { view.auditionMarkShown == shown }
        }

        /// Presses `key` in `view`.
        func press(_ key: String, in view: VisualizerView) throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, characters: key,
                    charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0))
            view.keyDown(with: event)
        }

        /// Presses K in `view`, then ticks a frame until the note is asked for.
        func pressK(in view: VisualizerView) async throws {
            try press("k", in: view)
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

    /// R rolls a look and Y keeps it (ADR 0447), wired from the keys to the frames and the
    /// keeps' folder beside the snapshots: the song isn't paused nor a note asked for, and the
    /// keep holds the look rolled, kept, its axes in the values the frame was drawn with. Fails
    /// if the frames don't take the audition's values or a keep goes anywhere else.
    @Test func rThenYKeepsTheLookRolledWithoutPausing() async throws {
        let harness = Harness(note: nil)
        let view = try await harness.shown()
        defer {
            harness.visualizer.window?.close()
            try? FileManager.default.removeItem(at: harness.folder.deletingLastPathComponent())
        }
        try await harness.tick(4)
        try harness.press("r", in: view)
        // The label names the roll (ADR 0449), some turns of main after the key on a busy Mac.
        let deadline = Date().addingTimeInterval(Self.waitSeconds)
        repeat { try await harness.tick(2) } while view.captionShown == nil && Date() < deadline
        #expect(
            view.captionShown?.contains("roll 1 · minor: ") == true, "\(view.captionShown ?? "")")
        try harness.press("y", in: view)
        let folders = try await keepFolders(harness, count: 1)
        let folder = try #require(folders.first)
        let keep = try LookKeep.decoded(
            Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.keepName)))
        #expect(keep.verdict == .kept)
        // The label says so once the keep is saved, after a turn of main.
        try await harness.tick(2)
        #expect(view.captionShown?.hasSuffix("\nkept") == true, "\(view.captionShown ?? "")")
        #expect(keep.snapshot.track?.path == "/m/a.flac")
        let genes = try keep.look()
        let drawn = Dictionary(
            uniqueKeysWithValues: keep.snapshot.tuning.map { ($0.name, $0.value) })
        for tune in Tune.lookAxes { #expect(drawn[tune.rawValue] == keep.genes[tune.rawValue]) }
        #expect(genes != LookGenes.of(TuningValues(), look: .start))
        #expect(harness.pauses.value == 0)
        #expect(harness.asked.isEmpty && harness.problems.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: harness.folder.path))
    }

    /// The keeps' folder of `harness`, and its folders, waiting until there are `count`.
    private func keepFolders(_ harness: Harness, count: Int) async throws -> [URL] {
        let keeps = harness.folder.deletingLastPathComponent().appendingPathComponent(
            "visualizer-keeps", isDirectory: true)
        let deadline = Date().addingTimeInterval(Self.waitSeconds)
        var folders: [URL] = []
        while folders.count < count, Date() < deadline {
            try await harness.tick(1)
            let made =
                (try? FileManager.default.contentsOfDirectory(
                    at: keeps, includingPropertiesForKeys: nil)) ?? []
            // A keep's folder is there before the file in it.
            folders = made.filter {
                let file = $0.appendingPathComponent(VisualizerSnapshots.keepName)
                return FileManager.default.fileExists(atPath: file.path)
            }
        }
        return folders.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// 1 recalls the look kept last into A, 1 again into B, W makes their middle a mingle and
    /// Y keeps it (ADR 0448), wired from the keys through the keeps' folder to the frames: the
    /// keep names its two parents, the keep recalled, and its kind. Fails if a number key
    /// doesn't read the keeps or a keep loses the middle on screen.
    @Test func numbersRecallKeepsAndAMiddleIsKeptWithItsParents() async throws {
        let harness = Harness(note: nil)
        let view = try await harness.shown()
        defer {
            harness.visualizer.window?.close()
            try? FileManager.default.removeItem(at: harness.folder.deletingLastPathComponent())
        }
        try await harness.tick(4)
        try harness.press("r", in: view)
        try await harness.tick(2)
        try harness.press("y", in: view)
        let first = try #require(try await keepFolders(harness, count: 1).first)
        try harness.press("1", in: view)
        try harness.press("1", in: view)
        // The keeps read on their queue, then post to the frames from main.
        VisualizerSnapshots.queue.sync {}
        try await Task.sleep(nanoseconds: 50_000_000)
        try await harness.tick(2)
        try harness.press("w", in: view)
        try await harness.tick(2)
        try harness.press("y", in: view)
        let folders = try await keepFolders(harness, count: 2)
        let second = try #require(folders.first { $0 != first })
        let keep = try LookKeep.decoded(
            Data(contentsOf: second.appendingPathComponent(VisualizerSnapshots.keepName)))
        let middle = try #require(keep.middle)
        #expect(middle.parents.map(\.keep) == [first.lastPathComponent, first.lastPathComponent])
        #expect(middle.kind == .mingle)
        #expect(harness.problems.isEmpty)
    }

    /// H with A and B filled breeds through the window without a crash, its label naming the
    /// parents, and the mode's mark shows while it is on and goes when A turns it off.
    @Test func hBreedsThroughTheWindowAndTheMarkShowsTheMode() async throws {
        let harness = Harness(note: nil)
        let view = try await harness.shown()
        defer {
            harness.visualizer.window?.close()
            try? FileManager.default.removeItem(at: harness.folder.deletingLastPathComponent())
        }
        try await harness.tick(4)
        try harness.press("r", in: view)
        try await harness.tickUntilAuditionMark(true, in: view)
        #expect(view.auditionMarkShown)
        try harness.press("y", in: view)
        _ = try await keepFolders(harness, count: 1)
        try harness.press("1", in: view)
        try harness.press("1", in: view)
        VisualizerSnapshots.queue.sync {}
        try await Task.sleep(nanoseconds: 50_000_000)
        try await harness.tick(2)
        try harness.press("h", in: view)
        try await harness.tickUntil { view.captionShown?.contains("roll 2 · bred: A One") == true }
        #expect(
            view.captionShown?.contains("roll 2 · bred: A One") == true,
            "\(view.captionShown ?? "")")
        try harness.press("a", in: view)
        try await harness.tickUntilAuditionMark(false, in: view)
        #expect(!view.auditionMarkShown)
        #expect(harness.problems.isEmpty)
    }

    /// K during an audition records the values the frame was drawn with, the audition's, not
    /// the panel's (ADR 0448): the look's axes the panel leaves to the director are the
    /// audition's. Fails if the snapshot takes the panel's values.
    @Test func kDuringAnAuditionRecordsItsValues() async throws {
        let harness = Harness(note: "audition")
        let view = try await harness.shown()
        defer {
            harness.visualizer.window?.close()
            try? FileManager.default.removeItem(at: harness.folder.deletingLastPathComponent())
        }
        try await harness.tick(4)
        try harness.press("r", in: view)
        try await harness.tick(2)
        try await harness.pressK(in: view)
        let deadline = Date().addingTimeInterval(Self.waitSeconds)
        var folders: [URL] = []
        while folders.isEmpty, Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
            folders =
                (try? FileManager.default.contentsOfDirectory(
                    at: harness.folder, includingPropertiesForKeys: nil)) ?? []
        }
        let folder = try #require(folders.first)
        let snapshot = try VisualizerSnapshot.decoded(
            Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.jsonName)))
        let recorded = Dictionary(
            uniqueKeysWithValues: snapshot.tuning.map { ($0.name, $0.value) })
        let panels = TuningValues.text(TuningValues()[.formation], of: .formation)
        #expect(recorded[Tune.formation.rawValue] != panels)
    }
}
