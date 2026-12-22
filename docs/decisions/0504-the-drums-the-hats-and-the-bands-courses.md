# 0504. The drums', the hats' and the bands' courses, and the lead by them

- **Date:** 2026-12-22
- **Status:** accepted

## Context

ADR 0496 stored one reading over the track, the acid line's, in one shape, `Course`. The
owner wants the director to use "the whole knowledge of the track" (plan 4g, 4h). The
survey's next readings were still live only, so a lone offbeat hat sparkled as large as the
busiest sixteenths, a kick's return was known only once heard, a break was measured on one
fixed scale, and the budget's lead (ADR 0482) was the kick wherever a kick sounded.

## Decision

**What the map stores**, in `DeepMap`, each optional:

- `hats`, hits a second, and `kick`, `snare`, `tomClap`, hits a bar: a second's value is the
  mean over the bar around it, so a steady pattern reads steady. Whole is 12 and 16.
- `breaks`, the density Break Intensity reads (`BreakDensity`, one reading for both).
- `mids` and `highs`, a `LevelRange` alone: their reader takes a level against the range and
  asks nothing of when. The low bands are in the map's frames already.

The pass runs the drum trackers for these, without the melody's, the sweep's or the drum
split. **Cost:** 0.07 s of processor time a minute of audio, 2.78 to 3.44 s
for the bench's 10-minute 16/44.1 FLAC, release build, primary Mac under other load. The
map's 2 s budget for it was missed before this too (2.4 to 2.8 s with the trackers off).

**What reads them.** `CourseScale` takes a live value against the course's low and high as
far as that range is wide, easing over a bar, and is the old value exactly with no course.
The hats' sparkle, Break Intensity's density and Arc Answer's mids and highs use it. A kick
at half time or out is read a bar ahead (`KickPattern`: Rhythm Answer, the budget a beat
ahead), and its return after 4 bars is an entrance, as the hats' first stretch is. The
densest break's top is prepared and swells as a lesser drop does.

**The budget's lead.** For each section, a reading's strength is its mean there against its
own range, times the share of the part it is present for (`CourseLeads`); one that hardly
changes stands at a half. The strongest of those sounding leads: kick, snare, toms and
claps, hats, acid line, voice, the first winning a tie. It is chosen at a section's start,
and takes the lead where it comes in later. In a loud part or one the drums lead, only drums
compete, and a drum coming in takes the lead whatever its strength (round 9). With no course
the lead is chosen as before.

## Alternatives considered

- **The drum split** — left out: about twice the cost, and hits a bar read without it.
- **Hits counted a second** — rejected: a kick at 125 BPM reads 2, 2, 3, 2 and swings.
- **A course for the mids and highs** — rejected: no reader asks when.
- **The strongest reading in every part, loud ones too** — rejected: a line at its top would
  hold back the drums of a hard track, what round 9 marked down.
- **The lead moving with the course inside a part** — rejected: the lead would flap.

## Consequences

- The revision is 9: every stored map is made again once.
- The constants are guesses, checked on written curves and generated audio only: no real
  track has been heard with them.
- A kick the tracker misreads for bars reads as a drop-out, and takes the pulse with it.
- A break under a tenth of the track doesn't move its range, so only its peak is used.
- Sweep, bass pitch and the melody's register stay unstored (plan 4f).
