/// The tuning panel's help (ADR 0247) for what the director does with the music's dynamics, the
/// part playing and the analysis's readings, apart from `help` for the file's size.
extension Tune {
    var directedHelp: String {
        switch self {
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
                + "in place of the beat's breath, a quick pulse in small lumps on hard, "
                + "fast music; under a wobble or a Reese bass's beating the flow's strength "
                + "swings with it, deeper pulses more. A bass line at the track's "
                + "lowest notes makes the flow stronger and slower, at its highest weaker and "
                + "quicker. 0 leaves them alone."
        case .acidRise:
            "As an acid line's filter opens, the flock's turbulence grows finer and faster and "
                + "brightens a little, burning white near the top, and while the line leads the "
                + "hue it turns from cool to hot. While the line is heard it takes the melody's "
                + "path, its point rising with the filter, and under Edge patches the kicks throw "
                + "out more of the edge. 0 leaves them alone."
        case .swellAnswer:
            "As a synth swells over seconds, the flock gathers into long, ordered streams, its "
                + "edge hardens and its hue drifts from cool to hot; as the swell falls, the body "
                + "comes loose, wider and softer than before, then settles over a few seconds. "
                + "Drums and a steady passage don't count; 0 leaves swells unanswered."
        case .spaceAnswer:
            "A wet part, one with a long reverb, lengthens the streaks and slow trails, and a "
                + "dry one shortens them, eased over a bar. It needs the track's map. "
                + "0 leaves the trails alone."
        case .drawnWiring:
            "Each track draws from its seed what its mids, its highs and its reverb each move: "
                + "the stirring's scale, the fine lines, the slow trails or the turning of the "
                + "streams. A track keeps its draw to the end. At 0 the mids move the stirring, "
                + "the highs the streaks and the reverb the trails, on every track."
        case .crashAnswer:
            "A crash washes the flock with light and throws the body's outer skin off as a "
                + "loose spray, which drifts back as it rings out. A cymbal swell winds "
                + "the body up round the orbs into the next part, its streaks growing "
                + "longer. 0 leaves cymbals unanswered."
        case .momentAnswer:
            "The track's hardest hit throws and lights hardest, its quietest point stills and "
                + "dims the body, a fill stutters pieces of it out, and a fake drop holds the "
                + "build. It needs the track's map. 0 leaves these moments unanswered."
        case .rhythmAnswer:
            "Each part's rhythm shapes the background pulse: half time pulses every second "
                + "beat, larger and slower, a break or tresillo pulses on its own hits, swung "
                + "ones late, and a part with no beat lets the pulse go. It needs the track's map."
        case .ownRhythm:
            "How far a part's pulse falls on the kicks, snares, toms and claps it really has, each "
                + "when it sounds, so a break pulses its own figure with its own swing. A set "
                + "pattern stands in where a hit is missing. 0 pulses on the set pattern alone."
        case .turnAnswer:
            "Where the drums, bass or voice drop out or come back inside a part, the flock "
                + "loosens, dims and drifts, then swells a little as they return. Where a section "
                + "turns and the scene stays, the light, the color, the density or the focus "
                + "answers. It needs the track's map; 0 leaves these turns unanswered."
        case .tomClapAnswer:
            "Each tom throws a piece of the body, turning with its pitch, so a tom run rolls "
                + "round. A clap flicks light across the body's edge in place of the snare's."
        case .arcAnswer:
            "The track's shape paces its plan: a ramp keeps its biggest looks for late, an "
                + "arch for its peak, and an even track dwells longer. Dissonance leans to "
                + "rougher looks, and moving chords change color more. It needs the track's map."
        case .entranceAnswer:
            "When the map hears an instrument come in, it leads for a few bars: the color leans "
                + "to a hue of its own, its notes stand out, strings and pads strengthen the flow, "
                + "and hats or applause set the particles further apart. Drums coming in after "
                + "bars without them, or the music back after a breakdown, are a small drop: the "
                + "flock draws in before, then is thrown and lit on the beat as the look "
                + "changes; a lead coming in opens the light and the color, and throws only hard "
                + "music. 0 leaves all of these unanswered."
        case .answerBudget:
            "How much a quiet part or a buildup holds its answers back: one lead, the kick "
                + "where a kick plays, keeps its whole strength and the rest ease back, the "
                + "flash and the light on a hit most. A slow build before the track's first peak "
                + "also holds the swimmers, rifts, takeovers, escaping strands, tracer looks and "
                + "color changes down. A drop, an intense part and a hit well over those around it "
                + "answer with everything; 0 lets every answer fire whole."
        case .edgeHold:
            "How far a hard part, a drop or an intense main part, holds the flock's edge hard: "
                + "it comes to the hard wall, stays there for 8 to 16 bars whatever the look, "
                + "then softens back over 16 to 32 bars. Calmer music keeps each look's own "
                + "edge; 0 leaves it to the look."
        case .drumVerbs:
            "How far each drum answers in its own way, drawn per track so no two share one: "
                + "light, a fast burst, a slow bloom of the body, pieces thrown off, or a step "
                + "of hue. A drum on another verb than light gives its light up; 0 leaves "
                + "every drum's answer as it was."
        case .swimmerShowings:
            "How often and how fully a look makes the swimmers the subject, likelier on quiet, "
                + "soft parts: they take most or all of the flock from the cloud, and the camera "
                + "stands back so their flocking reads. It eases in and out with the look; 0 "
                + "leaves each look's swimmers as drawn."
        case .cellSplit:
            "How often, and how hard, a look of cells or another compact body pulls itself into "
                + "two and then a few uneven pieces over 8 to 32 bars, likelier on soft, "
                + "repeating parts and long mingles. The smallest pieces swim off as swimmers, "
                + "and about half the time the pieces gather back; 0 leaves the body whole."
        case .cannon:
            "How often, and how hard, the rings open a shaft down their hoops and send part of "
                + "the flock through it, likelier on hard parts: drawn in at one end, out at the "
                + "other as a plume, back round the outside, or swimmers instead. The stream "
                + "follows the bass or the lead, a kick sends a denser slug and a drop throws the "
                + "plume further; 0 leaves the rings alone."
        case .hardForms:
            "How often, and how hard, a few flat faces and a box's corner stand unseen in the "
                + "flock for some bars, likelier on hard, sparse or dark parts. Some of the "
                + "particles near one settle on it, slide to its edges and let go again, and a "
                + "kick shakes a few loose; 0 for none."
        case .formClarity:
            "How far a figure is kept readable. On calm music the torus knot, the strip and the "
                + "tunnel's walls gather a narrower stream, and the tunnel runs its whole length "
                + "on any music; on a hard track's quiet stretch the lens and the slow push in "
                + "ease to rest, farther back from the mirror, and a hit crosses the galaxy as a "
                + "narrow front. 0 leaves them all as they were."
        case .hardViews:
            "How far hard music looks into its large forms: most tunnels are seen from their "
                + "mouth, their walls held evenly all round, and the mirror comes whole into "
                + "view for about half of each minute. 0 leaves both as they were drawn."
        case .nearBreath:
            "How far the particles ease apart and together again on calm music where the camera "
                + "is close to the body or inside it, and its outline is out of the frame. One "
                + "breath takes some bars, 8 seconds at least. 0 leaves only the outline's breath."
        case .filamentTear:
            "How fast the filaments move, tear and join as the music plays, slowly on calm music "
                + "and faster the harder it drives. The flow opens the walls that lie across it "
                + "into strands, and a hit shakes its particles loose. 0 leaves a web that stands."
        case .breakIntensity:
            "How far a dense stretch of drums (snares, rolls and fills, with or without a "
                + "steady kick) is answered as a drop: over a threshold each track draws, the "
                + "camera moves in its hard manner and the edge is held hard. As it builds, the "
                + "cuts and small look changes come closer together, and apart as it falls. The "
                + "burst and the new look stay the drop's; 0 leaves the part's own reading."
        case .ikebana:
            "How often a look, likelier in calm or sparse parts, holds the flock off centre: small "
                + "in a wide dark field, or large and cut by the frame's edge, anywhere round it. "
                + "The body grows unevenly out of its edge, longer through a build and falling "
                + "back in a breakdown, sometimes with a small mass set against it, and is gone "
                + "before a drop. 0 leaves "
                + "the flock to drift near the centre."
        case .wideCanvas:
            "How far the flock spreads over one picture across two displays or more: uneven masses "
                + "that travel from side to side, streams that run the whole width, and kicks and "
                + "drops that cross it. It does nothing in a frame up to 16:9. 0 keeps the "
                + "flock in the middle."
        case .chainDetonation:
            "How often, and how hard, drums that come thick and loud set off a dense pocket of "
                + "the flock, whose front may set off others where it finds the flock dense, on the "
                + "drums that follow. E sets one off by hand; 0 for none."
        case .collision:
            "How often, and how hard, a track's largest drop parts the body in two through the build "
                + "and throws the halves together on the beat, so a ragged sheet sprays out sideways. "
                + "O throws them by hand; 0 for none."
        case .snap:
            "How often, and how hard, a riser or a long build draws the body out thin, tears parts of "
                + "it on the drums and lets it snap at its end, so the pieces recoil. Z does it by "
                + "hand; 0 for none."
        case .flyby:
            "How often, and how hard, an unseen heavy mass passes the body and draws its near side out "
                + "into a long tail, which swings after it, loses some of itself to the space beyond "
                + "and falls back. F sends one by hand; 0 for none."
        case .slam:
            "How often, and how hard, a single huge hit or the end of a stop throws the body at a "
                + "surface that isn't drawn: it flattens, throws up an uneven crown and peels off. "
                + "L throws it by hand; 0 for none."
        case .missedDrops:
            "Answers as drops the moments the song's map doesn't name: a short stop with a fast, full "
                + "return, and the height of a swell. Where the music keeps swelling each one counts, "
                + "elsewhere a large one that builds for a while may. Off, only the map's "
                + "own drops are answered."
        case .dropActs:
            "How many drops keep the look that is there and act on it: the flock is pulled in, drawn "
                + "out, pushed or turned while the camera plunges, backs off, rises or swings to the "
                + "far side, and a new look comes bars later. 0 gives each drop a new look at once."
        case .dropVerbs:
            "How often a drop that keeps the look shatters it, squeezes it, cuts it in two, sets off its "
                + "dense pockets, changes its colors or, rarely, flashes it, in place of a pull or a push. "
                + "By chance some do little. 0 leaves drops their four acts."
        case .momentum:
            "How much spin a look that turns takes from the drops, swells and kicks that hit it, and "
                + "keeps. Quiet lets it run down; fast, the form widens and sheds, and a hit may "
                + "make it slip. 0 for none."
        case .fierceParts:
            "How far a loud part that lost its bass, or whose fast guitar the onsets miss, counts as "
                + "intense and not as a rest. Calm tracks aren't touched. 0 for none."
        case .swellStir:
            "How hard the noise of a swell stirs the flock as it plays. The faster its pitch moves, the "
                + "finer and quicker the eddies. 0 for none."
        case .wobbleRock:
            "How far a slow wobble in the sound, of one to six a second and not the beat's own, rocks the "
                + "shape: each part its own way and out of step, dying away as the sound does. "
                + "0 for none."
        case .shapeMemory:
            "How deep a dent, a tear or a loose piece a hit may leave in the shape. Each heals at its own "
                + "pace, and a later hit may deepen or close it; often one leaves nothing. 0 for none."
        case .loudLead:
            "How far a loud part's own drums take the picture: the flock stands still between hits, a "
                + "kick throws it, a snare cuts across it and each tom hits a side of its own. A loud "
                + "part with no drums, as a fast guitar's, strains and shears it. 0 for none."
        case .dropRunUp:
            "How much harder the drums hit over the last bars before a drop, now and then flashing the "
                + "whole light, and how far a hush just before it darkens and slows the picture, by how "
                + "loud the build was. 0 for none."
        case .turnHold:
            "On a track with no beat whose swells keep to a steady four-bar cycle, how likely a big "
                + "answer off the turn is to stay small and leave its force for the one on it, the flock "
                + "tightening meanwhile. A turn with no swell gets a quiet change instead. 0 for none."
        case .bassNotes:
            "How hard each bass note moves its own part of the body, apart from where the kicks "
                + "land: low notes low on it and high ones high, for as long as they sound. A part "
                + "of the track keeps its side, so the same note moves the same place. 0 for none."
        case .bassLead:
            "How far the bass takes the lead where it is what moves most in the music: its notes "
                + "keep their whole size, the form leans and moves with them, and the other answers "
                + "leave it room. A held note leads nothing, and a voice level with it keeps the "
                + "lead. 0 for never."
        case .partLeads:
            "How far the voice, a lead line, the piano, a synth and the drums lead by the same "
                + "measure as the bass: what moves most and is newest has the color and the form, a "
                + "voice by its own pitch, however loud the drums. 0 for a fixed order of what each "
                + "tracker is sure of."
        case .catchRelease:
            "How far an uneven part of the flock stops when the sound stops, a bass note holds, the "
                + "drums are about to come in or, now and then, a snare lands. Some of it keeps moving, "
                + "and a hit lets it go at the speed it had. 0 for none."
        case .speedTrails:
            "How long a streak a few particles leave as Catch and Release stops them, which lingers, "
                + "and draw as it lets them go. 0 for none."
        case .spreadingFreeze:
            "How often Catch and Release stops the flock from one place outward, the stillness passing "
                + "through the body unevenly, and the hit that lets it go breaks it from where it lands. "
                + "0 stops a whole region at once."
        case .quietRest:
            "How far quiet music lets the flock slow toward rest, dim and draw in, with a few "
                + "particles still moving. Each calm draws how deep it settles, so some barely do. 0 "
                + "for none."
        case .lineStrands:
            "How readily a synth line's notes and swells send strands of the body, columns, rings or "
                + "a lattice's lines, to a new place, a few at a time, each its own way; they stay "
                + "there. Looks with such strands come likelier meanwhile. 0 leaves them where they "
                + "are."
        case .leadLine:
            "How far one line that leads for whole phrases, such as a lead guitar, draws one "
                + "side of the body out, bent by its pitch, longer on a held note and home in the rests "
                + "between phrases, while the other answers hold back. 0 for none."
        case .spokenWord:
            "How far speech with no music under it turns drops, bursts and hits off and draws the "
                + "flock into one body that the words stir, a phrase leans and a pause tightens. "
                + "The song map says where someone speaks. 0 plays a talk as music."
        case .escapeStrands:
            "How often, how far and how hard a look lets thin strands of particles escape far "
                + "out of the body, likelier on loud parts: a drifting field picks where, mostly "
                + "on one side, so any number reach any length. They grow in, hold, and fall back "
                + "as the field moves on; 0 draws none."
        case .largerWorld:
            "How many particles may leave the body, past the screen's edge, thrown out by hits or, on "
                + "calm music too, drifting slowly to where a view from outside is empty. There they "
                + "gather loosely, more or fewer by the track and the look, and now and then none. "
                + "0 stops them at the old edge."
        case .smallFlocks:
            "How often what is out past the body gathers into flocks of their own, each with a size, a "
                + "pull and a temper of its own, which answer the music a little differently, trade "
                + "particles and join again. Likelier on some tracks and looks, and often there is "
                + "none. 0 leaves none, and Larger world at 0 has none either."
        case .manyFlocks:
            "How much of the body may part from it into flocks that live by themselves, large and "
                + "small, each as tight, as fast and as turning as what its particles hand on. They "
                + "leave the form, meet, join and come back, none of it on some tracks and looks and "
                + "most of it on others. 0 keeps one body."
        case .backgroundPart:
            "How far the particles outside the body follow a part of the music that the body shows "
                + "least, such as the hats, a clap, a synth's line, a voice or a pad, for bars at a "
                + "time. They show it softly, by turning, by a hue that crosses them and by "
                + "gathering and letting go. 0 leaves them to drift."
        case .lightDrain:
            "How deep a kick darkens the cells near it on hard, driven music, and a drop's strobe "
                + "the cells it starts from. They lose their light very fast and pass the loss on "
                + "to the dense cells beside them. At 0 kicks take none and the strobe dims it all."
        case .shoaling:
            "How far heavy hits feed a predator that is never drawn, which goes for the densest of the "
                + "flocks that have parted from the body, so they dart and the turn runs from particle to "
                + "particle. Fast, hard music feeds it most, and without hits it tires; calm music "
                + "leaves it nothing. 0 leaves none, and Many flocks at 0 has none either."
        case .shakenFlocks:
            "How shaken a flock is left where it darted from the predator, for some bars. It slows, lines "
                + "up less and holds together less, so its torn pieces may draw into small bodies that "
                + "swim by themselves until it has drained away. 0 leaves it as it was."
        case .listeningAreas:
            "How far each particle answers by the part of the music it hears, the bass, the drums, a line or "
                + "the voice, which it takes on from its neighbors. A bass area is heavy and swells late "
                + "and deep, a drums area is taut and snaps back, and the part that leads wins particles "
                + "over. 0 leaves the body one stuff."
        case .scenePressures:
            "How far a section's change moves how many flocks leave the body, the order, the spread, the "
                + "light, the hue and the parts' areas before the form. A new form is offered by chance, by how "
                + "far the music turned, so a small turn mostly keeps the one there is. 0 changes the "
                + "form at each section."
        case .circlingFlocks:
            "How far the flocks that have parted from the body turn on themselves or stream off in soft "
                + "music. The more of its own kind a particle has round it, the more it circles; held sound "
                + "feeds the turning, and silence lets it die. 0 leaves them to drift."
        case .turnGlint:
            "How much light a particle of the flocks that have parted from the body catches as it turns "
                + "sharply, the more the faster it goes. A fright then shows as a flash that crosses the flock. "
                + "0 leaves their light as it is."
        case .carriedLight:
            "How far the flocks that have parted from the body glow by the light they carry. A flock takes "
                + "light where it touches the body and where a flash runs into it, hands it on and loses it "
                + "over seconds, and one that nothing has reached goes dim. 0 lights them all alike."
        case .sungShape:
            "How far the way a voice sings shapes the strands it reaches out with: an open, held note draws "
                + "them long and smooth, and a noisy sound frays them, which the particles there carry off. "
                + "As it rests the body makes room where the next line will come."
        case .edgePatches:
            "How far a hit throws out only a few soft patches of the flock's edge, each at its "
                + "own strength and new on each kick, about a third of the edge. Fast, hard music "
                + "takes the whole edge for a bar now and then; 0 throws the whole edge on every "
                + "hit."
        case .tracerShowings:
            "How often a look makes the tracers the look, likelier on faster music: a few long "
                + "lines, their count, length and color (a hue of their own, the palette's or "
                + "white) drawn per look, over a dimmed body, often in monochrome. They ease in "
                + "and out with the look; 0 leaves the tracers as they are."
        case .snareBarrage:
            "How often a swell's peak, a part at the top of the track's range that it rises "
                + "into, makes the snare throw a massive comet on every hit for 2 to 8 bars, each "
                + "comet its own way; at most two a track. 0 draws none."
        case .praisedLeanings:
            "What the moments you praised share, as leanings in the camera's draw: close "
                + "shots before the track's peak and twice as often after it; a hard form "
                + "gets longer in a field of sand, cloud, fog or haze, and now and then orders "
                + "the flock as a build does; and without a map, hard music keeps its form "
                + "for more of its changes. Off, all of it is drawn as before them."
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
            "The camera looks at more than the flock's middle, picks where it goes next from the "
                + "part, each track's own leanings and what it hasn't shown lately, or stays, and "
                + "may take a returning section's moves again, changed. Now and then it glides "
                + "into the shape and looks round, and rarely it rolls, turns over the top or "
                + "passes through the form; from far off it circles the densest part, drifts back "
                + "in, and hits push harder. 0 does none of these."
        case .loopCuts:
            "Where the song loops, the camera cuts every 1, 2 or 4 bars and goes back to the views "
                + "the same bars had before, likelier the stronger the loop; now and then one is "
                + "drawn again. Where it doesn't loop, runs of cuts come half as often. 0, or a "
                + "track with no bars, cuts as before."
        case .microCuts:
            "In a fill, a roll or a riff's stabs, hits may shift the view by a few degrees and a "
                + "little of its distance, less the closer they come and each leaning on from the "
                + "last, and a hard one on the bar may be a full cut. The trails go on through "
                + "them, and calm music gets none. 0 for no such shifts."
        case .cameraArcs:
            "On the beat the camera swings round what it looks at in eased arcs of 1 to 4 beats, "
                + "each running into the next at its speed and bending from its way, more in loud "
                + "parts and less the more it has turned lately. None in calm music, before a drop "
                + "or for 8 beats after one, or on a wide canvas. 0 for none."
        case .cameraFlocks:
            "The camera sees the flocks that have parted from the body: it may drift toward the one "
                + "that stands out most and go round it, and it shifts and stands back a little so "
                + "one at the frame's edge isn't cut off. 0 frames the body alone."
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
        case .riftPunch:
            "Where a piano's or a lead's note opens the body: each at its own place away from "
                + "the middle, as a torn, bent rift stretched along the flow, and some open "
                + "slowly and drift apart over a few bars. 0 parts the flock round the note's "
                + "line of sight, a round hole through the middle for the middle keys."
        case .ambientFade:
            "How long a calm track's change of look takes to fade in."
        case .slowDrift:
            "How far the slow values wander over minutes: the haze's way and layers, the "
                + "trails, the tracers and the hold. 0 holds them at their middles."
        case .calmLightCeiling:
            "The most a calm track's light is raised, in stops, its own lift and that of a "
                + "frame pushed wide or short of its lit share together."
        case .echoAnswer:
            "When a delay repeats a snare, a tom, a clap or a hat, each repeat gives its hit's "
                + "push or sparkle again, smaller as it fades and on another part of the body. "
                + "0 answers a repeat as a hit of its own, where it is heard as one."
        case .gritAnswer:
            "How much each part's distortion, read from the song's map, roughens the flock: a "
                + "distorted part, against the rest of its own track, has a rougher grain and a "
                + "harder edge, and a clean one is smoother and softer. It adds no light and "
                + "does nothing without the map, or on a track that is one way throughout. 0 "
                + "leaves every part as it was."
        default: preconditionFailure("\(self) has its help in `help`")
        }
    }
}
