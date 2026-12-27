import AppKit
import Testing

@testable import Choreography
@testable import Visualizer

@MainActor @Suite struct VisualizerWindowTests {
    /// Shows the visualizer and waits for its flock to attach, which it does once the
    /// pipelines have compiled off the main actor (ADR 0284).
    private func shown(_ visualizer: Visualizer) async throws -> NSWindow {
        visualizer.show()
        let window = try #require(visualizer.window)
        await (window.windowController as? VisualizerWindow)?.opening?.value
        return window
    }

    @Test func theWindowTapsWhileOpenAndReleasesEverythingOnClose() async throws {
        let output = StandInAudio()
        let visualizer = Visualizer(
            playedAudio: { output }, track: { nil }, savedTuning: SavedTuning(),
            saveTuning: { _ in },
            settings: nil)
        weak var view: VisualizerView?
        _ = try await shown(visualizer)
        // The pool lets go of what the window's getters handed back autoreleased.
        try autoreleasepool {
            let window = try #require(visualizer.window)
            #expect(output.taps == [true])
            view = window.contentView as? VisualizerView
            #expect(view?.model.isTapping == true)
            window.close()
        }
        #expect(output.taps == [true, false])
        #expect(visualizer.window == nil)
        // AppKit lets go of a closed window's views on a later turn of the run loop. The view
        // holds the only reference to the renderer, so that frees the GPU's resources too.
        // Turns of the run loop until it has, 0.2 s at most.
        Self.turnRunLoop(seconds: 0.2) { view != nil }
        #expect(view == nil)
    }

    /// The Settings window's particle count is the tuning panel's value, saved at once.
    @Test func theParticleCountIsTheTuningPanels() {
        var saved: [String] = []
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(),
            saveTuning: { saved = $0.current }, settings: nil)
        #expect(visualizer.particles == ParticleChoice.tier.rawValue)
        #expect(
            Visualizer.particleChoices.map(\.rawValue) == ParticleChoice.allCases.map(\.rawValue))
        visualizer.particles = "300000"
        #expect(visualizer.tuning.values.particles(tier: 1) == 300_000)
        #expect(saved == ["particles = 300000"])
    }

    /// Opened with the setting on every display, the flock goes there, and the command for the
    /// same then brings it back to its window. The frame rate limit reaches the view.
    @Test func theVisualizerOpensWhereTheSettingsSay() async throws {
        let stand = DisplayWindowsTests.StandIn()
        stand.places = [DisplayWindowsTests.slow, DisplayWindowsTests.fast]
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(),
            saveTuning: { _ in }, settings: nil)
        visualizer.screens = stand.screens
        visualizer.displayLinks = StandInDisplays().make
        visualizer.options = VisualizerOptions(displays: .across, frameRateLimit: .fps30)
        let window = try await shown(visualizer)
        let controller = try #require(window.windowController as? VisualizerWindow)
        #expect(controller.displays?.arrangement == .spanning)
        #expect(controller.view?.frameRateLimit == 30)
        visualizer.toggleAcrossDisplays()
        #expect(controller.displays == nil)
        window.close()
    }

    /// The room's lights take the color on screen while the settings light the room and a song
    /// plays, twice a second; turned off, the frames stop sampling it.
    @Test func theRoomIsLitOnlyWhileTheSettingsSaySo() async throws {
        nonisolated(unsafe) var sent = 0
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(),
            saveTuning: { _ in }, settings: nil, light: { _ in sent += 1 })
        let color = LightColor(SIMD3(1, 0, 0))
        visualizer.lightRoom(color, playing: true, now: 1)
        #expect(sent == 0)
        visualizer.options = VisualizerOptions(lightsRoom: true)
        _ = try await shown(visualizer)
        let view = try #require(visualizer.window?.contentView as? VisualizerView)
        #expect(view.samplesScreen)
        for now in [2.0, 2.2, 2.5] { visualizer.lightRoom(color, playing: true, now: now) }
        visualizer.lightRoom(color, playing: false, now: 9)
        visualizer.lightRoom(nil, playing: true, now: 9)
        // A far color waits until it has held.
        visualizer.lightRoom(LightColor(SIMD3(0, 0, 1)), playing: true, now: 9)
        #expect(sent == 2)
        visualizer.options.lightsRoom = false
        #expect(!view.samplesScreen)
        visualizer.window?.close()
    }

    /// Turns the run loop while `going` holds, `seconds` at most. Not async, as
    /// `RunLoop.run(until:)` must not be.
    private static func turnRunLoop(seconds: Double, while going: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: seconds)
        while going() && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
    }

    @Test func aNewWindowStartsUnpausedAndShowingTheTunedValues() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.show()
        visualizer.tuning.isPaused = true
        visualizer.tuning.showsDefaults = true
        try #require(visualizer.window).close()
        visualizer.show()
        #expect(!visualizer.tuning.isPaused)
        #expect(!visualizer.tuning.showsDefaults)
        visualizer.window?.close()
    }

    @Test func theShortcutsIgnoreShiftAndCapsLockButNotChords() {
        let key = VisualizerView.key
        #expect(key("d", []) == .defaults)
        #expect(key("D", [.shift]) == .defaults)
        #expect(key("p", [.capsLock]) == .pause)
        #expect(key("p", [.command]) == nil)
        #expect(key("t", [.control]) == nil)
        #expect(key("i", [.option, .capsLock]) == nil)
        #expect(key("q", []) == nil)
        #expect(key("S", [.shift]) == .shock)
        #expect(key("b", []) == .burst)
        #expect(key("c", [.command]) == nil)
        #expect(key("m", []) == .mark)
        #expect(key("U", [.shift]) == .unmark)
    }

    /// The audition's keys (ADR 0447, ADR 0448): letters and numbers as the others, and the
    /// arrows, which come with Function set, unless with a chord. Fails if an arrow is taken
    /// for a chord, or a number names no kept look.
    @Test func theAuditionsKeys() {
        let key = VisualizerView.key
        #expect(key("r", []) == .roll)
        #expect(key("G", [.shift]) == .rollMajor)
        #expect(key("y", []) == .keep)
        #expect(key("x", []) == .reject)
        #expect(key("A", [.shift]) == .audition)
        #expect(key("j", []) == nil)
        #expect(key("\u{F702}", [.function, .numericPad]) == .back)
        #expect(key("\u{F703}", [.function, .numericPad]) == .forward)
        #expect(key("\u{F703}", [.function, .command]) == nil)
        // ADR 0448.
        #expect(key("w", []) == .middleKind)
        #expect(key("1", [])?.recall == 1)
        #expect(key("9", [])?.recall == 9)
        #expect(key("5", [.command]) == nil)
        #expect(key("0", []) == nil)
        #expect(key("H", [.shift]) == .breed)
    }

    /// The audition's label never shows where looks aren't auditioned, outside a development
    /// build or under `--home` (ADR 0449), and isn't one the view's keys can go to. Fails if
    /// the view shows a label without asking whether it auditions.
    @Test func theAuditionsLabelShowsOnlyWhereLooksAreAuditioned() async throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        _ = try await shown(visualizer)
        defer { visualizer.window?.close() }
        let view = try #require(visualizer.window?.contentView as? VisualizerView)
        let caption = LookCaption(lines: ["Lattice · Ember · Orbit", "kept"])
        view.show(caption)
        #expect(view.captionShown == nil)
        view.auditions = true
        view.show(caption)
        #expect(view.captionShown == caption.text)
        #expect(visualizer.window?.firstResponder === view)
    }

    /// Slash and question mark both open the menu, which leaves the view the keys; Escape takes
    /// it down before it reaches the window. Fails if the menu takes the focus, a click doesn't
    /// do what its key does, or Escape passes the menu by.
    @Test func theMenuPressesTheKeysItLists() async throws {
        #expect(VisualizerView.key(characters: "/", flags: []) == .menu)
        #expect(VisualizerView.key(characters: "?", flags: [.shift]) == .menu)
        var playing = VisualizedTrack(
            title: "Windowlicker", artist: "Aphex Twin", album: "Windowlicker", date: "1999",
            genre: "Electronic")
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { playing }, savedTuning: SavedTuning(),
            saveTuning: { _ in }, settings: nil)
        let window = try await shown(visualizer)
        defer { visualizer.window?.close() }
        let view = try #require(window.contentView as? VisualizerView)
        view.press(.menu)
        let menu = try #require(view.menuShown)
        #expect(window.firstResponder === view)
        #expect(view.bounds.contains(menu.frame))
        #expect(!menu.buttons.contains { $0.row.section == .audition })
        let song = try #require(menu.buttons.first { $0.row.key == .song })
        song.sendAction(song.action, to: song.target)
        #expect(song.isLit)
        #expect(view.songText == "Windowlicker\nAphex Twin\nWindowlicker · 1999\nElectronic")
        song.sendAction(song.action, to: song.target)
        #expect(view.songText == nil)
        playing.title = "Nannou"
        view.press(.song)
        #expect(view.songText?.hasPrefix("Nannou") == true)
        window.setContentSize(window.minSize)
        #expect(view.bounds.contains(menu.frame))
        let escape = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\u{1B}",
                charactersIgnoringModifiers: "\u{1B}", isARepeat: false,
                keyCode: DisplayWindow.escape))
        view.keyDown(with: escape)
        #expect(view.menuShown == nil)
    }

    /// No two rows show the same key cap, and every key has a row but 2 to 9.
    @Test func theMenuListsEveryKeyOnce() {
        let rows = KeyMenuRow.Section.allCases.flatMap {
            KeyMenuRow.rows($0, development: true)
        }
        #expect(Set(rows.map(\.cap)).count == rows.count)
        #expect(rows.count == VisualizerView.Key.allCases.count - 8)
    }

    @Test func holdingDEndsWhenTheViewLosesFocusOrTheWindowOrAppResigns() async throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        let window = try await shown(visualizer)
        defer { visualizer.window?.close() }
        let view = try #require(visualizer.window?.contentView as? VisualizerView)
        let tuning = visualizer.tuning
        tuning.showsDefaults = true
        #expect(view.resignFirstResponder())
        #expect(!tuning.showsDefaults)
        tuning.showsDefaults = true
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(!tuning.showsDefaults)
        tuning.showsDefaults = true
        NotificationCenter.default.post(
            name: NSApplication.didResignActiveNotification, object: NSApp)
        #expect(!tuning.showsDefaults)
    }

    @Test func showingItAgainKeepsOneWindow() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.show()
        let first = try #require(visualizer.window)
        visualizer.show()
        #expect(visualizer.window === first)
        first.close()
    }

    /// The view sizes its drawables itself, under the frames' drawable lock (ADR 0278): they
    /// follow the window's size in pixels.
    @Test func theDrawablesFollowTheWindowsSize() async throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        let window = try await shown(visualizer)
        defer { visualizer.window?.close() }
        let view = try #require(window.contentView as? VisualizerView)
        for size in [NSSize(width: 400, height: 300), NSSize(width: 640, height: 360)] {
            window.setContentSize(size)
            let pixels = view.convertToBacking(view.bounds).size
            #expect(view.drawableSize == pixels)
            // The frames draw to the layer's own.
            #expect((view.layer as? CAMetalLayer)?.drawableSize == pixels)
            #expect(view.bounds.size == size)
        }
    }

    /// With every display asleep a display link can't be made, and there is nothing to draw
    /// to: the window shows the flock's view, not an error, and nothing ticks. Once a display
    /// is active the link is made and ticks, and a frame runs; a display waking restarts it.
    @Test func withEveryDisplayAsleepTheViewWaitsForOne() async throws {
        let displays = StandInDisplays()
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), displayLinks: displays.make)
        controller.showWindow(nil)
        defer { controller.window?.close() }
        await controller.opening?.value
        let view = try #require(controller.window?.contentView as? VisualizerView)
        var frames = 0
        let drawn = Arrival()
        view.frameDrawn = { _ in
            frames += 1
            drawn.arrive()
        }
        // Visible whatever the real displays' state, so the view draws once something ticks.
        view.update(open: true, visible: true, miniaturized: false)
        #expect(displays.link == nil)
        displays.isActive = true
        NotificationCenter.default.post(
            name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        let link = try #require(displays.link)
        let tick = try #require(link.tick)
        tick()
        // The frame's report reaches main in a block of its own, which runs while this waits.
        await drawn.wait()
        #expect(frames > 0)
        #expect(link.isRunning)
        let before = link.calls.count
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.screensDidWakeNotification, object: NSWorkspace.shared)
        // A start while the link runs does nothing, so the restart has to stop it first.
        #expect(Array(link.calls.dropFirst(before)) == [.stop, .start])
        #expect(link.isRunning)
        #expect(link.tick != nil)
    }

    /// A change of the screens' parameters with the window's display the same, as each step of
    /// the screen's brightness posts, leaves the link ticking, untouched (ADR 0422). Fails if
    /// the view restarts the link, or follows the display again, on every such change.
    @Test func aChangeOfTheScreensParametersLeavesTheLinkTicking() async throws {
        let displays = StandInDisplays()
        displays.isActive = true
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), displayLinks: displays.make)
        controller.showWindow(nil)
        defer { controller.window?.close() }
        await controller.opening?.value
        let view = try #require(controller.window?.contentView as? VisualizerView)
        view.update(open: true, visible: true, miniaturized: false)
        let link = try #require(displays.link)
        #expect(link.isRunning)
        let before = link.calls.count
        for _ in 0..<3 {
            NotificationCenter.default.post(
                name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        }
        #expect(Array(link.calls.dropFirst(before)) == [])
        #expect(link.isRunning && link.tick != nil)
    }

    /// The ticks restart the link only when it was just made, a display woke, the window moved
    /// to another display or its refresh changed (ADR 0422). Fails if a move or a new refresh
    /// leaves the link as it was, or if a change with neither restarts it.
    @Test func theTicksRestartOnlyForAWakeAMoveOrANewRefresh() throws {
        let displays = StandInDisplays()
        displays.isActive = true
        let ticks = try DisplayTicks(makeLink: displays.make)
        let link = try #require(displays.link)
        ticks.start {}
        var before = link.calls.count
        ticks.follow(display: 1)
        ticks.displaysChanged(woke: false, refreshed: false)
        #expect(Array(link.calls.dropFirst(before)) == [.follow(1), .stop, .start])
        before = link.calls.count
        ticks.follow(display: 1)
        ticks.displaysChanged(woke: false, refreshed: false)
        #expect(link.calls.count == before)
        ticks.displaysChanged(woke: false, refreshed: true)
        ticks.displaysChanged(woke: true, refreshed: false)
        #expect(Array(link.calls.dropFirst(before)) == [.stop, .start, .stop, .start])
    }

    /// The window comes back while its pipelines compile, with the preparing line where the
    /// flock will be, and attaches the flock once they're ready (ADR 0284).
    @Test func theWindowShowsAtOnceAndAttachesTheFlockWhenItsPipelinesAreReady() async throws {
        let gate = GatedPipelines()
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), pipelines: gate.source)
        var attached: VisualizerView?
        controller.attached = { attached = $0 }
        controller.showWindow(nil)
        defer { controller.window?.close() }
        #expect(controller.view == nil)
        #expect(Self.line(in: controller.window) == VisualizerWindow.preparing)
        gate.finish(.success(try await FlockPipelines.built(for: FlockRenderer.systemDevice())))
        await controller.opening?.value
        let view = try #require(controller.view)
        #expect(controller.window?.contentView === view)
        #expect(attached === view)
        #expect(controller.window?.firstResponder === view)
    }

    /// A window closed while its pipelines compile drops them when they come.
    @Test func closingWhileThePipelinesCompileDropsThem() async throws {
        let gate = GatedPipelines()
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), pipelines: gate.source)
        var attached = false
        controller.attached = { _ in attached = true }
        controller.showWindow(nil)
        controller.window?.close()
        gate.finish(.success(try await FlockPipelines.built(for: FlockRenderer.systemDevice())))
        await controller.opening?.value
        #expect(controller.view == nil)
        #expect(!attached)
        #expect(controller.window?.contentView == nil)
    }

    /// Pipelines that don't compile leave the error where the flock would be.
    @Test func aCompileErrorShowsInTheWindow() async throws {
        let gate = GatedPipelines()
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), pipelines: gate.source)
        controller.showWindow(nil)
        defer { controller.window?.close() }
        gate.finish(.failure(VisualizerError(description: "The shaders didn't compile.")))
        await controller.opening?.value
        #expect(controller.view == nil)
        #expect(Self.line(in: controller.window) == "The shaders didn't compile.")
    }

    /// The snapshot waits for the flock to attach and fails if it doesn't, so it never draws
    /// the preparing line.
    @Test func theSnapshotWaitsForTheFlockAndFailsWithoutIt() async throws {
        let gate = GatedPipelines()
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.pipelines = gate.source
        visualizer.show()
        defer { visualizer.window?.close() }
        var finished = false
        let snapshot = Task {
            defer { finished = true }
            return try await visualizer.snapshotWindow()
        }
        for _ in 0..<10 { await Task.yield() }
        #expect(!finished)
        gate.finish(.failure(VisualizerError(description: "The shaders didn't compile.")))
        await #expect(throws: VisualizerError.self) { try await snapshot.value }
    }

    /// The window's pipelines never stand for the tests', whose frames wait for their kernels,
    /// though all of the window's are ready: which kernel stepped a frame would hang on when it
    /// compiled.
    @Test func theWindowsPipelinesAreNotTheTests() async throws {
        let device = try FlockRenderer.systemDevice()
        let windows = try await FlockPipelines.built(for: device)
        let until = Date().addingTimeInterval(60)
        while !windows.steers.isComplete && Date() < until {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        #expect(windows.steers.isComplete)
        #expect(try FlockPipelines.forDevice(device) !== windows)
    }

    /// A second ask while a device's pipelines compile waits for that compile, so opening the
    /// window again meanwhile starts no second one.
    @Test func aSecondAskWhileThePipelinesCompileWaitsForTheFirst() async throws {
        let device = try FlockRenderer.systemDevice()
        let compiles = Count()
        let release = DispatchSemaphore(value: 0)
        let cache = FlockPipelines.Cache { device in
            compiles.add()
            release.wait()
            return try FlockPipelines.forDevice(device)
        }
        async let first = cache.built(device)
        async let second = cache.built(device)
        while cache.waiting(device) < 2 { await Task.yield() }
        release.signal()
        let (one, two) = try await (first, second)
        #expect(one === two)
        #expect(compiles.value == 1)
    }

    /// With only the plain steer kernel compiled, the window attaches the flock, and a frame
    /// draws, the panel's helix stepping with the plain kernel and the director told that the
    /// plain one alone is ready (ADR 0284).
    @Test func theFlockDrawsWithOnlyThePlainSteerKernel() async throws {
        let device = try FlockRenderer.systemDevice()
        let pipelines = try FlockPipelines(
            device: device, steers: .alongside { _, _, _ in { _, _ in } })
        #expect(pipelines.steers.ready == [SteerKernel(.plain)])
        let gate = GatedPipelines()
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), pipelines: gate.source)
        controller.showWindow(nil)
        defer { controller.window?.close() }
        gate.finish(.success(pipelines))
        await controller.opening?.value
        #expect(controller.view != nil)
        let renderer = try FlockRenderer(device: device, particleCount: 1024, pipelines: pipelines)
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
        try OrganicShapeTests.step(renderer, frames: 2)
        let step = try #require(renderer.lastStep)
        #expect(step.shapeWeights.x > 0)
        #expect(pipelines.steer(for: step) == nil)
        #expect(renderer.director.steerReady == [SteerKernel(.plain)])
    }

    /// A steer kernel that doesn't compile is reported once, never compiled again however
    /// often it is asked for, and stays out of the kernels ready; the rest fill in.
    @Test func aSteerKernelThatFailsIsReportedOnceAndNeverReady() throws {
        let failing = SteerKernel(.helix, mingle: true)
        let plain = try FlockPipelines.forDevice(FlockRenderer.systemDevice()).steerPipeline
        let compiles = Count()
        let reports = Count()
        let steers = FlockSteerPipelines(
            plain: plain,
            compile: { kernel, done in
                compiles.add()
                done(
                    kernel == failing
                        ? .failure(VisualizerError(description: "no")) : .success(plain))
            },
            report: { _ in reports.add() })
        for _ in 0..<3 {
            #expect(steers.pipeline(failing) == nil)
            #expect(steers.ready == SteerKernel.all.subtracting([failing]))
        }
        #expect(!steers.isComplete)
        #expect(reports.value == 1)
        #expect(compiles.value == SteerKernel.all.count - 1)
    }

    /// The rebuilt forms' kernels, with every guide or pinned to one, and their mingle twins
    /// (ADR 0351, 0352, 0363) share one library: when it doesn't compile, it is tried once,
    /// reported once, and every one of them stays failed. Fails if each kernel compiles the
    /// source again or reports the failure itself.
    @Test func theRebuiltLibraryCompilesOnceForBothKernels() throws {
        let device = try FlockRenderer.systemDevice()
        let plain = try FlockPipelines.forDevice(device).steerPipeline
        let library = try device.makeLibrary(source: "kernel void k() {}", options: nil)
        let rebuilt = FlockSteerPipelines.compiler(
            device: device, library: library, source: "not a shader")
        let reports = Count()
        let steers = FlockSteerPipelines(
            plain: plain,
            compile: { kernel, done in
                kernel.variant == .rebuilt ? rebuilt(kernel, done) : done(.success(plain))
            },
            report: { _ in reports.add() })
        let both = SteerKernel.all.filter { $0.variant == .rebuilt }
        #expect(
            both.isSuperset(of: [
                SteerKernel(.rebuilt, pinned: .mirror), SteerKernel(.rebuilt, pinned: .walls),
            ]))
        let until = Date().addingTimeInterval(20)
        while reports.value == 0 && Date() < until { Thread.sleep(forTimeInterval: 0.05) }
        Thread.sleep(forTimeInterval: 0.2)
        #expect(reports.value == 1)
        #expect(steers.ready == SteerKernel.all.subtracting(both))
        #expect(both.allSatisfy { steers.pipeline($0) == nil })
    }

    /// With the rebuilt forms' kernel not ready, a tunnel under the treatment, its walls in the
    /// uniforms, steps on the plain kernel and draws finite, the rebuilt kernel not among the
    /// ready ones the director is told of (ADR 0352): the fallback a compile still running or
    /// failed leaves.
    @Test func theWallsStepOnThePlainKernelUntilTheirsIsReady() throws {
        let device = try FlockRenderer.systemDevice()
        let pipelines = try FlockPipelines(
            device: device,
            steers: .alongside { device, library, source in
                let compile = FlockSteerPipelines.compiler(
                    device: device, library: library, source: source)
                return { kernel, done in
                    if kernel.variant != .rebuilt { compile(kernel, done) }
                }
            })
        let renderer = try FlockRenderer(device: device, particleCount: 1024, pipelines: pipelines)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .tunnel)!)
        try OrganicShapeTests.step(renderer, frames: 120)
        let step = try #require(renderer.lastStep)
        #expect(step.organicA.x > 0)
        #expect(step.shapeKinds.x == Float(ShapeKind.walls.rawValue))
        #expect(pipelines.steer(for: step) == nil)
        #expect(!pipelines.steers.ready.contains(SteerKernel(.rebuilt)))
        let positions = try renderer.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// With the walls' pinned kernel not ready and the rebuilt forms' kernel with every guide
    /// ready, the walls step on that one, which steps them as theirs does to the rounding
    /// (ADR 0363). Fails with `steer(for:)` not falling back from a pinned kernel.
    @Test func theWallsStepOnTheRebuiltKernelUntilTheirPinnedOneIsReady() throws {
        let device = try FlockRenderer.systemDevice()
        let pipelines = try FlockPipelines(
            device: device,
            steers: .alongside { device, library, source in
                let compile = FlockSteerPipelines.compiler(
                    device: device, library: library, source: source)
                return { kernel, done in
                    if kernel.pinned == nil { compile(kernel, done) }
                }
            })
        let until = Date().addingTimeInterval(60)
        while pipelines.rebuiltSteerPipeline == nil && Date() < until {
            Thread.sleep(forTimeInterval: 0.05)
        }
        let rebuilt = try #require(pipelines.rebuiltSteerPipeline)
        let renderer = try FlockRenderer(device: device, particleCount: 1024, pipelines: pipelines)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .tunnel)!)
        try OrganicShapeTests.step(renderer, frames: 120)
        let step = try #require(renderer.lastStep)
        #expect(step.shapeKinds.x == Float(ShapeKind.walls.rawValue))
        #expect(pipelines.pinnedSteerPipeline(.walls) == nil)
        #expect(pipelines.steer(for: step) === rebuilt)
    }

    /// A pinned kernel that failed alone, with the rebuilt forms' kernel with every guide
    /// ready, leaves its form to the director (ADR 0363): the director is told it is usable, so
    /// a lone tunnel's kernels are all there, though the pinned one stays out of `ready`. With
    /// the rebuilt forms' kernel failed too it is not. Fails with the renderer telling the
    /// director `ready`.
    @Test func aFailedPinnedKernelLeavesItsFormToTheRebuiltOne() throws {
        let device = try FlockRenderer.systemDevice()
        let plain = try FlockPipelines.forDevice(device).steerPipeline
        let failing = SteerKernel(.rebuilt, pinned: .walls)
        func pipelines(failing failed: Set<SteerKernel>) throws -> FlockPipelines {
            try FlockPipelines(
                device: device,
                steers: .alongside { _, _, _ in
                    { kernel, done in
                        done(
                            failed.contains(kernel)
                                ? .failure(VisualizerError(description: "no")) : .success(plain))
                    }
                })
        }
        let alone = try pipelines(failing: [failing])
        #expect(!alone.steers.ready.contains(failing))
        let renderer = try FlockRenderer(device: device, particleCount: 1024, pipelines: alone)
        try OrganicShapeTests.step(renderer, frames: 2)
        let told = try #require(renderer.director.steerReady)
        #expect(told == SteerKernel.all)
        #expect(SteerKernel.needed([.tunnel, .none], mingle: true).isSubset(of: told))
        let both = try pipelines(failing: [failing, SteerKernel(.rebuilt)])
        #expect(!both.steers.usable.contains(failing))
        #expect(both.steers.usable.contains(SteerKernel(.rebuilt, mingle: true, pinned: .walls)))
    }

    /// The text of the line shown in the window in place of the flock.
    private static func line(in window: NSWindow?) -> String? {
        (window?.contentView?.subviews.first as? NSTextField)?.stringValue
    }

    /// The panel opens beside the visualizer, fits a 1440 by 900 screen, and closes again.
    @Test func theTuningPanelTogglesAndFits() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.toggleTuning()
        let panel = try #require(visualizer.tuningWindow)
        #expect(visualizer.window != nil)
        #expect(panel.isFloatingPanel)
        #expect(panel.frame.width <= 1440 && panel.frame.height <= 900 - 25)
        visualizer.toggleTuning()
        #expect(visualizer.tuningWindow == nil)
        visualizer.window?.close()
    }

    /// At the panel's default size the director's log shows at least eight lines, with text
    /// past them, and no row's label is cut short.
    @Test func theTuningPanelShowsTheLogAndWholeLabels() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.toggleTuning()
        let panel = try #require(visualizer.tuningWindow)
        panel.setContentSize(NSSize(width: 450, height: 800))
        let controller = try #require(panel.windowController as? TuningPanel)
        var log = DirectorLog()
        for line in 0..<40 { log.add("line \(line)", seconds: Float(line), beat: line) }
        controller.logView.show(log)
        panel.contentView?.layoutSubtreeIfNeeded()
        let lineHeight = try #require(controller.logView.textView.font).boundingRectForFont.height
        #expect(controller.logView.frame.height >= 8 * lineHeight)
        #expect(controller.logView.contentView.bounds.height >= 8 * lineHeight)
        #expect(controller.logView.textView.frame.height >= 40 * lineHeight * 0.9)
        let cut = Tune.allCases.filter { tune in
            let field = NSTextField(
                labelWithString: TuningPanelModel(overriding: TuningValues()).row(tune).label)
            field.font = TuningPanel.labelFont
            return field.intrinsicContentSize.width > TuningPanel.labelWidth - 10
        }
        #expect(
            cut.isEmpty, "\(cut.map { TuningPanelModel(overriding: TuningValues()).row($0).label })"
        )
        // And as laid out: no label shown is narrower than its text.
        func labels(_ view: NSView) -> [NSTextField] {
            view.subviews.flatMap(labels)
                + ((view as? NSTextField).map {
                    $0.isEditable || $0.isHiddenOrHasHiddenAncestor ? [] : [$0]
                } ?? [])
        }
        let narrow = labels(try #require(panel.contentView)).filter {
            $0.lineBreakMode == .byTruncatingTail
                && $0.frame.width + 0.5 < $0.intrinsicContentSize.width
        }
        #expect(narrow.isEmpty, "\(narrow.map { ($0.stringValue, $0.frame.width) })")
        visualizer.toggleTuning()
        visualizer.window?.close()
    }
}

/// A pipeline source that finishes only when the test calls `finish`.
final class GatedPipelines: @unchecked Sendable {
    private let lock = NSLock()
    private var waiting: CheckedContinuation<FlockPipelines, Error>?
    private var result: Result<FlockPipelines, Error>?

    var source: FlockPipelineSource { { _ in try await self.next() } }

    func finish(_ result: Result<FlockPipelines, Error>) {
        let waiter = lock.withLock {
            self.result = result
            defer { waiting = nil }
            return waiting
        }
        waiter?.resume(with: result)
    }

    private func next() async throws -> FlockPipelines {
        try await withCheckedThrowingContinuation { waiter in
            let now = lock.withLock {
                if result == nil { waiting = waiter }
                return result
            }
            if let now { waiter.resume(with: now) }
        }
    }
}

/// A count that any thread may add to.
final class Count: @unchecked Sendable {
    private let lock = NSLock()
    private var added = 0

    var value: Int { lock.withLock { added } }
    func add() { lock.withLock { added += 1 } }
}

/// Displays all asleep until `isActive`, and the link made once one is.
final class StandInDisplays {
    var isActive = false
    private(set) var link: StandInLink?

    func make() -> (any DisplayLink)? {
        guard isActive else { return nil }
        let made = StandInLink()
        link = made
        return made
    }
}

/// A display link that ticks only when the test calls its `tick`. Like `CoreVideoLink`, a
/// start while it runs takes the new tick and starts nothing.
final class StandInLink: DisplayLink {
    enum Call: Equatable {
        /// A start that started the link.
        case start
        /// A start while the link was running, which started nothing.
        case startWhileRunning
        case stop
        case follow(CGDirectDisplayID)
    }

    private(set) var tick: (@Sendable () -> Void)?
    private(set) var isRunning = false
    /// Each start and stop, in order.
    private(set) var calls: [Call] = []

    func follow(display: CGDirectDisplayID) { calls.append(.follow(display)) }
    func start(_ tick: @escaping @Sendable () -> Void) {
        self.tick = tick
        calls.append(isRunning ? .startWhileRunning : .start)
        isRunning = true
    }
    func stop() {
        tick = nil
        isRunning = false
        calls.append(.stop)
    }
}
