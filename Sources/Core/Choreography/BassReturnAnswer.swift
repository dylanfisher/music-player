import Analysis

/// The director's answer to a bass return (ADR 0437): the bass and the beat coming back after a
/// thinned-out stretch, which the deep map reads where no drop is (`BassReturns`). Planned
/// from the map as a drop is, so it is answered on its beat, not a heard moment late, but with
/// no build before it: a build's gather and push-in turned Chubrub's open strands into a fogged
/// ball before the bass came back. Answered with the kick's own forces: a kick wave on the
/// beat and the kick pushing harder over the next two bars, with the light lifted the same
/// way. No burst, no release, no camera move: a
/// return is a lighter moment than a drop, and the kick's push is the answer that moves each
/// particle its own way.
extension SongPlan {
    /// A bass return the director answers: its beat and its size, 0 to 1; whether a light
    /// burst comes with it, and what came back (`layerReturns(of:events:)`).
    struct BassReturn: Equatable {
        enum Part: String {
            case bass = "bass return"
            case drumsLayer = "drums return"
            case bassLayer = "bass layer return"
        }

        var seconds: Double
        var size: Float
        var burst = false
        var part = Part.bass
    }

    /// The size of a return the deep map is least sure of, and of one it is sure of.
    static let bassReturnSizes: ClosedRange<Float> = 0.35...0.7

    /// The bass returns of `map`'s deep map, sized by how sure each is, but none within a bar
    /// of a planned event or a fake drop, which answer the same moment.
    static func bassReturns(of map: SongMap, events: [Event]) -> [BassReturn] {
        guard let deep = map.deep else { return [] }
        let bar = (map.beats?.beatSeconds ?? 0.5) * Double(deep.bars?.beatsPerBar ?? 4)
        return deep.moments.filter { moment in
            moment.kind == .bassReturn
                && !events.contains { abs($0.seconds - moment.seconds) <= bar }
        }.map { moment in
            BassReturn(
                seconds: moment.seconds,
                size: bassReturnSizes.lowerBound
                    + (bassReturnSizes.upperBound - bassReturnSizes.lowerBound)
                    * moment.confidence)
        }
    }

    /// The bass return the position crossed from `reached` to `seconds`, the last if several.
    func bassReturn(from reached: Double, to seconds: Double) -> BassReturn? {
        score.bassReturns.last { $0.seconds > reached && $0.seconds <= seconds }
    }
}

/// The beats after a bass return's beat (ADR 0437), where the kick pushes harder, as after a
/// drop's burst (`AfterDrop`) but for half as long and at most `SongPlan.layerReturnSizes`'
/// top (ADR 0458): a share falling from the return's size to 0 over `beats`, smooth at both ends, and the
/// light lifted by `light` of it, eased in over `lightInBeats`. The kick's throw, which moves
/// each particle its own way (ADR 0438), is lifted by `throwLift` of the share, so the return
/// reads in the body's grain rather than as the wave's swell of the whole cloud (ADR 0450).
struct BassReturnLift {
    static let beats: Float = 8
    static let light: Float = 0.25
    static let throwLift: Float = 5
    static let lightInBeats: Float = 0.5

    /// A return the plan fired this step, waiting for the drums' stage to answer it.
    private(set) var pending: SongPlan.BassReturn?
    private(set) var size: Float = 0
    private(set) var beatsSince = Float.infinity

    mutating func fired(_ back: SongPlan.BassReturn) { pending = back }

    /// Starts the pending return at `size`, or drops it at 0; returns whether one started.
    mutating func start(size: Float) -> Bool {
        defer { pending = nil }
        guard pending != nil, size > 0 else { return false }
        self.size = size
        beatsSince = 0
        return true
    }

    mutating func step(dt: Float, beat: Float) {
        if dt > 0 { beatsSince += dt / beat }
    }

    var share: Float { size * (1 - TrackCharacter.smooth(beatsSince, 0...Self.beats)) }

    /// What the kick's throw is multiplied by.
    var throwFactor: Float { 1 + Self.throwLift * share }

    /// What the light is multiplied by.
    var lightLift: Float {
        1 + Self.light * share * TrackCharacter.smooth(beatsSince, 0...Self.lightInBeats)
    }
}

extension Director {
    /// A layer return's light burst at its full size, against a planned drop's 1 or more.
    static let layerReturnBurst: Float = 0.35

    /// Hands a bass return the plan fired this step to the drums' stage, which answers it
    /// (`answerBassReturn`). Not while idle.
    mutating func noteBassReturn(_ back: SongPlan.BassReturn?) {
        guard let back, !isIdle else { return }
        afterDrop.bassReturn.fired(back)
    }

    /// Answers a pending bass return on `direction`: its lift starts at its size times Bass
    /// Return and one less the calm, and the kick's wave fires on its beat; none within
    /// `CameraCuts.afterBurstBeats` of a burst or comet, nor within a bar of a comeback
    /// (`Comeback`), which answer the same moment (rule 8). Then the light's lift. Returns
    /// whether the kick's wave fires for it.
    mutating func answerBassReturn(_ direction: inout Direction, base: TuningValues, beat: Float)
        -> Bool
    {
        let pending = afterDrop.bassReturn.pending
        let calmed =
            direction.burst > 0 || direction.comet > 0
            || sinceBurst < CameraCuts.afterBurstBeats * beat
            || pending.map {
                comesBack(within: Double(Float(Self.barBeats) * beat), of: $0.seconds, base)
            } == true
        let size = (pending?.size ?? 0) * base.float(.bassReturn) * (1 - shown.calm)
        let started = afterDrop.bassReturn.start(size: calmed ? 0 : size)
        let bursts =
            started && pending.map { $0.burst && !drumsEnter(near: $0.seconds, base) } == true
        if let pending {
            note(
                started
                    ? String(
                        format: "%@, size %.2f%@", pending.part.rawValue,
                        afterDrop.bassReturn.size, bursts ? ", light burst" : "")
                    : String(
                        format: "%@ at %.1f s under a larger answer", pending.part.rawValue,
                        pending.seconds
                    ))
        }
        // A layer return in an intense part bursts lightly, and counts as a burst for rule 8.
        if bursts {
            direction.burst = max(
                direction.burst,
                Self.layerReturnBurst * afterDrop.bassReturn.size
                    * direction.orchestrated.directorBurst)
            sinceBurst = 0
        }
        direction.kick = max(direction.kick, afterDrop.kick)
        direction.light *= afterDrop.bassReturn.lightLift
        direction.kickThrowLift = afterDrop.bassReturn.throwFactor
        direction.bassReturn = started ? afterDrop.bassReturn.size : 0
        return started
    }
}
