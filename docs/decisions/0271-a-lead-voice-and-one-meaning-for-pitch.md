# 0271. A lead voice, and one meaning for pitch

- **Date:** 2026-12-12
- **Status:** accepted (slices 0, 2 and 3 of 99u2; the cast, the focus figures and the lead on
  shape, orbs and place are to come)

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

Each driver reports a confidence, 0 to 1: the piano (`PianoKeys.weight`), the synth's motif,
the melody (`Melody.confidence`), the key (`KeyHue.confidence`), the element layers (the kick
times the strongest other layer, as `Colorist` recolors only over a kick) and the timbre (how
far the warmth stands from neither warm nor cool). `Driver` is one table: each row gives the
channels a driver may lead (hue, shape, orbs, place), its floor and its keep. A later driver
(99v's riff, 99w's voice) adds a case and a row.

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
  their own: while they lead, the hue holds where it is and their accents recolor on top. The
  hue shown for the lead glides to the lead's over `LeadVoice.easeSeconds`, so a new note or a
  handover moves around the wheel at most half a turn over 2 s, never in one frame, and many
  short notes give the region of the notes' hues, not a flash a note.
- **One share, not one pull after another.** The base hue is the director's own hue pulled
  toward the lead's hue by the hue's owned share (the drivers' shares summed, 1 through a
  handover) times the panel's Lead voice. The key's and the timbre's pulls outside the lead
  shrink by (1 − Lead voice), so at 1 the hue is the director's own while nothing leads and the
  lead's once one does.
- **An owned hue stops wandering (rule 13).** The constant turn's rate, the wander and each
  new hue jump are scaled by `free`, 1 − Lead voice × the owned share. A jump already easing
  finishes. The hue is not one of `ParameterOrchestrator`'s values, so its hold is this factor
  on the director's three wanderers; the other channels' holds come with their slice.
- **The looks' palettes are apart.** A mingle's blend and a recall's palette move the palettes
  around the base hue (`LookFrame`), not the base hue, so the lead's hue goes on through their
  starts and ends; a test plays a handover through each.
- **Lead voice**, a color tune, 0 to 1, default 1. At 0 every value of the direction is the old
  one to the bit: a test steps two directors, one with every channel led at full shares, and
  finds no difference. The director leaves it fixed, as its neighbors Key and chord hue,
  Timbre warmth and Layered color: it is how far the music may take the hue, not a value to
  wander.

Default picture: this changes it. Where a driver leads, the base hue is the lead's hue and stops
drifting; where none does, it drifts as before without the key's and the timbre's weak pulls.
Over three corpus tracks, the director alone, the base hue's circular standard deviation and its
changes of over 30 degrees a minute, Lead voice 0 against 1 (`LeadStills`):

| Track | Spread | Changes a minute |
|---|---|---|
| C U Soon (the piano leads) | 142° → 62° | 9.6 → 33.0 |
| Breathe (layers, key, some melody) | 85° → 67° | 22.4 → 7.2 |
| Wormhole (the layers most of the time) | 123° → 7° | 41.8 → 0.6 |

The hue holds on Breathe. On the piano track it narrows to the region of the notes played but
changes more often, since a semitone is five twelfths of the wheel. On Wormhole the layers hold
the hue nearly the whole track: one hue. Not built here, the table change this points to: the
layers lead the orbs only, not the hue, so that their accents carry the drums and the hue stays
with the key, the timbre or the director's drift.

## Consequences

- The hue now means one thing at a time, and which thing is in the log and the panel.
- The piano's notes and the melody's are far apart on the wheel a semitone apart (five
  twelfths), so a chromatic line moves the hue a long way; the 2 s glide is what keeps it from
  flashing.
- `PitchMapTests.aFrameWithNoPianoIsUnchanged`, which pinned the base hue to values recorded
  before `PitchMap`, holds at a Lead voice of 0.
- The chord's bend of the palettes and the layers' accents still apply as before: they are not
  pulls of the base hue. Whether a lead should take them too is for a later slice.

## Deferred

- `TrackCast` and the home hue from the mode, tempo and energy (slice 4); the focus figures and
  the director holding them in a band (slices 1 and 5); the lead on shape, orbs and place, with
  `ParameterOrchestrator`'s per-value holds (slice 6).
