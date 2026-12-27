import Analysis
import simd

/// Cuts that come back because the music does (plan item 26, ADR 0627). The owner: "the more
/// repetitive the song, the more likely we want to do consistent on the beat cuts, 4/8/16 beats etc."
///
/// Each bar's first beat may cut. Whether the loop's cuts run, how many bars lie between them and the
/// view each lands on are draws a loop repeats (`LoopDraw`), so in a strong loop the same bar of it
/// cuts to the same view each time round, and as the loop weakens the draws come loose and the cuts
/// stop. Nothing keeps a set of views or their order. Where the loop's cuts end the camera stays, as
/// after a sequence (`CameraStay`). Values in, values out.
struct LoopCuts {
    /// What the director hears of the loop this step.
    struct Heard {
        var draw: LoopDraw
        /// The song's position in seconds, and how far the loops are followed (Loop Cuts), 0 to 1.
        var seconds: Double
        var share: Float
    }

    /// The bars the draws of whether and how often come from, and those between two cuts.
    static let phrase = 4
    static let gaps = [1, 2, 4]
    /// The fewest cuts before one may land on a view again by repeating: with fewer, a loop a bar long
    /// would cut from a view to itself.
    static let cutsApart = 4
    /// How much less likely each return makes the next one: a view's, and the figure's own.
    static let viewWear: Float = 0.03
    static let figureWear: Float = 0.12
    /// The strengths over which music that is not hard comes to take a loop's cuts, and how likely it
    /// is to at the most.
    static let mediumStrengths: ClosedRange<Float> = 0.82...0.94
    static let mediumShare: Float = 0.8
    /// How far each track leans to a loop's cuts, drawn once.
    static let leanings: ClosedRange<Float> = 0.75...1
    /// The share of today's sequences a loop's reading leaves, in music that doesn't loop and in a
    /// strong loop, whose cuts are the loop's.
    static let sequences: ClosedRange<Float> = 0.2...0.5
    /// The cuts after which the loop's end is stayed on.
    static let stayAfter = 4
    /// The views kept, for what a loop may still come back to, and where a riff may come back from
    /// longer ago. A new one is drawn among the first count of them.
    static let kept = 24
    static let keptReturning = 256
    /// The slots of the two draws.
    static let figureSlot: UInt32 = 1
    static let viewSlot: UInt32 = 2

    /// A view a bar's draw landed on: the place, the shot where a shape gave it, and how far the
    /// camera's own orbit had turned by then, which a return takes back.
    struct View {
        var origin: Int
        var formation: Formation
        var place: CameraCourse.Place
        var shot: CameraShot?
        var orbited: Float
    }

    var heard: Heard?
    /// How far the camera's own orbit has turned, in radians.
    var orbited: Float = 0
    /// Whether the loop's cuts have the camera, the cuts so far, the bar they count from (a phrase's
    /// first, or a section's) and the last bar stepped.
    private(set) var isOn = false
    private var count = 0
    private var start = 0
    /// The bars between the loop's cuts, as last drawn.
    private(set) var gap = 1
    private var stepped: Int?
    fileprivate(set) var views: [View] = []
    /// The bars between cuts, where the loop's cuts began this step, for the log.
    fileprivate(set) var began: Int?
    /// The log's words for that, before the bars.
    static let note = "camera loop, bars a cut: "

    /// Ends the loop's cuts with no stay, for what takes the camera from them.
    mutating func leave() { (isOn, count) = (false, 0) }

    /// How far a loop holds the camera now, 0 to 1.
    var hold: Float {
        guard let heard, let bar = heard.draw.loops.bar(at: heard.seconds) else { return 0 }
        return min(heard.share, 1) * heard.draw.hold(bar)
    }

    /// The share of today's sequences to leave, 1 with no reading.
    var leaves: Float {
        guard let heard else { return 1 }
        let left =
            Self.sequences.upperBound
            - (Self.sequences.upperBound - Self.sequences.lowerBound) * hold
        return 1 - min(heard.share, 1) * (1 - left)
    }

    /// What a step on a bar's first beat comes to: a cut on the bar, none, or the cuts' end.
    enum Step: Equatable {
        case cut, none
        case ended(run: Bool)
    }

    /// Steps the cuts on the first beat of bar `bar`, which may start a section or a `phrase` that
    /// the cuts, where they aren't running, count from. They begin where they `may`. `drawn` is how
    /// readily the camera cuts at all.
    mutating func step(
        _ heard: Heard, bar: Int, may: Bool, sectionStart: Bool, phrase: Bool, isHard: Bool,
        drawn: Float, energy: Float
    ) -> Step {
        if sectionStart || (phrase && !isOn) || bar < start { (start, stepped) = (bar, nil) }
        guard bar != stepped else { return .none }
        stepped = bar
        let first = bar - (bar - start) % Self.phrase
        let draw = heard.draw
        var random = draw.random(
            draw.origin(
                of: first, slot: Self.figureSlot, apart: Self.phrase, wear: Self.figureWear),
            slot: Self.figureSlot)
        var own = SeededRandom(seed: draw.seed ^ 0x26B2_1EA4)
        let strength = draw.loops.strengths[bar]
        let tier =
            isHard
            ? 1 : Self.mediumShare * TrackCharacter.smooth(strength, Self.mediumStrengths)
        let chance =
            min(heard.share, 1) * min(2 * drawn, 1) * tier * draw.hold(bar)
            * BoundOutline.within(Self.leanings, own.next())
        let drew = random.next()
        guard drew < chance else {
            defer { leave() }
            return isOn ? .ended(run: count >= Self.stayAfter) : .none
        }
        gap = Self.gap(
            random.next(), length: draw.loops.lengths[bar], energy: energy, lean: own.next())
        if !isOn {
            // At a loop's end the one cut left of it would be a stray one.
            let next = min(bar + gap, draw.loops.strengths.count - 1)
            guard may, bar == first, drew < chance * draw.hold(next) else { return .none }
            (isOn, began) = (true, gap)
        }
        return (bar - start) % gap == 0 ? .cut : .none
    }

    /// The bars between cuts, drawn by weight: near the loop's own length, fewer in a loud part, and
    /// as the track leans.
    static func gap(_ drawn: Float, length: Int, energy: Float, lean: Float) -> Int {
        let wanted = 0.5 * log2(Float(min(length, 4))) + 1.4 * (1 - energy) + lean - 0.5
        let weights = gaps.map { exp(-1.4 * abs(log2(Float($0)) - wanted)) }
        var left = drawn * weights.reduce(0, +)
        for (gap, weight) in zip(gaps, weights) {
            left -= weight
            if left <= 0 { return gap }
        }
        return gaps[gaps.count - 1]
    }

    /// The view `origin` drew on `formation`, as it stands now.
    func view(_ origin: Int, on formation: Formation) -> View? {
        views.last { $0.origin == origin && $0.formation == formation }.map(turned)
    }

    /// `view` with the orbit since taken back.
    func turned(_ view: View) -> View {
        var view = view
        view.place.angle = CameraCuts.wrapAngle(view.place.angle + view.orbited - orbited)
        view.orbited = orbited
        return view
    }

    /// Notes a cut to `view`, the bar's own from now on.
    mutating func landed(_ view: View) {
        count += 1
        views.removeAll { $0.origin == view.origin && $0.formation == view.formation }
        views.append(view)
        let kept = heard?.draw.returns == nil ? Self.kept : Self.keptReturning
        if views.count > kept { views.removeFirst(views.count - kept) }
    }
}

extension CameraCuts {
    /// Steps the loop's cuts: whether they have the camera, so nothing else draws a move. `free` where
    /// a build or a break has no part in it; `blocked` where rule 8 or a young look lets nothing cut,
    /// which leaves a bar's cut out and the count as it was.
    mutating func stepLoop(
        _ moment: Moment, due: Bool, free: Bool, blocked: Bool, idle: Bool, drawn: Float
    ) -> Bool {
        loop.began = nil
        let blocked = blocked || moment.holding
        guard let heard = loop.heard, heard.share > 0, free, let tier, tier != .calm else {
            loop.leave()
            return false
        }
        // A phrase's first beat is known only as it falls; the others fire in the frame that holds
        // them.
        guard due || moment.downbeat else { return loop.isOn }
        let ahead = moment.beatDue == true ? moment.timeToBeat ?? 0 : 0
        let beat = Double(moment.beatSeconds)
        let half = heard.seconds + Double(ahead) + 0.5 * beat
        guard let bar = heard.draw.loops.bar(at: half),
            half - heard.draw.loops.starts[bar] < beat
        else { return loop.isOn }
        let step = loop.step(
            heard, bar: bar,
            may: !blocked && idle, sectionStart: moment.sectionStart, phrase: moment.downbeat,
            isHard: tier == .hard, drawn: drawn, energy: course.energy)
        switch step {
        case .cut where !blocked: cutWithLoop(moment, heard: heard, bar: bar)
        case .ended(run: true): stay.begin(asRun: true)
        case .cut, .none, .ended: break
        }
        return loop.isOn
    }

    /// Cuts to the view of the bar this one repeats, or with none to one drawn from where the shape
    /// reads and from the views the loop has shown.
    private mutating func cutWithLoop(_ moment: Moment, heard: LoopCuts.Heard, bar: Int) {
        let formation = moment.formation
        let apart = LoopCuts.cutsApart * loop.gap
        let origin = heard.draw.origin(
            of: bar, slot: LoopCuts.viewSlot, apart: apart, wear: LoopCuts.viewWear)
        let before = standing
        let kept = loop.view(origin, on: formation)
        let drawn = kept.flatMap { Self.reads($0.place, after: before) ? $0 : nil }
        guard var view = drawn ?? drawView(moment, heard: heard, bar: bar) else { return }
        view.origin = origin
        (frame.angle, frame.elevation) = (view.place.angle, view.place.elevation)
        (cutDistance, tween, frame.cut, sinceCut) = (view.place.distance, nil, true, 0)
        if let shot = view.shot { self.shot = shot }
        loop.landed(view)
        landed(from: before)
    }

    /// Whether a jump from `last` to `next` reads as a cut and not a glitch (`CameraShot.leastTurn`).
    static func reads(_ next: CameraCourse.Place, after last: CameraCourse.Place) -> Bool {
        let turn = acos(min(max(simd_dot(next.way, last.way), -1), 1))
        return turn >= CameraShot.leastTurn || abs(next.distance / last.distance - 1) >= 0.2
    }

    /// A view drawn anew for bar `bar`: the shape's, free places where it has none, and those the loop
    /// showed on it, weighed by the course.
    private mutating func drawView(
        _ moment: Moment, heard: LoopCuts.Heard, bar: Int
    ) -> LoopCuts.View? {
        var random = heard.draw.random(bar, slot: LoopCuts.viewSlot)
        let (formation, before, orbited) = (moment.formation, standing, loop.orbited)
        func view(_ place: CameraCourse.Place, _ shot: CameraShot?) -> LoopCuts.View {
            LoopCuts.View(
                origin: bar, formation: formation, place: place, shot: shot, orbited: orbited)
        }
        var views = loop.views.suffix(LoopCuts.kept).filter { $0.formation == formation }.map(
            loop.turned)
        if formation.shotViews.isEmpty {
            for _ in 0..<CameraCourse.candidates {
                let turn = (1 + random.next()) / 3 * 2 * .pi
                views.append(
                    view(
                        CameraCourse.Place(
                            angle: Self.wrapAngle(
                                frame.angle + (random.next() < 0.5 ? turn : -turn)),
                            elevation: (random.next() * 2 - 1) * Self.maxElevation,
                            distance: BoundOutline.within(Self.distances, random.next())), nil))
            }
        } else {
            let shown = FlockCamera(
                azimuth: frame.angle, elevation: frame.elevation, distance: 1)
            // A figure read whole keeps its one distance (ADR 0302).
            let whole = formation.shapeKind.organicWhole
            let shots = CameraShot.shots(
                of: whole
                    ? formation.shotViews.map { ShapeView(offAxis: $0.offAxis, side: $0.side) }
                    : formation.shotViews,
                after: CameraShot(way: shown.back, axis: moment.axis, size: shot.size),
                axis: moment.axis,
                sizes: whole ? [.full] : moment.planned?.sizes ?? moment.sizes, turning: 0)
            views += shots.map { shot in
                let (angle, elevation) = Self.angles(shot, axis: moment.axis)
                return view(
                    CameraCourse.Place(angle: angle, elevation: elevation, distance: shot.distance),
                    shot)
            }
        }
        views.removeAll { !Self.reads($0.place, after: before) }
        let weights = views.map { course.weight($0.place, from: before) }
        var left = random.next() * weights.reduce(0, +)
        for (view, weight) in zip(views, weights) {
            left -= weight
            if left <= 0 { return view }
        }
        return views.last
    }
}
