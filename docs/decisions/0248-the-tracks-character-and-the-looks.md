# 0248. The track's character picks the visualizer's looks

- **Date:** 2026-12-08
- **Status:** accepted

## Context

After 99g the owner asked for hard techno and ambient to look plainly unlike each other, from
the track's tags as well as its sound, with a drop accented where the genre is known for
them (dubstep). They asked for more looks and more emergence so the picture doesn't get old:
whole-field takeovers that feel zoomed in, then a shape that fills the frame; geometric,
parallel and symmetric arrangements at times; palettes such as mostly black and white with a
few saturated streaks, or tracer fire; particles of unlike brightness, leaning bright. Orbs
changing in number must fade, never jolt, and a particle stays one crisp pixel. ADR 0246 had
four moods, each a set of value changes, and ADR 0247's `Calm` measured only how calm a track
is.

## Decision

**`TrackCharacter`: hardness, pace, drops and calm, each 0 to 1.** Two sources, mixed:

- **The tags.** `GenreFamily` is one table of thirteen families (ambient, downtempo, house,
  techno, hard techno, trance, drum and bass, dubstep, rock, metal, pop, jazz, classical),
  each with its words and a prior. The genre and the styles are matched against it, longest
  phrase first, and never the artist or the title: a word there says nothing of the sound
  ("peakgabber" makes ambient music). Within one item of a tag the last family named is the
  one, as a compound's head word says what it is ("Drone Metal" is metal); the families of
  several items ("House/Techno") average; none gives no prior. A tag is read to its first
  1000 characters.
  `VisualizedTrack.styles` comes from the index's MOOD column, where YATE writes Discogs
  styles.
- **The sound.** The onset rate, the tempo lock and BPM, the level, the low bands, the
  intensity's span and the drops heard give traits of their own. With a prior, the character
  follows the sound over 40 s; with none, or once the sound contradicts the tag by 0.35 after
  15 s, over 12 s; past that, over half as long as it has been heard, so it is the whole
  track's. The drops can't contradict a tag before a drop is heard. The sound overrules a tag
  the audio contradicts.

The log says what the tags gave, and each later move of 0.15 or more. The readout shows it.

**The character shapes the director.** The kick is the drive's 1.5th power times 0.6 + 0.6 ×
hardness, softened by calm (× (1 − 0.8 calm)), and so are the shocks; the strobe multiplies
the beat's light pulse by 1 + Strobe (2) × how hard the track is; the drift's pace follows the
pace trait; a bar's shock fades with calm. These ease over 2 s, so a new track's character
doesn't jump them. Hard music (hardness over 0.65) cuts the look on phrases, alternating a
section's change and a quick cut; calm music eases over two bars. Where drops matter, a build
of up to 8 beats gathers, dims and slows the flock, and the drop's burst is scaled by
1 + how much drops matter, with the thump. The mids steer the flow's scale and the highs the
streaks.

**A look is five axes picked one by one,** so the combinations multiply, each weighted by the
character (`LookDirector`):

- **Formation**: ribbons, field, vortex, shells (the four moods), sheets (parallel planes),
  lattice (lines of a grid along three axes), mirror (one to three planes or an n-fold turn, a kaleidoscope),
  rings (stacked about an axis), columns, and takeover (the camera zoomed into a full field
  drawn with larger sprites; it ends on a downbeat by gathering into a frame-filling
  formation in two beats, or for a calm track over its slow ease, with no snap). Never the
  formation it has or the one before, so a burst never takes over right after a takeover.
  Lattice and columns are hard looks, which a calm track (calm over 0.6) never gets.
- **Palette**: the orbs' hues; mono, gray with Mono Accents (2%) of particles in one bright
  saturated hue, which show as streaks; tracer, dark with the fastest particles hot and
  saturated, judged by the speed over the top speed unclamped, since the soft limits and hits
  let most of the flock past it; duotone by crowding;
  ember by speed; a hue by the direction of travel. Tracer is a hard look. A palette cross-fades
  on its own clock and doesn't change again until it has: a change of look meanwhile leaves
  the fade going, and a palette the panel fixes waits for its end.
- **Brightness law**: each particle's light is (k + 1) xᵏ of its own number x, whose mean is 1:
  even (k = 0), power (k = 5, most faint and a few very bright) and bright (k = 0.5, most
  bright), bright weighted most.
- **Camera**: orbit, inside, a slow push, from above.
- **Orbs**: 2 to 8, on their paths, a ring, a line or the corners of a solid, and pairs that
  circle each other.

Every axis can be fixed in the panel's Look group; N in the window picks the next look. A
burst's look changes the orb count at once; any other change fades.

**Formations are forces behind weights,** so two cross-fade and each costs nothing at weight 0.
Sheets, lattice, rings and columns are springs toward their shapes in an axis's frame, at
Formation Pull. The mirror lets a share of particles that grows with its weight steer as their
image in the folded part would, sampling the grid, flow and orbs there and unfolding the
result: the halves become each other's image without doubling any work. It folds in the
camera's frame, left from right, then top from bottom, then near from far, or n-fold about the
line of sight, so the symmetry faces the screen as the camera orbits; folded in a fixed frame
it was often seen face-on, where it doesn't show. The flock stirs
itself by the curl of its own velocity grid, written beside the gradient and fed back behind
Self-Stir. A comet's swirl stays along the path it flew for Comet Wake Time.

**Orbs come and go without a jolt.** `Orbs` keeps eight slots, each with a presence that eases
over Orb Fade Time: a leaving orb shrinks and loses its pull and light, a new one grows from
nothing, and the corners and bands cross-fade between layouts.

**Size stays.** No formation, palette or law changes a particle's drawn size. Only the takeover
draws larger sprites, cross-faded with the lines by its weight, so the size eases.

**The seed comes from the track and the time,** an FNV-1a hash the view passes with a new
track, so no two plays match and a test repeats.

## Consequences

Hard techno now picks geometric looks and tracer, cuts on phrases and strobes; ambient picks
fields, shells, sheets and rings in hues or duotone, eased slowly, with no hard look. The hard
GPU test runs over every formation the hard character can pick and over the director's own
picks; the takeover is exempt from the upper occupancy bound, since filling the frame is what
it is for. The uniforms grow by five float4s. The genre table and the weights are guesses to be
tuned against the owner's library; 99i's song map can later replace the live character with
one known from the first second.

## Tuned on the owner's music (99h2)

The rules above were guesses, tuned against generated stand-ins. They are now tuned against
four real tracks: "Breathe" (breakbeat with drops), a Liebing remix (hard techno), "Powder
Fog" and "Untitled 12" (ambient, the second 48 minutes).

**The harness.** `FlockTrackTests` runs only when `VISUALIZER_TRACK` names a file. It decodes
the track with the app's own `FileDecoder`, mixes it to mono at its rate as the tap does, and
feeds `LiveAnalyzer`, the shaping and the director at 120 frames a second without drawing; the
48-minute track runs in about 23 s. It reads the genre and styles with the app's metadata
reader and seeds each track as the app would at the epoch. It writes a summary, a timeline
and a chart under `.build/visualizer-track/<name>/`. `VISUALIZER_STILLS` draws stills at 300k
particles through the renderer, `looks` for one after each change of look, or seconds.
`VISUALIZER_TRACK=pattern`, `ambient` or `hard` runs a stand-in for 300 s instead.

**The reference folder.** The tracks are read-only copies in
`~/Library/Caches/MusicPlayer/visualizer-reference/` on the build Mac. Nothing reads them from
the NAS, nothing writes there, nothing plays aloud, and nothing that could rebuild the audio
goes into the repo: the outputs are measures and pictures, under `.build/`.

**What the tracks showed.** The ambient tracks are mastered as loud, with as much bass, as the
rest (level 0.8 to 0.9, low bands 0.5 to 0.76); only the onset rate tells them apart, 1.7 and
2.4 a second against "Breathe"'s 6.7 and the remix's 12.8. A rolling bass on the offbeats made
the old tempo vote flip between tempos. The remix's breakdown leaves the bass up, so no
breakdown is detected and its return is a lull of the kick. The stand-ins now read at these
levels.

**What changed.**

- The tempo is voted from the pairs of recent onsets, each pair's interval explained by a
  candidate beat past chance, half beats at half weight, near 128 BPM preferred within
  0.4 octave. Six steady votes lock it on the grid with the most onsets. It unlocks only after
  five misfits with the vote also gone.
- Once locked, the flock's kick lands on each beat a low onset was heard within two beats of.
- Busy music (2.5 to 5.5 onsets a second) is what can be hard or fast. Calm is 0.8 of not
  busy and 0.1 each of quiet level and bass; a locked tempo says nothing of calm.
- The intensity weighs the onsets as much as the level (0.35, 0.3 low, 0.35 onsets), its quiet
  and loud mixes at 0.55 and 0.75. Its rise is over a trough that follows over three beats, as
  a share of the track's span, at least 0.25.
- An entrance alone doesn't burst. The kick back after a lull bursts: the fast intensity
  0.2 over its value 4 beats before and 0.2 over the lull's of the last 32 beats, 30 s into a
  track that isn't calm. A drop bursts only after a breakdown that held two beats past its
  start: the remix's outro falls for under one.
- A comeback's hand-off rises over 0.1 s, so a second one doesn't jump the values.
- A calm track holds a full, slow field up to a drive 0.4 higher, and one calm enough to slow
  gains up to a stop of light.
- Hard music leans away from ribbons and the field and gets at least five orbs: four rings
  around four orbs clumped under its kick.

**Before and after.** Mean directed top speed, as a share of the panel's.

| Track | Tempo | Character | Intensity p5 to p95 | Bursts | Comets | Top speed |
|---|---|---|---|---|---|---|
| Liebing, before | 133.3 BPM at 21.8 s, locked 25% | hard | 0.70 to 1 | none | 16 | 0.98 |
| Liebing, after | 126.9 BPM at 20.9 s, locked 97% | hard from 0 s | 0.78 to 1 | 5:09 (the return) | 17 | 0.99 |
| "Breathe", before | 107.5 BPM at 11.1 s, locked 14% | hard from 241 s | 0.29 to 1 | none | 8 | 0.77 |
| "Breathe", after | 107.5 BPM at 11.1 s, locked 55% | neither | 0.12 to 1 | 0:38, 1:21, 2:08, 3:23 | 6 | 0.61 |
| "Powder Fog", before | 84.7 BPM at 136 s | calm 0.96 | 0.30 to 0.99 | none | 14 | 0.70 |
| "Powder Fog", after | 84.7 BPM at 136 s | calm from 0 s | 0.23 to 0.48 | none | none | 0.08 |
| "Untitled 12", before | 97.3 BPM at 18.3 s | hard from 1374 s | 0.79 to 0.99 | none | 66 | 0.86 |
| "Untitled 12", after | 97.3 BPM at 18.3 s | calm from 12 s | 0.30 to 0.89 | none | none | 0.21 |

The remix's kick lands on 97% of its beats, none off them. The ambient tracks run at 8% and
21% of its pace, fully spread, a stop brighter, and pick no hard look; they may take over,
slowly. The remix leans to mirror, sheets, rings and vortex in heading, mono and ember;
"Powder Fog" to shells, fields and sheets in hues; "Untitled 12" to fields, mirror and shells
in duotone.

Still reading wrong: the remix locks only once its kick enters at 0:17, and its columns don't
read as columns under the kick. "Breathe"'s burst at 2:08 sits on a slow build, not a plain
change. A director held to rings around a ring of orbs still dips under the clump line about
three times in two and a half minutes of hard techno, so that test allows three.

## After the 99h2 review (99i)

- A new track starts the beat clock over (its lock, onsets, votes and time), and the lull
  samples, the burst spacing and the comeback with it.
- Locked, the clock lets the lock go after 64 beats with no low onset: a breakdown of 32 still
  keeps the count for its drop, a passage with no beat no longer runs the old tempo on.
- Votes on the tempo run at most every 0.15 s; each tries every beat length against every
  pair of onsets, and dense hats had asked for one every few frames.
- The lull is sampled a beat apart at any frame rate: the remainder past each beat carries.
- The character follows the sound over half as long as it has been heard, up to two minutes,
  so an hour-long mix still moves.
- A calm word before a dance genre ("Dub Techno", "Ambient House") adds its family, so the
  prior is calmer than the genre's alone; "Drone Metal" is still metal.
- A review read the votes as locking a 70 to 90 BPM kick at its double. Run, they don't: four
  agreeing intervals lock the slow tempo first, and the tempo test now covers 75 and 85 BPM.
- Held to rings, hard techno still dips under the clump line about three times in 150 s, at
  the limit of that test. Loud music tightens the spread to none, so the unclump's spread
  can't act and only a passing comet answers; the dips follow the rings formation over
  several orb arrangements (ring, line, a solid of five), not one. Keeping ring and line from
  the rings formation, changing the arrangement on a clump, and holding the loosening's
  spread over the loud tightening each left three or more, so none was kept.

## Settings that stay (99i2)

The owner, on 2026-12-08: the tuning settings are saved to the player's config as the user
has them set, besides copying, pasting and presets. This replaces ADR 0245's
`visualizer-tuning.json`, which is no longer read.

- **What is saved:** the panel's base values, every `Tune` the user changed, the particle
  count and the Diagnostics group's switches included, since those are what the user set. The
  director's moving values (`Direction`) are never saved, nor the window's momentary state
  (the stats line, pause, the defaults hold): they belong to the session, not the setting.
- **Where:** `config.json`, under two keys the settings window shows no row for:
  `"visualizer.tuning"`, a list of the changed values as `identifier = value` lines, and
  `"visualizer.tuningPresets"`, an object of preset name to such a list. It is the text Copy
  Settings writes and Paste Settings and `--visualizer-settings` read, so there is one format.
  Presets sit beside the values in the config, as the Discogs tagger's saved mappings do.
- **When:** a change in the panel saves after a second with no other change, so a slider's
  drag writes once; a preset, a paste and Reset All save at once, and so do closing the panel
  or window and quitting. A set equal to what was last saved isn't written. The write is the
  config store's patch of those keys alone (ADR 0082): the other keys' text, the two secrets
  included, stays as it was, and the file stays mode 0600. A config file with a problem that
  blocks it refuses the save, which the panel shows.
- **What is discarded:** the Core setting holds only text, so no tuning line can block the
  config. The visualizer reads the lines at launch: a line whose parameter is unknown or whose
  value is out of range or malformed, a line given twice and a preset with no name are
  discarded, logged and listed in the panel, and the rest loads. A hand edit while the app runs
  is read at the next launch, and the next change in the panel writes over it.
- **Scene cap off by default:** a particle is one screen pixel. At 6016×3384 the scene is
  6016×3384 (20.4 MP, against 2.3 MP capped), and on the M1 Max the test pattern costs 10.85 ms
  of GPU a frame at 1M particles and 20.62 ms at 2M there (`measureParticleCounts` at that
  size); 99l does the performance work.
- **The owner's diagnostics are the defaults:** timestep smoothed, scene cap off, halving off,
  audio smoothing 0 (the owner on the M5 Max, 2026-12-08). The director eases the level and
  bands it reads over its own 0.3 s whatever the panel's smoothing, since its values were
  tuned on input eased that much and with none they jumped with each frame's level.
- **The count chosen is the count drawn.** The owner chose 5,000,000 on an M5 Max and saw
  1,250,000 with nothing saying why: halving, on then, had cut it twice, and a budget never
  grew back. Now a count picked in the panel is made as picked, limited only by what the GPU
  can allocate; with halving off nothing cuts it, and turning halving off restores it. When
  the drawn count differs, the stats line and the panel's readout say why: "1,250,000
  particles (halved from 5,000,000 for late frames)" or "(5,000,000 couldn't be made)".
- **The device tier is the default only, and scales with the GPU** (`ParticleTier`): any
  GPU that isn't Apple's keeps 150,000 (the 2015 MacBook Pro); an Apple GPU draws 1,000,000
  times its generation's speed (M1 1, M2 1.15, M3 and M4 1.5, M5 2) times the square root of
  its cores (from the IORegistry's `gpu-core-count`) over the base M1's 8, rounded down to one
  of the panel's counts, at most 5,000,000. Calibrated on the M1 Max here (1M at 1920×1080 in
  5.4 ms, 2M in 9.6 ms) and the owner's M5 Max (1.25M at 5120×2880 in 6.15 ms). Square root,
  not linear: the flock's cost grows with the screen too, which a bigger chip usually drives.

  | Mac | Default |
  |---|---|
  | Intel (2015 MacBook Pro) | 150,000 |
  | M1, M1 Pro, M2, M4 | 1,000,000 |
  | M1 Max, M1 Ultra, M2 Max, M5 | 2,000,000 |
  | M3 Max, M4 Max | 3,000,000 |
  | M5 Max | 4,000,000 |
  | M5 Ultra | 5,000,000 |

## Breathe's pace (99i2)

After 99i the map read Vapourspace's "Breathe" calm 0.78 and it moved at a sixth of its 99h2
pace: the map's calm counted a missing beat grid as no beat (its tempo drifts, so it has none)
and counted only hard hits, of which it has few. Two causes, both in the map:

- **The map counted onsets the live intensity doesn't.** It counted every hop whose pulse was
  set, so a ringing texture's retriggers gave 11 to 23 onsets a second on every track and the
  rate said nothing. It now counts an onset only when its group's pulse was under a half the
  hop before, as the director counts them at 120 frames a second: "Breathe" 6.9 a second,
  Powder Fog 1.9, the untitled track 3.0, the Liebing remix 12.8, matching the live rates. The
  map's intensity mix uses that rate too, so the live intensity, scaled on the map's range, is
  scaled on the same mix; before, the map's mix sat higher and the live intensity read low.
- **Calm and pace no longer need a grid.** The map's calm is the live measure's over the whole
  track: 0.8 × (1 − busy, from 2.5 to 5.5 onsets a second) + 0.1 × quiet level + 0.1 × little
  bass. Its pace is the live one's too: the tempo when a grid holds, by its confidence, and the
  onset rate, scaled by how busy. The constants are shared with `TrackCharacter`.

Tried and dropped: a windowed low-band periodicity, a beat without one tempo. "Breathe" scored
0.18, below Powder Fog's 0.47 and the untitled track's 1.0, which pulses slowly; and the
intensity's range, which was 0.89 for "Breathe" and 0.88 for Powder Fog.

The director keeps "how calm" and "how fast now" apart: the calm slows the motion, and the
fast intensity wakes it, but the calmer the track the higher it must come (the waking range
moves up by 0.4 × the calm's slowing), so an ambient track's louder minutes stay slow while a
track that only leans calm still surges. An arrival needs at most 0.7 intensity, not always
0.2 over the median, since "Breathe" spends half its length over 0.68.

| Track | calm (map) | top speed p50 / p95 | bursts, swells, comets |
|---|---|---|---|
| Breathe, 99h2 | – | 0.63 / – | 4 bursts |
| Breathe, 99i | 0.78 | 0.11 / 0.51 | 0, swells 202 s and 329 s, 0 |
| Breathe, now | 0.05 | 0.49 / 0.89 | 0, swells 202 s and 329 s, 5 |
| Powder Fog, 99i / now | 0.85 / 0.87 | 0.06 / 0.09, 0.08 / 0.09 | none / none |
| Untitled, 99i / now | 0.62 / 0.74 | 0.12 / 0.15, 0.08 / 0.12 | swell 32:55, 0, 0 / none |
| Liebing, 99i / now | 0.10 / 0.00 | 0.87 / 1.07, 0.92 / 1.12 | bursts 16.8 s, 308.3 s; 12 / 8 comets |

"Breathe"'s quiet passage, 174 to 202 s, moves at 0.17 to 0.20 against 0.45 to 0.75 around it.
It stays drop-less: it has 0.28 hard hits a second, under a drop's 0.5.

## Rings that don't clump (99i2)

Held to rings, hard techno dipped under the clump line three times in 150 s, the formation
the only one to do so, its lowest occupancy 0.03. The rings' pull now gives near the line:
whole from half again above it, falling to 30% at it, by the share of rings in the shape.
Held to rings the same run never dips (lowest 0.08, mean 0.16 to 0.19), and no other
formation changed; the test's limit is back to two.

## Ambient that fills the frame, and trails (99i3)

The owner, on 2026-12-09, of the two ambient tracks: the particles bunch up and leave "so
much empty space"; they should blow apart "much slower and more gentle. more like blowing in
the wind, or clouds, or layers of haze"; an ambient mode "shouldn't get stuck on one phrase";
trails are welcome on slow particles but must not read as a glow; tracers should vary; and
"all parameters are always slowly shifting and changing".

**Why calm looks left the frame black.** Three causes, seen in the stills and the counts:

- The formations' springs pull at full strength (Formation Pull 40 per second squared) while a
  calm flock barely moves (its top speed 0.08 u/s, its flow at a fifth of its speed at full
  spread), so the shape wins outright: thin rings or planes with black between. Rings held
  "Powder Fog" for 15 minutes.
- The flock is a sphere of radius 1, and the frame is wide: at the orbit camera's distance a
  full sphere leaves the sides black, and the drift and the shells' offset move the camera
  back as far as 2.4, which leaves a small ball.
- A calm track's look changed only at a section of the map, never within one, so a picture
  that had collapsed stayed collapsed.

**The lit share.** The GPU's occupancy count now also adds each grid cell's particles into a
32 by 18 grid of the frame, as the camera sees it, and the lit share is the share of those
cells holding at least a quarter of the mean. A ball with black around it, a few rings, or a
clump all read low; a haze across the frame reads near 1. The occupancy alone can't tell: a
ball fills its sphere. A first cut that counted a frame cell lit for any occupied grid cell
in it read the ball as lit, and at low counts a single particle; the quarter of the mean
doesn't depend on the count.

**Filling the frame.** For a calm track (calm from 0.45 to 0.7), the push that keeps Calm
Keeps the Frame Lit (0.8) rises over 40 s while the share is under it and falls over 90 s once
it is 0.08 over; a resting 35% is always on. At the full push the bounding sphere widens by
45%, the camera's distance past the panel's falls by 80%, the formations' pull gives by 75%,
and the frame gains up to a stop and a half of light, by the push or by how far it is under
its share, whichever is more, eased over 4 s, since the push spreads the same light over
about three times the room. The particles steer,
at Calm Haze Drift per second, toward the haze's flow: layers drifting past each other, a
shear along a way that turns over minutes, their speed changing with their depth along a
normal square to it, Haze Layers of them across the sphere; and a cloud's large curl, the
flow field at a third of its scale. Both are divergence free, so they spread the flock without
bunching it, and both move at the calm top speed, so nothing bursts and the speed limits hold.
A uniform wind was rejected: in a bounded sphere it piles the flock against one side.

**Trails by speed.** The panel's Trails is a running average of whole frames, so every
particle trails alike and fast music glows. The director's slow trails are a second picture,
the scene's size, with its own fade (Slow Trail Length, wandering), into which only a run of
the particles draws: each a one-pixel line from where it was last frame, its light falling
from whole at 60% of Trails End at Speed (0.15 u/s) to none at it, so a particle of hard
techno, at 0.9 u/s, draws nothing; and fainter, so shorter, by its own number, over up to 3.5
octaves. A line across a pixel adds about 0.8 of the particle's light whatever its speed. The
run is Slow Trails' share of the particles (0.4, wandering from 20% to all of it), from a
start that slides once round in about ten minutes, so which particles trail changes and the
seed's order makes them random. The trails come in over 20 s once the directed top speed is
under that speed and go over 3 s. Drawing a run rather than every particle with a weight
keeps the cost to the share. With no trail asked for and the last faded, nothing is drawn.
Since 99m (ADR 0252) the fade shortens as the trails fill the frame and as their light goes,
a change of track fades them within 0.3 s, and a share of the run draws dark.

**Tracers.** In the mono and tracer palettes a saturated particle's streak is drawn up to
Tracer Length times longer, by its own number; the mono accents' share is multiplied by 0.4
to 2.3, and the tracer palette's heat reaches particles up to 0.6 slower by their own number,
both wandering. Since 2026-12-26 the tracer palette's packed particles glow in its hue and only
the loose are dark: a form that holds its particles slow has none fast enough to be hot, and a
play that opened on one stayed nearly black, 0.0005 to 0.004 of mean light for a minute.
The embers' packed particles glow too, dark red to orange by themselves and in the main color under
a scheme: on columns and rings their own ramp had a third of the hues' light. Their glow is weaker
and goes by speed: at the tracers' 0.8 a body packed all through was one flat color. Of the ten
palettes on five formations no other was too dark.

**A calm look keeps changing.** A calm track's look holds at most Calm Look's Longest Hold
(75 s, wandering from 53 to 106), then one axis changes, the formation one time in three,
over Calm Look's Crossfade (20 s); a takeover gathers instead. Nothing else about the looks
changed, and music that isn't calm never draws the extra picks, so its looks are as before.

**What drifts.** The director's sixteen wanderers already move, at periods of 13 to 40 s on
its own clock: the spread, top speed, path speed, orb attraction and spin, flow strength and
scale, streak length, camera distance, field of view, orbit speed, hue, hue band and step,
saturation, pairing and self-stir. `Ambience` adds nineteen, each at a period of one to
seven minutes drawn from the track's seed, by Slow Drift Depth: the haze's way, tilt,
strength, layer turn, count and speed, the cloud's share and scale, the steer, the trails'
light, share, length, spread and slide, the tracers' share, length and reach, the hold, and
the formations' pull (±23%, all music). Deliberately not drifted: the light, kick, shocks,
strobe and whiteness, which follow the music and would blur it; the lowest speed and flow
speed, which the calm sets; the speed limits, which keep calm music slow; the seed's
geometry and the orb count, which change with a look; and anything the panel marks
structural. The panel's values stay the user's: the drift is in `Direction` only and never
saved.

**Measured** on the track harness, rendered at 300k particles, before (99i2, with the same
lit share measure) and after:

| | Powder Fog before | after | untitled12 before | after |
|---|---|---|---|---|
| lit share p5 / p50 | 0.32 / 0.47 | 0.61 / 0.76 | 0.39 / 0.61 | 0.69 / 0.83 |
| time under 0.6 | 95% | 4% | 48% | 0% |
| look changes | 3 | 19 | 9 | 47 |
| longest without one | 15:21 | 1:38 | 17:46 | 1:36 |
| slow trails on | - | 100% | - | 99% |

"Liebing" is unchanged: no slow trail (its top speed is over the line but for a few seconds,
the light at most 0.07), bursts at 0:16.8 and 5:08.3, three comets. "Breathe" keeps its pace
(top speed p50 0.47, p95 0.91) and draws no slow trail. The GPU's time a frame on the M1 Max,
mean: 4.96 ms at 1M particles with the haze and trails off, 5.44 ms on; 8.47 and 9.52 ms at
2M. The stills now cover the frame edge to edge, where before rings and a ball left most of it
black; at 300k particles they are still dim, a scattering of white, cyan and blue specks and
short curls rather than a haze, and the app's million particles light about three times as
many pixels.

**The haze's banks (99j).** The 99i3 frame was lit edge to edge but even, "like static": the
owner wanted "blowing in the wind, or clouds, or layers of haze", and the even field was "a
much less interesting and dynamic picture". Two causes, one found by counting pixels:

- Most of a calm flock drew nothing. A particle is a line over its streak, and a line under a
  pixel long covers no pixel's center, so the rasterizer skips it; a calm particle moves a
  fraction of a pixel a frame. At a million particles under 4% of a 1080p frame's pixels
  were lit, by the few fast particles. The line is now drawn at least a pixel long (a fix of
  its own): every particle lights one crisp pixel.
- Nothing gave the field large-scale shape. At full spread the flock settles at 1 particle a
  grid cell with separation at three times, so any denser place parts at once.

So a calm track's haze now gathers into banks: a density field of four plane waves along
tetrahedral ways in the frame of the haze's wind and layers (so the field turns as they do,
over minutes), about one and a half waves across the sphere, each wave's phase sliding at its
own rate (0.5 of the calm top speed times its wavenumber), so fronts form and dissolve. A
particle steers up the field's slope toward where it is high and stops once there, so a bank
fills evenly instead of gathering to points; 30% of the particles, by their own number, keep
out, the veils between. Under it the flock's settling density is multiplied by 2.5 and its
separation halved, by the banks' weight, or the banks part as they form. Haze Banks (1.5)
sets the strength, which wanders with the bank's scale, level and slide. A frame short of its
lit share loosens its banks, by up to 65% at 0.15 short, since banks leave black between them;
the lit share's target is unchanged.

The contrast, the spread of the 32 by 18 frame cells' particles over their mean, is now
counted with the lit share and charted: near 0.9 for an even haze, about 1.6 for the clumped
frame with no haze, on the generated calm signal held to rings. With the banks it sits at 0.98
there, which a test holds between the two.

**Brighter.** A calm track gains 3 stops (1 before) and the frame's push up to 1.5 more,
capped together at Calm Light Ceiling (4 stops; the 99i3 review found the push alone could
hold 1.5 forever), and its particles go 60% toward white but for 12%, by their own number,
that keep their color: white banks with saturated specks. The power law, most particles faint,
is no longer picked for calm music.

**The hold.** 47 changes in 44 minutes was many: Calm Look's Longest Hold is now 210 s and its
crossfade 30 s, and a drift waits for the last crossfade and 10 s more (a fix of the review).

At a million particles, against the 99i3 run: "Powder Fog" holds a lit share of 0.77 (0.76),
contrast 0.99, 15 changes, the longest 3:43 (19, 1:38); "untitled12" 0.76 (0.83), contrast
1.03, 20 changes in 44 minutes, the longest 4:13 (47, 1:36), under 0.6 lit 10% of the time
(0%). The stills show banks and veils sliding past each other, a cloud of particles at last,
but still dim and tinted rather than bright white, with black gaps between banks: a step, not
the look asked for. The GPU's time a frame of the calm haze (`measureSlowTrails`, the banks
on) is 5.44 ms at 1M with the slow trails, as before, and 5.10 without (4.88); at 2M 9.58
(9.49) and 9.13 (8.51).

## Quality round 1: the pump's most (2026-12-10)

The beat's light pulse (Beat Pulse × the kick's hardness and the director's share of it × the
strobe) reached 1.6 over the light on hard music with the strobe at 3, so the beat swung the
whole frame: 58 pump flashes a minute on 01 and 52 on 06, the largest moving 0.53 to 1.0 of the
frame, and round 0's clip marks fail a beat that moves more than a quarter of the frame's
light. The director now gives the most the pump may raise the light, `Direction.pumpMost`: a
third in a main part, which moves a quarter of the light, easing to a tenth at full calm with
the shown calm. The renderer holds the pulse's top to it (`Direction.pump`), so the beat keeps
its shape, and the flash accounting reads the same held depth. With the director off the panel's
values are drawn as they are.

## The aim gives to the lit share (2026-12-11)

ADR 0276's body amendment drifts the whole picture's aim up to 0.4 of the frame's half width.
On the calm signal held to rings (`theLitShareHoldsOnACalmSignal`) the camera stands at the
haze's edge with the floor off, and an aim of 0.35 to 0.4 left a third of the frame near black
on the side away from it, with the form cut by the other edge: 20.3% of the samples from 90 s
were under 0.7 lit, nearly all of them in the two stretches the aim sat out there. The push
couldn't answer: it was whole from before 90 s, so nothing was left to raise. Now a calm frame
short of its share multiplies the aim down, by all of it from 0.05 to 0.1 short
(`Ambience.aimSparse`, a smoothstep), eased over 8 s, so the form comes back at 0.05 frame halves
a second at most, under the drift's own pace. Samples under 0.7: 2.7%, the rest at an aim near 0;
the median 0.760 to 0.774. Where the frame holds its share the aim still reaches 0.39 (37% of
the samples past 0.2 across, 64% before). Stills: `.build/soak/lit-share/sheet.png` and
`sheet-after.png`. Rejected: a smaller calm reach for the aim, which would hold the form near
the center on calm frames that stay lit off it.

## A sparse pulse's lock (2026-12-22)

The vote needs 10 low onsets in 6 s, which a pulse under 100 BPM never gives, so a slow or sparse
one locked only when four folded intervals in a row agreed. Hits missing by twos break that, and
at 70 BPM, the edge of the range, a beat folds to 70 or to 140 by its jitter. While the last 6 s
hold too few onsets, the unlocked clock now also votes on those of the last 16 s: at least 8,
over at least 6 s, two votes in a row agreeing on a beat that explains 0.55 of their pairs past
chance (the full vote asks 0.06, six times). It doesn't lean to 128 BPM, so 76 isn't read as 152,
and it tries beats down to 57 BPM, counting one under 70 as its double.

Such a lock starts at a confidence of 0.5; an onset on the beat adds 0.1 and one off the grid
takes 0.15, and under 0.25 it lets go. Every other lock is at 1. The breath (ADR 0327) is as deep
as the confidence. On generated onsets, 60 to 80 BPM with two hits in five missing locks at 11 to
18 s (15 to 20 before, and not in a minute at 70). Over 1,000 minutes of random onsets the sparse
vote locked 3 times, all on onsets that fall on tenths of a second. At 7 onsets and 0.45 it locked
on the director's generated ambient music and held its cells look past 45 s (`FreeTimeTests`). On
700 minutes of dense beats the clock was the old one frame for frame. The live clock alone changed:
no map is made again.
The constants are guesses from those runs; no real track was read.
