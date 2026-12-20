import Foundation
import Log

private let logger = moduleLogger()

/// The tuning panel's logic, with no AppKit (ADR 0245): the values the visualizer draws with,
/// their rows built from the registry, Copy and Paste Settings, the presets, the A/B hold,
/// pause and step, and when the readouts are due. One lives as long as the app, so the values
/// outlast the window, and the player's config keeps them across launches (ADR 0248).
@MainActor
package final class TuningPanelModel {
    /// How often the readouts' text changes, and how often the chart and meters redraw, so
    /// updating them costs little each frame.
    static let textSeconds = 0.25
    static let chartSeconds = 1.0 / 15
    /// The most problems the panel lists at once.
    static let shownProblems = 8
    static let copyHeader = "# Visualizer tuning: the values that differ from the defaults"
    /// How long after the last change the values are saved, so a slider's drag writes the
    /// config once, not each frame.
    static let saveDelaySeconds = 1.0

    /// The panel's sections: each group with its parameters, in the registry's order.
    package struct Section {
        package var group: Tune.Group
        package var tunes: [Tune]
    }

    package static let sections: [Section] = Tune.Group.allCases.map { group in
        Section(group: group, tunes: Tune.allCases.filter { $0.group == group })
    }

    package private(set) var values: TuningValues
    package private(set) var presets: [String: TuningValues]
    /// While true, the visualizer draws with the defaults, to compare.
    package var showsDefaults = false
    package var isPaused = false
    private var stepPending = false
    /// What the panel says went wrong last: lines that a paste couldn't use, saved values that
    /// were discarded or didn't save.
    package private(set) var report: [String] = []
    /// Called after the values, the presets or the report change, for the panel to show them.
    package var changed: () -> Void = {}
    /// Writes the values and presets to the player's config; nil while the values came from
    /// `--visualizer-settings`, which mustn't overwrite the owner's own.
    private let write: ((SavedTuning) throws -> Void)?
    /// Runs the debounced save after a wait; tests run it when they choose.
    private let runAfter: (Double, @escaping @MainActor () -> Void) -> Void
    /// What was last saved or loaded, as a save would write it, so an unchanged set isn't
    /// written again.
    private var saved: SavedTuning
    /// The saved lines the panel can't use, written back with each save rather than lost.
    private var kept = SavedTuning()
    private var saveScheduled = false
    private var lastText: Double?
    private var lastChart: Double?

    /// The values and presets the config gave; a line that can't be used is logged and listed
    /// in the panel, kept for the next save when another build might use it, and the rest
    /// loads. `write` saves them back.
    package init(
        saved: SavedTuning, write: @escaping (SavedTuning) throws -> Void,
        runAfter: @escaping (Double, @escaping @MainActor () -> Void) -> Void = { seconds, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                MainActor.assumeIsolated { work() }
            }
        }
    ) {
        self.write = write
        self.runAfter = runAfter
        let read = saved.read()
        values = read.current
        presets = read.presets
        kept = read.kept
        self.saved = SavedTuning(current: read.current, presets: read.presets, kept: read.kept)
        for line in read.discarded {
            logger.error("couldn't use from the saved visualizer tuning: \(line, privacy: .public)")
        }
        report = Self.listed(read.discarded, heading: "The saved tuning couldn't use")
    }

    /// `values`, sent with the launch, which nothing saves.
    package init(overriding values: TuningValues) {
        write = nil
        runAfter = { _, _ in }
        saved = SavedTuning()
        self.values = values
        presets = [:]
    }

    /// What the visualizer draws with now: while the defaults are shown, the tuned values of the
    /// structural parameters, so a hold doesn't rebuild the particles.
    package var effective: TuningValues {
        showsDefaults ? values.asDefaultsKeepingStructure : values
    }

    package var presetNames: [String] { presets.keys.sorted() }

    package func isChanged(_ tune: Tune) -> Bool { values.changes.contains(tune) }

    /// The rows the panel's search for `query` and Changed Only show, by section in order,
    /// leaving out a section with none: a parameter whose label or identifier holds the query,
    /// or all of a section whose title does, ignoring case and accents; with `changedOnly`, only
    /// those that differ from their defaults. A query of spaces matches every row.
    package func shown(matching query: String, changedOnly: Bool) -> [Section] {
        let query = query.trimmingCharacters(in: .whitespaces)
        func holds(_ text: String) -> Bool {
            query.isEmpty
                || text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return Self.sections.compactMap { section in
            let whole = holds(section.group.rawValue)
            let tunes = section.tunes.filter {
                (whole || holds($0.label) || holds($0.rawValue)) && (!changedOnly || isChanged($0))
            }
            return tunes.isEmpty ? nil : Section(group: section.group, tunes: tunes)
        }
    }

    /// How many of `section`'s parameters differ from their defaults, for its title.
    package func changedCount(in section: Section) -> Int { section.tunes.filter(isChanged).count }

    /// What a parameter's row shows.
    package struct Row: Equatable {
        package var tune: Tune
        /// The label, with the unit in parentheses.
        package var label: String
        package var value: Double
        package var text: String
        package var isChanged: Bool
        /// What the parameter does, for the row's question mark and tooltip.
        package var help: String
    }

    package func row(_ tune: Tune) -> Row {
        var label = tune.label
        if case .number(_, _, let unit) = tune.kind, !unit.isEmpty { label += " (\(unit))" }
        return Row(
            tune: tune, label: label, value: values[tune], text: values.text(of: tune),
            isChanged: isChanged(tune), help: tune.help)
    }

    /// What a row the director moves shows beside its base value (ADR 0247): the value the
    /// director gives it this frame, where the slider's marker goes, and as text; nil with the
    /// director off or for a parameter it doesn't move.
    package struct Live: Equatable {
        package var value: Double
        package var text: String
    }

    package static func live(_ tune: Tune, in direction: Direction?) -> Live? {
        guard let value = direction?.value(of: tune) else { return nil }
        return Live(value: Double(value), text: String(format: "%.3g", value))
    }

    package func set(_ tune: Tune, _ value: Double) {
        values[tune] = value
        forgetKept(tune)
        saveSoon()
        changed()
    }

    /// A value typed in a field; one that isn't a value of `tune` is reported and changes
    /// nothing.
    package func set(_ tune: Tune, text: String) {
        switch TuningValues.value(text, of: tune) {
        case .success(let value):
            values[tune] = value
            forgetKept(tune)
            report = []
            saveSoon()
        case .failure(let problem):
            report = [problem.description]
        }
        changed()
    }

    package func reset(_ tune: Tune) {
        values[tune] = tune.defaultValue
        forgetKept(tune)
        saveSoon()
        changed()
    }

    package func resetAll() {
        values = TuningValues()
        kept.current = []
        report = []
        save()
        changed()
    }

    /// Loads `scene` over the defaults, as a preset loads.
    package func load(_ scene: TestScene) {
        values = scene.values(keeping: values)
        kept.current = []
        report = []
        save()
        changed()
    }

    /// Raises the levers that wait on the owner's try to their tops, over the values as they are.
    package func raiseNewLevers() {
        values = NewLevers.values(over: values)
        report = []
        save()
        changed()
    }

    /// Copy Settings' text: the changed values, then the readouts.
    package func copyText(_ readouts: TuningReadouts) -> String {
        ([Self.copyHeader] + values.lines + [readouts.summary]).joined(separator: "\n") + "\n"
    }

    /// Paste Settings: the values of `text`'s lines over the defaults (a value the text doesn't
    /// list returns to its default, as Copy Settings writes only what differs), the lines it
    /// couldn't use reported, the rest applied. Text with no usable line, such as a URL or
    /// prose, is reported and changes nothing.
    package func paste(_ text: String) {
        let (parsed, problems, applied) = TuningValues.read(text)
        guard applied > 0 else {
            report =
                ["Paste Settings found no \"identifier = value\" line, so nothing changed."]
                + Self.listed(problems.map(\.description), heading: "It skipped")
            changed()
            return
        }
        values = parsed
        kept.current = []
        report = Self.listed(problems.map(\.description), heading: "Paste Settings skipped")
        save()
        changed()
    }

    package func savePreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            report = ["A preset needs a name."]
            changed()
            return
        }
        let replaced = presets[trimmed] != nil
        presets[trimmed] = values
        kept.presets[trimmed] = nil
        report = replaced ? ["Replaced preset \(trimmed)."] : []
        save()
        changed()
    }

    package func loadPreset(named name: String) {
        guard let preset = presets[name] else {
            report = ["There's no preset named \(name)."]
            changed()
            return
        }
        values = preset
        report = []
        save()
        changed()
    }

    package func deletePreset(named name: String) {
        presets[name] = nil
        kept.presets[name] = nil
        save()
        changed()
    }

    /// Drops the kept line for `tune`, which the user has now set: set back to its default,
    /// the old line would otherwise come back with the next save.
    private func forgetKept(_ tune: Tune) {
        kept.current.removeAll { SavedTuning.identifier(of: $0) == tune.rawValue }
    }

    /// Saves after `saveDelaySeconds` with no other change, for a slider's drag.
    private func saveSoon() {
        guard write != nil, !saveScheduled else { return }
        saveScheduled = true
        runAfter(Self.saveDelaySeconds) { [weak self] in
            guard let self, saveScheduled else { return }
            save()
        }
    }

    /// Writes the current values and the presets to the config now, unless they're what was
    /// last saved, reporting a failure.
    package func save() {
        saveScheduled = false
        guard let write else { return }
        let next = SavedTuning(current: values, presets: presets, kept: kept)
        guard next != saved else { return }
        do {
            try write(next)
            saved = next
        } catch {
            logger.error("couldn't save the visualizer tuning: \(error, privacy: .public)")
            report = ["Couldn't save the tuning to the config: \(error)"]
            changed()
        }
    }

    /// Shows `problem`, which happened outside the panel, such as particles that couldn't be
    /// made.
    package func reportProblem(_ problem: String) {
        report = [problem]
        changed()
    }

    package func stepOnce() {
        stepPending = true
    }

    /// Whether a step was asked for since the last call.
    package func takeStep() -> Bool {
        defer { stepPending = false }
        return stepPending
    }

    /// Which of the readouts to redraw for a frame drawn at `now`.
    package func refreshDue(now: Double) -> (text: Bool, chart: Bool) {
        let text = lastText.map { now - $0 >= Self.textSeconds } ?? true
        let chart = lastChart.map { now - $0 >= Self.chartSeconds } ?? true
        if text { lastText = now }
        if chart { lastChart = now }
        return (text, chart)
    }

    /// `problems` under `heading`, at most `shownProblems` of them and a count of the rest.
    package static func listed(_ problems: [String], heading: String) -> [String] {
        guard !problems.isEmpty else { return [] }
        let shown = problems.prefix(shownProblems)
        let more = problems.count - shown.count
        return ["\(heading):"] + shown + (more > 0 ? ["and \(more) more"] : [])
    }
}
