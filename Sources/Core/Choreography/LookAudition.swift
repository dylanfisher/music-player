import Foundation

/// The audition of looks in a development build's visualizer window (item 26, ADR 0447): the
/// owner rolls looks with keys while the music plays, steps back and forward through them and
/// keeps or rejects the one on screen. While it is on, the look's axes are fixed to the one
/// rolled, as the panel fixes them, so the director's picks are held and its hold eases them;
/// the other genes are the panel values the director moves around, eased here over the same
/// time. The director still drives every value, and hits, bursts, comets and the camera's cuts
/// run as they do. Leaving eases back to the director's look from when it began, then hands
/// the panel's values on untouched. Never on, it hands them on untouched (rule 2).
///
/// Kept looks recalled into two slots, A and B, give a look between them (ADR 0448): its
/// numbers at the share from A to B, which scrolling moves and the audition eases, and its
/// formations and palettes held by the director as a change from A to B stopped at the share,
/// blended or mingled.
package struct LookAudition {
    /// A key the owner pressed.
    package enum Press: Sendable, Equatable {
        /// R: a few genes moved a small step from the look on screen.
        case roll
        /// G: a new formation or palette, and more genes moved further.
        case rollFar
        /// Left and Right: the look rolled before or after the one on screen.
        case back, forward
        /// L: back to the director's look.
        case leave
        /// 1 to 9: a kept look into the slot filled longer ago.
        case recall(Recalled)
        /// Scrolling: the share between A and B moved by this much.
        case scroll(Double)
        /// W: a blend for a mingle in the middle, or a mingle for a blend.
        case middleKind
    }

    /// A kept look recalled: the name of its keep's folder, its genes, and what the director's
    /// log calls it.
    package struct Recalled: Sendable, Equatable {
        package var keep: String
        package var genes: LookGenes
        package var label: String

        package init(keep: String, genes: LookGenes, label: String) {
            (self.keep, self.genes, self.label) = (keep, genes, label)
        }
    }

    /// The time over which the share on screen closes on the share scrolled to, as a
    /// first-order ease: about a second for the whole way, so a scroll answers at once and never
    /// jumps. Within `shareSnap` it lands, so the ends are the parents exactly.
    static let shareSeconds: Float = 0.25
    static let shareSnap = 0.001
    /// How far a scroll moves the share: a trackpad's, in points, the whole way in 400, about
    /// a long swipe; a mouse wheel's, in lines, a tenth a notch. Down a page is toward B.
    package static func shareChange(scrolled deltaY: Double, precise: Bool) -> Double {
        -deltaY / (precise ? 400 : 10)
    }

    /// How many genes R moves, and how many of the rest G moves beside its formation or palette.
    static let rollGenes = 3
    static let farRollGenes = 8
    /// The chance G changes the palette with its formation, the palette alone instead, and the
    /// camera's move too.
    static let farPaletteShare: Float = 0.4
    static let farPaletteOnlyShare: Float = 0.25
    static let farCameraShare: Float = 0.3

    /// The looks rolled this session, the first the look on screen when it began.
    private(set) var rolls: [LookGenes] = []
    /// The one on screen, or easing in.
    package private(set) var index = 0
    package private(set) var isOn = false
    private var random = SeededRandom(seed: 0)
    /// The director's look when the mode began, which leaving eases back to.
    private var entered: Look?
    /// The numbers' ease: where it started, how far it has gone, and whether it is leaving.
    private var from: [Tune: Double] = [:]
    private var shown: [Tune: Double] = [:]
    private var progress: Float = 1
    private var easing = false
    private var leaving = false
    /// The slots, A and B, the one a recall fills next, and whether the look on screen is the
    /// middle between them rather than a roll.
    package private(set) var slots: [Recalled?] = [nil, nil]
    private var parents: [Look?] = [nil, nil]
    private var nextSlot = 0
    private var showsMiddle = false
    /// The share from A to B scrolled to, and the one on screen, easing to it.
    package private(set) var share = 0.0
    private(set) var shownShare = 0.0
    package private(set) var kind = LookMiddle.Kind.blend
    /// Whether a scroll that moves nothing has said why since the last press.
    private var saidScroll = false

    package init() {}

    /// The look the owner auditions now, nil while the mode is off.
    package var onScreen: LookGenes? {
        guard isOn else { return nil }
        guard showsMiddle, let a = slots[0]?.genes else { return rolls[index] }
        guard let b = slots[1]?.genes else { return a }
        return LookGenes.between(a, b, share: shownShare)
    }

    /// The middle the director holds now: with both slots filled and the share on screen
    /// strictly between them; at 0 or 1 the look is a parent alone, the panel's fixed look.
    package var middle: LookMiddle? {
        guard isOn, showsMiddle, let a = parents[0], let b = parents[1],
            shownShare > 0, shownShare < 1
        else { return nil }
        return LookMiddle(from: a, to: b, share: Float(shownShare), kind: kind)
    }

    /// The middle on screen as a keep records it, with both slots filled, at its ends too.
    package var keptMiddle: LookKeep.Middle? {
        guard isOn, showsMiddle, let a = slots[0], let b = slots[1] else { return nil }
        return LookKeep.Middle(
            parents: [a, b].map { .init(keep: $0.keep, genes: $0.genes.text) },
            share: shownShare, kind: kind)
    }

    /// Whether the values the frames draw with are the audition's: on, or easing back.
    package var isActive: Bool { isOn || leaving }

    /// Takes `press` with the panel's `base`, `look` the director's on screen now, and `seed`
    /// the play's; returns a line for the director's log, nil for a scroll that moved the
    /// share. The first R, G or recall starts the mode, its rolls drawn from `seed`.
    package mutating func press(
        _ press: Press, base: TuningValues, look: Look, seed: UInt32
    ) -> String? {
        if case .scroll(let change) = press { return scroll(change) }
        saidScroll = false
        switch press {
        case .roll, .rollFar:
            if !isOn { enter(base: base, look: look, seed: seed) }
            let far = press == .rollFar
            // From the look on screen, a middle's too.
            let from = onScreen!
            let next = Self.rolled(
                from, far: far, step: base[far ? .farRollStep : .rollStep], random: &random)
            rolls.append(next)
            showsMiddle = false
            show(rolls.count - 1)
            let moved = Tune.genes.filter { next[$0] != from[$0] }
            return "audition: look \(rolls.count - 1), "
                + moved.map { "\($0.rawValue) \(TuningValues.text(next[$0], of: $0))" }
                .joined(separator: ", ")
        case .back, .forward:
            guard isOn else { return Self.notOn }
            // From a middle, back to the roll shown before it.
            let step = showsMiddle ? 0 : (press == .back ? -1 : 1)
            showsMiddle = false
            show(min(max(index + step, 0), rolls.count - 1))
            return "audition: look \(index) of \(rolls.count - 1)"
        case .recall(let recalled):
            if !isOn { enter(base: base, look: look, seed: seed) }
            let slot = nextSlot
            (slots[slot], parents[slot], nextSlot) = (recalled, recalled.genes.look, 1 - slot)
            // The look recalled shows alone, eased in as a roll is, and the share waits at its
            // end until it has.
            showsMiddle = true
            (share, shownShare) = (Double(slot), Double(slot))
            startEase()
            let named = (0..<2).map { "\(Self.slotNames[$0]) \(slots[$0]?.label ?? "empty")" }
            return "audition: " + named.joined(separator: ", ")
        case .middleKind:
            guard isOn else { return Self.notOn }
            kind = kind == .blend ? .mingle : .blend
            return kind == .blend
                ? "audition: the middle blends A and B"
                : "audition: the middle mingles A and B, each particle steering by one"
        case .scroll: preconditionFailure("taken above")
        case .leave:
            guard isOn else { return Self.notOn }
            isOn = false
            leaving = true
            startEase()
            return "audition: back to the director's look"
        }
    }

    static let notOn = "no audition: R, G or 1 to 9 starts one"
    static let slotNames = ["A", "B"]

    /// Moves the share scrolled to by `change`, within 0 to 1; once until the next press, says
    /// why a scroll moves nothing.
    private mutating func scroll(_ change: Double) -> String? {
        guard isOn, showsMiddle, slots[1] != nil else {
            if saidScroll { return nil }
            saidScroll = true
            return isOn ? "no middle: 1 to 9 recall kept looks into A and B" : Self.notOn
        }
        share = min(max(share + change, 0), 1)
        return nil
    }
    package static let directorOff = "no audition: the director is off"

    private mutating func enter(base: TuningValues, look: Look, seed: UInt32) {
        let start = LookGenes.of(base, look: look)
        // Back before the last leave had eased out, the numbers ease on from where they are.
        if !leaving { shown = start.values }
        isOn = true
        leaving = false
        entered = look
        random = SeededRandom(seed: seed)
        rolls = [start]
        index = 0
        (slots, parents, nextSlot, showsMiddle) = ([nil, nil], [nil, nil], 0, false)
        (share, shownShare, kind) = (0, 0, .blend)
    }

    private mutating func show(_ roll: Int) {
        index = roll
        startEase()
    }

    private mutating func startEase() {
        from = shown
        progress = 0
        easing = true
    }

    /// The values a frame draws with, from the panel's `base`, `dt` after the last frame on a
    /// beat of `beatSeconds`: `base` itself while the mode is off and done leaving. The
    /// numbers ease over the time the director's hold eases the axes in: a bar, at least Look
    /// Ease's floor (`LookEase`).
    package mutating func values(over base: TuningValues, dt: Float, beatSeconds: Float)
        -> TuningValues
    {
        guard isActive, let entered else { return base }
        // The share moves once the look recalled has eased in.
        if isOn && showsMiddle && !easing {
            let gap = share - shownShare
            let moved = gap * Double(1 - exp(-dt / Self.shareSeconds))
            shownShare = abs(gap - moved) < Self.shareSnap ? share : shownShare + moved
        }
        let goal = leaving ? LookGenes.of(base, look: entered) : onScreen!
        if easing {
            let lever = base.float(.lookEase)
            let seconds = LookEase.floored(
                Float(Director.barBeats) * beatSeconds, beat: beatSeconds, lever: lever)
            progress = min(progress + dt / max(seconds, .leastNonzeroMagnitude), 1)
            let share = Double(LookEase.share(progress, slow: lever > 0))
            for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
                shown[tune] = from[tune]! + (goal[tune] - from[tune]!) * share
            }
            easing = progress < 1
        } else {
            for tune in Tune.genes where !Tune.lookAxes.contains(tune) { shown[tune] = goal[tune] }
        }
        for tune in Tune.lookAxes { shown[tune] = goal[tune] }
        if leaving && !easing {
            leaving = false
            self.entered = nil
            return base
        }
        var values = base
        for (tune, value) in shown { values[tune] = value }
        values[.directorOrbs] = 0
        return values
    }

    /// `genes` rolled: R moves `rollGenes` of the numbers and the lesser axes by up to `step`
    /// of each one's band; G gives a new formation, or palette, or both, sometimes a new
    /// camera move, and moves `farRollGenes` of the rest by up to `step`. Each value stays in
    /// its gene's band; one outside it, as the panel may hold, comes into it.
    static func rolled(
        _ genes: LookGenes, far: Bool, step: Double, random: inout SeededRandom
    ) -> LookGenes {
        var next = genes
        var pool = Tune.genes.filter { ![.formation, .palette, .cameraMove].contains($0) }
        if far {
            let draw = random.next()
            if draw >= farPaletteOnlyShare { next = moved(next, .formation, step, &random) }
            if draw < farPaletteOnlyShare + farPaletteShare {
                next = moved(next, .palette, step, &random)
            }
            if random.next() < farCameraShare { next = moved(next, .cameraMove, step, &random) }
        }
        for _ in 0..<(far ? farRollGenes : rollGenes) {
            let tune = pool.remove(at: min(Int(random.next() * Float(pool.count)), pool.count - 1))
            next = moved(next, tune, step, &random)
        }
        return next
    }

    /// `genes` with `tune` moved: a number by up to `step` of its band, at least half that,
    /// either way, kept in the band; a choice or count to another of its options.
    private static func moved(
        _ genes: LookGenes, _ tune: Tune, _ step: Double, _ random: inout SeededRandom
    ) -> LookGenes {
        switch tune.gene! {
        case .number(let band):
            let span = band.upperBound - band.lowerBound
            let size = step * span * Double(0.5 + 0.5 * random.next())
            let sign: Double = random.next() < 0.5 ? -1 : 1
            var value = genes[tune] + sign * size
            // Off an end, the step goes the other way.
            if !band.contains(value) { value = genes[tune] - sign * size }
            return genes.with(tune, min(max(value, band.lowerBound), band.upperBound))
        case .options(let options):
            return genes.with(tune, random.pick(from: options, avoiding: genes[tune]))
        }
    }
}
