import Analysis
import Choreography
import Foundation

/// One discrete move the director made, for its survey (99v-a), named by what it is: a burst
/// and its reason, a comet, a change of look and its reason (`LookDirector.Reason`), a
/// takeover, a phrase's or an unclump's event, a planned swell, an entrance, a shock at a drop
/// or a contrast surge, a bar's accent, a camera cut, the start of a cut sequence or of an
/// eased view change, a macro-event and a field takeover coming in, a field's part and shake,
/// the flock gathering for a drop, a planned drop's move, and the camera zooming in or out.
struct SurveyMove: Equatable {
    var name: String
    var seconds: Double
    var detail: String

    /// The moves that come on every beat or bar, which say nothing of how the director
    /// answers a moment: a bar's accent, each cut of a running sequence, and a field
    /// takeover's part on each kick and shake on each bar.
    static let background: Set<String> = ["bar accent", cut, "field part", "field shake"]
    /// The names the report reads.
    static let cut = "cut"
    static let zoomIn = "zoom in"
    static let takeover = Formation.takeover.rawValue
    static let lookPrefix = "look for "
    static let burstPrefix = "burst: "
    static let dropMovePrefix = "drop move: "
}

/// Turns each frame of a director's run into its discrete moves, and keeps what the survey
/// reads around a moment: the camera's distance, the spread, the takeover and the kick, a
/// frame each.
struct MoveRecorder {
    /// A zoom is the camera's distance falling under `zoomIn` of what it was `zoomSeconds`
    /// before, or rising over `zoomOut` of it; another counts once it has come back within
    /// `rearm` of 1.
    static let zoomSeconds = 1.0
    static let zoomIn: Float = 0.75
    static let zoomOut: Float = 1.33
    static let rearm: Float = 0.9
    /// The preparation from which the flock counts as gathering for a drop.
    static let gathering: Float = 0.2

    /// What the survey reads of a frame.
    struct Frame {
        var distance: Float
        var spread: Float
        /// How much of the look is a takeover, which spreads the flock whole (`LookShape`).
        var takeover: Float
        var kick: Float
    }

    let framesPerSecond: Double
    let base: TuningValues
    private(set) var moves: [SurveyMove] = []
    private(set) var frames: [Frame] = []
    /// The look at each change of it, with its time, the first the track's.
    private(set) var looks: [(seconds: Double, look: Look)] = []
    private var last: DirectorTrace?
    private var lastMacro: Float = 0
    private var lastField: Float = 0
    private var zoomedIn = false
    private var zoomedOut = false

    init(framesPerSecond: Double, base: TuningValues = TuningValues()) {
        self.framesPerSecond = framesPerSecond
        self.base = base
    }

    /// The camera's distance from the flock's center in a frame of `direction`, framed as the
    /// renderer frames it (`FlockRendererUniforms`): the look's, a field form's views, the cut
    /// or push, and the formation's framing. Before the camera floor, which needs the GPU's
    /// measure of the flock's reach, and an eye's own distance.
    static func distance(_ direction: Direction, base: TuningValues) -> Float {
        let shape = direction.look.shape
        let organic = direction.shapeOrganic
        let look = CameraFraming.lookDistance(
            DirectedTuning(base: base, direction: direction), shape: shape, organic: organic)
        let form = CameraFraming.formDistance(
            look: look, formRadius: organic.formRadius(sphereRadius: FlockSpace.sphereRadius),
            radii: organic.formRadii, follow: organic.follow)
        return form * direction.camera.distance
            * CameraFraming.active(
                shape: shape, formationPull: direction.ambience.formationPull, organic: organic
            ).distanceScale
    }

    mutating func record(seconds: Double, direction: Direction, trace: DirectorTrace) {
        func move(_ name: String, _ detail: String = "") {
            moves.append(SurveyMove(name: name, seconds: seconds, detail: detail))
        }
        if direction.burst > 0 {
            let name =
                if case .burst? = direction.event {
                    direction.event!.description
                } else {
                    SurveyMove.burstPrefix + "?"
                }
            move(name, String(format: "%.2f", direction.burst))
        }
        if direction.comet > 0 { move("comet", direction.event?.description ?? "") }
        if trace.lookChanges != last?.lookChanges ?? 0 || looks.isEmpty {
            looks.append((seconds, trace.look))
            if last != nil {
                move(SurveyMove.lookPrefix + trace.lookReason.rawValue, Self.label(trace.look))
                if trace.look.formation == .takeover { move(SurveyMove.takeover) }
            }
        }
        switch direction.event {
        case .phrase?, .unclump?, .swell?: move(direction.event!.description)
        case .entrance? where direction.burst == 0: move(direction.event!.description)
        case .bar?: move("bar accent")
        default: break
        }
        if direction.shock > 0, direction.event != .bar {
            move(
                direction.event == .cue(.drop) ? "drop shock" : "contrast shock",
                String(format: "%.2f", direction.shock))
        }
        if direction.camera.cut { move(SurveyMove.cut) }
        if trace.dropMoves != last?.dropMoves ?? 0, let picked = trace.dropMove {
            move(SurveyMove.dropMovePrefix + picked.rawValue)
        }
        if trace.cameraSequence, last?.cameraSequence == false { move("camera sequence") }
        if trace.cameraTween, last?.cameraTween == false { move("camera ease") }
        let present = CauseRecorder.presentWeight
        if direction.macro.weight > present, lastMacro <= present {
            move("macro: \(direction.macro.kind.name)")
        }
        if direction.field.weight > present, lastField <= present {
            move("field: \(direction.field.kind.name)")
        }
        (lastMacro, lastField) = (direction.macro.weight, direction.field.weight)
        if direction.field.part > 0 { move("field part") }
        if direction.field.shake > 0 { move("field shake") }
        if trace.preparation > Self.gathering, (last?.preparation ?? 0) <= Self.gathering {
            move("build gather")
        }
        let distance = Self.distance(direction, base: base)
        frames.append(
            Frame(
                distance: distance, spread: direction.spread,
                takeover: direction.look.shape.takeover, kick: direction.kick))
        let back = frames.count - 1 - Int(Self.zoomSeconds * framesPerSecond)
        if back >= 0 {
            let ratio = distance / max(frames[back].distance, 1e-6)
            if ratio < Self.zoomIn, !zoomedIn {
                zoomedIn = true
                move(SurveyMove.zoomIn, String(format: "to %.2f in 1 s", ratio))
            } else if ratio > Self.rearm {
                zoomedIn = false
            }
            if ratio > Self.zoomOut, !zoomedOut {
                zoomedOut = true
                move("zoom out", String(format: "to %.2f in 1 s", ratio))
            } else if ratio < 1 / Self.rearm {
                zoomedOut = false
            }
        }
        last = trace
    }

    /// The frame at `seconds`, held to the run.
    func frame(at seconds: Double) -> Frame? {
        guard !frames.isEmpty else { return nil }
        return frames[min(max(Int(seconds * framesPerSecond) - 1, 0), frames.count - 1)]
    }

    /// The look on screen at `seconds`.
    func look(at seconds: Double) -> Look? {
        looks.last { $0.seconds <= seconds }?.look ?? looks.first?.look
    }

    /// A look's formation, palette and camera.
    static func label(_ look: Look) -> String {
        "\(look.formation.rawValue)/\(look.palette.rawValue)/\(look.camera.rawValue)"
    }
}
