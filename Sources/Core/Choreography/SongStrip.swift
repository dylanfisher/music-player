import Analysis

/// The tuning panel's song strip (ADR 0280): the whole track as the director's `SongPlan` sees
/// it, laid out in a width. The layout is made once a plan, for the view to draw into an image
/// it keeps; `now(at:leadBeats:)` gives what moves, the playhead and the lead window before
/// the next event, with no allocation. It reads the plan, never the analysis, so the strip
/// shows what the director will do, and a replaced plan (the deep map arriving) replaces it.
package struct SongStrip {
    /// A section of the map, from x to x.
    package struct Span: Equatable {
        package var from: Double
        package var to: Double
        package var kind: SongSection.Kind
        package var intensity: Float
    }

    /// A planned drop or arrival, or a drop the deep map reads as a fake.
    package struct Marker: Equatable {
        package var x: Double
        /// "D1" for the largest drop, "A2" for the second arrival, "F2" for a fake that the
        /// map ranks second among its drops.
        package var label: String
        package var isDrop: Bool
        /// A fake drop, which fires nothing and isn't prepared for.
        package var isFake = false
        /// The label's row, 1 where it would overlap the label before it on row 0.
        package var row: Int
        /// Where what built up to it starts, nil for none.
        package var build: Build?
        /// Whether the drop may take the picture over; always true for an arrival.
        package var takesOver: Bool
    }

    /// What built up to a drop, from x.
    package struct Build: Equatable {
        package var from: Double
        /// A rest, the music stopping before the drop, rather than a breakdown or a build.
        package var isRest: Bool
    }

    /// What the strip draws once a plan.
    package struct Layout: Equatable {
        package var width: Double = 0
        package var spans: [Span] = []
        package var markers: [Marker] = []
        /// The x of each phrase downbeat, where the deep map's bars are sure.
        package var ticks: [Double] = []
        /// The map's intensity, 0 to 1, every `curveStep` from x = 0.
        package var curve: [Float] = []
        /// Where the fade out starts, nil for a track that ends by a cut.
        package var fadeFrom: Double?
        /// Said in place of the track when there is nothing to draw.
        package var message: String?
        /// Said in a corner beside the track.
        package var note: String?
        /// The voice, the drums and the bass under the track, on its time axis
        /// (`lanes(of:width:)`), and said in their place when there are none.
        package var lanes: [Lane] = []
        package var lanesMessage: String?
    }

    /// What moves each refresh.
    package struct Now: Equatable {
        package var playhead: Double?
        /// The preparation before the next event, nil with none ahead.
        package var lead: Lead?
        /// Where the look on screen arrived, nil where that isn't known.
        package var look: LookMark?

        package init(playhead: Double? = nil, lead: Lead? = nil, look: LookMark? = nil) {
            self.playhead = playhead
            self.lead = lead
            self.look = look
        }
    }

    /// The look's arrival, and while it comes in, the band from there to the playhead.
    package struct LookMark: Equatable {
        package var x: Double
        /// The band's end, nil once the look has come in.
        package var bandTo: Double?
    }

    package struct Lead: Equatable {
        package var from: Double
        package var to: Double
        /// Whether the position is inside it, the director preparing now.
        package var preparing: Bool
    }

    /// The curve's spacing in points.
    package static let curveStep = 2.0
    /// A label's width in points, for keeping labels apart.
    package static let labelWidth = 22.0
    static let noPlan = "No song map yet: the director plays live until it is made."
    static let noLength = "The song map has no length."
    static let noDeepMap = "deep map still being made"

    package private(set) var layout = Layout()
    private var plan: SongPlan?
    /// The map the lanes are of.
    private var layers: SongMap?

    package init() {}

    /// Shows `plan` in `width`, with the lanes of `layers`, the map the app has, which gains
    /// its sound layers after the plan's; true where the layout changed and the drawn image is
    /// stale. The same plan and map again, which the panel hands over each refresh, change
    /// nothing, and comparing maps of shared storage costs next to nothing.
    package mutating func show(_ plan: SongPlan?, layers: SongMap?, width: Double) -> Bool {
        guard plan?.map != self.plan?.map || layers != self.layers || width != layout.width
        else { return false }
        self.plan = plan
        self.layers = layers
        layout = Self.layout(of: plan, width: width)
        // The plan comes through the render queue and the layers' map from main, so for a
        // refresh or two after a track change they are of two tracks: the lanes wait for the
        // plan's.
        let sameTrack = plan?.map.durationSeconds == layers?.durationSeconds
        (layout.lanes, layout.lanesMessage) = Self.lanes(of: sameTrack ? layers : nil, width: width)
        return true
    }

    /// Lays the plan and lanes shown out again in `width`; true where that changed the layout.
    package mutating func resize(to width: Double) -> Bool {
        show(plan, layers: layers, width: width)
    }

    /// The layout of `plan` in `width`, empty with a message where there's nothing to draw.
    package static func layout(of plan: SongPlan?, width: Double) -> Layout {
        var layout = Layout(width: width)
        guard let plan else {
            layout.message = noPlan
            return layout
        }
        let duration = plan.map.durationSeconds
        guard duration.isFinite, duration > 0 else {
            layout.message = noLength
            return layout
        }
        guard width > 0 else { return layout }
        func x(_ seconds: Double) -> Double {
            Self.x(at: seconds, duration: duration, width: width)
        }
        layout.spans = plan.map.sections.map { section in
            Span(
                from: x(section.startSeconds), to: x(section.endSeconds), kind: section.kind,
                intensity: section.intensity)
        }
        var lastOnRow0 = -Double.infinity
        let fakes = Set(plan.fakes.map(\.section))
        let marked = (plan.events + plan.fakes).sorted { $0.seconds < $1.seconds }
        layout.markers = marked.map { event in
            let at = x(event.seconds)
            let row = at - lastOnRow0 < labelWidth ? 1 : 0
            if row == 0 { lastOnRow0 = at }
            let isFake = fakes.contains(event.section)
            let label: String
            let isDrop: Bool
            switch event.kind {
            case .drop(let rank): (label, isDrop) = ("\(isFake ? "F" : "D")\(rank)", true)
            case .arrival(let rank): (label, isDrop) = ("A\(rank)", false)
            }
            return Marker(
                x: at, label: label, isDrop: isDrop, isFake: isFake, row: row,
                build: isFake
                    ? nil
                    : event.buildUp.map {
                        Build(from: x(event.seconds - $0.seconds), isRest: $0.kind == .rest)
                    }, takesOver: !isFake && event.takesOver)
        }
        if let phrases = plan.phrases, phrases.seconds > 0 {
            let last = min(phrases.grid.seconds(ofBeat: phrases.grid.count - 1), duration)
            var index = 0
            while phrases.start(of: index) <= last {
                layout.ticks.append(x(phrases.start(of: index)))
                index += 1
            }
        }
        layout.curve = (0...Int(width / curveStep)).map { step in
            plan.map.frame(at: Double(step) * curveStep / width * duration).intensity
        }
        if plan.fadesOut, let last = plan.map.sections.last {
            layout.fadeFrom = x(last.startSeconds)
        }
        if plan.map.deep == nil { layout.note = noDeepMap }
        return layout
    }

    /// A section kind's color, in sRGB, the same on the panel's strip and the corpus's
    /// reading sheets.
    package static func sectionColor(_ kind: SongSection.Kind) -> (
        red: Double, green: Double, blue: Double
    ) {
        switch kind {
        case .intro: (0.35, 0.45, 0.6)
        case .build: (0.85, 0.55, 0.15)
        case .breakdown: (0.2, 0.45, 0.85)
        case .drop: (0.85, 0.2, 0.2)
        case .main: (0.25, 0.6, 0.3)
        case .outro: (0.4, 0.4, 0.45)
        }
    }

    /// The x of `seconds` into a track of `duration` drawn in `width`, held inside it.
    package static func x(at seconds: Double, duration: Double, width: Double) -> Double {
        min(max(seconds / duration, 0), 1) * width
    }

    /// The playhead at `seconds`, the position the director plans from, and the lead window
    /// before the next event for a lead of `leadBeats`, as the director prepares
    /// (`SongPlan.advance`); and where `look` arrived, with its band while it comes in.
    package func now(at seconds: Double?, leadBeats: Float, look: LookStatus? = nil) -> Now {
        guard let plan, let seconds, seconds.isFinite, layout.width > 0,
            plan.map.durationSeconds > 0
        else { return Now() }
        let duration = plan.map.durationSeconds
        let width = layout.width
        let playhead = Self.x(at: seconds, duration: duration, width: width)
        var now = Now(playhead: playhead)
        if let next = plan.events.first(where: { $0.seconds > seconds }) {
            let start = next.seconds - plan.lead(next, leadBeats: leadBeats)
            now.lead = Lead(
                from: Self.x(at: start, duration: duration, width: width),
                to: Self.x(at: next.seconds, duration: duration, width: width),
                preparing: seconds > start)
        }
        if let look, let arrived = look.arrived {
            let x = Self.x(at: arrived, duration: duration, width: width)
            now.look = LookMark(x: x, bandTo: look.isChanging ? max(playhead, x) : nil)
        }
        return now
    }
}
