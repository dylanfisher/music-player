/// After a run of cuts, a stay (ADR 0428). The owner, on a techno track: "i like sometimes
/// being able to spend more time on a interesting moment, like this, without shifting or
/// changing camera again. this works especially well after the camera did do a big series of
/// jumps. then, on an interesting shape (interesting here means we see well defined hard edges
/// and unique angles) we get a chance to dwell on it and observe". A sequence that ends with
/// `runCuts` cuts or more in its last `runBars` bars starts a stay of `stayBars`: nothing cuts
/// and no move starts, and the look holds. On a look with no hard edge (`hasEdge`) the stay
/// first waits up to `waitBars` for one, which the director changes to on a bar's downbeat, and
/// counts its bars from it; with none it holds the camera for the rest of its bars. A look
/// still new or mingling can't change yet, so while one shows the wait counts nothing. A
/// build, counting back to a planned drop, ends a stay. Values in, values out.
struct CameraStay {
    /// The cuts in `runBars` bars that make a run: more than one a bar.
    static let runCuts = 10
    static let runBars: Float = 8
    /// The bars a stay holds.
    static let stayBars: Float = 8
    /// The bars a stay waits for a look with an edge.
    static let waitBars: Float = 2
    /// The log's words for a stay's end, before its seconds.
    static let note = "camera stay: "

    /// Whether `formation` holds a shape with a hard edge: formed (`LookShape.formed`), not
    /// a free look, and not the tunnel, which is flown through.
    static func hasEdge(_ formation: Formation) -> Bool {
        var look = Look.start
        look.formation = formation
        return hasEdge(look)
    }

    /// Whether `look` shows a shape with a hard edge from outside it: one of `hasEdge`'s
    /// formations, not soft (`SoftVisits.isSoft`) and not seen from inside.
    static func hasEdge(_ look: Look) -> Bool {
        let shape = LookShape.of(look)
        return shape.formed > 0 && shape.within == 0 && look.camera != .inside
            && !SoftVisits.isSoft(look)
    }

    /// The seconds of the cuts in the last `runBars`, oldest first, and the seconds counted.
    private(set) var cuts: [Float] = []
    private var seconds: Float = 0
    /// The bars left of the stay, 0 with none; whether it waits for a look with an edge, and
    /// the bars it has waited; and the seconds since it began.
    private(set) var left: Float = 0
    private(set) var waiting = false
    private var waited: Float = 0
    private var lasted: Float = 0
    /// The seconds a stay that ended this step lasted, for the log.
    private(set) var ended: Float?

    /// Whether the stay holds the camera: no cut and no new move.
    var isOn: Bool { left > 0 }
    /// Whether the stay waits for a look with an edge.
    var wantsEdge: Bool { isOn && waiting }
    /// Whether the stay holds the look.
    var holdsLook: Bool { isOn && !waiting }

    /// Counts `dt` seconds with bars `barSeconds` long and whether the look shown has an
    /// `edge`, nil while it is new or mingling.
    mutating func step(dt: Float, barSeconds: Float, edge: Bool?) {
        ended = nil
        seconds += dt
        let window = Self.runBars * barSeconds
        cuts.removeAll { $0 < seconds - window }
        guard isOn else { return }
        let bars = dt / max(barSeconds, 1e-3)
        lasted += dt
        if waiting {
            guard let edge else { return }
            waited += bars
            if edge {
                (waiting, left) = (false, Self.stayBars)
                return
            }
            if waited >= Self.waitBars { waiting = false }
        }
        left = max(left - bars, 0)
        if left == 0 { ended = lasted }
    }

    /// Ends the stay, if one holds, on this step.
    mutating func end() {
        guard isOn else { return }
        (left, waiting, ended) = (0, false, lasted)
    }

    /// A cut on this step.
    mutating func cut() {
        cuts.append(seconds)
    }

    /// Whether the cuts of the last `runBars` make a run.
    var isRun: Bool { cuts.count >= Self.runCuts }

    /// Starts a stay where the cuts made a run, or came `asRun`; the run's cuts count no more.
    mutating func begin(asRun: Bool = false) {
        guard isRun || asRun else { return }
        (left, waiting, waited, lasted) = (Self.stayBars, true, 0, 0)
        cuts = []
    }
}

extension Director {
    /// A stay's change on a bar's downbeat to a look with a hard edge, over `seconds`: one of
    /// `edgeChoices`, seen from outside, for the free flock's share; none while the panel fixes
    /// the formation. Out of `onBeat`'s frame, whose stack a debug build fills (ADR 0288).
    @inline(never)
    mutating func changeForStay(over seconds: Float, base: TuningValues) -> Bool {
        guard LookFrame.fixedLook(base).formation == .director, let among = edgeChoices(base)
        else { return false }
        return changeLook(
            .share, over: seconds, base: base, hidden: takenOver, among: among, outside: true)
    }

    /// The formations a stay's change may pick (`CameraStay`): the cast's with a hard edge, or
    /// with no cast every one with an edge the track's character allows; never the one shown
    /// or the last. Nil where none is left.
    func edgeChoices(_ base: TuningValues) -> [Formation]? {
        let shown = [looks.look.formation, looks.lastFormation]
        let choices = (castInUse(base)?.formations ?? Formation.picks).filter {
            CameraStay.hasEdge($0) && !shown.contains($0)
                && LookDirector.weight($0, character.traits) > 0
        }
        return choices.isEmpty ? nil : choices
    }
}
