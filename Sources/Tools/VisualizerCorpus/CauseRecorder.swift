import Analysis
import Choreography
import Foundation

/// Turns each frame's direction into the causes it holds (ADR 0273): instants as they fire,
/// states as they come on and go off. A render that steps the director records with it too, so
/// its causes are the ones its own director meant.
struct CauseRecorder {
    /// The change in the director's light, in stops over an eighth of a second, that counts.
    static let lightStops: Float = 0.25
    /// The strobe a look asks for over its resting 1 that counts.
    static let strobeOver: Float = 0.05
    /// The weight a macro-event or takeover counts from.
    static let presentWeight: Float = 0.05
    /// The kick weight and shock scale a hit counts from.
    static let hitWeight: Float = 0.05

    /// The pump's depth that counts: a tenth more light on the beat.
    static let pumpOver: Float = 0.1

    private(set) var causes: [Cause] = []
    private let lightFrames: Int
    private let base: TuningValues
    private var states: [Cause.Kind: (start: Double, detail: String, peak: Float)] = [:]
    private var lights: [Float] = []
    private var lastKick: Float = 0
    private var lastOnsets = SIMD3<Float>.zero
    /// The seconds each group last started a shock.
    private var lastShocks = SIMD3<Double>(repeating: -.infinity)
    private var lastPhase: Float = 0

    /// A recorder for a director stepped at `framesPerSecond` with the panel's `base`.
    init(framesPerSecond: Double, base: TuningValues = TuningValues()) {
        lightFrames = max(Int(framesPerSecond / 8), 1)
        self.base = base
    }

    /// The most the beat pump multiplies the particles' brightness by on a beat, less 1, as the
    /// renderer reads it: the beat pulse, the kick's hardness and the director's share of it,
    /// and the look's strobe, held to the director's most.
    func pumpDepth(_ direction: Direction) -> Float {
        let t = DirectedTuning(base: base, direction: direction)
        return Direction.pump(
            t.float(.beatPulse) * t.float(.kickHardness) * direction.kick * direction.look.strobe,
            most: direction.pumpMost) * direction.pumpGate
    }

    /// The frame at `seconds`: the features the director heard, what it gave, its trace, and
    /// whether a look started this frame, with its label.
    mutating func record(
        seconds: Double, features: LiveFeatures, direction: Direction, trace: DirectorTrace,
        lookStarted: String?
    ) {
        func instant(_ kind: Cause.Kind, _ detail: String) {
            causes.append(Cause(start: seconds, end: seconds, kind: kind, detail: detail))
        }
        if direction.burst > 0 {
            let reason =
                if case .burst(let reason)? = direction.event { reason.rawValue } else { "" }
            instant(.burst, String(format: "%@ %.2f", reason, direction.burst))
        }
        if direction.comet > 0 { instant(.comet, String(format: "%.2f", direction.comet)) }
        if direction.camera.cut { instant(.camera, "cut") }
        switch direction.event {
        case .entrance?, .swell?, .cue?: instant(.planned, direction.event?.description ?? "")
        case .phrase?, .unclump?: instant(.phrase, direction.event?.description ?? "")
        case .bar?: instant(.accent, Director.Event.bar.description)
        default: break
        }
        let kick = direction.lowOnset ?? features.onsets[0]
        if DirectorTrace.isOnset(kick, after: lastKick), direction.kick > Self.hitWeight {
            instant(.hit, String(format: "%.2f", direction.kick))
        }
        // The pump follows the low onset the renderer reads: the beat clock's ticks while it is
        // locked, and each low onset, the heard kick's or the band's, while it isn't.
        let locked = trace.isLocked && direction.lowOnset != nil
        let ticked = locked && trace.beatPhase < lastPhase
        if ticked || (!trace.isLocked && DirectorTrace.isOnset(kick, after: lastKick)) {
            let depth = pumpDepth(direction)
            if depth >= Self.pumpOver { instant(.pump, String(format: "%.2f", depth)) }
        }
        lastPhase = trace.beatPhase
        lastKick = kick
        // As the renderer's shocks follow them: a group's onset within its gap of the last
        // shock it started starts none.
        for (group, name) in [(1, "mid"), (2, "high")]
        where DirectorTrace.isOnset(features.onsets[group], after: lastOnsets[group])
            && direction.shockScale > Self.hitWeight
            && seconds - lastShocks[group] >= Double(FlockEvents.minorGapSeconds) - 1e-6
        {
            instant(.shock, String(format: "%@ %.2f", name, direction.shockScale))
            lastShocks[group] = seconds
        }
        lastOnsets = features.onsets
        if direction.hatSparkle > 0 {
            instant(.sparkle, String(format: "%.2f", direction.hatSparkle))
        }
        if let lookStarted {
            close(.look, at: seconds)
            states[.look] = (seconds, lookStarted, 0)
        } else if trace.lookProgress >= 1 {
            close(.look, at: seconds)
        }
        state(.strobe, direction.look.strobe - 1 > Self.strobeOver, seconds, direction.look.strobe)
        state(
            .macro, direction.macro.weight > Self.presentWeight, seconds, direction.macro.weight,
            direction.macro.kind.name)
        state(
            .takeover, direction.field.weight > Self.presentWeight, seconds, direction.field.weight,
            direction.field.kind.name)
        let stops = log2(max(direction.light, 1e-6))
        lights.append(stops)
        if lights.count > lightFrames + 1 { lights.removeFirst() }
        let moved = stops - lights[0]
        state(.light, abs(moved) > Self.lightStops, seconds, moved)
    }

    /// Closes every state still on at `seconds`, the track's end, and puts the causes in time
    /// order.
    mutating func finish(at seconds: Double) {
        for kind in Cause.Kind.allCases { close(kind, at: seconds) }
        causes.sort {
            $0.start != $1.start ? $0.start < $1.start : $0.kind.rawValue < $1.kind.rawValue
        }
    }

    /// A state on while `on`, its peak `value` by size kept for its detail.
    private mutating func state(
        _ kind: Cause.Kind, _ on: Bool, _ seconds: Double, _ value: Float, _ detail: String = ""
    ) {
        guard on else { return close(kind, at: seconds) }
        if let open = states[kind] {
            if abs(value) > abs(open.peak) { states[kind] = (open.start, detail, value) }
        } else {
            states[kind] = (seconds, detail, value)
        }
    }

    private mutating func close(_ kind: Cause.Kind, at seconds: Double) {
        guard let open = states.removeValue(forKey: kind) else { return }
        let detail =
            switch kind {
            case .look: open.detail
            case .light: String(format: "%+.2f stops", open.peak)
            default:
                (open.detail.isEmpty ? "" : open.detail + " ") + String(format: "%.2f", open.peak)
            }
        causes.append(Cause(start: open.start, end: seconds, kind: kind, detail: detail))
    }
}
