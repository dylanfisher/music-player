# 0271. A lead voice, and one meaning for pitch

- **Date:** 2026-12-12
- **Status:** accepted (slices 0 to 7 of 99u2)

## Context

The base hue was the panel's hue plus a constant turn (`hueTurns`), a wander (`w(11)`) and the
phrases' hue jumps, then pulled toward the key's hue, then toward the timbre's warmth
(`Colorist.Frame.pulled`, one pull after the other), with the melody palette's own hue and the
element layers recoloring on top. Each was diluted by the others, so none could be seen: the
corpus found the look's palette leading the hue 100% of the time on every track, the key's
pull never over 0.5 and the melody palette never chosen (`corpus-findings-round0.md`). Pitch had
two meanings too: `Melody` mapped a pitch class to a hue in a chromatic order by default,
`KeyHue` in fifths, and the piano's glints put a key's height at a golden-angle scatter, so a
higher note could sit lower. Rules 12 to 14 of phase 99 ask for one lead a channel, an owned
value that stops wandering, and one meaning for pitch.

## Decision

### `PitchMap`: one meaning of pitch (slice 0)

`PitchMap` is the one definition of a pitch in the picture. A key's place rises with the key
on a diagonal, low keys left and low, high keys right and high, with no scatter: pitch goes
with height for most listeners (Evans and Treisman 2010, who found elevation the strongest
mapping, then size and spatial frequency, and no mapping to contrast). A pitch class's hue is
its place on the circle of fifths, each fifth a twelfth of the wheel, so notes that sound close
are close in hue. That order is a convention: no mapping of key or note to color holds outside
synesthetes, and a viewer will read no meaning in it. `Melody`, `KeyHue` and `PianoKeys` read
it; `Melody.Order` and the Melody hue order tune are gone.

Default picture: the piano's glints moved from the scatter to pitch. The melody's hue moved from
chromatic to fifths, which shows only in the melody palette, never chosen at the default Melody
Color of 0. Lightness and size by pitch are not built: pitch to lightness rests on Marks and on
Spence's review, read only as quoted, and stays behind a tune at 0 when it comes.

### `LeadVoice`: one lead a channel (slice 2)

Each driver reports a confidence, 0 to 1: the piano (`PianoKeys.confidence`, the detector held
over its enter and leave seconds and eased, whatever Piano Notes' amount, and only once a note
was struck this track, before which it has no hue to give), the synth's motif,
the melody (`Melody.confidence`), the key (`KeyHue.confidence`), the element layers (the kick
times the strongest other layer, as `Colorist` recolors only over a kick) and the timbre (how
far the warmth stands from neither warm nor cool). `Driver` is one table: each row gives the
channels a driver may lead (hue, shape, orbs, place), its floor and its keep. A later driver
(99v's riff, 99w's voice) adds a case and a row. The rows are worked out once into a bit mask
of channels and lanes of floors and keeps, so a step on the render thread allocates and
retains nothing.

The lead of a channel is the first driver in the table's order (piano, motif, melody, key,
layers, timbre) that may lead it and is at or over its floor. The order decides, not the
highest confidence: the confidences are a detector's share, a ratio and a correlation, not one
scale, and calibrating them is more than a fixed order buys. The floors and keeps are the
drivers' own where they had one (`PianoKeys.sure` and `unsure`, `Melody.clear` and `unclear`),
else 0.5 and 0.3. A channel chooses at a section's start (the map's, or every
`sectionBeats` without one), and between sections only once its lead falls under its keep.
With no driver over its floor the channel is the director's own. Every driver has a share of
each channel, eased toward 1 for the lead and 0 for the rest over 2 s (`easeSeconds`), so a
handover crosses over and never jumps. A new track or a seek leaves every channel the
director's until a driver is over its floor again; the shares ease on. The log and the tuning
panel say who leads what.

### The hue goes through its lead (slice 3)

`HueLead` makes the base hue from one lead:

- **The lead's hue.** The key's hue, the melody's note's, the piano's strongest struck note's
  (glided as the melody's is) or the timbre's warmth's hue. The element layers have no hue of
  their own, so their row leads the orbs only: led by them, the hue only stood still (on
  Wormhole, where they led most of the time, its spread fell from 123° to 7°, one hue for the
  whole track). With no lead the director's own hue turns, wanders and jumps as before. The
  hue shown for the lead glides to the lead's over `LeadVoice.easeSeconds`, so a new note or a
  handover moves around the wheel at most half a turn over 2 s, never in one frame, and many
  short notes give the region of the notes' hues, not a flash a note.
- **One share, not one pull after another.** The base hue is the director's own hue mixed
  with the lead's hue by the hue's owned share (the drivers' shares summed, 1 through a
  handover) times the Lead voice. The two are mixed as points on the wheel, not along the
  shorter way between them, which flips where they are opposite and would move a share of a
  turn in one frame. The key's and the timbre's pulls are the director's own and act by
  `free`, as the wanderers do: while a lead owns the hue only the lead pulls it, and with no
  lead the hue is the old one to the bit, pulls included.
- **An owned hue stops wandering (rule 13).** The constant turn's rate, the wander and each
  new hue jump are scaled by `free`, 1 − Lead voice × the owned share. A jump already easing
  finishes. The hue is not one of `ParameterOrchestrator`'s values, so its hold is this factor
  on the director's three wanderers; the other channels' holds come with their slice.
- **The looks' palettes are apart.** A mingle's blend and a recall's palette move the palettes
  around the base hue (`LookFrame`), not the base hue, so the lead's hue goes on through their
  starts and ends; a test plays a handover through each.
- **Lead voice**, a color tune, 0 to 1, default 1. The hue takes it eased over 2 s, so a move
  of the slider moves no hue in one frame. At 0 every value of the direction is the old one to
  the bit: a test steps two directors, one with every channel led at full shares, and finds no
  difference. The director leaves it fixed, as its neighbors Key and chord hue,
  Timbre warmth and Layered color: it is how far the music may take the hue, not a value to
  wander.

Default picture: this changes it. Where a driver leads, the base hue is the lead's hue and stops
drifting; where none does, it is the old hue.
Over three corpus tracks, the director alone, the base hue's circular standard deviation and its
changes of over 30 degrees a minute, Lead voice 0 against 1 (`LeadStills`):

| Track | Spread | Changes a minute |
|---|---|---|
| C U Soon (the piano leads) | 142° → 62° | 9.6 → 33.0 |
| Breathe (timbre, key, melody, none) | 85° → 71° | 22.4 → 22.6 |
| Wormhole (melody, piano, timbre, none) | 123° → 96° | 41.8 → 39.2 |

On the piano track the hue narrows to the region of the notes played but changes more often:
each struck key pulls the base hue toward its pitch class through the 2 s ease, and a semitone
is five twelfths of the wheel. Two seconds apart it moved 5° in the stills (199° to 194°), and
the picture before and after looks alike, for the reason below; it is left as it is.

### What the base hue governs, and what it doesn't

The lead's hue governs the base hue only. The picture's color is the base hue as the look's
palette uses it, and the palettes use it unequally: the orbs' hues, duotone, complement and
triad take every particle's color from it; mono, tracer and melody put a few particles in it
and leave the rest gray or dark; ember, heading and shadows ignore it (a ramp by speed, a hue
by direction of travel, blue and orange by speed). On top of it the renderer swings the hue by
the hue band (±48° over 48 s by default), the orbs step their hues apart, the element layers
recolor up to 12% of the particles, and depth and density tint it. A mingle or a recall moves
the palette, not the base hue.

Over each track at the default, weighted by the palettes' blend, the share of time whose
palette takes all its color from the base hue, a few particles' or none:

| Track | All | A few | None |
|---|---|---|---|
| C U Soon | 1% | 1% | 98% |
| Breathe | 32% | 51% | 17% |
| Wormhole | 39% | 23% | 38% |

So the base hue is the picture's color for a third of the time at most on these tracks, and on
the piano track almost never: there the lead's hue is all but invisible. That is the main
finding of this slice. Which palettes a look may use while a lead holds the hue is left to
`TrackCast` and the home hue.

The first round's Wormhole figure (a spread of 7°) disagreed with its stills, which showed four
quite different hues. The figure was the director alone at 120 frames a second; the stills'
labels were the render's own director at 60, which hears the GPU's counts and so makes other
looks, bursts and leads. With the layers holding the hue the two runs could freeze it at
different hues and for different stretches. Measured over the same stretch in the second round,
the two agree: spreads of 96° and 110°, 35.5 and 35.3 changes a minute on Wormhole.

### The focus figure, measured only (slice 1)

`FocusFigure` is three numbers over the frame's 32 by 18 cells. The Gini index of the cells'
light is 0 for an even field and (cells − 1) / cells for one lit cell. It is the measure of
concentration that doesn't change with the light's scale or with the data copied (Hurley and
Rickard's Scaling and Cloning), and the old brightest tenth's share was one point on its curve.
The dark share is the share of cells under a quarter of the mean cell, the live lit share's own
line. The compactness is the share of the light within 4.5 cells, a quarter of the frame's height,
of the cell whose 3 by 3 block holds the most. Gini doesn't know where the light is, and
compactness tells one mass from the same cells scattered. All three are ratios, so brightness
doesn't move them.

The live figure comes from `OccupancyCount`'s particle counts, which the GPU already reads back
about twice a second, so there is no new pass or readback. The corpus figure comes from
`LightGrid`'s 64 by 36 luminance summed into the same cells. Given the same picture, both give
the same figure, and a test holds that. The live figure counts particles, not light: a dense dark
cell and a bright sparse one count the other way round. The render's timeline rows, the full
depth's `timeline.tsv` and the tuning panel's occupancy line show it. Nothing steers by it yet.
The scorecard keeps its brightest-tenth focus share until the director holds the figure in a band
(slice 5), so the corpus baseline is not re-recorded.

Measured once over three whole tracks at 2 million particles (`FocusRun`), with a frame drawn
four times a second and the first 10 s skipped, against the research note's band of 0.2 to 0.95
on the Gini index:

| Track | Gini mean (corpus, live) | In band | Under | Over | Live against corpus, r |
|---|---|---|---|---|---|
| C U Soon | 0.37, 0.49 | 100% | 0% | 0% | 0.84 |
| Breathe | 0.63, 0.64 | 100% | 0% | 0% | 0.59 |
| Wormhole | 0.77, 0.75 | 99.6% | 0% | 0.4% (1.5 s at 5:58) | 0.66 |

The figure ranks the extremes the way the eye does. On Breathe, 0.87 is one bright ring on dark
and 0.25 is the camera inside a sphere, an even wall of grain. On Wormhole, 0.97 is one small lit
crescent on black. But the band calls the walls focused: the frames with the lowest Gini, a sphere
filling the frame (Breathe 0.25, Wormhole 0.21) and a grain wash (C U Soon 0.22), all sit just
inside its floor, because the black edge of the frame makes even a wall unequal. On light, the
floor should be nearer 0.4. That would put 74% of C U Soon under the band, and 1% of Breathe and
of Wormhole. Slice 5 sets the band, by look, from these figures.

### A cast for each track (slice 4)

`TrackCast` is drawn as a track starts, from its seed and the character known then, and drawn
again from the same seed when the director knows the track better: at the first step planning
from the map, with the map's character as the character takes it beside the tags, again when
the deep map comes (only its key changes the cast, so only the home hue moves), and without a
map when the sound has measured a character that was a guess, and again where the measure
comes to lean plainly calm or hard, or stops, as the one drawn from didn't. That leaning has
a margin, as the log's calm has (`Director.calmLeaving`): a cast that leans calm or hard stops
only 0.1 under the line, so a measure hovering at it draws the cast once; and the sound draws
it again at most once a section. A cast drawn from the map stays the map's for the track, so
the plan's switching off and on doesn't flip it between the map's and the sound's. A draw
changes no look on screen; the next change picks inside it; and the home hue keeps the
character it was first drawn with until the key arrives or changes, so a draw for the
character alone doesn't move it. The log notes each draw
("cast: …, from the map") and the tuning panel shows it under the lead line. The panel's "A
cast for each track", off by default since 2026-12-17 (the owner's call: the cast kept
a track to a few looks), turns it on: off, the director picks from everything and the key
leads to its own hue, the old picture to the bit; on, the cast is as described here.

- **Four formations:** a free look (`Formation.free` but the cells), the cells look, one of
  the shape library's, and one more with a shape or a force of its own, each drawn by the
  character's weights from what is left. The plan asks for 3 or 4; it is always 4, because the
  free flock's band (ADR 0275) needs them: a change never takes the current or the last
  formation, so a band that asks for a look with a shape needs two of them besides the free
  ones. Inside a cast the band is narrowed to fit so few: the cells come only while their share
  is short, and a free look only while the free share is under the middle of its aim, since a
  cast that turns through one free look and two others gives the free looks a third of the
  time, the top of their aim. Where nothing else of the cast suits the band, the last
  formation may come back, and with that none either, the current one stays; over 200 seeds of
  10 minutes each, of hard and of ambient music, none of 4,794 picks came to that. A cast takes a
  hard formation or palette only for a track that is plainly hard already, and a calm one only
  for one plainly calm: the character still moves after a draw, and a weight that falls to 0
  leaves a member the looks can't pick. A calm cast takes no formation that drives the flock
  faster than its pace (the vortex, at 1.3): its one free look holds all its free time, and the
  vortex kept the flock over the speed the slow trails end at, so a calm track lost them
  (`AmbienceTests.aHardSignalGetsNoTrailAndACalmOneDoes`, seed 3). The first draw from the
  sound came at its first measure, calm 0.3, before the track was plainly calm; hence the
  redraw where the leaning changes.
- **Two palettes:** a home, drawn from those whose every particle takes its color from the base
  hue (the orbs' hues, duotone, complement, triad), and a contrast, any other palette. A burst
  takes the contrast, and so does a quarter of the other changes; the rest take the home. A
  first rule let the contrast in on those other changes only if it too took its color from the
  base hue: every track then showed the hue in all its particles all the time, which overshot
  "most of the track" and left ember, shadows, heading, mono and tracer nearly out of the app,
  a loss of variety between tracks. Over 200 seeds of a calm, a neutral and a hard character,
  64, 75 and 76 casts have a contrast that ignores the hue, and 101, 53 and 87 one that a few
  particles take. No palette is gone from the app, none of their shaders changed, and the
  panel's Color palette still sets any of them.
- **Two camera moves**, at least one outside the flock.
- **The home hue.** The mode and the tempo set its arc, as listeners match them (Palmer et al.
  2013): warmth = half the pace plus half the mode (major 1, minor 0, unknown ½), and the arc's
  middle is `Colorist.hue(warmth:)`, blue for slow and minor, orange for fast and major. The
  key's hue through `PitchMap` places it within 0.16 of a turn, the seed within 0.06 more, and
  the energy (0.7 hardness, 0.3 drops) takes it up to 0.15 of the way to red (Whiteford et al.
  2018). With no key the seed places it across the arc. The home hue is what the key leads to:
  while the key leads the hue, its target is the home hue of the key heard now and its
  minorness, not `KeyHue.hue`, which gave a minor key its relative major's hue. With no lead
  the director's own hue is as before, so the home hue shows only through the key's lead. The
  energy sets the hue, not the saturation the plan names: the saturation is the panel's and the
  director's and is left to a later slice.

`LookDirector.change` takes the cast: the cast's formations of those the reason asks for (a
gather's framing ones, say), else, logged as "outside the cast", the reason's own; the cast's
palette and cameras. The director's own events are exempt, by design: a burst's takeover, a
planned one or a live burst's by chance, is no member of any cast; a drop's move draws among
all the dense forms it names (`DropMoves.dense`), since every cast holds the cells and a cut
or a morph limited to the cast nearly always went to them, whose framing closes the camera
in; and a takeover's end, by a gather or a drift, keeps its orbit. A burst's palette is the cast's contrast and its
camera one of the cast's, outside the flock where the move asks. An axis a redraw left
outside the cast comes back in with the next change. The N key ignores the cast, and the panel's fixed axes are held after the pick,
as before. A recall brings back a section's look only while the cast holds it, so a look kept
before a redraw gives a section's new look instead. A mingle's two looks are the look on screen
and a pick, both of the cast.

Over the three corpus tracks, the director alone, the cast off against on, the share of time
whose palette takes all its color from the base hue, a few particles' or none (`CastStills`):

| Track | Off | On | Cast |
|---|---|---|---|
| C U Soon | 1 / 1 / 98% | 85 / 0 / 15% | shells, cells, cymatics, rings · hues, heading · orbit, push · home 329° |
| Breathe | 32 / 51 / 17% | 100 / 0 / 0% | vortex, cells, helix, sphere · hues, triad · orbit, push · home 15° |
| Wormhole | 39 / 23 / 38% | 100 / 0 / 0% | ribbons, cells, torus knot, mirror · triad, duotone · inside, above · home 314° |

Breathe's and Wormhole's contrasts take their color from the base hue too, so the rule
that lets any contrast in changes only C U Soon's figures, whose heading shows 15% of its time.
A first pass let the home be mono or tracer too ("a few"); C U Soon then drew mono, 84% of its
time, and the stills showed it gray: a few particles in the piano's hue don't read. So the home
takes all its color from the base hue.

Over 200 seeds each of a calm, a neutral and a hard character there are 193, 198 and 199
different casts, and 112, 88 and 140 different sets of formations (`TrackCastTests`).

Three tests pinned to seeds broke under the cast. The calm trail's was the vortex above, a
defect of the cast, fixed in it. The calm drift's (`AmbienceTests`) needs four drifts to read
their waits by; on seed 1 the cast's changes for the free flock's band took one of them, as
seeds 5 and 6 do with no cast, so it runs on seed 2. In the survey's largest drop
(`DirectorSurveyTests`) seed 4's look before the drop became a dense one, which draws a
compression rather than a cut, and seeds 19 and 20 showed a shape framed close in the bar
before the drop: the compression and the bands close in to the same distance (0.47 and 0.44),
but from 0.68 and 0.63 rather than 1.16 and 1.33, over 0.6 of it. That happens with no cast
too, after a look framed as close: over 80 seeds, 8 drops miss a claim with no cast and 11
with it, a cast showing its shape a quarter of the time. They run on seeds 32, 5 and 29, which
give the same move either way.

The renderer's own swing of the hue is not changed here. The tone pass and the orbs show the
base hue plus Hue band × sin(2π × phase), the phase turning once a Hue drift period
(`FlockRendererUniforms.swift`, the `stir` uniform's third lane, and `Orbs.swift`'s `hue`): ±48°
over 48 s at the defaults, the band itself moved by the director's wander (`octaves(12, 1)`).
So a led hue is shown swinging up to 48° either side of the lead's, more than a fifth's step on
the wheel (30°). The proposal: scale `direction.hueBand` by the hue's `free` share where the
director sets it, so a led hue holds and the swing comes back as the lead lets go. It is not
one line: `free` is worked out after that line in the step, the parts' pacing writes the band
too (`DirectorParts`), and `Direction`, what the renderer reads, doesn't carry `free`. So the
swing is left as it is here; slice 7 scales it (below).

### The director holds the focus in its band (slice 5)

The band is 0.4 to 0.95 on the Gini index, not the research note's 0.2: the walls the eye
reads as nowhere to look scored 0.21 to 0.25 (slice 1). `FocusHold` reads the live figure,
which arrives about twice a second, a count late and noisy, eases it over 3 s, and leans the
direction toward the band over 10 s. The lean is proportional: 0 inside the band, whole at
0.2 under the floor or 0.04 over the ceiling (the Gini index of 576 cells stops at 0.998).
It moves what the director already has:

| | Gathering (under 0.4) | Opening (over 0.95) |
|---|---|---|
| Lit share the calm push holds | × (1 − 0.4), 0.8 to 0.48 | × 1.2, at most 0.95 |
| Haze banks | × 1.5 | unchanged |
| Spread | − 0.25 | + 0.25 |
| Orbs' pull | × 2 | × 0.5 |

The calm push (`Ambience.step`'s `fill`) is what spreads a calm flock into the even field
99i3's stills showed, so on calm music a lower lit share is the main lever: the push lets go
over its own 90 s and the banks, loosened less, leave dark between them. The spread and the
orbs' pull are the values a sweep found changing the picture (ADR 0279), and they carry the
lean on music that isn't calm, where the push is off. At four times the pull the voice's answer
closed the flock into a ball, so the gathering stops at twice it.

The loop is the figure moving the push moving the figure. With a lag in the picture the lean
can pass where it settles while the picture catches up, then come back: each swing back under
half the one before, never from gathering to opening. A test runs it against a stand-in picture
that answers the lean over 5 s and over 60 s, read by a count every half second that arrives a
count late. An all-or-nothing lean in the same loop swings for good.

It gives way, eased in over a quarter second and out over 4 s, to a takeover (so a crisp
full-field takeover is never corrected), a field, a macro-event, a drop's move closing in or
framing, a drop's lead-in and a burst's `CameraCuts.afterBurstBeats`; while it gives way the
lean holds. During a mingle it holds still rather than giving way: neither pushing further nor
letting go. In a test of calm music a calm drift's mingle ran from 52 s to 92 s and from 102 s
on, most of the time, and giving way to it left the lean off and the push filling the frame
again. It doesn't start over with a track or a seek, since it reads the picture, which carries
on across both.

The panel's Focus hold, beside the lit share, defaults to 1, a change of the default picture.
At 0, or with no figure arriving (as in a run of the director alone), every value of the
direction is the old one, which a test holds. The lit share's default stays 0.8: lowering it,
as the research note proposed, would change the picture at a Focus hold of 0 too. It is a
strength the director doesn't move, as Lead voice is. The scorecard gains "focus gini" with the
band, full run and stills, beside the brightest-tenth share; the baseline keeps no picture
figures but the stills', so it is not re-recorded here.

The live figure reads the drawn light. Counted from particles (slice 1), it disagreed with the
picture where it mattered: C U Soon's flat stretch, 38% of it under 0.4 by light, counted 0.47 to
0.56, while Breathe's frames inside the band by light counted 0.38 to 0.74, so no live floor told
them apart, and a first measurement of the hold changed nothing. The tone pass already counts
one pixel in 4 by 4 of the drawn frame for the white ceiling (`WhiteCount`, ADR 0252), into a
buffer read back by the command buffer's completion handler. Each counted pixel now also adds
its luminance, clamped to 0 to 1 and in 1/4096ths, into its frame cell, 576 counters after the
white count's in the same buffer: one atomic add a counted pixel, no new pass and no new
readback. `OccupancyCount` no longer works out a figure. A frame whose size doesn't divide into
the 32 by 18 cells in steps of four pixels counts some cells' pixels once more a side than
others' (at 3456 by 2234, 31 or 32 rows a cell), a bias of a few percent that the figure doesn't
correct; placing pixels by the target's size rather than the scene's doesn't change that. A
pixel's cell is its place over the target's size, the scene's size over its share, so a scene the
diagnostic cap draws smaller doesn't pile the right and bottom into the last cells. A test holds
the live figure to the corpus's of the same frame within 0.05 of Gini and compactness, with the
cap off and on. The director gets a figure only from a count finished since its last step; a
step without one keeps the reading, so the next figure eases in from it, and a reading 3 s old,
its counting stopped, lets the lean go back to 0.

Measured once over the three tracks of slice 1 (`FocusRun`, now taking `VISUALIZER_FOCUS_HOLD`
and stills at named seconds), live against light, then a Focus hold of 0 against 1 by light:
mean Gini, then the share of frames under 0.4, in the band and over 0.95.

| Track | Live against light, r (counts) | Hold 0 | Hold 1 |
|---|---|---|---|
| C U Soon | 0.98 (0.72) | 0.433, 38 / 62 / 0% | 0.439, 32 / 68 / 0% |
| Breathe | 0.90 (0.61) | 0.595, 8 / 92 / 0% | 0.596, 8 / 92 / 0% |
| Wormhole | 0.86 (0.83) | 0.788, 0 / 98 / 2% | 0.788, 0 / 98 / 2% |

On light the live floor separates: of the frames under 0.4 by the corpus's figure, 90% are under
0.4 live, against 1.4% of those inside the band, so the band stays 0.4 to 0.95. The hold moves
C U Soon's flat stretch up by 0.02 to 0.04 a ten seconds, and a sixth of its frames under the
floor into the band; the other two tracks leave the band for a few seconds at a time, shorter
than the hold's reading and lean, and don't move. The stills at the named moments are the same
picture before and after. The tone pass's added count needs the performance lane's timing.

### The shape, the orbs and the place through their leads (slice 6)

`LeadChannels` does for the other three channels what `HueLead` does for the hue. Each channel
follows its lead's value, and the lead takes the values the channel owns by its pull: the
Lead voice, as the hue takes it, times the channel's owned share. The director's own values
act by the rest, so an owned value stops wandering (rule 13) and at a Lead voice of 0 is the
old one to the bit.

- **The shape** (the piano, the motif, the melody) follows its lead's key. The form's cover
  leans toward the end of its axis the note sits at on `PitchMap`'s diagonal: the organic
  treatment's lean, -1 to 1, which the showing drew and wandered, is the note's side, paced as
  the treatment paces every value, so a new note moves the dense part along the form over a
  second or two. It reads as the form leaning with the line, not an object moved. Cymatics
  shows the shape's lead's note's mode while a voice takes the shape, and the director's own
  note (`Director.ownNote`, the priority list it used before) while none does, retuning a
  beat after a change as before. The formation's
  pull, an orchestrated value, is held where it is while a voice leads
  the shape. Only the organically treated forms lean (the helix, the galaxy, the sphere, the
  torus, the columns, sheets, lattice and rings) and only cymatics takes a note; on the other
  looks a shape lead moves nothing.
- **The place** (the piano, the motif, the melody) follows its lead's key: the form's aim
  (`FormBody`), which drifted on two slow waves, goes to the key's side among the notes the
  place's lead has played lately, a higher note higher and to the right. Their lowest and
  highest are `LeadChannels.placeReach` either side of the middle, 0.2 and 0.1 frame halves:
  a fifth of the frame's width between them and a tenth of its height, so the form is often
  off centre and stays mostly in frame. The ends ease out over 2 s to each new extreme, draw
  in toward the notes played over 30 s, and span at least an octave, so two near notes don't
  cross the frame. Without the drawing in, C U Soon's piano, which reaches keys 36 and 90
  once but mostly plays near the middle, kept the form within 0.02 of the frame's width of
  its middle in the render; with it, the register of the last half minute spans the frame. The
  ambience's give scales the drift and not the lead's aim. The aim shifts the whole frame
  alike and the renderer follows it by its spring, so the flock moves as one body. A first
  version took the side on `PitchMap`'s whole keyboard within the drift's reach; the stills
  showed no move, because the drift moves the form as far as that did, so before and after
  looked alike, and the pairs drawn were moments the note hardly moved.
  - A new track or a seek forgets the notes reached, and the notes shown ease from the old
    ones to the new track's first while the pulls ease out, so the aim takes no step. A lead
    pulls nothing until its first note is heard, then eases in over 2 s; until then the
    lean and the aim would go to the low end of the keyboard. A key that isn't a number or
    lies off the keyboard the analysis hears is no note.
  - Which looks show it: the aim moves the frame as far as the camera stands outside the
    flock, so a view from inside isn't pushed sideways by the drift. Cymatics, the rings, the
    shells and the torus knot are seen from outside and show all of it. A view from inside
    (the tunnel, half of cells, a helix or sphere whose camera follows the treated form)
    turns its look toward a lead's aim by half of it (`FormBody.insideLook`) instead: the
    camera's look-at moves by a small angle, the one place lean those kinds have. Cells take
    the frame's turn too: their field is the gathered flock's, so its centre of density moves
    with the frame. No kind is left without a place lead.
  - The piano's glints already sit at `PitchMap`'s places; with the piano leading the place,
    the form leans the same way as the glints.
- **The orbs** (the element layers) follow the layers' share, the mean of the kick's, the
  hats', the bass's and the synths' presence: the orbs' paths' radius goes across its
  character's range to that share, so the orbs spread as the layers stack up and draw in as
  they drop out, and their radius at rest is held where it is.
- **Holds.** `ParameterOrchestrator.Holds` holds the rows a lead owns, each by its channel's
  pull: where the value is now, or with an aim across the character's range, the section's
  lifts and the morph left out. The orchestrator's own ease and rate cap still apply, so a
  hold or its end moves no value faster than before. The shape's lean in `ShapeOrganic` and
  the place's aim are mixed the same way.
- **One channel follows the events.** The notes' drivers (the piano, the motif, the melody)
  are fast in `Driver`'s table. A channel whose lead is fast follows each note in 0.15 s when
  the arbiter grants it, otherwise it glides to the region of the notes over 2 s. The arbiter
  grants one channel when the onsets come faster than one each 0.7 s and two when they come
  slower (Wilbiks and Dyson 2016: about one audiovisual event bound at a time, a little more
  at 700 ms apart than at 200), in the order shape, place, orbs: the form breathing with each
  note reads before the frame moving with it. The hue never follows notes one by one; its 2 s
  glide stays. Cymatics retunes a beat after the last change on the shape's note while it
  follows the events, and waits 2 s while it glides.
- **The director's own events win.** While a takeover or a macro-event holds the picture, a
  drop's compression closes in or its morph is framed, or within a burst's seconds of a burst,
  the pulls stand down over 0.5 s and come back over 2 s. A look mingle, a chorus recall and
  the cast are not events of the picture's own: the leads move the parameters of the looks
  they pick, through them.
- The lead voice is stepped after the shapes and the orchestrator in the director's step, so
  the channels read the follows of the step before, a frame late.

Default picture: this changes it wherever a voice leads the shape or the place, or the layers
the orbs. At a Lead voice of 0 every pull is 0 and cymatics takes the director's own note, so
the whole direction is the old one: a test steps two directors, with no formation held, the
helix held and cymatics held, one with every channel led at full shares, and finds no
difference; another finds the default's direction, with no driver leading any channel, the
same as a Lead voice of 0's.

Over the three corpus tracks, the director alone, Lead voice 0 against 1
(`LeadChannelStills`): the share of time each channel is led, and the correlation of the value
it owns with its lead's over the led frames, then over the frames its pull is over 0.8 (the
shape: the cover's lean against the note's side, where a form is treated; the place: the aim
along the diagonal against the note's side; the orbs: the paths' radius against the layers'
share).

| Track | Channel | Led | r before → after | Pulled over 0.8: time, r |
|---|---|---|---|---|
| C U Soon | shape (piano) | 99% | 0.17 → 0.49 | 46%, 0.66 |
| C U Soon | place (piano) | 99% | −0.15 → 0.98 | 98%, 1.00 |
| C U Soon | orbs | 0% | – | – |
| Breathe | shape (melody) | 32% | −0.11 → −0.04 | 9%, 0.43 |
| Breathe | place (melody) | 32% | −0.27 → −0.25 | 9%, 0.88 |
| Breathe | orbs (layers) | 84% | −0.10 → 0.53 | 58%, 0.80 |
| Wormhole | shape | 13% | no treated form while led | – |
| Wormhole | place | 13% | 0.66 → 0.50 | 7%, 0.98 |
| Wormhole | orbs (layers) | 95% | −0.01 → 0.04 | 55%, 0.31 |

The form's centre on the frame from the place's lowest led note to its highest, as the
director alone gives it (the aim times the share of it the look shows), in shares of the
frame's width and height: the least-squares slope of the centre on the note's side over the
frames the place's pull is over 0.8, across the side's whole range; and the centre's move
between the frames on the lowest tenth of led notes and those on the highest. Before is the
drift on the same frames.

| Track | Lowest to highest note, across; up | Lowest tenth to highest, across; up |
|---|---|---|
| C U Soon | −0.10 → 0.19; −0.04 → 0.10 | −0.12 → 0.10; 0.03 → 0.05 |
| Breathe | 0.18 → 0.16; −0.03 → 0.04 | 0.03 → 0.03; 0.00 → 0.00 |
| Wormhole | 0.84 → 0.24; 0.41 → 0.12 | 0.24 → 0.10; 0.12 → 0.05 |

Before, the drift wanders as far as the lead moves the form, by chance with or against the
note (on Wormhole's few pulled frames, 7% of the track, it happens to run with it). After,
the form crosses about a fifth of the width from the lowest note to the highest, and about a
tenth between the notes it mostly plays, and the drift no longer moves it. Breathe's melody
holds the place in short stretches on looks seen from inside (the helix and the sphere,
whose camera follows the form, show a fifth to two fifths of the aim), so it moves little
there.

Where a lead holds, its value follows it: the place on the piano track throughout, and on the
other two wherever the pull is whole. Breathe's melody leads in short stretches, so its pull
averages 0.47 and the led frames are mostly the ease in and out, where the drift still shows.
The lean lags its note by the treatment's pace, a second or two, which keeps its correlation
under the place's. Wormhole's layers share hardly moves (its spread is 0.08) and its bursts
stand the pull down often (mean pull 0.62), so the orbs' radius follows it weakly there.

### The orbs' lead gives way on hard music

The layers' lead held the paths' radius at the layers' share. Over the hard music of
`hardTechnoStaysTightWithoutCollapsing(.rings)` that held the paths tighter and steadier than
the unled wanderers leave them (0.72 to 0.74 of the unit where they wander 0.72 to 0.81, with
no drop's lift), and the rings flock framed at 0.3027 against its bound of 0.3, 0.2822 with the
orbs' pull at 0 (the place's and the shape's leads changed nothing). So the aim cannot be
bounded: the share sat at the middle, inside the range, and a clamp to the range changed
nothing. An aimed hold's amount now falls as the hard weight `step` already works out rises
(`amount * (1 - hardMix)`), so on hard music the paths are the director's own and the lead
never makes a held form differ from the unled one; rule 6 asks for it, calm and hard being
separate worlds. On calm music the amount is whole, and the paths still follow the layers across
the calm range (0.78 to 1.28 of the base); between the two the reach shrinks with the weight.
The orbs' radius at rest, held with no aim, is still held on hard music.

### The renderer's swing held under the lead (slice 7)

`Direction` carries the hue's free share (`hueFree`, `HueLead.free`), and gives the hue band
through it (`value(of: .hueBand)`), which the tone pass's `stir` and the orbs' hue both read.
So the swing is the band times the free share: an owned hue holds and an unowned one swings as
before. The share is applied where the band is read rather than where the director sets it,
since the parts' pacing writes the band later in the step. No shader changed. At a Lead voice
of 0 the share is 1 and every uniform is the old one; the panel's Hue band marker shows the
scaled band, which is what is drawn.

Default picture: this changes it wherever a lead owns the hue. Stills of C U Soon at the start
and end of the two 20 s stretches where the piano holds the hue closest (3:02 to 3:22, 4:42 to
5:02; `LeadStills` with `VISUALIZER_LEAD_SWING`): before, the picture is lavender at all four
moments whatever the piano's hue (291°, 195°, 172°, 179°); after, it takes the piano's hue,
magenta at 291° and pale cyan at 195° and 179°. A cymatics frame drawn near white looks alike
in both. The render's own director moved the base hue 96° across the first stretch, so
there the picture moves with the piano after, where before it barely moved.

### What the part did, on three tracks (slice 7)

Over the three corpus tracks at the defaults: the director alone at 120 frames a second for
the leads, the cast, the base hue and the palettes (`LeadStills`); a render at 2 million
particles, drawn four times a second after the first 10 s, for the picture's dominant hue
(the drawn frame's hues averaged around the wheel, weighted by chroma; `FocusRun`), before
(the swing unscaled) and after. Leads are each channel's share of the
track; "none" is the director's own.

C U Soon. Cast: shells, cells, cymatics, rings · hues, heading · orbit, push · home 329°.

| Figure | Value |
|---|---|
| Hue | piano 90%, melody 8%, timbre 1% |
| Shape, place | piano 90%, melody 8%, none 1% |
| Orbs | none 100% |
| Base hue, Lead voice 0 → 1: spread, changes a minute | 112° → 62°, 12.8 → 33.0 |
| Picture's hue, swing unscaled → scaled: spread, changes a minute | 136° → 112°, 30.1 → 31.3 |
| Palettes: all / a few / none from the base hue | 85 / 0 / 15% |
| Focus at a Focus hold of 1 (slice 5): Gini; under / in / over the band | 0.439; 32 / 68 / 0% |

Breathe. Cast: vortex, cells, helix, sphere · hues, triad · orbit, push · home 15°.

| Figure | Value |
|---|---|
| Hue | none 44%, key 27%, melody 25%, timbre 4% |
| Shape, place | none 68%, melody 29%, motif 4% |
| Orbs | layers 84%, none 16% |
| Base hue, Lead voice 0 → 1: spread, changes a minute | 123° → 67°, 22.3 → 22.6 |
| Picture's hue, swing unscaled → scaled: spread, changes a minute | 64° → 68°, 24.5 → 21.5 |
| Palettes: all / a few / none from the base hue | 100 / 0 / 0% |
| Focus at a Focus hold of 1 (slice 5): Gini; under / in / over the band | 0.596; 8 / 92 / 0% |

Wormhole. Cast: ribbons, cells, torus knot, mirror · triad, duotone · inside, above · home 314°.

| Figure | Value |
|---|---|
| Hue | none 85%, melody 7%, piano 7%, timbre 2% |
| Shape, place | none 87%, melody 7%, piano 7% |
| Orbs | layers 95%, none 5% |
| Base hue, Lead voice 0 → 1: spread, changes a minute | 112° → 117°, 44.3 → 40.9 |
| Picture's hue, swing unscaled → scaled: spread, changes a minute | 102° → 110°, 37.4 → 38.2 |
| Palettes: all / a few / none from the base hue | 100 / 0 / 0% |
| Focus at a Focus hold of 1 (slice 5): Gini; under / in / over the band | 0.788; 0 / 98 / 2% |

The Lead voice 0 figures here are with the cast on, so they differ from slice 3's, taken
before the cast. The render's base hue is the same before and after the swing (spreads 62°,
80° and 89°), so the picture's figures differ by the swing alone. The focus figure barely
moved with the swing (Gini within 0.004 in this slice's renders, taken before the focus
hold landed), so the focus rows are slice 5's run with the hold, on the band of 0.4 to 0.95.

What the part achieved against its goal, one lead per channel that can be seen: every channel
now has one named lead at a time, in the log, the panel and the timeline, and an owned value
stops wandering; the hue on all three tracks is taken from a palette that shows it all the
time (85 to 100%, against 1 to 39% before the cast); where the piano leads, the place follows
its notes (r 0.98) and the color of the picture follows its hue, now without the swing. What
it did not: the place's lead barely shows on C U Soon's fast piano line, because the aim
glides over 2 s and moves about a fifth of the frame's width, so stills two seconds apart
look alike; Breathe's melody leads only in short flicks (29% of the track, its pull averaging
0.47), so its shape and place mostly show the ease in and out; Wormhole's layers lead the orbs
95% of the time, but their share hardly moves (spread 0.08), so the orbs barely change; on
Wormhole the hue is the director's own 85% of the time, and the picture's hue changes as
often as before; the piano's hue changes over 30° about 33 times a minute, since a semitone is
five twelfths of the wheel, so a held lead does not mean a held color; and the focus hold
moves only C U Soon, a sixth of its frames under the floor into the band, leaving 32% of the
track an even field under it.

### The seam for 99v-c: a new driver

A new driver (99v-c's riff, sweep, accents or surge, 99w's voice) is a case and a row, never a
second table. Checked against the code at this slice:

1. `Sources/Core/Choreography/LeadVoice.swift`: a case in `LeadVoice.Driver` at its place in the
   order, since the first driver over its floor leads; where it goes is a decision to record.
   The lanes are `SIMD16`, so the table holds 16 drivers (10 now).
2. The same file, `Driver.row`: its `Row`, the label, the channels it may lead, its floor and
   keep (else `LeadVoice.floor` and `keep`), and `fast` if it speaks in notes.
3. `Sources/Core/Choreography/DirectorLead.swift`, `leadReports`: its confidence, 0 to 1, and 0
   while it hears nothing.
4. The same file, `leadKey`: its MIDI key if it may lead the shape or the place, nil
   otherwise. The switch is exhaustive, so the compiler asks.
5. The same file, `leadHue`'s target: its hue if it may lead the hue. A driver with no hue of
   its own must not list the hue among its channels: leading it with none only holds it still,
   as the layers did on Wormhole.
6. The same file, `orbsTarget`: the orbs' value, 0 to 1, which their paths' radius goes
   toward. A driver with a key gives its height on `PitchMap`'s diagonal; one without needs a
   case there.
7. A strength of its own, if it gets one, is a `Tune` with its panel row, `TuneHelp` text and
   saved setting, at 0 the old picture; Lead voice already scales every lead.
8. Tests: a case in `Tests/ChoreographyTests/LeadVoiceTests.swift` for its place in the order
   and its floor. The test that a Lead voice of 0 is the old direction covers it as it is. The
   log, the panel's lead line, the timeline (`TimelineRecorder.leads`) and `LeadStills`'
   channel shares read `label` and need nothing.

### 99v-c's drivers: the riff, the sweep, the accents and the surge

The trackers of ADR 0261 that count beats run live on the beat clock (`BeatTrackers`,
`Director.trackers`), and four of their readings are rows of the table. Each takes a channel at
`TrackerRun.leading` and loses it under the same value, so it leads only while its tracker is
as sure as `TrackerRun` calls leading; the floor is that constant, not a copy. The warm-up is the
tracker's own: the riff's and the accents' confidence is 0 until three of their cycles were
heard.

| Driver | Reports | Channels | Value | After |
|---|---|---|---|---|
| riff | `RiffReading.figureConfidence` | hue, shape, orbs | the melody's note's hue and key; the key's height for the orbs | the melody |
| sweep | `SweepReading.confidence`, at most `trust` (0.4) | shape, orbs | its resonance's key; the key's height for the orbs | the riff |
| accents | `PatternReading.confidence` | orbs | the accent the pattern expects at this sixteenth, the cycle's mean at a half | the layers |
| surge | the kick's four-on-the-floor confidence, at most `DrumTracker.kickTrust` (0.4), from a surge while four on the floor holds (`BeatTrackers.surging`) | orbs | 1, the paths open whole | the accents |

The order is piano, motif, melody, riff, sweep, key, layers, accents, surge, timbre.

- **The riff after the melody.** A riff is the melody's notes repeating, so when both are sure
  they give one key. The melody's values are the ones wired now; the riff's own (a twist or
  tilt that steps at its changes, an orb nudge) come with the next slice. Put first, the riff
  would take the hue and the shape from the melody at each section's start and give the same
  note. After it, the riff leads where the melody isn't sure, and the orbs, which the melody
  never leads.
- **The accents and the surge after the layers.** All three are hard music's, on the orbs, and
  the layers' lead is the one the corpus has seen work.
- **The sweep and the surge never lead on real music.** Their trackers cap them under the floor
  (ADR 0261: the sweep finds steady chords as often as sweeps, and a retriggered bass strikes
  kicks). They are wired and tested on scripted readings; neither cap nor floor moved to make
  them lead.
- **The surge lasts.** `BeatTrackers.surge` is the one hop the kick came in; a lead chosen on it
  would go the next frame. `surging` holds from that hop while four on the floor does.
- **Silent, they change nothing.** A driver at 0 is under its floor, so the leads, the shares and
  the picture are the old ones: a test pins the director's frames over hard music and a
  wandering melody to values recorded before the rows came, and `Director` stayed 5,552 bytes.

**The riff's own value** (the next slice). The riff leads with `RiffSteps`: the melody's key
taken at each change of its figure (`RiffReading.changed`), first once the figure may lead,
then held. Its shape lean, orbs' height and hue read that key, so they step at the riff's
changes and stand still between (rule 13), where the melody's key moves with every note of the
figure. A change is known only once its sixteenth ends: on a scripted figure moving a whole tone
every 16 beats at 150 BPM the key stepped 0.12 to 0.13 s after each move. No tune of its own.

**The melody's path.** Not a driver but a value the place's lead moves: a point inside the
flock, its height the lead's key among its recent notes (`LeadChannels.side`), circling the
middle once in 24 s, which 4% of the particles, by their number, are pulled toward by a spring
(12/s²) in the steer pass, each toward its own place in a ball of 0.3 radii round it, so they
gather as a loose cloud, never a line (rule 17; organic, not drawn). Its weight is the place's
pull, so it follows only a pitched lead (the piano, the motif, the melody) and eases out with
none; Melody path scales it, 0 by default until its stills are judged, and at 0 the steer pass
never calls it. One uniform lane at the struct's end.

**Why the sweep and the surge never lead**, measured with the trackers' corpus run's lead
columns (`VISUALIZER_TRACKERS`) on TMA3, the track ADR 0261 names for sweeps: the sweep sits at
its cap, 0.4, on 15.3% of hops and never over it; 23% of hops read over half its cap, which
is how often it would lead if the driver scaled it to the floor, and ADR 0261 found that rate
on steady chords as much as on sweeps. The cause is the analysis's cap, set on purpose, not a
floor or a scale in the driver, so neither moved. The surge needs the riff to have led a second
before (0% of TMA3's hops), a beat grid for the pattern (TMA3 has none) and a kick confidence
the kick's own cap holds at 0.4: it is barred three ways, two of them in the analysis.

How often each leads on the whole corpus is not measured yet: the director over the 30 tracks' cached
features did not finish in ten minutes at a load of 50, and a run of `./scripts/visualizer-corpus
timeline` after this change makes new caches, since the analysis's sources changed. ADR 0261's
figures say what to expect: the riff finds a figure on under 1% of hops, and the sweep and the
surge cannot lead.

## Consequences

- The hue now means one thing at a time, and which thing is in the log and the panel.
- The piano's notes and the melody's are far apart on the wheel a semitone apart (five
  twelfths), so a chromatic line moves the hue a long way; the 2 s glide is what keeps it from
  flashing.
- At the default, music with no confident hue driver still turns the hue around the whole
  wheel, and a steady key holds it within 10° of the key's hue; tests hold both.
- `PitchMapTests.aFrameWithNoPianoIsUnchanged`, which pinned the base hue to values recorded
  before `PitchMap`, holds at a Lead voice of 0.
- The chord's bend of the palettes and the layers' accents still apply as before: they are not
  pulls of the base hue. Whether a lead should take them too is for a later slice.

## Deferred

- The home hue's saturation.
- A shape lead on the looks no treatment leans and that aren't cymatics; a lead the orbs follow
  that moves more than the layers' share does on hard music.
