import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The player's config as the panel sees it: what was last written, how many writes, and the
/// debounced saves waiting, which a test runs when it chooses.
@MainActor final class StandInConfig {
    var saved = SavedTuning()
    var writes = 0
    var waiting: [@MainActor () -> Void] = []
    var refuses = false

    func write(_ next: SavedTuning) throws {
        if refuses { throw TuningProblem("the file is broken") }
        saved = next
        writes += 1
    }

    func runWaiting() {
        let work = waiting
        waiting = []
        for item in work { item() }
    }
}

@MainActor @Suite struct TuningPanelModelTests {
    private func model(_ config: StandInConfig = StandInConfig()) -> TuningPanelModel {
        TuningPanelModel(
            saved: config.saved, write: { try config.write($0) },
            runAfter: { seconds, work in
                #expect(seconds == TuningPanelModel.saveDelaySeconds)
                config.waiting.append(work)
            })
    }

    private func readouts() -> TuningReadouts {
        TuningReadouts(
            frames: FrameStats.Summary(
                averageSeconds: 1.0 / 120, worstSeconds: 0.0125, spreadSeconds: 0.0004,
                frames: 360),
            nominalSeconds: 1.0 / 120, gpuSeconds: 0.0061, particles: 1_000_000,
            sceneSize: TuningReadouts.Size(width: 1920, height: 1200),
            drawableSize: TuningReadouts.Size(width: 3840, height: 2400), headroom: 4,
            timestep: .fixed, stepSeconds: 1.0 / 120, features: .untapped, occupancy: 0.234,
            focus: FocusFigure(gini: 0.52, dark: 0.3, compact: 0.41),
            director: [
                "128.0 BPM locked  beat 1 bar 9 phrase 3", "vortex  intensity 0.70  last comet",
            ],
            gpuName: "Apple M1 Max", system: "macOS 15.2")
    }

    /// The search shows the rows whose label or identifier holds the query, ignoring case, or
    /// all of a section whose title does; Changed Only narrows them to those moved off their
    /// defaults; an empty query shows every row.
    @Test func theSearchAndChangedOnlyPickTheRows() {
        let panel = model()
        let all = panel.shown(matching: "  ", changedOnly: false)
        #expect(all.map(\.group) == TuningPanelModel.sections.map(\.group))
        #expect(all.flatMap(\.tunes).count == Tune.allCases.count)
        let trail = panel.shown(matching: "TRAIL LENGTH", changedOnly: false).flatMap(\.tunes)
        #expect(trail.contains(.trailSeconds))
        #expect(trail.allSatisfy { $0.label.lowercased().contains("trail length") })
        #expect(
            panel.shown(matching: "trailSeconds", changedOnly: false).flatMap(\.tunes)
                .contains(.trailSeconds))
        let camera = panel.shown(matching: "camera", changedOnly: false)
        let cameraSection = TuningPanelModel.sections.first { $0.group == .camera }?.tunes
        #expect(camera.first { $0.group == .camera }?.tunes == cameraSection)
        #expect(panel.shown(matching: "no such parameter", changedOnly: false).isEmpty)
        #expect(panel.shown(matching: "", changedOnly: true).isEmpty)
        panel.set(.trailSeconds, 0.5)
        panel.set(.cameraOrbit, Tune.cameraOrbit.defaultValue == 0 ? 1 : 0)
        let changed = panel.shown(matching: "", changedOnly: true)
        #expect(Set(changed.flatMap(\.tunes)) == [.trailSeconds, .cameraOrbit])
        #expect(
            panel.shown(matching: "trail", changedOnly: true).flatMap(\.tunes) == [.trailSeconds])
        let particles = TuningPanelModel.sections.first { $0.group == .particles }!
        #expect(panel.changedCount(in: particles) == 1)
    }

    @Test func theRowsAreTheRegistryInGroups() {
        let listed = TuningPanelModel.sections.flatMap(\.tunes)
        #expect(listed.count == Tune.allCases.count)
        #expect(Set(listed) == Set(Tune.allCases))
        #expect(TuningPanelModel.sections.map(\.group) == Tune.Group.allCases)
        let panel = model()
        let row = panel.row(.trailSeconds)
        #expect(row.label == "Trail length (s)")
        #expect(!row.isChanged)
        panel.set(.trailSeconds, 0.5)
        #expect(panel.row(.trailSeconds).isChanged)
        #expect(panel.row(.trailSeconds).text == "0.5")
        panel.reset(.trailSeconds)
        #expect(!panel.row(.trailSeconds).isChanged)
    }

    @Test func aTypedValueOutOfRangeIsReportedAndChangesNothing() {
        let panel = model()
        panel.set(.alignment, text: "12")
        #expect(panel.values[.alignment] == 12)
        panel.set(.alignment, text: "300")
        #expect(panel.values[.alignment] == 12)
        #expect(panel.report.first?.contains("outside") == true)
    }

    @Test func copyThenPasteCarriesTheValues() {
        let first = model()
        first.set(.alignment, 14)
        first.set(.streaks, Double(StreakMode.allCases.firstIndex(of: .lines)!))
        first.set(.trails, 1)
        let text = first.copyText(readouts())
        #expect(
            text == """
                # Visualizer tuning: the values that differ from the defaults
                streaks = lines
                trails = on
                alignment = 14
                # 120.0 fps, worst 12.50 ms, spread 0.40 ms, GPU 6.10 ms, 1,000,000 particles, \
                scene 1920×1200, drawable 3840×2400, headroom 4.00, timestep fixed, occupancy 23%, \
                focus gini 0.52 dark 0.30 compact 0.41, \
                director 128.0 BPM locked  beat 1 bar 9 phrase 3  vortex  intensity 0.70  last comet, \
                Apple M1 Max, macOS 15.2

                """)
        let second = model()
        second.set(.cohesion, 2)
        second.paste(text)
        #expect(second.values == first.values)
        #expect(second.report.isEmpty)
    }

    @Test func aPasteReportsWhatItSkippedAndAppliesTheRest() {
        let panel = model()
        panel.paste("alignment = 3\nbogus = 1\ncohesion = -4\n")
        #expect(panel.values[.alignment] == 3)
        #expect(panel.values.changes == [.alignment])
        #expect(panel.report.count == 3)
        #expect(panel.report[0] == "Paste Settings skipped:")
        let many = (0..<20).map { "nothing\($0) = 1" }.joined(separator: "\n")
        panel.paste(many + "\nalignment = 4")
        #expect(panel.report.count == 1 + TuningPanelModel.shownProblems + 1)
        #expect(panel.report.last == "and 12 more")
        #expect(panel.values.changes == [.alignment])
    }

    @Test(arguments: [
        "https://example.com/a?b=c d", "just some prose", "", "bogus = 1\n# alignment = 3",
        "\u{0}\u{1}=\u{FFFF}\n=\n==", String(repeating: "= = =\n", count: 500),
    ])
    func aPasteWithNoSettingChangesAndSavesNothing(_ text: String) {
        let config = StandInConfig()
        let panel = model(config)
        panel.set(.alignment, 3)
        panel.save()
        let saved = config.saved
        panel.paste(text)
        #expect(panel.values.changes == [.alignment])
        #expect(panel.report.first?.contains("nothing changed") == true)
        #expect(config.saved == saved)
        #expect(config.writes == 1)
    }

    @Test func aPasteOfADefaultValueIsStillAPaste() {
        let panel = model()
        panel.set(.alignment, 3)
        panel.paste("cohesion = \(Tune.cohesion.defaultValue)")
        #expect(panel.values == TuningValues())
        #expect(panel.report.isEmpty)
    }

    /// Every parameter at a value that isn't its default goes through the text and back.
    @Test func everyParameterRoundTripsThroughTheText() {
        for tune in Tune.allCases {
            var values = TuningValues()
            values[tune] =
                tune.defaultValue == tune.range.upperBound
                ? tune.range.lowerBound : tune.range.upperBound
            #expect(values.changes == [tune])
            let read = TuningValues.read(values.lines.joined(separator: "\n"))
            #expect(read.values == values, "\(tune)")
            #expect(read.problems.isEmpty)
            let saved = SavedTuning(current: values, presets: ["P": values]).read()
            #expect(saved.current == values && saved.presets["P"] == values)
        }
    }

    @Test func presetsAndTheCurrentValuesOutliveTheModel() {
        let config = StandInConfig()
        let first = model(config)
        first.set(.trailSeconds, 0.3)
        first.savePreset(named: "Long trails")
        first.set(.trailSeconds, 0.05)
        first.save()
        #expect(config.saved.current == ["trailSeconds = 0.05"])
        #expect(config.saved.presets == ["Long trails": ["trailSeconds = 0.3"]])
        let second = model(config)
        #expect(second.values[.trailSeconds] == 0.05)
        #expect(second.presetNames == ["Long trails"])
        second.loadPreset(named: "Long trails")
        #expect(second.values[.trailSeconds] == 0.3)
        #expect(config.saved.current == ["trailSeconds = 0.3"])
        second.deletePreset(named: "Long trails")
        #expect(model(config).presetNames.isEmpty)
        second.savePreset(named: "  ")
        #expect(second.report == ["A preset needs a name."])
    }

    /// A slider's drag sets a value each frame; the config is written once, after it stops.
    @Test func aDragIsSavedOnceAfterItStops() {
        let config = StandInConfig()
        let panel = model(config)
        for step in 1...120 { panel.set(.alignment, Double(step) / 10) }
        #expect(config.writes == 0)
        #expect(config.waiting.count == 1)
        config.runWaiting()
        #expect(config.writes == 1)
        #expect(config.saved.current == ["alignment = 12"])
        // Nothing changed since, so a save at quit writes nothing.
        panel.save()
        #expect(config.writes == 1)
        panel.reset(.alignment)
        panel.save()
        config.runWaiting()
        #expect(config.writes == 2)
        #expect(config.saved.current.isEmpty)
    }

    /// What the director moves each frame is never what's saved: only the panel's own values.
    @Test func theDirectorsMovingValuesAreNotSaved() {
        let config = StandInConfig()
        let panel = model(config)
        panel.set(.topSpeed, 0.6)
        var director = Director(seed: 1)
        var direction: Direction?
        for frame in 0..<240 {
            direction = director.step(
                features: TestPattern.at(Double(frame) / 120), occupancy: 0.3, dt: 1.0 / 120,
                base: panel.effective)
        }
        #expect(direction?.value(of: .topSpeed).map(Double.init) != 0.6)
        panel.save()
        #expect(config.saved.current == ["topSpeed = 0.6"])
    }

    @Test func badSavedLinesAreDiscardedAndTheRestLoads() {
        let config = StandInConfig()
        config.saved = SavedTuning(
            current: ["alignment = 4", "nonsense = 1", "cohesion = 400", "trails = on"],
            presets: ["A": ["alignment = 400", "cohesion = 2"], " ": ["alignment = 1"]])
        let panel = model(config)
        let shown = panel.report
        #expect(panel.values.changes == [.trails, .alignment])
        #expect(panel.presetNames == ["A"])
        panel.loadPreset(named: "A")
        #expect(panel.values.changes == [.cohesion])
        #expect(shown.first == "The saved tuning couldn't use:")
        #expect(shown.count == 5, "\(shown)")
        #expect(shown.contains { $0.contains("nonsense") })
        #expect(shown.contains { $0.contains("preset A") && $0.contains("alignment") })
    }

    /// A hand-written, reordered or unusable config isn't rewritten when nothing changed, and
    /// the lines the panel can't use outlive a save of something else.
    @Test func anUnchangedTuningIsNeverWrittenAndUnusableLinesStay() {
        let config = StandInConfig()
        config.saved = SavedTuning(
            current: ["trailSeconds=0.4", "alignment = 4", "renamed = 1", "cohesion = 400"],
            presets: ["A": ["cohesion = 2", "gone = 3"], " B ": ["alignment = 1"]])
        let panel = model(config)
        panel.save()
        #expect(config.writes == 0)
        #expect(panel.presetNames == ["A", "B"])
        panel.set(.separation, 2)
        panel.save()
        #expect(config.writes == 1)
        #expect(
            config.saved.current == [
                "alignment = 4", "separation = 2", "trailSeconds = 0.4", "renamed = 1",
                "cohesion = 400",
            ])
        #expect(
            config.saved.presets == ["A": ["cohesion = 2", "gone = 3"], "B": ["alignment = 1"]])
        // Setting a parameter the kept line names drops the old line, so it isn't given twice.
        panel.set(.cohesion, 1)
        panel.save()
        #expect(config.saved.current.filter { $0.hasPrefix("cohesion") } == ["cohesion = 1"])
        // Set back to its default, the parameter's old unusable line doesn't come back.
        panel.reset(.cohesion)
        panel.save()
        #expect(!config.saved.current.contains { $0.hasPrefix("cohesion") }, "\(config.saved)")
        // A preset saved over has the current values only, not the old preset's kept lines.
        panel.savePreset(named: "A")
        #expect(config.saved.presets["A"]?.contains("gone = 3") == false)
    }

    @Test func savingOverAPresetSaysSo() {
        let panel = model()
        panel.savePreset(named: "Calm")
        #expect(panel.report.isEmpty)
        panel.set(.alignment, 3)
        panel.savePreset(named: " Calm ")
        #expect(panel.report == ["Replaced preset Calm."])
        #expect(panel.presetNames == ["Calm"])
    }

    @Test func aSaveTheConfigRefusesIsReportedAndRetried() {
        let config = StandInConfig()
        config.refuses = true
        let panel = model(config)
        panel.set(.alignment, 5)
        panel.save()
        #expect(panel.report.first?.contains("Couldn't save") == true)
        config.refuses = false
        panel.save()
        #expect(config.saved.current == ["alignment = 5"])
    }

    @Test func nothingSavedIsTheDefaults() {
        let panel = model()
        #expect(panel.values == TuningValues())
        #expect(panel.report.isEmpty)
    }

    @Test func launchSettingsAreNeverSaved() throws {
        var values = TuningValues()
        values[.alignment] = 2
        let panel = TuningPanelModel(overriding: values)
        panel.set(.cohesion, 1.5)
        panel.save()
        panel.paste("alignment = 2\ncohesion = 2")
        panel.savePreset(named: "Launch")
        panel.resetAll()
        panel.loadPreset(named: "Launch")
        #expect(panel.values[.alignment] == 2)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("visualizer-settings-\(UUID().uuidString)", isDirectory: true)
        let settings = folder.appendingPathComponent("settings.txt")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("alignment = 2\n".utf8).write(to: settings)
        #expect(try VisualizerSettings(contentsOf: settings).values == values)
        try Data("alignment = 2\nwhat = 1\n".utf8).write(to: settings)
        #expect(throws: TuningProblem.self) { try VisualizerSettings(contentsOf: settings) }
    }

    @Test func theSceneIsntCappedByDefault() {
        #expect(!TuningValues().isOn(.sceneCap))
    }

    @Test func holdingShowsTheDefaultsAndLettingGoTheTunedValues() {
        let panel = model()
        panel.set(.alignment, 20)
        panel.showsDefaults = true
        #expect(panel.effective == TuningValues())
        panel.showsDefaults = false
        #expect(panel.effective[.alignment] == 20)
    }

    @Test func holdingKeepsWhatRebuildsAtTheTunedValues() {
        let panel = model()
        panel.set(.alignment, 20)
        for tune in Tune.allCases where tune.isStructural { panel.set(tune, tune.range.upperBound) }
        panel.showsDefaults = true
        #expect(panel.effective[.alignment] == Tune.alignment.defaultValue)
        #expect(Tune.allCases.filter(\.isStructural).count == 4)
        for tune in Tune.allCases {
            let expected = tune.isStructural ? tune.range.upperBound : tune.defaultValue
            #expect(panel.effective[tune] == expected, "\(tune)")
        }
        #expect(panel.effective.particles(tier: 1) == panel.values.particles(tier: 1))
    }

    @Test func aStepIsTakenOnce() {
        let panel = model()
        #expect(!panel.takeStep())
        panel.stepOnce()
        #expect(panel.takeStep())
        #expect(!panel.takeStep())
    }

    @Test func theReadoutsAreThrottled() {
        let panel = model()
        #expect(panel.refreshDue(now: 1) == (true, true))
        #expect(panel.refreshDue(now: 1.05) == (false, false))
        #expect(panel.refreshDue(now: 1.1) == (false, true))
        #expect(panel.refreshDue(now: 1.3) == (true, true))
    }
}

@Suite(.largeStack) struct AudioShapingTests {
    static let loud = LiveFeatures(
        bands: SIMD16(repeating: 0.8), level: 0.8, onsets: SIMD3(1, 0, 0), isTapped: true)

    @Test func eachModeGivesItsSource() {
        var shaping = AudioShaping()
        #expect(
            shaping.features(live: Self.loud, mode: .live, smoothingSeconds: 0, dt: 0.01)
                == Self.loud)
        #expect(
            shaping.features(live: Self.loud, mode: .none, smoothingSeconds: 0, dt: 0.01)
                == .untapped)
        #expect(
            shaping.features(live: Self.loud, mode: .frozen, smoothingSeconds: 0, dt: 0.01)
                == Self.loud)
        #expect(
            shaping.features(live: .untapped, mode: .frozen, smoothingSeconds: 0, dt: 0.01)
                == Self.loud)
        let pattern = shaping.features(
            live: .untapped, mode: .pattern, smoothingSeconds: 0, dt: 0.5)
        #expect(pattern == TestPattern.at(0.5))
    }

    @Test func smoothingEasesTheLevelAndBandsButNotTheOnsets() {
        var shaping = AudioShaping()
        _ = shaping.features(live: .untapped, mode: .live, smoothingSeconds: 0.3, dt: 1.0 / 60)
        let next = shaping.features(
            live: Self.loud, mode: .live, smoothingSeconds: 0.3, dt: 1.0 / 60)
        #expect(next.level > 0 && next.level < 0.1)
        #expect(next.bands[0] < 0.1)
        #expect(next.onsets == Self.loud.onsets)
        var settled = next
        for _ in 0..<300 {
            settled = shaping.features(
                live: Self.loud, mode: .live, smoothingSeconds: 0.3, dt: 1.0 / 60)
        }
        #expect(abs(settled.level - 0.8) < 1e-3)
    }

    /// A kick on every beat at 120 BPM: the low onset peaks every half second, and the snare
    /// on every other beat.
    @Test func thePatternKicksAt120BPM() {
        #expect(TestPattern.at(10).onsets.x == 1)
        #expect(TestPattern.at(10.5).onsets.x == 1)
        #expect(TestPattern.at(10.25).onsets.x < 0.25)
        #expect(TestPattern.at(10.5).onsets.y == 1)
        #expect(TestPattern.at(11).onsets.y < 0.1)
        #expect(TestPattern.at(3).isTapped)
        #expect(TestPattern.at(1).bands != TestPattern.at(3).bands)
    }

    /// The last 8 beats of each 32-beat phrase have no kick and quiet low bands, and the
    /// phrase's first beat, the drop, is louder than the beats after it.
    @Test func thePatternHasABreakdownAndADrop() {
        let beat = TestPattern.beatSeconds
        let breakdown = TestPattern.at(24.25 * beat)
        let groove = TestPattern.at(20.25 * beat)
        #expect(breakdown.onsets.x == 0)
        #expect(breakdown.bands[0] < groove.bands[0] / 2)
        #expect(breakdown.level < groove.level)
        #expect(TestPattern.at(31.9 * beat).onsets.x == 0)
        let drop = TestPattern.at(32 * beat)
        #expect(drop.onsets.x == 1)
        #expect(drop.level > TestPattern.at(33 * beat).level)
        #expect(drop.bands[0] > TestPattern.at(33 * beat).bands[0])
    }

    /// Every parameter says what it does, in a sentence or two, and its row carries it.
    @MainActor @Test func everyParameterHasHelp() {
        let panel = TuningPanelModel(overriding: TuningValues())
        for tune in Tune.allCases {
            let help = panel.row(tune).help
            #expect(help == tune.help)
            #expect(help.count > 20 && help.hasSuffix("."), "\(tune.rawValue): \(help)")
            let sentences = help.split(separator: ". ").count
            #expect(sentences <= 3, "\(tune.rawValue) has \(sentences) sentences")
        }
    }

    /// A row the director moves shows its directed value; one it doesn't, or with the
    /// director off, shows none.
    @MainActor @Test func aRowShowsTheDirectorsLiveValue() {
        var direction = Direction(base: TuningValues())
        direction.topSpeed = 0.7123
        let live = TuningPanelModel.live(.topSpeed, in: direction)
        #expect(live == TuningPanelModel.Live(value: Double(Float(0.7123)), text: "0.712"))
        #expect(TuningPanelModel.live(.cohesion, in: direction) != nil)
        #expect(TuningPanelModel.live(.boundPull, in: direction) == nil)
        #expect(TuningPanelModel.live(.topSpeed, in: nil) == nil)
    }
}
