import simd

/// The director's looks (ADR 0248): which look the picture has, how far the change to it has
/// eased, and the picks. Each axis is picked on its own, weighted by the track's character, so
/// the combinations multiply; the formation never repeats the current or the last one, so no
/// look comes twice in a row, and a calm track never gets a hard one. An axis the panel fixes
/// stays fixed. Values in, values out: the randomness is the director's.
package struct LookDirector {
    /// Why the look changes.
    package enum Reason: String {
        /// A section's downbeat: a new formation, and each other axis by even chance.
        case section
        /// After a burst: a new formation and palette, a takeover likely where drops matter.
        case burst
        /// A phrase's downbeat in hard music: one other axis, a fast cut.
        case cut
        /// The end of a takeover, on a downbeat: a formation that fills the frame.
        case gather
        /// N in the window: every axis the director picks.
        case hand
        /// A calm look held its longest: one axis, the formation most often, over a slow fade.
        case drift
        /// A new track started: a fresh look eased smoothly over a dissolve.
        case track
        /// The free flock's time out of its band, or a stretch at its cap (`FreeTime`): a new
        /// formation, and each other axis by even chance, as a section's.
        case share
        /// A section that returns to one heard before: that section's look, one axis moved, as
        /// a cut moves it (`Director.changeSectionLook`).
        case recall
    }

    /// The axis the geometric formations line up on, which planes or turns a mirror folds
    /// by, and how far apart the sheets, lines and rings are; kept while a geometric formation
    /// is in the picture, so a change between two of them doesn't turn it in one frame.
    package struct Geometry: Equatable {
        package var axis = SIMD3<Float>(0, 1, 0)
        /// 1 to 3 mirror planes, or 0 to turn `turns`-fold about the axis.
        package var planes = 1
        package var turns = 0
        package var spacing: Float = 0.25
        /// The older formations' measures for the showing (ADR 0282).
        package var measures = FormationMeasures()
    }

    /// The hardness across which the looks come to cut on phrases and strobe, and the calm
    /// over which a track gets no hard look.
    static let hardCuts: ClosedRange<Float> = 0.55...0.75
    static let calmLooks: Float = 0.6
    /// The hardness over which a track gets no calm look (`Formation.calm`).
    static let hardLooks: Float = 0.6
    /// The share of a burst's new looks that are takeovers where drops matter fully.
    static let burstTakeover: Float = 0.6
    /// What the cells look's weight is multiplied by in a calm part or a breakdown, where its
    /// slow streaming cells belong most (ADR 0275).
    static let calmCells: Float = 3
    /// The shares of a cut's changes that are the palette's and the camera's where cuts lean
    /// toward them, the two the owner's praised cuts changed (ADR 0502's amendment); the
    /// brightness law and the orbs have the rest, evenly.
    static let leanedAxis: Float = 0.375

    /// The axis a cut changes for a `draw` of 0 up to 1: 0 the palette, 1 the camera, 2 the
    /// brightness law, 3 the orbs; evenly, or with `leans` by `leanedAxis`.
    static func cutAxis(_ draw: Float, leans: Bool) -> Int {
        guard leans else { return Int(draw * 4) }
        let rest = draw - 2 * leanedAxis
        return rest < 0
            ? Int(draw / leanedAxis) : min(2 + Int(rest / (0.5 - leanedAxis)), 3)
    }

    package private(set) var look = Look.start
    /// The look `look` is changing or changed from, for the panel's look line.
    package private(set) var from = Look.start
    /// For the panel: the change `from` cut short, its look and progress, nil if it had
    /// finished; and the seconds the change has run and those its ease took at the last step.
    private(set) var earlier: (from: Look, progress: Float)?
    private(set) var elapsed: Float = 0
    private(set) var easeTime: Float = 2
    private(set) var lastFormation = Formation.ribbons
    private var fromShape = LookShape.of(.start)
    package private(set) var fromPalette = Palette.hues
    /// How far the change to `look` has eased, 0 to 1, and over how many seconds.
    package private(set) var progress: Float = 1
    package private(set) var seconds: Float = 2
    /// Whether the change easing now is a mingle (ADR 0281), and the look it leaves.
    private(set) var mingles = false
    private var fromLook = Look.start
    /// The running mingle's stop between its looks (ADR 0495); nil for a share that eases
    /// straight through.
    private(set) var mingleHold: MingleHold?
    /// The running mingle as the music leads it (ADR 0639), in place of a drawn curve; and what the
    /// music gives it.
    private(set) var spread: FormSpread?
    var heard = FormSpread.Heard()
    /// The particles' clock of sides in a mingle, in turns, and the bars in which a particle
    /// changes side twice at the last step.
    var mingleTurns: Float = 0
    var mingleSideBars: Float = 0
    /// The middle the audition asks for (`Director.audition`, ADR 0448), the one held,
    /// and the shape at its share 0, A's.
    var asked: LookMiddle?
    /// Whether the audition's mode is on (`Director.audition`, ADR 0449).
    var auditioned = false
    private(set) var middle: LookMiddle?
    private var middleFrom = LookShape()
    /// The palette's change eases on its own, since two palettes are all the picture mixes: a
    /// change while it eases doesn't start it over, and a palette the panel fixes meanwhile
    /// waits in `heldPalette` until it's done.
    private var paletteProgress: Float = 1
    private var paletteSeconds: Float = 2
    private var heldPalette: Palette?
    package private(set) var geometry = Geometry()
    /// The formations' measures' own draws, apart from the picks', so drawing them moves no
    /// pick (ADR 0282).
    private var measuring = SeededRandom(seed: Self.measuringSeed)
    private static let measuringSeed: UInt32 = 0x0282_F0A1
    /// Why the look last changed, and how many changes there have been, for a corpus run's
    /// survey of what the director does (`DirectorTrace`).
    private(set) var lastReason = Reason.track
    private(set) var changes = 0
    /// Whether the last change's formation was the evolving style's relay (ADR 0454).
    private(set) var relayed = false
    /// Whether the last change's camera and orbs were the evolving style's (ADR 0456).
    private(set) var stepped = false
    /// Whether the last change reached outside the track's cast for a formation, as a planned
    /// drop's move may where the cast has nothing for it.
    private(set) var outsideCast = false
    /// How the track's calm formations are weighed against each other (ADR 0257).
    package var ambient = AmbientVariety(seed: 1)
    /// Whether the track's character is measured yet: until it is, no hard formation or
    /// palette, which the neutral guess's low calm would let a calm track open on.
    package var measured = true
    /// The swarm's mood when the look changes, which the cells look's weight follows.
    package var mood = SwarmPhysics.Mood.main
    /// The steer kernels compiled so far (ADR 0284): a formation that needs one still
    /// compiling isn't picked, and a change that would need a mingle's twin still compiling
    /// doesn't mingle. Nil, with no renderer to ask, for all of them.
    package var steerReady: Set<SteerKernel>?
    /// The promoted looks (ADR 0451), those near the reading at a change, and the promoted
    /// looks' numbers on screen.
    var promoted = PromotedLook.read
    var kept = KeptPull()
    /// How far one line leads the strands (`LineStrands.leading`).
    var line: Float = 0
    /// Whether a cut's axis leans toward the palette and the camera (`cutAxis`).
    var leansCuts = false
    private(set) var keptShown = KeptMix()
    /// The cells look's conditions, drawn as each of its showings starts (ADR 0275).
    package private(set) var cells = CellsLook()
    /// The free flock's time in the track so far (ADR 0275).
    private(set) var band = FreeTime()
    /// The track's length in seconds, when its map gives it, which the band reads.
    var trackLength: Float? {
        get { band.length }
        set { band.length = newValue }
    }

    /// Takes the music's sharpness, a bar's seconds and whether it rests over `dt`, for the soft
    /// looks' visits.
    mutating func hear(sharpness: Float, barSeconds: Float, resting: Bool, dt: Float) {
        band.visits.hear(sharpness: sharpness, barSeconds: barSeconds, resting: resting, dt: dt)
    }

    /// Whether the free flock's time is out of its aim in a way a change of formation would
    /// mend (`FreeTime.outOfAim`); never with a formation `fixed` holds, which no change moves.
    func outOfAim(fixed: Look?) -> Bool {
        band.outOfAim && (fixed?.formation ?? .director) == .director
    }

    /// Whether a change eases on Look Ease's slow start (`LookEase.share`), as the panel's
    /// Look Ease over 0 sets it at each change.
    var slowStart = true
    /// Whether the change easing now took Look Ease's floor, which a comeback leaves whole
    /// (`LookEase.comebackCap`); the director sets it at each change.
    var floored = false

    /// How far the change has eased, 0 to 1.
    var eased: Float {
        spread?.share ?? mingleHold?.share(at: progress)
            ?? LookEase.share(progress, slow: slowStart)
    }

    /// The shape now, partway through a change, or at a middle's share.
    package var shape: LookShape {
        if let middle { return middleFrom.mixed(with: .of(middle.to), middle.share) }
        return fromShape.mixed(with: .of(look), eased)
    }

    /// The two looks of a mingle still easing (ADR 0281) and how far it has gone, eased; nil
    /// with none. A middle of the mingle's kind is one held at its share.
    package var mingle: (from: LookShape, to: LookShape, share: Float)? {
        if let middle {
            return middle.kind == .mingle ? (middleFrom, .of(middle.to), middle.share) : nil
        }
        guard mingles, progress < 1 else { return nil }
        return (fromShape, .of(look), eased)
    }

    /// The mingle running now, by value; nil with none.
    var mingleState: LookMingle.State? {
        guard mingles, progress < 1 else { return nil }
        return LookMingle.State(
            from: fromLook, to: look, elapsed: spread?.elapsed ?? progress * seconds,
            length: seconds)
    }

    /// Holds the mingle that starts now, if one does, as `hold` gives, over `seconds`.
    mutating func holdMingle(_ hold: MingleHold, over seconds: Float) {
        guard mingles, progress == 0 else { return }
        (mingleHold, self.seconds, easeTime) = (hold, seconds, seconds)
    }

    /// Lets the music lead the mingle that starts now, if one does, as `spread` has it.
    mutating func spreadMingle(_ spread: FormSpread) {
        guard mingles, progress == 0 else { return }
        (self.spread, seconds, easeTime) = (spread, spread.most, spread.most)
    }

    /// Shortens the mingle that starts now, if one does, to `seconds` at most.
    mutating func shortenMingle(to seconds: Float) {
        guard mingles, progress == 0 else { return }
        spread?.shorten(to: seconds)
        self.seconds = min(self.seconds, max(seconds, 0))
    }

    /// Ends the mingle easing now, if one is, as a plain change whose rest eases over
    /// `seconds` at most.
    mutating func unmingle(over seconds: Float) {
        guard mingles else { return }
        mingles = false
        if mingleHold != nil || spread != nil {
            // A held share isn't the plain ease's: the rest eases on from the shape it holds.
            fromShape = shape
            let rest = min((1 - progress) * self.seconds, seconds)
            (mingleHold, spread, progress, self.seconds) = (nil, nil, 0, rest)
            return
        }
        self.seconds = min(self.seconds, seconds / max(1 - progress, 1e-3))
    }

    /// How far the palette has gone from `fromPalette` to the look's, eased; a middle's share.
    package var paletteShare: Float {
        middle?.share ?? LookEase.share(paletteProgress, slow: slowStart)
    }

    /// Eases the change by `dt`, over at most `fastest` seconds when given; `hidden` while a
    /// macro-event or a field takeover hides the look, which the band doesn't count.
    package mutating func step(dt: Float, fastest: Float? = nil, hidden: Bool = false) {
        let time = fastest.map { min(seconds, $0) } ?? seconds
        if progress < 1 { (elapsed, easeTime) = (elapsed + min(dt, (1 - progress) * time), time) }
        if spread != nil, mingles, progress < 1 {
            spread?.step(dt: dt, heard: heard, fastest: fastest)
            progress = spread?.share ?? 1
        } else {
            progress = min(progress + dt / max(time, 1e-3), 1)
        }
        cells.step(dt: dt, toward: shape.cells)
        band.step(dt: dt, formation: look.formation, hidden: hidden, soft: SoftVisits.isSoft(look))
        let paletteTime = fastest.map { min(paletteSeconds, $0) } ?? paletteSeconds
        paletteProgress = min(paletteProgress + dt / max(paletteTime, 1e-3), 1)
        if paletteProgress >= 1, let heldPalette {
            self.heldPalette = nil
            changePalette(to: heldPalette, over: seconds)
        }
    }

    /// Starts the palette's change to `palette` over `seconds`, from the one it shows.
    private mutating func changePalette(to palette: Palette, over seconds: Float) {
        guard palette != look.palette else { return }
        fromPalette = look.palette
        look.palette = palette
        paletteProgress = 0
        paletteSeconds = seconds
    }

    /// Takes `palette` over `seconds`, alone of the axes; after the palette's change still
    /// easing, if one is.
    mutating func usePalette(_ palette: Palette, over seconds: Float) {
        if paletteProgress >= 1 {
            changePalette(to: palette, over: seconds)
        } else {
            heldPalette = palette == look.palette ? nil : palette
        }
    }

    /// Changes the look for `reason` over `seconds`, weighted by `traits`, with the axes
    /// `fixed` holds, and returns it. `takeover` true makes a burst's look a takeover, false
    /// keeps every pick from one, as the plan holds it back for the song's largest moment
    /// (ADR 0249); nil leaves it to chance. A new formation is one of `among`, by default the
    /// reason's own: `Formation.framing` for a gather, else `Formation.picks`. With `outside`
    /// the camera stays out of the flock: no inside camera and no tunnel, which is flown
    /// through. A recall starts from `recalling`. With a `cast` (99u2) every pick but the N
    /// key's is one of the cast's, a formation outside it only where the cast has none to
    /// give; the director's own events keep theirs: a burst's takeover, a drop's move's forms
    /// (`among`) and a gather's orbit. With a `relay` (ADR 0454), a change of formation takes
    /// the relay's formation, and its palette where it has one, in place of those picked,
    /// which are still drawn, as a mingle over the relay's seconds at least. With `steps`
    /// (ADR 0456), the camera and the orbs the change drew are held or stepped to a near one,
    /// after every draw of the director's own.
    @discardableResult
    package mutating func change(
        _ reason: Reason, traits: TrackCharacter.Traits, fixed: Look?, over seconds: Float,
        takeover allowed: Bool? = nil, among: [Formation]? = nil,
        outside: Bool = false, massed: Bool = false, mingle: Bool = false,
        recalling: Look? = nil, cast: TrackCast? = nil, relay: ShapeRelay.Choice? = nil,
        steps: CameraOrbsRelay.Choice? = nil, random: inout SeededRandom
    ) -> Look {
        let cast = reason == .hand ? nil : cast
        var outsideCast = false
        let now = shape
        let ambient = self.ambient
        let mood = self.mood
        let kept = self.kept
        let was = look.formation
        let left = look
        if reason == .track { band = FreeTime(length: band.length) }
        let band = self.band
        let (current, last) = (look.formation, lastFormation)
        // A drop's move names the forms it needs (`among`, `DropMoves.dense`): the director's
        // event, drawn among all of them whatever the cast.
        let formationCast = among == nil ? cast : nil
        /// Whether every steer kernel a change from the shapes now to `formation`'s may need is
        /// compiled, with `mingle`, the twins too (ADR 0284).
        func ready(_ formation: Formation, mingle: Bool) -> Bool {
            guard let steerReady else { return true }
            let kinds: Set = [now.shapes.first.kind, now.shapes.second.kind, formation.shapeKind]
            return SteerKernel.needed(kinds, mingle: mingle).isSubset(of: steerReady)
        }
        /// A formation from `choices`, weighted by the track, the ambience and the mood, and by
        /// the band where it leaves any choice. In a cast, the last formation comes back where
        /// nothing else of the cast suits the band, and with that none either, the current one
        /// stays: in four formations, never the current or the last could leave the band only
        /// a formation it rules out. One whose kernels still compile is never offered; with
        /// nothing ready left to pick, the current one stays.
        func pickFormation(_ choices: [Formation], avoiding: [Formation]) -> Formation {
            let open = choices.filter { ready($0, mingle: mingle) }
            if open.count < choices.count, open.allSatisfy({ avoiding.contains($0) }) {
                return current
            }
            func weight(_ formation: Formation) -> Float {
                Self.weight(formation, traits) * ambient.weight(formation, calm: traits.calm)
                    * unmeasured(formation) * Self.moodWeight(formation, mood)
                    * kept.formation(formation) * LineStrands.weight(formation, leading: line)
            }
            let casted =
                formationCast.map { cast in open.filter(cast.formations.contains) } ?? open
            // The band's lift of the cells look brings it up among twenty formations; among a
            // cast's two or three left it would show the cells at nearly every change, so in a
            // cast the cells come only while the band finds their share short. A cast turning
            // through its free look and two others gives the free looks a third of the time,
            // the top of their aim, so it takes a free look only under the aim's middle.
            let lifts = formationCast == nil
            func banding(_ formation: Formation) -> Float {
                guard !lifts else { return band.weight(formation) }
                if formation == .cells && !band.cellsShort { return 0 }
                let aim = band.aimNow
                if Formation.free.contains(formation), let share = band.freeShare,
                    share > (aim.lowerBound + aim.upperBound) / 2
                {
                    return 0
                }
                return min(band.weight(formation), 1)
            }
            func suits(_ avoiding: [Formation]) -> Bool {
                casted.contains { !avoiding.contains($0) && weight($0) * banding($0) > 0 }
            }
            var avoiding = avoiding
            if formationCast != nil, !suits(avoiding) {
                if last != current, suits(avoiding.filter { $0 != last }) {
                    avoiding.removeAll { $0 == last }
                } else if casted.contains(current), weight(current) * banding(current) > 0 {
                    // Nothing else of the cast suits the band: the formation stays.
                    return current
                }
            }
            let inCast = casted.contains { !avoiding.contains($0) && weight($0) > 0 }
            if formationCast != nil && !inCast { outsideCast = true }
            let choices = inCast ? casted : open
            let banded = choices.contains {
                !avoiding.contains($0) && weight($0) * banding($0) > 0
            }
            let weighed = choices.filter { !avoiding.contains($0) }.map {
                ($0, weight($0) * (banded ? banding($0) : 1))
            }
            let weights = lifts ? band.lifted(weighed) : weighed
            return Self.pick(weights.map(\.0), avoiding: [], random: &random) { formation in
                weights.first { $0.0 == formation }!.1
            }
        }
        /// A palette picked as `picks` would, or the cast's.
        func castPalette(_ picks: LookDirector, _ formation: Formation, massed: Bool = false)
            -> Palette
        {
            cast?.palette(burst: reason == .burst, massed: massed, random: &random)
                ?? picks.pickPalette(traits, &random, formation, massed: massed)
        }
        /// A camera picked as `picks` would, or one of the cast's other than the one it has;
        /// with none left, the one it has.
        func castCamera(_ picks: LookDirector, _ formation: Formation, outside: Bool = false)
            -> CameraMove
        {
            guard let cast else {
                return picks.pickCamera(traits, &random, formation, outside: outside)
            }
            let open = cast.cameras.filter {
                $0 != picks.look.camera && !(outside && $0 == .inside)
            }
            guard !open.isEmpty else { return picks.look.camera }
            return Self.pick(open, avoiding: [], random: &random) {
                Self.weight($0, traits) * kept.camera($0, with: formation)
            }
        }
        // A palette still easing keeps the one it eases to, so no color jumps.
        let paletteDone = paletteProgress >= 1 && heldPalette == nil
        fromShape = now
        var next = look
        let avoided = (allowed == false ? [Formation.takeover] : []) + (outside ? [.tunnel] : [])
        func chance(_ share: Float) -> Bool { random.next() < share }
        switch reason {
        case .cut, .recall:
            // A recall's axis moves off the recalled look's, not off the look it leaves.
            var picks = self
            if let recalling {
                (next, picks.look) = (recalling, recalling)
                // A recalled formation whose kernels still compile waits; the look keeps its own.
                if !ready(recalling.formation, mingle: mingle) { next.formation = look.formation }
            }
            switch Self.cutAxis(random.next(), leans: leansCuts) {
            // A recall's palette waits for one still easing (`heldPalette`), so its axis moves.
            case 0:
                next.palette =
                    paletteDone || recalling != nil
                    ? castPalette(picks, next.formation) : look.palette
            case 1: next.camera = castCamera(picks, next.formation)
            case 2: next.law = picks.pickLaw(traits, &random)
            default:
                next.arrangement = picks.pickArrangement(traits, &random)
                next.orbs = pickOrbs(traits, &random)
            }
        case .drift where look.formation == .takeover, .gather:
            next.formation = pickFormation(
                reason == .gather ? among ?? Formation.framing : Formation.framing,
                avoiding: [look.formation, lastFormation] + avoided)
            next.camera = .orbit
        case .drift:
            // The free flock's time out of its band changes the formation (ADR 0275).
            switch outOfAim(fixed: fixed) ? 0 : Int(random.next() * 6) {
            case 0, 1:
                next.formation = pickFormation(
                    Formation.picks, avoiding: [look.formation, lastFormation] + avoided)
            case 2: next.palette = paletteDone ? castPalette(self, next.formation) : look.palette
            case 3: next.camera = castCamera(self, next.formation)
            case 4: next.law = pickLaw(traits, &random)
            default:
                next.arrangement = pickArrangement(traits, &random)
                next.orbs = pickOrbs(traits, &random)
            }
        case .section, .burst, .hand, .track, .share:
            let takeover =
                reason == .burst && allowed != false
                && (allowed == true || chance(Self.burstTakeover * traits.drops))
                && look.formation != .takeover && lastFormation != .takeover
            // A takeover belongs to a drop: never a new track's look, nor a change for the
            // free flock's share.
            let noTakeover = reason == .track || reason == .share ? [Formation.takeover] : []
            next.formation =
                takeover
                ? .takeover
                : pickFormation(
                    among ?? Formation.picks,
                    avoiding: [look.formation, lastFormation] + avoided + noTakeover)
            if reason == .burst, Formation.flat.contains(next.formation) {
                // Picked again without them, and the draws after it left as they were.
                let draws = random
                next.formation = pickFormation(
                    among ?? Formation.picks,
                    avoiding: [look.formation, lastFormation] + avoided + Formation.flat)
                random = draws
            }
            let all = reason == .hand || reason == .track
            if paletteDone && (all || reason == .burst || chance(0.5)) {
                next.palette = castPalette(self, next.formation, massed: massed)
            }
            if all || chance(0.5) || outside && look.camera == .inside {
                next.camera = castCamera(self, next.formation, outside: outside)
            }
            if all || chance(0.5) { next.law = pickLaw(traits, &random) }
            if all || chance(0.4) {
                next.arrangement = pickArrangement(traits, &random)
                next.orbs = pickOrbs(traits, &random)
            }
        }
        // The relay takes a change of formation; the director's pick is drawn and left.
        let picked = next.formation
        // A free look the director picks for the free flock's share stays its own (ADR 0454).
        let relayed =
            relay != nil && picked != look.formation && picked != .takeover
            && !Formation.free.contains(picked)
        if relayed, let relay {
            next.formation = relay.formation
            if paletteDone, let palette = relay.palette { next.palette = palette }
        }
        // An axis a cast drawn again since left outside it comes back in with the change.
        if let cast {
            // A takeover's end, a gather or a drift, frames its shape from the orbit, the
            // director's own move.
            let ending = reason == .gather || reason == .drift && left.formation == .takeover
            if !cast.cameras.contains(next.camera) && !ending {
                next.camera = castCamera(self, next.formation)
            }
            if ![cast.home, cast.contrast].contains(next.palette) {
                next.palette = castPalette(self, next.formation)
            }
        }
        // The style's camera and orbs, chosen after the director's draws, which stay as they were.
        let stepped = steps != nil && left.formation != .takeover
        if stepped, var steps {
            next = Self.stepped(
                next, from: left, traits: traits, cast: cast, outside: outside, kept: kept,
                choice: &steps)
        }
        if next.formation != look.formation { lastFormation = look.formation }
        next = Self.holding(next, to: fixed)
        let palette = next.palette
        next.palette = look.palette
        (earlier, from, elapsed, easeTime) = (
            progress < 1 ? (from, progress) : nil, look, 0, seconds
        )
        look = next
        if palette != look.palette {
            if paletteDone {
                changePalette(to: palette, over: seconds)
            } else {
                heldPalette = palette
            }
        }
        if !now.isGeometric {
            geometry = Geometry(
                axis: Self.axis(&random), planes: 1 + min(Int(random.next() * 3), 2),
                turns: random.next() < 0.4 ? 3 + min(Int(random.next() * 4), 3) : 0,
                spacing: 0.2 + 0.1 * random.next(), measures: .drawn(&measuring))
            if geometry.turns > 0 { geometry.planes = 0 }
        }
        // The director's draw of the cells' conditions is made as for its own pick.
        if (relayed ? picked : look.formation) == .cells && was != .cells {
            cells.draw(&random, jump: cells.presence == 0)
        }
        if relayed, look.formation == .cells, was != .cells, picked != .cells,
            var draws = relay?.cells
        {
            cells.draw(&draws, jump: cells.presence == 0)
        }
        keptShown.change(at: progress, to: kept.picked(look.formation, palette))
        (progress, mingleHold, spread) = (0, nil, nil)
        let seconds = relayed ? max(seconds, relay?.seconds ?? 0) : seconds
        (self.seconds, easeTime) = (seconds, seconds)
        // A mingle whose twins still compile is a plain change over the same seconds.
        // Nor does one whose relay keeps the form (`heldForm`), which has no two shapes to mingle.
        let keeps = relayed && relay?.formation == was
        (mingles, fromLook) = (
            (mingle || relayed) && !keeps && ready(look.formation, mingle: true), left
        )
        (lastReason, changes, self.outsideCast) = (reason, changes + 1, outsideCast)
        (self.relayed, self.stepped) = (relayed, stepped)
        return look
    }

    /// Counts the change that starts now as part of the showing `shown` had, so what is drawn
    /// for each showing stays as it was drawn.
    mutating func keepShowing(of shown: LookDirector) { changes = shown.changes }

    /// Aims the change easing now at `picked`'s look instead (ADR 0300): `picked` is this
    /// director as it was before the change, which made the change again. It stays one
    /// change, its count and reason the same: the shape eases from where it is now to the new
    /// look over what is left of the ease, or `shortest` if that is longer, so nothing jumps
    /// even near the ease's end. The palette, still easing to the first pick's, keeps it,
    /// since two palettes are all the picture mixes; and the orbs, their arrangement and the
    /// geometry stay as the change drew them, since they don't ease. Only while a change
    /// eases: with it done this would start another.
    mutating func reaim(
        at picked: LookDirector, shortest: Float, random: inout SeededRandom
    ) {
        let left = max((1 - progress) * seconds, shortest)
        let was = look.formation
        fromShape = shape
        var next = picked.look
        (next.arrangement, next.orbs, next.palette) = (look.arrangement, look.orbs, look.palette)
        look = next
        outsideCast = picked.outsideCast
        if look.formation == .cells && was != .cells {
            cells.draw(&random, jump: cells.presence == 0)
        }
        keptShown.change(at: progress, to: picked.kept.picked(look.formation, look.palette))
        (progress, mingleHold, spread) = (0, nil, nil)
        seconds = left
    }

    /// Whether every steer kernel a change from the shapes now to `formation` may need is
    /// compiled, with `mingle` the twins too (ADR 0284); all of them with no renderer to ask.
    func isReady(_ formation: Formation, mingle: Bool) -> Bool {
        guard let steerReady else { return true }
        let kinds: Set = [shape.shapes.first.kind, shape.shapes.second.kind, formation.shapeKind]
        return SteerKernel.needed(kinds, mingle: mingle).isSubset(of: steerReady)
    }

    /// A new track: the formations' measures draw from `seed`.
    mutating func reseed(_ seed: UInt32) {
        measuring = SeededRandom(seed: seed ^ Self.measuringSeed)
    }

    /// Takes the panel's fixed axes over `seconds` where they differ from the look's; true
    /// when it changed anything. A cells look it brings in draws its showing from `random`, as
    /// a pick's does.
    package mutating func hold(
        _ fixed: Look?, over seconds: Float, random: inout SeededRandom
    ) -> Bool {
        var held = Self.holding(look, to: fixed)
        let palette = held.palette
        held.palette = look.palette
        var changed = false
        if palette != (heldPalette ?? look.palette) {
            if paletteProgress >= 1 {
                changePalette(to: palette, over: seconds)
            } else {
                heldPalette = palette == look.palette ? nil : palette
            }
            changed = true
        }
        guard held != look else { return changed }
        // A geometric formation the panel brings in is a showing too: its measures are drawn,
        // from their own stream, and its geometry kept, so the picks stay as they were.
        if !shape.isGeometric && LookShape.of(held).isGeometric {
            geometry.measures = .drawn(&measuring)
        }
        fromShape = shape
        if held.formation != look.formation { lastFormation = look.formation }
        if held.formation == .cells && look.formation != .cells {
            cells.draw(&random, jump: cells.presence == 0)
        }
        (earlier, from, elapsed, easeTime) = (
            progress < 1 ? (from, progress) : nil, look, 0, seconds
        )
        look = held
        progress = 0
        self.seconds = seconds
        (mingles, mingleHold, spread) = (false, nil, nil)
        return true
    }

    /// Holds the middle `asked` gives, true while it does: a change from its A to its B stopped
    /// at its share, which the audition eases, so the look here is B's but for the orbs'
    /// arrangement and count, the nearer parent's. Its palettes mix by the share. The audition
    /// starts one at an end, once that parent has eased in, so the picture doesn't jump. With
    /// none asked, a middle held ends: the picture eases from it to its nearer parent over
    /// `seconds`, as a plain change, and the palette runs on to that parent's from where it
    /// is, so whatever the panel's look asks next starts from the picture on screen. A cells look or geometric formation it brings in draws as
    /// `hold(_:over:random:)`'s does.
    mutating func holdMiddle(over seconds: Float, random: inout SeededRandom) -> Bool {
        guard let asked else {
            if let middle { endMiddle(middle, over: seconds) }
            return false
        }
        if middle?.from != asked.from || middle?.to != asked.to {
            if let middle { endMiddle(middle, over: seconds) }
            middleFrom = .of(asked.from)
            if !shape.isGeometric && LookShape.of(asked.to).isGeometric {
                geometry.measures = .drawn(&measuring)
            }
            if asked.to.formation == .cells && look.formation != .cells {
                cells.draw(&random, jump: cells.presence == 0)
            }
            if asked.to.formation != look.formation { lastFormation = look.formation }
            (earlier, from, fromLook, elapsed, easeTime) = (nil, asked.from, asked.from, 0, seconds)
        }
        middle = asked
        look = asked.to
        (look.arrangement, look.orbs) = (asked.nearer.arrangement, asked.nearer.orbs)
        (fromPalette, heldPalette, paletteProgress) = (asked.from.palette, nil, 1)
        // The share as the change's progress, for the panel's look line.
        (progress, self.seconds, mingles) = (asked.share, seconds, asked.kind == .mingle)
        (mingleHold, spread) = (nil, nil)
        return true
    }

    private mutating func endMiddle(_ ended: LookMiddle, over seconds: Float) {
        fromShape = shape
        middle = nil
        let near = ended.share >= 0.5
        (earlier, from, elapsed, easeTime) = (nil, near ? ended.from : ended.to, 0, seconds)
        look = ended.nearer
        (progress, self.seconds, mingles, mingleHold, spread) = (0, seconds, false, nil, nil)
        // Two palettes are all the picture mixes: the one it leaves and the nearer parent's.
        fromPalette = near ? ended.from.palette : ended.to.palette
        let toward = near ? ended.share : 1 - ended.share
        paletteProgress = LookEase.progress(at: toward, slow: slowStart)
        paletteSeconds = seconds
    }

    /// `look` with each axis `fixed` holds that isn't the director's.
    static func holding(_ look: Look, to fixed: Look?) -> Look {
        guard let fixed else { return look }
        var held = look
        if fixed.formation != .director { held.formation = fixed.formation }
        if fixed.palette != .director { held.palette = fixed.palette }
        if fixed.law != .director { held.law = fixed.law }
        if fixed.camera != .director { held.camera = fixed.camera }
        if fixed.arrangement != .director { held.arrangement = fixed.arrangement }
        if fixed.orbs > 0 { held.orbs = fixed.orbs }
        return held
    }

    // MARK: The weights

    /// How likely each formation is for `t`: hard music leans geometric, calm music to fields,
    /// veils and rings and never a hard look, and drops to takeovers, vortices and mirrors.
    package static func weight(_ formation: Formation, _ t: TrackCharacter.Traits) -> Float {
        if t.calm > calmLooks && Formation.hard.contains(formation) { return 0 }
        if t.hardness > hardLooks && Formation.calm.contains(formation) { return 0 }
        if Formation.awaitingOwner.union(Formation.awaitingOrganicPass).contains(formation) {
            return 0
        }
        return switch formation {
        case .director: 0
        // Hard music leans away from the loose ones.
        case .ribbons: 1 - 0.6 * t.hardness
        case .field: (0.5 + 1.5 * t.calm) * (1 - 0.6 * t.hardness)
        case .vortex: max(0.6 + 0.6 * t.drops - 0.5 * t.calm, 0.05)
        case .shells: 0.6 + 0.6 * t.calm
        case .sheets: 0.5 + t.hardness + 0.8 * t.calm
        case .lattice: 1.6 * t.hardness
        case .mirror: 0.4 + t.hardness + t.drops
        case .rings: 0.5 + 0.8 * t.calm + 0.4 * t.drops
        case .columns: 1.4 * t.hardness
        case .takeover: 0.4 + 0.8 * t.drops
        case .helix: 0.4 + 0.5 * t.hardness + 0.3 * t.calm
        case .torusKnot: 0.3 + 0.9 * t.hardness
        case .galaxy: 0.4 + 0.5 * t.drops + 0.3 * t.calm
        case .sphere: 0.3 + 0.8 * t.hardness
        case .torus: 0.4 + 0.4 * t.calm + 0.3 * t.hardness
        case .mobius: 0.2 + 1.0 * t.calm
        case .tunnel: 0.2 + 0.9 * t.hardness * t.pace
        case .cymatics: 0.4 + 0.4 * t.calm
        case .waveTerrain: 0.2 + 0.9 * t.calm
        case .landscape: 0.3 + 0.5 * t.hardness
        case .attractor: 0.4 + 0.3 * t.calm + 0.3 * t.drops
        case .nova: 0.2 + 0.8 * t.drops + 0.3 * t.hardness
        case .fountain: 0.3 + 0.4 * t.pace
        case .subFlocks: 0.3 + 0.7 * t.hardness
        // Any music, and more in a calm part or a breakdown (`moodWeight`).
        case .cells: 0.5 + 0.3 * t.calm
        }
    }

    /// What `formation`'s weight is multiplied by in `mood`.
    static func moodWeight(_ formation: Formation, _ mood: SwarmPhysics.Mood) -> Float {
        formation == .cells && (mood == .calm || mood == .breakdown) ? calmCells : 1
    }

    package static func weight(_ palette: Palette, _ t: TrackCharacter.Traits) -> Float {
        if t.calm > calmLooks && Palette.hard.contains(palette) { return 0 }
        return switch palette {
        case .director: 0
        // Calm music leans black and white with saturated specks; the tinted palettes stay
        // as occasional picks.
        case .hues: 1 - 0.5 * t.calm
        case .mono: 0.5 + t.hardness + 3 * t.calm
        case .tracer: 1.5 * t.hardness + 0.5 * t.drops
        case .duotone: 0.6 - 0.3 * t.calm
        case .ember: 0.4 + 0.6 * t.hardness + 0.4 * t.drops
        case .heading: 0.6 + 0.4 * t.pace
        // Only the melody brings it in (`Melody`).
        case .melody: 0
        // The harmonies, as occasional picks that the tinted ones leave room for (ADR 0258).
        case .complement: 0.5 - 0.3 * t.calm
        case .triad: 0.4 + 0.3 * t.pace - 0.2 * t.calm
        case .shadows: 0.4 + 0.4 * t.calm + 0.2 * t.drops
        }
    }

    /// A palette for the next look; for a drop that holds the flock in one dense mass,
    /// `massed`, not the tracer palette, whose few lit tracers the mass buries in its grey.
    private func pickPalette(
        _ t: TrackCharacter.Traits, _ random: inout SeededRandom, _ formation: Formation,
        massed: Bool = false
    ) -> Palette {
        Self.pick(Palette.picks, avoiding: [look.palette], random: &random) {
            Self.weight($0, t) * (measured || !Palette.hard.contains($0) ? 1 : 0)
                * (massed && $0 == .tracer ? 0 : 1) * kept.palette($0, with: formation)
        }
    }

    /// What a formation's weight is multiplied by while the character isn't measured: 0 for a
    /// hard one, and for a free one `SoftVisits.pickWeight`, since a soft look opening a track
    /// holds until the music's sharpness is read (ADR 0426), longer than any cap after it.
    @inline(never) private func unmeasured(_ formation: Formation) -> Float {
        guard !measured else { return 1 }
        if Formation.hard.contains(formation) { return 0 }
        return Formation.free.contains(formation) ? SoftVisits.pickWeight : 1
    }

    private func pickLaw(_ t: TrackCharacter.Traits, _ random: inout SeededRandom)
        -> BrightnessLaw
    {
        Self.pick(BrightnessLaw.picks, avoiding: [look.law], random: &random) { law in
            switch law {
            case .director: 0
            case .even: 0.5 + t.calm
            // Most particles faint: a calm haze would read black.
            case .power: t.calm > Self.calmLooks ? 0 : 0.4 + t.hardness
            // The owner: mostly lean towards brightness.
            case .bright: 1.5
            }
        }
    }

    package static func weight(_ camera: CameraMove, _ t: TrackCharacter.Traits) -> Float {
        switch camera {
        case .director: 0
        case .orbit: 1 + t.calm
        case .inside: 0.3 + 0.5 * t.drops
        case .push: 0.4 + t.calm
        case .above: 0.3 + 0.6 * t.hardness
        }
    }

    private func pickCamera(
        _ t: TrackCharacter.Traits, _ random: inout SeededRandom, _ formation: Formation,
        outside: Bool = false
    ) -> CameraMove {
        Self.pick(
            CameraMove.picks, avoiding: [look.camera] + (outside ? [.inside] : []),
            random: &random
        ) { Self.weight($0, t) * kept.camera($0, with: formation) }
    }

    private func pickArrangement(_ t: TrackCharacter.Traits, _ random: inout SeededRandom)
        -> OrbArrangement
    {
        Self.pick(OrbArrangement.picks, avoiding: [look.arrangement], random: &random) {
            Self.weight($0, t)
        }
    }

    static func weight(_ arrangement: OrbArrangement, _ t: TrackCharacter.Traits) -> Float {
        switch arrangement {
        case .director: 0
        case .paths: 1 + t.calm
        case .ring: 0.5 + 0.5 * t.hardness
        case .line: 0.3 + 0.6 * t.hardness
        case .solid: 0.5 + 0.5 * t.hardness
        }
    }

    private func pickOrbs(_ t: TrackCharacter.Traits, _ random: inout SeededRandom) -> Int {
        let (fewest, most) = Self.orbRange(t)
        return min(fewest + Int(random.next() * Float(most - fewest + 1)), min(most, Orbs.most))
    }

    /// Calm music gets few orbs, hard music many: at least five, since four rings or columns
    /// under hard techno's kick clump. The fewest and the most, the most not capped at
    /// `Orbs.most`.
    static func orbRange(_ t: TrackCharacter.Traits) -> (fewest: Int, most: Int) {
        let fewest = Orbs.fewest + Int((3 * t.hardness).rounded())
        return (fewest, max(fewest, Orbs.fewest + 2 + Int((4 * t.hardness - 2 * t.calm).rounded())))
    }

    /// A world axis more often than not, so sheets and lines read as parallel to the frame.
    private static func axis(_ random: inout SeededRandom) -> SIMD3<Float> {
        let roll = random.next()
        if roll < 0.6 {
            return [SIMD3<Float>(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)][min(Int(roll * 5), 2)]
        }
        let z = random.next() * 2 - 1
        let angle = random.next() * 2 * .pi
        let r = (1 - z * z).squareRoot()
        return SIMD3(r * cos(angle), r * sin(angle), z)
    }

    /// A pick from `choices` by `weight`, never one of `avoiding`; with no weight left, any
    /// allowed one.
    package static func pick<Choice: Equatable>(
        _ choices: [Choice], avoiding: [Choice], random: inout SeededRandom,
        weight: (Choice) -> Float
    ) -> Choice {
        let allowed = choices.filter { !avoiding.contains($0) }
        precondition(!allowed.isEmpty, "nothing left to pick from \(choices.count) choices")
        let weights = allowed.map { max(weight($0), 0) }
        let total = weights.reduce(0, +)
        let roll = random.next()
        guard total > 0 else {
            return allowed[min(Int(roll * Float(allowed.count)), allowed.count - 1)]
        }
        var left = roll * total
        for (choice, share) in zip(allowed, weights) {
            if left < share { return choice }
            left -= share
        }
        return allowed[weights.lastIndex { $0 > 0 }!]
    }
}
