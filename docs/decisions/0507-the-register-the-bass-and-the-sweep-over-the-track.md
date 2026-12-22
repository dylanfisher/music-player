# 0507. The register, the bass and the sweep over the track

- **Date:** 2026-12-22
- **Status:** accepted

## Context

The survey's last readings worth a course (plan 4f, rank 4) were the melody's register, the
bass's pitch and the filter's sweep. The map's pass had left their trackers out for cost (ADR
0504), and was over its 2 s for a 10-minute track.

## Decision

**First a saving.** The pass ran the struck notes' FFT and note search, the voice's cues and the
pitch classes and kept none of them. It skips them now, and the maps are the same bytes.

**Three courses** (`NoteCourses`, ADR 0496's shape), each a mean a second over sure readings:

- `register`: the melody's key where its confidence is 0.5 or more, weighted by it, over the
  tracker's five octaves; a second needs a quarter of its readings sure.
- `bassPitch`: `SweepReading.bassHz`, 30 to 250 Hz in octaves, where it moves under half a
  semitone from one reading to the next for 40% of a second. `bassHz` needs no resonance now,
  which a plain bass hasn't, but its own first harmonic, since a lead alone read as a bass an
  octave under it; and one read at the second harmonic of a pitch under 65 Hz, which the
  salience sums no peak for, is put an octave down. No live code reads it.
- `sweep`: the extent over 3 octaves, where the confidence is half its cap for half a second.

A second that isn't sure is absent; a rest under 4 s keeps the pitch before it. The trackers run
at every second spectrum (1024 samples), enough for a mean a second. The revision is 11.

**Cost,** release, generated 10-minute 16/44.1 FLACs: the bench's noise 3.6 s before, 2.0 with
the saving and with the courses; a tonal one 1.3 with the saving, 1.9 with the courses.

**What reads them.** With no course each is as before, bit for bit.

- `LeadRegister`, under Lead voice: the hue's lead takes from half its pull at the melody's
  lowest register to all at its highest; the place in the frame and the melody's path use the
  track's range, not the last half minute's; and the camera's next eased move leans up or down
  with the next 8 bars' register, inside the reach it had. No camera move answers a note.
- `BassWeight`, under Pulse Answer: the flow is up to 25% stronger and slower at the bass's
  lowest notes, and the other way at its highest, eased over a beat. While a wobble swings the
  strength the weight sizes its swing instead, and an acid texture takes the speed (rule 12).
- Acid Rise's texture takes the live extent against the track's own range where the map says
  the filter sweeps, at 0.4, the sweep's trust; the budget's strength of the acid line in a
  part gains as little.

## Alternatives considered

- **Bass weight on the layers' bass answer** — rejected: it has no lever.
- **On the populations' bass** — rejected: Populations is off by default.
- **The camera's height following the melody live** — rejected: no camera move answers a note.
- **The live bass pitch against the course** — rejected: it is 0 between notes and jumps; the
  course holds only what is sure.

## Consequences

- The constants are guesses, checked on written curves and generated audio only.
- A sine sub has no harmonics, so no bass pitch. A bass in unison with a kick may read badly.
- A shape's own views, and a hard tier's jumps, keep their heights: only the eased moves with
  no view and the calm path lean.
