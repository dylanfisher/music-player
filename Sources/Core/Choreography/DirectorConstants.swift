import simd

/// The director's constants (ADR 0246, ADR 0247, ADR 0248).
extension Director {
    static let barBeats = 4
    static let sectionBeats = 64
    /// At most one burst in this many beats, in seconds at the beat's length, which a drop's
    /// realigning of the count or an unlocked clock counting onsets can't shorten.
    static let burstBeats = 32
    /// A drop moves the count to a phrase's downbeat at most once in this many beats; a drop
    /// with no burst is a shock this share of a burst's size.
    static let dropBeats: Float = 16
    static let smallDrop: Float = 0.3
    /// A drop bursts, decided on its own frame, when the music before the breakdown was
    /// intense, its peak, which falls over `peakSeconds` outside a breakdown and is held in
    /// one, reaching the burst's threshold; when it had a steady kick, at least `steadyKick`
    /// low onsets a beat over the `peakSeconds` before the breakdown, so the drop brings back
    /// a kick that was there, not a rare low hit in music without one; and when the track
    /// isn't calm. The onset itself has no size to judge: the analysis gives each one as 1.
    static let peakSeconds: Float = 16
    static let steadyKick: Float = 0.4
    /// The beats a breakdown must hold, past the four it takes to start, for its drop to
    /// burst: the hard reference track's outro falls for under one before its last kick.
    static let heldBreakdownBeats: Float = 2
    /// How long the flock must stay under the clump threshold before it's loosened, and for
    /// how long a loosening spread holds before it eases back.
    static let clumpSeconds: Float = 4
    static let loosenSeconds: Float = 6
    static let loosenSpread: Float = 0.6
    /// Silence this long, in seconds, is as idle as nothing tapped.
    static let idleSeconds: Float = 2
    /// What an idle phrase's downbeat can do: nothing that crosses the flock.
    static let idleEvents: [PhraseEvent] = [.hueJump, .flowFlip, .spread]
    /// What a phrase's downbeat can do when the music isn't intense enough for a comet.
    static let gentleEvents: [PhraseEvent] = [.hueJump, .spinFlip, .flowFlip, .spread]
    /// The drift's depth, the dynamics and the intensity's whitening come in over this many
    /// seconds from the director's start, so switching it on moves nothing in one frame.
    static let easeInSeconds: Float = 2
    /// A phrase's downbeat this soon after a burst, in beats, takes it as its event.
    static let mergeBeats: Float = 0.5
    /// After a comeback the dynamics read the fast intensity, handing back to the swell over
    /// this many beats.
    static let comebackBeats: Float = 4
    static let comebackRiseSeconds: Float = 0.1
    /// No entrance in a track's first seconds: the onsets' rate, started over with it and
    /// weighing as much as the level, climbs for about this long.
    static let entranceSeconds: Float = 10
    /// The drive between which the flock goes from a full field to none, so a quiet track's
    /// loudest part, which reads about 0.3, is still a wide field.
    static let fullField: ClosedRange<Float> = 0.3...0.6
    /// How far up a fully calm track's full field reaches past it: the owner's ambient tracks
    /// read up to 0.6 at their loudest and should stay a field that fills the frame.
    static let calmField: Float = 0.4
    /// How far a look's tightening (its pace, attraction, spin, flow, spread and distance, not
    /// its formation's own forces) is blended toward the ribbons at full intensity.
    static let loudMoodShare: Float = 0.8
    /// How much of the intensity's stops of light a quiet part dims by.
    static let quietLightShare: Float = 1.0 / 3
    /// The stops of light a fully calm track gains: its slow particles draw short lines, so
    /// the owner's ambient tracks drew a field near black at no dimming at all.
    static let calmLight: Float = 3
    /// A look's ease after a comeback runs in this many beats, no faster, so no value moves
    /// more than 3 of its spans a second.
    static let comebackLookBeats: Float = 2
    /// The most of its span a drifted value moves in a second, and for top speed and spread
    /// in the `comebackWindow` seconds after an entrance, a drop or a burst.
    static let fastestSpans: Float = 3
    static let comebackSpans: Float = 6
    static let comebackWindow: Float = 2
    /// A section's downbeat this soon after a burst's change of look, in beats, keeps it.
    static let lookHoldBeats = sectionBeats / 2
    /// How long a takeover lasts before a phrase's downbeat gathers it, in beats, and how
    /// long the gathering takes.
    static let takeoverBeats = 16
    static let gatherBeats: Float = 2
    /// How long a dubstep build takes to gather and dim the flock fully, in beats, and how
    /// far it gathers, dims and slows it.
    static let buildBeats: Float = 8
    static let buildGather: Float = 0.5
    static let buildDim: Float = 0.5
    static let buildSlow: Float = 0.3
    /// The drops trait from which a build gathers and a drop gets the largest burst.
    static let dropHeavy: ClosedRange<Float> = 0.5...0.9
    /// The intensity under which a part is quiet and over which it is loud, for the log and
    /// the bar shocks, and how far back it must come to leave.
    static let quietIntensity: Float = 0.3
    static let loudIntensity: Float = 0.7
    static let zoneMargin: Float = 0.05
    /// How far a trait of the character moves before the log says so again.
    static let characterLogged: Float = 0.15
    /// How far back from `LookDirector.calmLooks` the calm must come for the log to call it
    /// over.
    static let calmLeaving: Float = 0.1
    /// The wanderers' rates on the drift clock, in radians a second at rate 1, so each
    /// value turns over in about 13 to 40 seconds.
    static let slowestWander: Float = 0.15
    static let fastestWander: Float = 0.5
    /// The share of its rate the camera's distance and field of view wander at, on the plain clock:
    /// 30 to 105 s a turn. On the drift's, two waves each, hard music zoomed the view in and out some
    /// eleven times a minute, by a third.
    static let viewWander: Float = 0.4
    static func viewSway(
        _ rates: SIMD16<Float>, _ phases: SIMD16<Float>, at seconds: Float
    ) -> SIMD16<Float> { sin(viewWander * seconds * rates + phases) }
    /// Seconds for one turn of the hue around the wheel at drift rate 1.
    static let hueTurnSeconds: Float = 150
    /// How long the drift's rate takes to follow the music.
    static let rateSeconds: Float = 2
    /// The beats after the last low onset over which the kick counts as heard, for the
    /// pulse on the beat.
    static let kickHeardBeats: Float = 2
    /// With the map's grid, a beat shows its kick only if one was heard within about a beat:
    /// the grid runs on through a breakdown, the kick doesn't. A quarter over a beat, so a
    /// kick heard a little before its beat still counts.
    static let gridKickHeardBeats: Float = 1.25
    /// How far, in beats, a low onset may be from a grid beat to nudge the grid's phase, the
    /// most the nudge goes, and the share of the gap each onset closes.
    static let nudgeReach = 0.25
    static let nudgeShare = 0.1
    /// A gap under this, about a frame and a half at 138 BPM, is the frame's own and moves
    /// nothing.
    static let nudgeDeadband = 0.03
    /// How fast the pulse on the beat decays, as the analysis's onsets do.
    static let beatKickSeconds: Float = 0.15
    /// How long the level and bands the director reads take to follow the music, whatever the
    /// panel's smoothing gives the flock: its values were tuned on input eased this much, and
    /// with none they'd jump with each frame's level (ADR 0248).
    static let heardSeconds: Float = 0.3
    /// The melody's palette comes in and goes over this many seconds.
    static let melodyFade: Float = 3
    /// A calm look's drift waits this long past the last change's crossfade.
    static let driftMargin: Float = 10
    /// The wanderers: one for each value moved, and the last for the drift's rate.
    static let wanderers = 16
    static let phraseEvents = PhraseEvent.allCases
}
