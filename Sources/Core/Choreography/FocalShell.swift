import Foundation

/// The focal shell (ADR 0417): the light of the flock weighted by a band about a depth through
/// its body as the camera sees it, over a floor, the total kept, so a thin slice of the body
/// stands sharp and the rest is dimmed. Light only: nothing moves a particle, and the camera
/// doesn't answer it. The renderer measures the body's depth, its centre of light and its near
/// and far surfaces, and draws the band there (`FlockFocalShaders`); this decides how much
/// and where.
///
/// How much: Focal Shell times the music's sharpness, its hardness out of calm, the more
/// so the sparser its onsets, and times the look's depth, whole with a shape or a formation
/// and less on a free look; little on calm music.
///
/// Where: coming into focus is a move. On a phrase's downbeat, or on sharp music any bar's,
/// once the band has drifted out of focus, its depth eases through the body to the centre of
/// light over `moveBeats` while it narrows, so the frame lands sharp. It holds there, the
/// sharper the music the shorter, then widens and slides toward one surface, the other each
/// time, until the next move. The sharper the music, the sooner it is out of focus enough for
/// the next bar to bring it back.
package struct FocalShell {
    /// What the renderer draws.
    package struct Frame: Equatable {
        /// How much of the light the band takes, 0 for none.
        package var strength: Float = 0
        /// The band's middle across the body's depth: 0 at its centre of light, -1 at its near
        /// surface and 1 at its far.
        package var place: Float = 0
        /// The band's width, the deviation of its Gaussian, as a share of the body's depth.
        package var width: Float = FocalShell.softWidth

        package static let none = Frame()
    }

    /// What one step hears.
    struct Moment {
        /// Focal Shell, the panel's.
        var lever: Float
        var hardness: Float
        var calm: Float
        /// The onsets a beat.
        var onsets: Float
        /// The look's depth, 0 to 1 (`depth(of:)`).
        var depth: Float
        /// The beat clock's count, and when the last phrase's downbeat came: a bar's downbeat
        /// is where the count moves onto a multiple of a bar, a phrase's where the time moves.
        var beats: Int
        var phraseAt: Float
        /// The beat's length in seconds.
        var beat: Float
        var dt: Float
    }

    /// The band's width in focus and out of it.
    static let sharpWidth: Float = 0.15
    static let softWidth: Float = 0.45
    /// How far toward a surface the band slides as it drifts out of focus.
    static let side: Float = 0.8
    /// The beats a move takes.
    static let moveBeats: Float = 1.5
    /// How far out of focus, 0 to 1, the band must be for a move.
    static let outOfFocus: Float = 0.5
    /// The music's sharpness from which any bar's downbeat brings the focus back.
    static let barSharpness: Float = 0.4
    /// The bars the band holds in focus and drifts out over: the first on the sharpest music,
    /// the second added as the sharpness falls to 0.
    static let holdBars: (sharpest: Float, more: Float) = (1, 3)
    static let driftBars: (sharpest: Float, more: Float) = (2, 6)
    /// The seconds the strength follows the music over.
    static let strengthSeconds: Float = 2
    /// The onsets a beat at which the music counts as sparse, and as dense.
    static let sparseOnsets: (sparse: Float, dense: Float) = (1, 3)

    /// The light a particle outside the band keeps, before the gain that keeps the total.
    package static let floor: Float = 0.12
    /// The slabs across the view the renderer measures the body's light in, from
    /// `depthReach` in front of the flock's centre to as far behind it.
    package static let depthBins = 128
    package static let depthReach: Float = 2 * FlockSpace.gridHalfWidth
    /// The shares of the light nearer than the body's near surface and than its far one.
    static let surfaces: (near: Float, far: Float) = (0.1, 0.9)

    private(set) var frame = Frame.none
    /// How far out of focus the band is: 0 in focus, 1 out.
    private var blur: Float = 1
    private var sinceLanding: Float = 0
    /// The surface the next drift slides toward, -1 or 1.
    private var towards: Float = 1
    /// A move under way: where it set out from, its blur then, and how far along it is.
    private var move: (place: Float, blur: Float, done: Float)?
    private var beats = 0
    private var phraseAt: Float = 0

    /// The music's sharpness, 0 to 1: its hardness out of calm, the sparser the more.
    static func sharpness(hardness: Float, calm: Float, onsets: Float) -> Float {
        let range = sparseOnsets.dense - sparseOnsets.sparse
        let sparse = 1 - min(max((onsets - sparseOnsets.sparse) / range, 0), 1)
        return min(max(hardness * (1 - calm) * (0.7 + 0.3 * sparse), 0), 1)
    }

    /// The band's strength for the moment: Focal Shell times the sharpness, a quarter on music
    /// with none, and times the look's depth; a quarter of that on the calmest music.
    static func strength(_ moment: Moment) -> Float {
        let sharp = sharpness(hardness: moment.hardness, calm: moment.calm, onsets: moment.onsets)
        return moment.lever * (0.25 + 0.75 * sharp) * (1 - 0.75 * moment.calm) * moment.depth
    }

    /// How much depth `shape` gives the band to work with: whole with a shape or a formation,
    /// 0.6 on a free look, whose body is a cloud; on sharp music, by `sharp` (the soft looks'
    /// `SoftVisits.reach`), whole on any look, so the soft look's few bars come into focus
    /// as fully as a shape does (ADR 0426).
    static func depth(of shape: LookShape, sharp: Float = 0) -> Float {
        0.6 + 0.4 * max(shape.formed, min(max(sharp, 0), 1))
    }

    /// The body's near surface, centre of light and far surface in `bins`, light by slab as
    /// `depthBins` lays them out, as offsets from the flock's centre's depth: the depths
    /// `surfaces.near`, a half and `surfaces.far` of its light lie nearer than; nil for none.
    package static func body(of bins: [Float]) -> SIMD3<Float>? {
        let total = bins.reduce(0, +)
        guard total > 0 else { return nil }
        let slab = 2 * depthReach / Float(bins.count)
        func depth(_ share: Float) -> Float {
            var below: Float = 0
            for (index, light) in bins.enumerated() where light > 0 {
                if below + light >= share * total {
                    let within = (share * total - below) / light
                    return (Float(index) + within) * slab - depthReach
                }
                below += light
            }
            return depthReach
        }
        return SIMD3(depth(surfaces.near), depth(0.5), depth(surfaces.far))
    }

    /// The band `frame` draws on a `body` (`body(of:)`) whose centre is `centre` from the eye,
    /// as the shader reads it: x the strength, y the middle's depth from the eye, z the
    /// deviation, w the gain over `bins` that keeps the total light; zero for none.
    package static func band(
        _ frame: Frame, body: SIMD3<Float>?, bins: [Float], centre: Float
    ) -> SIMD4<Float> {
        guard frame.strength > 0, let body else { return .zero }
        let toward = frame.place < 0 ? body.y - body.x : body.z - body.y
        let middle = body.y + frame.place * toward
        // A slab wide at least, so a flat body seen face on still has a band to fill.
        let slab = 2 * depthReach / Float(max(bins.count, 1))
        let deviation = max(frame.width * (body.z - body.x), slab)
        var (kept, total): (Float, Float) = (0, 0)
        for (index, light) in bins.enumerated() where light > 0 {
            let off = ((Float(index) + 0.5) * slab - depthReach - middle) / deviation
            kept += light * (floor + (1 - floor) * exp(-0.5 * off * off))
            total += light
        }
        guard kept > 0 else { return .zero }
        return SIMD4(frame.strength, centre + middle, deviation, total / kept)
    }

    mutating func step(_ moment: Moment) -> Frame {
        let dt = max(moment.dt, 0)
        let sharp = Self.sharpness(
            hardness: moment.hardness, calm: moment.calm, onsets: moment.onsets)
        frame.strength +=
            (Self.strength(moment) - frame.strength) * (1 - exp(-dt / Self.strengthSeconds))
        let barSeconds = Float(Director.barBeats) * moment.beat
        let bar = moment.beats != beats && moment.beats % Director.barBeats == 0
        let phrase = moment.phraseAt != phraseAt
        (beats, phraseAt) = (moment.beats, moment.phraseAt)
        if move == nil, blur >= Self.outOfFocus, phrase || bar && sharp >= Self.barSharpness {
            move = (frame.place, blur, 0)
        }
        if var moving = move {
            moving.done = min(moving.done + dt / (Self.moveBeats * moment.beat), 1)
            let eased = moving.done * moving.done * (3 - 2 * moving.done)
            frame.place = moving.place * (1 - eased)
            blur = moving.blur * (1 - eased)
            move = moving.done < 1 ? moving : nil
            if move == nil { (sinceLanding, towards) = (0, -towards) }
        } else {
            sinceLanding += dt
            let hold = (Self.holdBars.sharpest + Self.holdBars.more * (1 - sharp)) * barSeconds
            let drift = (Self.driftBars.sharpest + Self.driftBars.more * (1 - sharp)) * barSeconds
            if sinceLanding > hold { blur = min(blur + dt / drift, 1) }
            frame.place = towards * Self.side * blur
        }
        frame.width = Self.sharpWidth + (Self.softWidth - Self.sharpWidth) * blur
        return frame
    }
}

extension Director {
    /// `direction` with the focal shell's frame, after every stage that sets the look.
    /// The music's sharpness, read here once, also paces the soft looks' visits (ADR 0426),
    /// for the next step's changes of look.
    mutating func focused(_ direction: Direction, base: TuningValues, dt: Float) -> Direction {
        var direction = direction
        let onsets = intensity.onsetRate * clock.beatSeconds
        looks.hear(
            sharpness: FocalShell.sharpness(
                hardness: shown.hardness, calm: shown.calm, onsets: onsets),
            barSeconds: Float(Director.barBeats) * clock.beatSeconds,
            resting: cues.isBreakdown || zone < 0, dt: dt)
        let focal = focalShell.step(
            FocalShell.Moment(
                lever: base.float(.focalShell), hardness: shown.hardness, calm: shown.calm,
                onsets: onsets,
                depth: FocalShell.depth(
                    of: direction.look.shape, sharp: looks.band.visits.reach),
                beats: clock.beats, phraseAt: phraseAt, beat: clock.beatSeconds, dt: dt))
        direction.focal = sceneShift.deepened(synthSwell.sharpened(focal))
        return direction
    }
}
