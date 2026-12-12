# 0271. A lead voice, and one meaning for pitch

- **Date:** 2026-12-12
- **Status:** accepted (slices 0 to 3 of 99u2; the cast, the director holding the focus in a
  band and the lead on shape, orbs and place are to come)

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

- `TrackCast` and the home hue from the mode, tempo and energy (slice 4); the director holding
  the focus figure in a band, and the scorecard's figure and baseline with it (slice 5); the lead on shape, orbs and place, with
  `ParameterOrchestrator`'s per-value holds (slice 6).
