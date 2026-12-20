/// What each parameter does, for the tuning panel's question marks and tooltips (ADR 0247): one
/// or two plain sentences, what it changes and what turning it up shows.
extension Tune {
    package var help: String {
        switch self {
        case .timestep:
            "How far each frame moves the flock. Smoothed, the default, follows an average of "
                + "the clock; Fixed to frames steps by the screen's frame interval, so timing "
                + "jitter doesn't reach the motion; Measured follows the clock frame by frame."
        case .streaks:
            "How each particle is drawn: a one-pixel line back along its velocity, a line back "
                + "to where it was last frame, or a soft, wider capsule."
        case .softLimits:
            "On, the default, most particles are held between the lowest speed and the "
                + "flock's pace, the top speed times the force scale, and a quarter of them may "
                + "run up to the headroom times the top speed: past the speed knee their speed "
                + "bends toward that ceiling, which nothing passes, and they keep a hit's speed, "
                + "and on calm music any push's, longer, so a few run past the slow bulk. Off, "
                + "every speed is clamped between the lowest and the top speed each frame."
        case .sceneCap:
            "Draws the particles into a smaller picture on a big screen and scales it up, which "
                + "saves GPU time. Off, the default, every screen pixel is drawn, the crispest look."
        case .upscale:
            "How the capped picture is scaled up to the screen: Linear blends neighboring "
                + "pixels, softer; Nearest repeats them, blockier but sharp."
        case .trails:
            "Keeps a fading copy of the frames before, so particles leave trails."
        case .orbForces:
            "Lets the orbs push, pull and spin the flock. Off, only the flock's own rules and "
                + "the events move it."
        case .orbDrawing:
            "Draws each orb's glowing core, halo and onset ring over the particles."
        case .cameraOrbit:
            "Circles the camera slowly around the flock."
        case .halving:
            "Halves the particles when frames run late for two seconds, down to 50,000. Off, "
                + "the default, the count chosen is always the count drawn."
        case .audio:
            "Where the music the flock follows comes from: what's playing, held still, none, "
                + "or a 120 BPM test pattern with breakdowns and drops."
        case .audioSmoothing:
            "How long the level and bands take to follow the music. Higher is calmer; 0, the "
                + "default, follows every change."
        case .alignment:
            "How strongly each particle turns to move with its neighbors. Higher makes long "
                + "parallel ribbons."
        case .cohesion:
            "How strongly particles in a sparse area are drawn toward the crowd. Higher makes "
                + "tighter clumps."
        case .separation:
            "How strongly particles in a crowded area push apart. Higher spreads crowds out."
        case .crowdDensity:
            "The crowding the flock settles at: below it particles gather, above it they "
                + "spread. Higher makes denser, brighter ribbons."
        case .flowStrength:
            "How strongly a slowly changing current stirs the flock. Higher swirls it more."
        case .flowSpeed:
            "How fast the stirring current moves."
        case .flowScale:
            "How fine the stirring current is. Higher makes smaller swirls."
        case .centerPull:
            "A weak spring that keeps the flock centered. Higher gathers it into a ball."
        case .boundPull:
            "How hard particles that leave the sphere are pulled back in."
        case .selfHeld:
            "How much the flock holds itself together in place of the sphere: a particle on "
                + "its outskirts is drawn back toward where the flock is densest around it, so "
                + "the outline is what the flock settles into, lobes and arms rather than a "
                + "ball. At 1 there is no sphere, only the grid's edge; 0 is the sphere."
        case .localOrder:
            "Scales each particle's noise by how well its neighbors agree, where Order and "
                + "disorder is above 0. Over 0, aligned streams grow restless and loose "
                + "patches calm, so order forms and dissolves in places; under 0, streams "
                + "freeze and the seams between them boil."
        case .flockOrder:
            "Puts the flock where it tips between ordered streams and a boil: the alignment is "
                + "raised and the noise set to the measured edge, so bodies form, merge and "
                + "split. The director then moves Local order by the part. 0 is the flock as before."
        case .densityDrag:
            "Slows each particle where the flock is dense and speeds it where it is sparse, so a "
                + "body moves heavily while thrown pieces fly and slow as they rejoin. 0 is off."
        case .holdRange:
            "How far around itself a particle sees the flock it is drawn back to, in the "
                + "sphere's radii: short splits the body into lobes, long holds it as one."
        case .topSpeed:
            "The fastest a particle moves. Higher makes the whole picture faster."
        case .lowestSpeed:
            "The slowest a particle moves. Higher keeps everything moving."
        case .headroom:
            "With soft limits, how far the fastest particles may go: a push carries a few of "
                + "them toward this many times the top speed, never past it, and they keep a hit's "
                + "speed, and on calm music any push's, longer than the rest, which stop at the "
                + "flock's pace."
        case .speedKnee:
            "With soft limits, the share of the flock's pace a fast particle reaches before "
                + "pushes start to give way. Lower bends more of them toward their ceiling; the "
                + "rest stop at the pace."
        case .forceScale:
            "With soft limits, what the steering forces are multiplied by, and the share of the "
                + "top speed most particles stop at. The director lowers it for calm music, so "
                + "the flock moves more gently and slower; the bound, the shapes' and formations' "
                + "pulls, the haze's wind and the events keep their strength."
        case .levelPace:
            "How much the music's loudness raises the top speed."
        case .speedSpread:
            "How widely particles vary in speed from cell to cell: 0 moves all at one pace, "
                + "higher lets some cells crawl while others race, widened on calm music."
        case .orbAttraction:
            "How strongly each orb pulls particles in from beyond its shell."
        case .orbRepulsion:
            "How strongly each orb pushes out particles inside its shell."
        case .orbShell:
            "Where an orb's push gives way to its pull, in orb radii; particles gather in a "
                + "shell there. Higher makes wider shells."
        case .orbSpin:
            "How fast particles are swept around each orb's axis. Higher makes vortices."
        case .orbReach:
            "How far an orb's forces reach, in orb radii."
        case .onsetKick:
            "How hard an orb kicks particles outward when its onset hits."
        case .onsetStrength:
            "How much an onset strengthens its orb for a moment."
        case .onsetSwell:
            "How much an onset swells its orb for a moment."
        case .orbAttack:
            "How long an orb's shape and push take to follow an onset. Lower is snappier."
        case .orbEase:
            "How long an orb takes to follow its bands' energy."
        case .idleStrength:
            "How strong the orbs are with nothing playing, so the flock still moves."
        case .bandStrength:
            "How much an orb's bands strengthen it. Higher lets loud bands dominate."
        case .orbRadius:
            "An orb's size at rest, which scales its shell and reach."
        case .bandSwell:
            "How much an orb's bands swell it."
        case .pathRadius:
            "How far from the center the orbs travel."
        case .pathSpeed:
            "How fast the orbs travel their paths."
        case .orbCount:
            "How many orbs push the flock, 2 to 8; the bands and onsets are shared out among "
                + "them. More makes a busier, more tangled flock."
        case .spread:
            "From 0, ribbons, to 1, a field the particles fill evenly and nearly rest in, "
                + "where shocks cross like waves in sand."
        case .spreadDensity:
            "The crowding a full spread settles at. Lower spreads the field thinner."
        case .spreadSeparation:
            "How much a full spread multiplies separation."
        case .spreadFlowScale:
            "How much finer the stirring current is at full spread."
        case .spreadFlowSpeed:
            "How fast the stirring current moves at full spread, as a share of its speed."
        case .shockKick:
            "The speed a shock's ring gives what it passes. Higher throws particles farther on "
                + "each beat."
        case .shockSpeed:
            "How fast a shock's ring widens."
        case .shockWidth:
            "How thick a shock's ring is."
        case .shockReach:
            "How far a full shock's ring travels before it ends."
        case .minorShocks:
            "How strong the shocks from mid and high onsets are, against the kick's."
        case .hitLight:
            "How much brighter a particle an event hits glows."
        case .hitWhite:
            "How far toward white a hit particle goes, so hits show even where the picture is "
                + "already bright."
        case .hitSpeed:
            "How far past the top speed a hit lets a particle fly, as a multiple."
        case .hitSeconds:
            "How long a hit's glow and extra speed take to fade."
        case .beatPulse:
            "How much the whole picture brightens on a kick: on each kick the drums tracker "
                + "hears, wherever it falls, and not on a snare; where it hears none, on the beat."
        case .cameraPunch:
            "How far the camera zooms in on a kick, as a share of the field of view. 0 keeps the "
                + "field of view still on a kick, so only particles move. Its kicks are the light "
                + "pulse's."
        case .kickHardness:
            "How hard the kick hits: it scales the kick's shock, brightness pulse, camera "
                + "punch and thump; the shock stops growing at 0.75 of the onset kick. With the "
                + "director on, intense music gets nearly all of it and quiet music nearly none."
        case .thump:
            "How far a kick pushes every particle out from the center, the farther ones more, "
                + "and lets them back as it fades; the flock's forces answer the push. Its kicks "
                + "are the light pulse's."
        case .burstKick:
            "How hard a burst throws the flock outward."
        case .burstSeconds:
            "How long a burst's scatter keeps the flock loose, and how long the change of look "
                + "after it takes."
        case .burstSpeed:
            "How much a burst's scatter raises the top speed."
        case .eventAim:
            "How far from the center a burst may start and a comet may pass."
        case .cometKick:
            "How hard a comet throws what it hits."
        case .cometDrag:
            "How much of a comet's push drags particles along its path, the rest pushing them "
                + "aside."
        case .cometRadius:
            "How wide a comet's channel is."
        case .cometWake:
            "How far behind its head a comet keeps pushing."
        case .cometSeconds:
            "How long a comet takes to cross. Lower is faster and more violent."
        case .cometGlow:
            "How bright the particles at a comet's head are."
        case .occupiedDensity:
            "How crowded a cell must be to count toward the occupancy, the share of the "
                + "sphere the flock fills."
        case .spreadLight:
            "How much the light rises as the flock fills more of the picture, so a field is "
                + "as bright as the ribbons."
        case .stereoSpread:
            "How much a wide mix loosens the flock, from the side channel's share of the "
                + "sound over a usual master's. 0 is the picture without it."
        case .stereoOrbs:
            "How far each group of orbs leans toward the side its bands are panned to, so a "
                + "hard-panned sound draws the flock its way. 0 is the picture without it."
        case .stereoSides:
            "How hard the flock follows the stereo image: the particles of each band group "
                + "are pushed toward the side its sound is panned to, and a wide mix pulls the "
                + "flock's two sides apart, along the screen. 0 is the picture without it."
        case .stereoLight:
            "How brightly a hit panned to one side lights that side of the flock, in "
                + "scattered sparks. 0 is the picture without it."
        case .stereoTone:
            "How far a wide mix turns the hue of the flock's two sides apart, the right "
                + "warmer, the left cooler; a mono mix keeps one hue. 0 is the picture without it."
        case .stereoHits:
            "How far a hat's, a snare's or a piano note's answer leans to the side its sound "
                + "is panned to. 0 is the picture without it."
        case .director:
            "Lets the director move the values around the panel's, follow the song and fire "
                + "events. Off, the picture uses the panel's values only."
        case .driftDepth:
            "How far the values wander between events. Higher changes the picture more over "
                + "time."
        case .driftRate:
            "How fast the values wander."
        case .phraseLength:
            "How many beats a phrase runs; each phrase's first beat fires an event. Where the "
                + "song's map is sure of its bars, a phrase is 8 of them instead."
        case .directorBurst:
            "How big the bursts on drops and entrances are. 0 turns them off."
        case .directorComet:
            "How big the director's comets are. 0 turns them off."
        case .directorShift:
            "How far a phrase's jump of hue or change of spread goes."
        case .barAccent:
            "How strong the shock and flash on each bar's first beat are."
        case .clumpOccupancy:
            "Under this occupancy for four seconds the flock counts as clumped and is "
                + "loosened."
        case .intensityLight:
            "How many stops the intensity moves the light: at 1.5 the most intense part is "
                + "about three times as bright as the middle, the quietest about 0.7 times: a quiet "
                + "part's wide field carries its light."
        case .intensityWhite:
            "How far intense parts go toward white."
        case .burstIntensity:
            "How intense the music after a drop or an entrance must be for a burst. Higher "
                + "keeps bursts for the biggest moments."
        case .entranceRise:
            "How sharply the music must rise within about two beats, on the track's own scale "
                + "from its quietest to its loudest, to count as an entrance. Higher needs a "
                + "bigger change."
        case .cometIntensity:
            "How intense the music must be for the director to send a comet."
        case .dynamicSpread:
            "How far the intensity moves the spread: quiet parts loosen into a wide, slow "
                + "field, loud parts tighten."
        case .dynamicSpeed:
            "How many stops the intensity moves the top speed, slower when quiet and faster "
                + "when loud."
        case .dynamicDistance:
            "How far quiet parts move the camera back; loud parts bring it close."
        case .dynamicStreak:
            "How many stops the intensity moves the streak length, longer when loud."
        case .dynamicShocks:
            "How much quiet parts weaken the onset shocks; at 1 a quiet part has none."
        case .calmSlowing:
            "How much a calm track slows everything: few onsets, no steady beat, quiet. At "
                + "0.6 a fully calm track moves at 40% of the pace."
        case .slowBody:
            "How much of a calm track's slow body music that isn't calm takes: the flock's "
                + "speed, the flow, the orbs, the shapes' spin and the camera's orbit slow, a "
                + "look holds longer and changes more slowly, the camera's moves last longer, "
                + "and the calm swarm, haze, slow trails and swimmers come in, while kicks, "
                + "snares, colour, light, bursts and cuts keep the music's own pace, larger by "
                + "Accent Lift. The director gives it to medium music and less of it to hard "
                + "music, whole in a main part, more in a breakdown, less into a build and "
                + "none at a drop, back over a few bars. 0 leaves the body's pace as it was."
        case .accentLift:
            "How much the accents gain while Slow Body slows the body, so they carry the "
                + "pace: the kick's and snare's throws, the shocks, colour on hits, comets, "
                + "sparkle, the piano's glints and bursts grow, and a hit's light a little. "
                + "Nothing changes with Slow Body at 0 or at a drop."
        case .partShare:
            "How far the director reads the part playing rather than the whole track: how "
                + "hard, fast and calm the music is now moves the looks' pace and ease, what the "
                + "calm holds back, the light, the pump, Slow Body, the swimmers and the focal "
                + "shell, over a bar at a section's start. The track's formations, palettes and "
                + "drops stay its own. 0 reads the whole track alone."
        case .pulseAnswer:
            "While the map hears a sure sidechain, gate or tremolo, the body swells at its rate "
                + "in place of the beat's breath; under a wobble or a Reese bass's beating the "
                + "flow's strength swings with it. Deeper pulses answer more. 0 leaves them alone."
        case .acidRise:
            "As an acid line's filter opens, the flock brightens and more of it burns white, "
                + "and it loosens again as the filter closes. A sweep up leads the rise a little. "
                + "0 leaves the light alone."
        case .swellAnswer:
            "As a synth swells over seconds, the flock brightens, saturates and its edge "
                + "hardens while the body draws in a little; as the swell falls they loosen. "
                + "Drums and a steady loud passage don't count. 0 leaves swells unanswered."
        case .spaceAnswer:
            "A wet track, one with a long reverb, lengthens the streaks and slow trails, and a "
                + "dry one shortens them, eased over a bar. It needs the track's map. "
                + "0 leaves the trails alone."
        case .crashAnswer:
            "A crash washes the flock with light and lets the body out a little, fading as the "
                + "cymbal rings out; a cymbal swell brightens the hats' sparkle into the next "
                + "part. 0 leaves cymbals unanswered."
        case .momentAnswer:
            "The track's hardest hit throws and lights hardest, its quietest point stills and "
                + "dims the body, a fill stutters pieces of it out, and a fake drop holds the "
                + "build. It needs the track's map. 0 leaves these moments unanswered."
        case .rhythmAnswer:
            "Each part's rhythm shapes the background pulse: half time pulses every second "
                + "beat, larger and slower, a break or tresillo pulses on its own hits, swung "
                + "ones late, and a part with no beat lets the pulse go. It needs the track's map."
        case .turnAnswer:
            "Where the drums, bass or voice drop out or come back inside a part, the flock "
                + "loosens, dims and drifts while they are gone and swells a little on the bar "
                + "they return. It needs the track's map. 0 leaves these turns unanswered."
        case .tomClapAnswer:
            "Each tom throws a piece of the body, turning with its pitch, so a tom run rolls "
                + "round. A clap flicks light across the body's edge in place of the snare's."
        case .arcAnswer:
            "The track's shape paces its plan: a ramp keeps its biggest looks for late, an "
                + "arch for its peak, and an even track dwells longer. Dissonance leans to "
                + "rougher looks, and moving chords change color more. It needs the track's map."
        case .litShare:
            "The share of the frame a calm track keeps lit. Under it, slow forces spread the "
                + "flock wider and the picture brightens, over tens of seconds, never at once."
        case .focusHold:
            "How far the director leans the picture toward somewhere to look: an even field "
                + "of particles gathers its light (less of the frame kept lit, denser banks, "
                + "less spread, a stronger pull to the orbs), and one small object alone opens "
                + "up. It moves over seconds, never during a takeover, a drop or a burst. Needs "
                + "the director; 0 leaves the picture as it was."
        case .ambientWind:
            "How hard a calm track's particles follow the haze: layers drifting past each "
                + "other at different depths, and a cloud's slow curl. 0 turns it off."
        case .hazeLayers:
            "How many layers of haze lie across the flock, around which the count wanders."
        case .ambientHold:
            "The longest a calm track keeps one look before the director changes part of it. "
                + "The hold itself wanders around this."
        case .hazeBanks:
            "How hard a calm track's haze gathers into banks: a few large dense places that "
                + "slide and change over minutes, with thin veils between. 0 leaves it even."
        case .cameraCuts:
            "How often hard music's camera cuts, in one frame, to another side, height or "
                + "distance on a phrase's downbeat: the chance a section's start cuts, half that "
                + "a phrase's. Between cuts it pushes in slowly; music that doesn't cut swings in "
                + "and out. 0 holds the camera to the drift alone."
        case .cameraTurnCeiling:
            "The fastest the camera turns on average over a bar, in radians a second: an eased "
                + "move that would turn faster takes longer. Cuts aren't turns and don't count. "
                + "The director lowers it on calm music and raises it a little on hard music."
        case .cameraRollCeiling:
            "The fastest calm music's camera rolls about its line of sight, in radians a "
                + "second, as its slow path tilts the picture a few degrees either way. 0 keeps "
                + "the picture level. The director lowers it on the calmest music."
        case .cameraGlide:
            "How long the view takes to catch up with what turns it, in seconds: the moves, a "
                + "change of look's framing and a shape's pull toward its views all turn it as "
                + "one, so two causes close together make one smooth turn, not two steps. Cuts "
                + "stay instant. 0 turns the view at once, as before."
        case .cameraPace:
            "The least an ordinary eased camera move lasts, in seconds: a section's turn, a "
                + "phrase's rotation and the return after a run of cuts. Cuts, a drop's move, "
                + "an opening's moves and the beat-locked moves inside a run of cuts keep their "
                + "length; the director lengthens it on calm music and in a breakdown and "
                + "shortens it on hard music. 0 keeps the moves' own lengths."
        case .insideNeedsForm:
            "Keeps the camera out of a shape whose particles are a loose cloud round it, as a "
                + "calm haze or a field takeover leaves it, so it shows whole with black round "
                + "it and not as grain from edge to edge; a shape held firm still lets the "
                + "camera in. On calm music the look round from inside stops at the haze's edge, "
                + "and a view from outside is left to the fog count, so the haze can fill the "
                + "frame. 0 lets the camera in as before."
        case .cameraExplore:
            "Now and then, outside hard music's runs of cuts, the camera glides into the "
                + "middle of the shape and turns slowly about it for 16 to 32 seconds, its turn "
                + "wandering through different ways, then turns back and glides out: a look "
                + "round from inside. How far in it goes and how fast it turns; the director "
                + "picks when. 0 never takes it."
        case .melodyColor:
            "The most times an hour the melody palette comes in: black and white with the "
                + "few saturated streaks in the hue of the note the melody holds, once the note "
                + "has stood out for a few seconds, and out when it no longer does. 0 never, the default: "
                + "it follows a held tone, a drone or a bass note, more than a tune."
        case .pianoNotes:
            "How brightly a piano's struck notes light the flock: each note lights and gently "
                + "pushes the particles at its own place, low keys left and high keys right, as "
                + "bright as it was struck, fading as it decays. Only while the track sounds like "
                + "a piano. 0 turns it off."
        case .pianoAnswers:
            "What a piano's note does to the form at its place. At 1 each look draws, from what "
                + "suits its shape, two of four answers that its notes take in turn: a rounded "
                + "swell of the surface, a punch outward that throws a small plume and falls "
                + "back, a pulse that runs along the form's strands, and a press on the form's "
                + "side from the side its key sits on, each lit a little; a loose look takes the "
                + "press and the glint. At 0 every note is a glint, a lit place the flock parts "
                + "around, as before."
        case .ambientFade:
            "How long a calm track's change of look takes to fade in."
        case .slowDrift:
            "How far the slow values wander over minutes: the haze's way and layers, the "
                + "trails, the tracers and the hold. 0 holds them at their middles."
        case .calmLightCeiling:
            "The most a calm track's light is raised, in stops, its own lift and that of a "
                + "frame pushed wide or short of its lit share together."
        case .planFromMap:
            "With the song's map, read from the file when a track starts, the director knows "
                + "the whole track: its character and range from the first second, the beat "
                + "from the first kick, and its drops, which it prepares and bursts on. Off, it "
                + "judges only what it has heard, as it does before the map is ready."
        case .planLead:
            "How many beats before a drop the picture gathers, dims and slows, or seconds "
                + "for music with no steady beat; twice as long where the genre is known for "
                + "its drops."
        case .mapLead:
            "How far the map's position is moved back: the app reports what the output has "
                + "taken, which the device plays this much later. Raise it if planned bursts "
                + "and the grid's beats land before the sound."
        case .arrivalSwell:
            "How far the whole field widens, brightens and speeds up when a track with no "
                + "drops reaches one of its two largest rises."
        case .bassReturn:
            "How hard the kick pushes and how much the light lifts where the map hears the "
                + "bass come back after a thinned-out stretch with no drop there, falling "
                + "away over two bars. 0 leaves it to the kick alone."
        case .particles:
            "How many particles there are: the device's tier, or a fixed count up to 5 "
                + "million. More looks finer and costs more GPU time; the size stays."
        case .streakFrames:
            "How many frames of motion a particle's streak spans. Higher draws longer "
                + "streaks."
        case .longestStreak:
            "The longest a streak may get, in frames, whatever moves it."
        case .spriteWidth:
            "The soft sprites' radius in pixels. Lower is crisper."
        case .denseGrain:
            "Past half a million particles, how much of the light goes to half a million of "
                + "them, so bright strands stand out of the denser flock instead of merging "
                + "into felt. 0 spreads it evenly; the total light stays the same."
        case .brightness:
            "How much light each particle adds."
        case .whiteHot:
            "How fast, as a share of the top speed, a crowded particle must be to go toward "
                + "white. Lower whitens more."
        case .heat:
            "How far fast, crowded particles go toward white."
        case .trailSeconds:
            "How long trails take to fade, with trails on."
        case .slowTrails:
            "The most of the particles that leave a thin trail when they move slowly. Which "
                + "ones, how many and how long wander over minutes; fast particles leave none."
        case .slowTrailSeconds:
            "How long the slow trails take to fade, around which the length wanders; each "
                + "particle's trail is shorter by its own amount."
        case .trailSpeed:
            "The speed, in units a second, at which a particle's slow trail has faded to "
                + "nothing; it starts fading at 60% of this, so fast music leaves none."
        case .tracerLength:
            "How many times longer the saturated streaks of the mono and tracer palettes can "
                + "be drawn; each particle draws its own share of it, and the share wanders."
        case .tracers:
            "The share of the particles that draw a line over their motion, a little longer "
                + "and brighter than before, so each reads as a thin tracer; the rest draw as "
                + "sharp points. Faster music has fewer. 1 draws every particle's line, as "
                + "before; 0 none."
        case .tailFade:
            "How many stops shorter the slow trails' fade gets once they light half the "
                + "frame, so old light leaves as new is drawn; 0 keeps their length."
        case .darkTrails:
            "The most of the trailing particles that draw dark, cutting thin black lines into "
                + "the lit trails. It comes in as the trails fill the frame and wanders; 0 "
                + "turns it off."
        case .trailVariety:
            "How far each track's trails differ from the old split of full trails for calm "
                + "music and none for the rest. At 1 a calm track sometimes has none and a fast "
                + "one sometimes thin trails; 0 is the old split."
        case .trailBias:
            "Moves every track's trail level, down at -1 so more tracks have none and up at 1 so "
                + "more have full trails, on top of the calm's lean and the track's own appetite. It does nothing at Trail Variety 0, the old split."
        case .slowTrailLight:
            "How bright a slow trail is against its particle, before the track's trail level "
                + "and the wanderer scale it."
        case .slowTrailSpread:
            "How many octaves shorter the shortest slow trail is than the longest, around "
                + "which the spread wanders; 0 gives every trailing particle the same length."
        case .ambientVariety:
            "How far calm tracks differ from each other in how hard the haze pushes and the "
                + "formations pull, their spread, pace and how loose their shapes are. 0 gives "
                + "all of them the same."
        case .fieldTakeovers:
            "How often medium and fast music brings in a sand, cloud, fog or haze for a few "
                + "phrases, on a phrase's downbeat. 0 turns it off."
        case .fieldExcitement:
            "How hard the beat excites a field takeover: the cores pulse, kicks part the "
                + "particles and bars shake them. 0 leaves the field still."
        case .macroEvents:
            "How likely a rare macro-event is: in an intro or just before the largest drop, the "
                + "whole flock gathers into a sphere, a block, daughter spheres or a lattice, "
                + "then bursts back into the swarm. 0 turns them off."
        case .swarmJitter:
            "Noise in the flock's steering against its alignment, held at the point where it "
                + "just flips between order and chaos: a breakdown goes toward chaos and a "
                + "build toward order, so the drop snaps. Needs the director for the parts; "
                + "0 adds none."
        case .slimeTrails:
            "A fading trail the particles leave in the grid and follow, so they gather into "
                + "veins. It lasts long in calm parts and short in drops. 0 leaves none."
        case .cellEscape:
            "Dense clumps swim off together and outward from the middle. 0 leaves them where "
                + "they gather."
        case .cellBranch:
            "How far an escaping clump splits into two branches that swim apart."
        case .cellExplode:
            "A clump that grows far denser still bursts, and its particles scatter back into "
                + "the field, lit."
        case .speciesLife:
            "Splits the flock into three species that chase and flee each other, each its "
                + "own force in the grid. Costs a second splat of the particles; 0, the "
                + "default, builds and runs none of it."
        case .speciesBands:
            "How far each species' force follows its own band, the lows, the mids or the "
                + "highs."
        case .populations:
            "Makes the species the map's bass, voice and drums, each a loose body in a place "
                + "the director moves as they play: the drums trail the bass, the voice stands "
                + "apart, and a silent one melts back into the others. 0 is the species as before."
        case .planetGravity:
            "Orbs pull the flock into orbit about their axes, flattened into a disk, in "
                + "concentric rings: strongest in a breakdown or a calm part, none in a build "
                + "or a drop. 0 turns it off."
        case .kickRipples:
            "A kick reaches particles after the time a ripple takes to cross the distance from "
                + "the orb, so it spreads as a ring. 0 kicks every particle at once."
        case .rippleSpeed:
            "How fast a kick's ripple, and the excitation wave, travel."
        case .excitationWaves:
            "A kick excites the cells around its orb and the excitement spreads through the "
                + "dense parts as a lit front that stops at a gap, then rests before it can "
                + "pass again. 0 draws none."
        case .voiceFigure:
            "How hard a share of the particles gathers in a loose cloud of its own while the "
                + "analysis is sure a voice sings: higher as the voice's pitch rises, swelling "
                + "with its syllables, shimmering with its vibrato, and dispersing in the gaps "
                + "between phrases. Needs the director. 0 gathers none, as before."
        case .melodyPath:
            "How hard a few percent of the particles gather in a loose cloud round the note "
                + "of the part that leads where the form sits (the piano, the synth's motif or "
                + "the melody): higher as the note rises, circling the flock slowly, so a tune "
                + "draws its notes out through it. Needs the director and Lead voice; with no "
                + "such lead it eases out. 0 gathers none, as before."
        case .kickWave:
            "On each kick the drums tracker hears, a front crosses the whole flock from its "
                + "center, pushing what it passes outward with a lit band at its front, deeper on "
                + "hard music and near nothing on calm. Where no kick is heard it follows the beat. 0 sends none."
        case .kickWaveSpeed:
            "How fast the kick's wave crosses the flock, in the flock's radii a second."
        case .kickWaveWidth:
            "How deep the kick's wave front is, in the flock's radii: wider moves more of the "
                + "flock at once."
        case .kickWavePush:
            "How hard the kick's wave pushes the particles it passes outward, times the depth "
                + "Kick Wave gives it. The flock's own forces pull them back after. 0 moves none."
        case .thumpPush:
            "How hard the kick's thump pushes the flock out from the center as it rises and "
                + "back as it falls, times Thump. 0 moves none."
        case .kickSpeedAllowance:
            "How much of the speed the kick's wave and thump add may pass the top speed while "
                + "they push. 0 keeps the top speed, so the clamp takes most of the push; 1 lets "
                + "all of it through."
        case .snareTwist:
            "On each snare the drums tracker hears, particles are thrown sideways, each its own "
                + "distance and way, some far and many a little, and the flock takes them back "
                + "in, each snare the other way. Larger on hard music, near nothing on calm. 0 "
                + "sends none."
        case .snareTwistPush:
            "How fast the snare throws particles sideways, times the size Snare Twist gives it. "
                + "The flock's own forces bring them back. 0 throws none."
        case .snareSpeedAllowance:
            "How much of the speed the snare's throw gives may pass the top speed while it "
                + "fades. 0 keeps the top speed; 1 lets all of it through."
        case .snareParts:
            "How often a look's snare throws only a part of the body: one side of it, a few "
                + "pieces of it, or a scattered share of its particles, a new place each snare, "
                + "a small part on a soft passage and half the body on a loud one. The rest of "
                + "the looks throw the whole body. 0 throws the whole body on every look."
        case .buildRise:
            "Over a build toward a drop, the flock draws in to its center and winds faster and "
                + "faster about the line of sight, and at the drop it is let go; under a field's haze "
                + "a little of it shows and the haze moves faster. Only where the music is not "
                + "calm. 0 leaves a build as it was."
        case .buildRelease:
            "At the drop after a build, the flock the build drew in is thrown outward, harder "
                + "the further the build had drawn it in, and settles over two beats. 0 throws "
                + "none."
        case .hatSparkle:
            "On a hat the drums tracker hears, at most one every 0.4 seconds, a scattered share "
                + "of the flock jumps a little way, each particle its own way, and back, its "
                + "light rising and fading. Larger on hard music, near nothing on calm, and dimmer "
                + "on music that is loud but not hard. 0 jolts none."
        case .pulseBreath:
            "Where the beat is steady and no kick is heard, as on calm and medium music, the "
                + "flock swells out on each beat and settles back before the next, never drawing in "
                + "past where it rests. Where kicks are heard the kick's own pushes carry the "
                + "beat. 0 breathes none."
        case .pulsePeriod:
            "How many beats the background pulse takes (the breath, the brightness pulse and "
                + "the low orb's throb), which the director picks with each look: a beat, 2, a "
                + "bar, 2, 4 or 8 bars, mostly a bar or longer, longest on calm music and a beat "
                + "most often on hard music played hard, each pulse on a downbeat and the gentler "
                + "the longer. A kick's own wave and push stay on every kick. This multiplies "
                + "the period; 0 pulses on every beat, as before."
        case .breathOnBeat:
            "Where the flock breathes once a beat, how early in the beat it is out: at 1 it "
                + "swells out over the first fifth of the beat, a smaller swell, and settles over "
                + "the rest, so it lands with the beat; 0 swells over the first half, at its "
                + "most on the offbeat."
        case .kickThrow:
            "With each kick's wave, the particles are thrown a short way, each its own way and "
                + "most only a little, and the flock's forces take them back, so the kick moves "
                + "the body's grain rather than the whole body. 0 throws none."
        case .hitsTravel:
            "How much the kick travels: it enters the body at a point, at its dense core or "
                + "at its edge, and spreads as a front through where the particles are, "
                + "quicker through the dense parts and bending round gaps; its ring and throw "
                + "reach each particle as the front does. At 1 it travels wholly; 0 throws "
                + "every particle at once."
        case .flashTravel:
            "On each kick and snare, a light starts at the densest part near the hit and "
                + "spreads through the connected particles, fading as it goes, so a dense body "
                + "carries it far and thin matter lets it die. The director weakens it on calm "
                + "music. 0 lights none."
        case .hitTravelSpeed:
            "How fast the kick's front crosses the body, in the body's widths a beat; each "
                + "look crosses a little faster or slower than another."
        case .loneKick:
            "A heavy kick heard with little else playing, as when a song breaks down to its "
                + "kick, throws the flock about as hard as a loud part's kick, where otherwise "
                + "the quiet would leave it barely moving. 0 leaves the kick to the music's "
                + "drive."
        case .coreLight:
            "How bright an orb's core is, with the orbs drawn."
        case .coreSize:
            "How big an orb's core is."
        case .coreWhite:
            "How white an orb's core is."
        case .haloLight:
            "How bright an orb's halo is."
        case .haloReach:
            "How far an orb's halo reaches."
        case .ringLight:
            "How bright an orb's ring is on its onset."
        case .ringWidth:
            "How thick an orb's onset ring is."
        case .ringTravel:
            "How far an orb's onset ring travels."
        case .ringRays:
            "How many bright rays an orb's ring has."
        case .baseHue:
            "The hue the colors center on, around the color wheel."
        case .hueBand:
            "How far the base hue swings over minutes."
        case .hueDriftSeconds:
            "How long one swing of the hue takes."
        case .hueStep:
            "How far apart the orbs' hues are. Higher is more varied."
        case .heatColor:
            "How far a fast, crowded or struck particle turns a brighter, more saturated hue "
                + "instead of white. 0 washes to white as before."
        case .trailCooling:
            "How far the slow trails' channels fade at different rates, so an aging trail "
                + "cools into an ember for warm music and into deep blue or violet for cool "
                + "music, instead of going gray. 0 fades all three alike."
        case .depthHue:
            "Warms near particles and cools far ones along the depth fade. 0 leaves the hue "
                + "the same at every depth."
        case .densityRamp:
            "Where bright pixels pile up, takes the white out and runs them along a curve "
                + "from violet to orange. 0 leaves the overlap as it is."
        case .keyColor:
            "How far the music's key, found on the circle of fifths, pulls the base hue, and "
                + "the chord now sounding bends the palettes' hue. Needs the director. 0 "
                + "ignores the harmony."
        case .timbreColor:
            "How far the sound's brightness moves the hues: dark, warm timbre toward orange, "
                + "bright, thin timbre toward blue. Needs the director. 0 ignores the timbre."
        case .elementColor:
            "Colors the music's layers. A kick alone holds one hue, nearly black and white, "
                + "and each element that comes in (hats, bass, synths and mids) unlocks an "
                + "accent color of its own. Needs the director; 0 leaves the color as it is."
        case .leadVoice:
            "How far the picture follows the one part of the music that leads each of its "
                + "channels: the base hue (the piano's notes, the melody's, the key or the "
                + "timbre, in that order), the form's lean and cymatics' note and where the "
                + "form sits in the frame (the piano, the synth's motif or the melody: a "
                + "higher note leans and sits higher and to the right), and the orbs' paths "
                + "(the layers playing). While one leads, what it moves stops drifting and "
                + "jumping. Needs the director; 0 adds the key's and the timbre's pulls one "
                + "after the other and keeps every drift, as before."
        case .chainLightning:
            "How often and how bright particle lightning spreads through dense cells on a big "
                + "accent or drop. 0 draws none."
        case .saturation:
            "How saturated the colors are. Lower is paler."
        case .orbitSpeed:
            "How fast the camera circles the flock."
        case .cameraDistance:
            "How far the camera is from the center. Lower is closer and fills the picture."
        case .fieldOfView:
            "How wide the camera sees. Higher shows more, smaller."
        case .formation:
            "The shape the flock takes: Director picks one for the music, or fix ribbons, a "
                + "field, a vortex, shells, sheets, a lattice, a mirror, rings, columns, a "
                + "takeover from inside a full field, a helix, a torus knot, a galaxy, a "
                + "pulsing sphere, a torus, a Möbius strip, a tunnel to fly through, a plate's "
                + "nodal lines that change with the melody's note, a terrain the bass ripples, "
                + "the live spectrum as a landscape, a strange attractor the intensity speeds, "
                + "a nova that bursts on the kick and falls back, rain or a fountain as dense as "
                + "the onsets, or three to six sub-flocks, as many as the arrangement is busy, "
                + "that chase and merge, or cells: dense clumps of the flock streaming off with "
                + "tails."
        case .palette:
            "How the particles are colored: Director picks, or fix the orbs' hues, black and "
                + "white with a few saturated streaks, tracer fire, two hues, embers or a hue "
                + "by direction of travel."
        case .brightnessLaw:
            "How brightness varies between particles: all alike, most faint and a few very "
                + "bright, or most bright and a few faint. The total light stays the same."
        case .cameraMove:
            "How the camera moves: Director picks, or fix an orbit, inside the flock, a slow "
                + "push in and out, or looking down from above."
        case .orbArrangement:
            "Where the orbs sit: on their own slow paths, on a turning ring, on a line, or at "
                + "the corners of a turning solid."
        case .directorOrbs:
            "Lets the director change how many orbs there are with the look. Off, the Orbs "
                + "value holds."
        case .trackCast:
            "Gives each track a cast: 3 or 4 formations, a home palette that shows the base "
                + "hue and a contrast for the peaks, two camera moves, and a home hue the key "
                + "leads to. The director picks inside it; the N key and the axes fixed here "
                + "don't. Off, it picks from everything, and the key leads to its own hue."
        case .formationPull:
            "How hard sheets, a lattice, rings and columns pull the particles onto their shape. "
                + "Higher draws crisper lines and planes. Rings' pull gives as the flock falls "
                + "toward Clumped Below Occupancy, down to 30% of it at the line."
        case .shapeShare:
            "The share of the particles that take a place on a shape such as a torus or a "
                + "helix. The rest flock around and through it. Lower makes a thinner, crisper "
                + "shape and a livelier flock."
        case .formAndField:
            "How much a shape and the flock around it move and light as one: the flock "
                + "thickens toward the shape and streams along and around it, the shape's lines "
                + "swell, fray and break up with the music, and light follows how near the "
                + "shape a particle is, not whether the shape holds it. Applies to the helix, "
                + "galaxy, sphere and torus and the terrains; 0 leaves the picture as it was."
        case .jetEntrainment:
            "How far the fountain jet draws the whole flock into its flow: in toward the "
                + "disc, up around the jets, out at their heads and back down, a turning cell "
                + "the size of the jet. 0 moves only the flock near it."
        case .jetGirth:
            "How wide and turbulent the fountain jet's columns grow: wider, swelling along "
                + "their length, rolling into billows at the edge. 0 keeps them thin."
        case .jetKink:
            "How far the fountain jet's axis bends and corkscrews, turning slowly. 0 keeps it "
                + "straight."
        case .jetBillows:
            "How large the fountain jet's lobes grow and how far they spread before they "
                + "fall back. 0 keeps them small."
        case .terrainBend:
            "How far the wave terrain and the spectrum landscape curl in 3D. Each showing draws "
                + "its own bend, from a flat sheet through a trough to a nearly closed tube, "
                + "which the music opens and breathes. 0 keeps the sheet flat."
        case .terrainSaddle:
            "How much of a showing's second curve the terrains take, across the bend: a bowl "
                + "one way, a saddle the other. 0 bends them one way only."
        case .terrainTwist:
            "How much of a showing's twist the terrains take, so a curled sheet spirals along "
                + "its length. 0 leaves it untwisted."
        case .terrainWaves:
            "How far each showing's waves on the wave terrain move from the old ones: taller "
                + "or flatter, longer or shorter. 0 keeps the old waves."
        case .terrainPulls:
            "How far the wave terrain and the spectrum landscape leave their rings for the "
                + "song's pulls: wells and columns, each fed by its own part of the spectrum, "
                + "draw the particles in and raise or sink the sheet. 0 keeps the rings."
        case .shapeProportions:
            "How far each showing of the torus knot, the Möbius strip and the attractor draws "
                + "its own shape: the knot's tube and the strip's width, which the bass and hard "
                + "music swell, the attractor's flow, whose wings the intensity opens, and the "
                + "helix's coil, loops and beads. 0 keeps the old shapes."
        case .bodyThrow:
            "How far each kick throws the flock as a body across the view: it springs back, "
                + "flattening along the throw at the far end and rounding again, the form inside "
                + "going with it. 0 keeps the flock where it is."
        case .edgeBand:
            "How firmly the flock's edge slows particles flying out past it, over a band of its "
                + "own depth, so loud music thins the flock out there instead of piling it on a "
                + "hard sphere at the edge of the space. One showing in ten keeps the hard edge, "
                + "and the director gives hard music the most. 0 keeps the hard edge throughout."
        case .boundOutline:
            "How far the flock's edge leaves the sphere on calm music, stretched along a slowly "
                + "turning axis and gently lobed, its band thinning a slow flock out too, so the "
                + "form isn't shut in a bowl. Hard music and one showing in ten keep the sphere. "
                + "0 keeps the old edge throughout."
        case .focalShell:
            "How much the light gathers in a thin band through the flock's depth, the rest "
                + "dimmed and the total kept, so one slice of a shape stands sharp. The director "
                + "gives hard, sparse music and shapes the most and calm music little, and brings "
                + "the band back into focus on a phrase, or on hard music a bar. 0 for none."
        case .fineStructure:
            "Past half a million particles, how much finer the strands, sheets and shells are "
                + "drawn: the more particles, the less each wanders from its strand, so a dense "
                + "flock draws thin bright lines instead of felt. 0 draws them as thick as at "
                + "half a million."
        case .filaments:
            "Past half a million particles, how hard a look with no shape (the field, the vortex, "
                + "the shells, the ribbons, the cells) gathers into curved sheets and threads "
                + "that drift and change, with dark between, so a dense cloud has edges. 0 "
                + "leaves the cloud as it was."
        case .swimmers:
            "On some looks, more often on calm, slow music and rarely on hard music, a share "
                + "of the particles leaves the shape and the music's large pushes for the slow "
                + "balance of a paused song, and forms small head-and-tail cells that swim round "
                + "and through the body; the drums move the body less then, and now and then a "
                + "kick or snare shoots some cells off along their way. This multiplies the "
                + "share and how much the drums give up. 0 for none."
        case .swimmersFeel:
            "How much the swimmers feel the body: they are drawn in toward it rather than "
                + "pushed out to a shell round it, they feel the orbs, and the kick, the snare, "
                + "a piano glint and a drop pass through them as "
                + "through the body, a little weaker; on some looks the snare throws the "
                + "swimmers alone, which shoot off along their way and come back. 0 leaves "
                + "them apart from the body, swimming on their own."
        case .swimmersJoin:
            "How hard the swimmers are drawn onto the body's dense parts, a ring's band or a "
                + "strand, and carried along as those move, so the cells travel on the shape "
                + "rather than across empty space. The director moves it with the music's drive. "
                + "0 leaves them where the body alone puts them."
        case .calmStructure:
            "How firmly a lattice or columns keep their lines: each showing draws a structure "
                + "from loose lines to crisp ones, hard music half of it, and this scales it. Higher pulls them stiffer, damps motion across "
                + "them and loosens the flock's own gathering. 0 leaves them as they were."
        case .latticeBend:
            "How far the lattice's lines bend and wander: each showing draws a slow bend that "
                + "differs along each line and from line to line and drifts over time, so the "
                + "lines read as strands rather than a drawn grid. 0 leaves them straight, as "
                + "they were."
        case .strandLength:
            "How far the lattice's and the columns' strands run before they break: their "
                + "swells and gaps spread out along each line, the flock streams along a line "
                + "faster, and motion across a line dies away sooner, so a strand reaches out "
                + "from the dense middle. The director lengthens them on calm music and shortens "
                + "them on hard music. 0 leaves the strands as they were."
        case .ringSpread:
            "How far the rings pull apart along their axis: the stack opens like a spring, "
                + "the outer rings moving furthest, and each ring drifts on its own way, so the "
                + "gaps between them vary and swing back. The director opens them as a build "
                + "rises and lets them close at the drop. 0 leaves the rings as they were."
        case .formVariety:
            "How far each showing's rings and lattice break from even: the rings' number, "
                + "radii, thickness and strength, and the lattice's cell size and each bar's "
                + "width and length, all drawn per showing. A kick or a snare pushes one or a few "
                + "rings, not all of them. 0 leaves the rings and the lattice as they were."
        case .formationLight:
            "How far the sheets, lattice, rings and columns are lit as the helix and the "
                + "galaxy are: warm toward the light and cool away, dimmer off the middle of the "
                + "flock, and topping out where they crowd. The director raises it on hard music, "
                + "where their mixed hues added up to gray. 0 leaves their light as it was."
        case .edgeSwing:
            "How far the music moves the edge of the flock from each showing's own softness: "
                + "softer in a quiet stretch, harder in a loud one. Calm music keeps its edge, and "
                + "the harder the music the more it swings. 0 keeps each showing's edge as it was "
                + "drawn."
        case .coilFamily:
            "How far the helix's strands are wound round a coil, looped round themselves and "
                + "clumped into beads. The director gives calm music the most. 0 leaves the "
                + "helix's own two strands."
        case .cymaticsBands:
            "How far the song's low, middle and high bands weight the three standing waves "
                + "whose nodes cymatics gathers on, so its surfaces shift as the mix does. The "
                + "director gives hard music the most. 0 weights the three alike."
        case .novaBurst:
            "How hard the nova's burst on a kick throws its flock out from the core, to fall "
                + "back after. The director gives hard music the most. 0 leaves the core and its "
                + "lobes swelling with no throw."
        case .selfStir:
            "Feeds the swirl of the flock's own motion back into it, so vortices grow where it "
                + "is dense and fast. Higher makes more of them."
        case .orbPairing:
            "How far the director lets orbs pair up and circle each other before they part."
        case .orbFade:
            "How long an orb takes to grow in or shrink away when the number of orbs changes."
        case .lookEase:
            "How slowly a change of look comes in: at 1 a change lasts at least 3 s and 8 "
                + "beats and starts so gently that its first frames hardly move. 2 doubles the "
                + "least length; 0 eases as before, a section's change in a bar and a hard "
                + "track's in half of one. A drop's burst, its move and N keep their own length."
        case .lookBlend:
            "Now and then a change of look the director makes on its own blends over 4 to 8 "
                + "bars, 10 to 24 seconds, in place of its own length: more often on calm music "
                + "and in a track's first 45 seconds. The most chance it has, on the calmest "
                + "music; a new track's first look, a drop's burst, a mingle and N keep their "
                + "own length. 0 never does."
        case .monoAccents:
            "In the black and white palette, the share of particles drawn in a saturated hue."
        case .strobe:
            "How much harder the beat flashes the picture in hard music. 0 leaves the beat's "
                + "pulse as it is."
        case .takeoverZoom:
            "In a takeover, the camera's distance as a share of its usual one: lower puts it "
                + "deeper inside the field."
        case .takeoverSprites:
            "In a takeover, the radius particles are drawn at, the one time they grow past a "
                + "crisp pixel. They ease to it and back."
        case .cometSpin:
            "How hard a comet's wake keeps spinning the flock around its path after it has "
                + "passed."
        case .cometSpinSeconds:
            "How long a comet's wake keeps spinning after it has passed."
        case .rollStep:
            "How far R, in a development build's visualizer window, moves each of the few "
                + "values it rolls, as a share of the values a roll may give it. Larger gives "
                + "a new look sooner and fewer in between."
        case .keptLooks:
            "How much the director favors the looks kept in the audition and promoted to its "
                + "table, where the music is like what each was kept on: its formation, its "
                + "palette with it and its camera move come more often, and its values ease in "
                + "with it. A rejected look's formation and palette come less often. 0 picks "
                + "as before."
        case .evolvingStyle:
            "How far the look's values follow a style that evolves: on each phrase's "
                + "downbeat one value, such as the spacing, the flow's scale, the filaments or "
                + "the trails, moves a small step, larger on intense music and several at a "
                + "drop, toward where the look hasn't lately been and never much softer than "
                + "the music's sharpness allows, eased over four bars. It carries on from one "
                + "track to the next and goes a new way each play, while the formations, "
                + "palettes, camera and orbs stay the director's picks. 0 leaves the values "
                + "the panel's."
        case .mingleBars:
            "How long a change of look that marks no boundary mingles the two looks: a "
                + "phrase's change, on a hard track every other one, and a calm track's slow "
                + "drift; sections, drops and bursts stay quick. Each particle steers by one "
                + "look and keeps changing side, so the old look's share of the flock passes to "
                + "the new one while they flock together. The director makes it longer on calm "
                + "music and in a breakdown, shorter on hard music; 0 mingles nothing."
        case .mingleChurn:
            "How often a particle changes side in a mingle: twice in this many bars. Short "
                + "mixes the two looks finely; long keeps two groups that hold each look. The "
                + "director makes it slower on calm music, quicker on hard music and in a "
                + "build."
        case .mingleLoose:
            "How much the formations' and shapes' pulls give at the mingle's middle, so "
                + "neither look holds hard lines. 0 keeps them whole."
        case .mingleEdge:
            "How long one particle's change of side takes, as a share of its side's cycle: "
                + "small snaps it across, large eases it."
        case .sceneMegapixels:
            "With the scene capped, the most pixels drawn before scaling up. Higher is "
                + "crisper on a big screen and costs more."
        case .knee:
            "Where the tone curve starts to compress the brightest light, as a share of the "
                + "screen's headroom."
        case .whiteCeiling:
            "The most of the frame that may be near white. Past it the slow trails' light, "
                + "then the whole picture's, comes down slowly until it's under; 1 for no "
                + "ceiling."
        case .accentMargin:
            "On an HDR screen, how far under the screen's headroom the hits' and the orbs' "
                + "light may reach: their peak is the headroom less this, never under the "
                + "flock's own peak, two over the knee, and never past the headroom. Where a "
                + "hit lights a wide area it keeps the flock's peak. No effect on an SDR screen."
        case .denseLight:
            "How far a dense core of the flock is brought down from the brightest white so "
                + "its streaks, gradients and color show instead of a flat white patch. Sparks, "
                + "lines and small hits keep their peak; 0 leaves the light as it was."
        }
    }
}
