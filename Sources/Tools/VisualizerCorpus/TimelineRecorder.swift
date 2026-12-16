import Analysis
import Choreography
import Foundation

/// What a timeline run keeps of each frame for the scorecard and the moments (ADR 0273): the
/// showings of shapes, who led the hue, the looks and bursts, and a few values ten times a
/// second.
struct TimelineRecorder {
    /// The formations with no place of their own to read: the flock, the ribbons, a field and a
    /// takeover. Every other formation is a shape.
    static let unshaped: Set<Formation> = [.director, .ribbons, .field, .takeover]
    /// A showing counts once it held this many beats (99u's Time on shape).
    static let countedBeats: Float = 8
    /// The beat a showing is counted in while no tempo is locked.
    static let restingBeatSeconds: Float = 0.5
    /// A shape counts as formed, with no measure of its particles, once its weight is this.
    static let formedWeight: Float = 0.9
    static let seriesPerSecond = 10.0
    static let rowsPerSecond = 2.0

    /// One showing of a shape: from its look's start to the next, held until a burst, a comet,
    /// a cut, a macro-event or a takeover broke it; formed `toForm` seconds after its start,
    /// nil if it never was.
    struct Showing: Equatable {
        var formation: Formation
        var start: Double
        var end: Double
        var held: Double
        var beatSeconds: Float
        var toForm: Double?
        var counted: Bool { Float(held) >= TimelineRecorder.countedBeats * beatSeconds }
        /// The seconds it held formed (99u's Time on shape).
        var formed: Double { toForm.map { max(held - $0, 0) } ?? 0 }
    }

    /// The hue's drivers: the melody's palette, the key's pull, or the look's own palette.
    enum HueLead: String, CaseIterable {
        case melody, key, look
    }

    /// The values kept ten times a second.
    struct Point {
        var seconds: Double
        var intensity: Float
        var mids: Float
        var spinRate: Float
        /// The shape library's weight in the look, 0 to 1 (ADR 0260).
        var shapeWeight: Float
        var hueLead: HueLead
        var look: String
        /// Who the lead voice says leads each channel (`leads(_:)`).
        var leads: String
        /// The frame's focus figure as the renderer last counted it, nil with no GPU.
        var focus: FocusFigure?
    }

    let framesPerSecond: Double
    private(set) var showings: [Showing] = []
    private(set) var looks: [(seconds: Double, label: String)] = []
    private(set) var bursts: [(seconds: Double, reason: String)] = []
    private(set) var hueSeconds: [HueLead: Double] = [:]
    private(set) var points: [Point] = []
    private(set) var rows: [String] = [Self.rowHeader]
    private(set) var formations: Set<Formation> = []
    private(set) var palettes: Set<Palette> = []
    private var open: Showing?
    private var broken = false
    private var last: DirectorTrace?
    private var frame = 0

    static let rowHeader =
        "time\tint\tfast\tcalm\thard\tbpm\tlock\tbreak\tformation\tpalette\tstrobe\tlight\tkick\thue"
        + "\tleads\tgini\tdark\tcompact\t" + cameraHeader

    /// The camera's columns and the director's values that move it or the flock's size: a
    /// drop's release and a build's rise, a drop's compression, the takeover's weight, the
    /// macro-event's and the director's spread.
    static let cameraHeader =
        CameraReading.header + "\trelease\trise\tcompress\ttakeover\tmacro\tspread"

    init(framesPerSecond: Double) {
        self.framesPerSecond = framesPerSecond
    }

    /// Each channel's lead as `channel:driver`, `-` for the director's own.
    static func leads(_ voice: LeadVoice) -> String {
        LeadVoice.Channel.allCases.map { "\($0.label):\(voice.lead(of: $0)?.label ?? "-")" }
            .joined(separator: " ")
    }

    static func label(_ trace: DirectorTrace) -> String {
        "\(trace.formation.rawValue)/\(trace.palette.rawValue)"
    }

    /// Whether `trace` starts a look after `last`: the formation or palette changed, or the
    /// look's ease began again.
    static func startsLook(_ trace: DirectorTrace, after last: DirectorTrace?) -> Bool {
        guard let last else { return true }
        return trace.formation != last.formation || trace.palette != last.palette
            || trace.lookProgress < last.lookProgress
    }

    /// The frame at `seconds`; returns the look's label when one started. `formed` says
    /// whether the shape's particles sit on it, measured on the GPU; without it a shape is
    /// formed once its weight reaches `formedWeight`. `focus` is the frame's focus figure as
    /// the renderer last counted it, nil with no GPU; `camera` the frame's camera, nil for a
    /// run that reads none.
    mutating func record(
        seconds: Double, direction: Direction, trace: DirectorTrace, formed: Bool? = nil,
        focus: FocusFigure? = nil, camera: CameraReading? = nil
    ) -> String? {
        frame += 1
        let dt = 1 / framesPerSecond
        let started = Self.startsLook(trace, after: last) ? Self.label(trace) : nil
        last = trace
        let beat = trace.isLocked && trace.bpm > 0 ? 60 / trace.bpm : Self.restingBeatSeconds
        if let started {
            looks.append((seconds, started))
            closeShowing(at: seconds)
            if !Self.unshaped.contains(trace.formation) {
                open = Showing(
                    formation: trace.formation, start: seconds, end: seconds, held: 0,
                    beatSeconds: beat, toForm: nil)
                broken = false
            }
        }
        if direction.burst > 0 {
            let reason =
                if case .burst(let reason)? = direction.event { reason.rawValue } else { "" }
            bursts.append((seconds, reason))
        }
        if var showing = open, !broken {
            if direction.burst > 0 || direction.comet > 0 || direction.camera.cut
                || direction.macro.weight > Director.hidingWeight
                || direction.field.weight > Director.hidingWeight
            {
                broken = true
            } else {
                showing.held = seconds - showing.start
                showing.beatSeconds = beat
                let weight = direction.look.shape.shapes.weights.sum()
                if showing.toForm == nil, showing.formation.isLibraryShape,
                    formed ?? (weight >= Self.formedWeight)
                {
                    showing.toForm = showing.held
                }
                open = showing
            }
        }
        formations.insert(trace.formation)
        palettes.insert(trace.palette)
        let lead: HueLead =
            trace.palette == .melody ? .melody : trace.keyPull > 0.5 ? .key : .look
        hueSeconds[lead, default: 0] += dt
        let every = Int(framesPerSecond / Self.seriesPerSecond)
        if frame % max(every, 1) == 0 {
            points.append(
                Point(
                    seconds: seconds, intensity: trace.intensity, mids: trace.mids,
                    spinRate: trace.spinRate,
                    shapeWeight: direction.look.shape.shapes.weights.sum(), hueLead: lead,
                    look: Self.label(trace), leads: Self.leads(trace.leads), focus: focus))
        }
        if frame % max(Int(framesPerSecond / Self.rowsPerSecond), 1) == 0 {
            rows.append(
                Self.row(
                    seconds, direction: direction, trace: trace, lead: lead, focus: focus,
                    camera: camera))
        }
        return started
    }

    mutating func finish(at seconds: Double) {
        closeShowing(at: seconds)
    }

    private mutating func closeShowing(at seconds: Double) {
        guard var showing = open else { return }
        showing.end = seconds
        if !broken { showing.held = seconds - showing.start }
        showings.append(showing)
        open = nil
    }

    private static func row(
        _ seconds: Double, direction: Direction, trace: DirectorTrace, lead: HueLead,
        focus: FocusFigure?, camera: CameraReading?
    ) -> String {
        let figures =
            focus.map { String(format: "%.3f\t%.3f\t%.3f", $0.gini, $0.dark, $0.compact) }
            ?? "-\t-\t-"
        return String(
            format:
                "%.1f\t%.2f\t%.2f\t%.2f\t%.2f\t%.1f\t%@\t%@\t%@\t%@\t%.2f\t%+.2f\t%.2f\t%@\t%@\t%@",
            seconds, trace.intensity, trace.fast, trace.traits.calm, trace.traits.hardness,
            trace.bpm, trace.isLocked ? "L" : "-", trace.isBreakdown ? "B" : "-",
            trace.formation.rawValue, trace.palette.rawValue, direction.look.strobe,
            log2(max(direction.light, 1e-6)), direction.kick, lead.rawValue, leads(trace.leads),
            figures) + "\t" + cameraColumns(direction, camera: camera)
    }

    /// `camera`'s columns and `direction`'s that move it, in `cameraHeader`'s order.
    static func cameraColumns(_ direction: Direction, camera: CameraReading?) -> String {
        (camera?.columns ?? CameraReading.none)
            + String(
                format: "\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f", direction.release,
                direction.rise, direction.compression, direction.look.shape.takeover,
                direction.macro.weight, direction.spread)
    }
}
