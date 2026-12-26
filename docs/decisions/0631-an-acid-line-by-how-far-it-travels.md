# 0631. An acid line by how far its resonance travels

- **Date:** 2026-12-26
- **Status:** accepted (amends [0496](0496-a-readings-course-over-the-track.md) on what is heard)

## Context

The acid line's reading was how far a resonance stands out times how open the filter is. Any
clear tone stands out, so the course was present for 91 to 100% of each of seven corpus tracks:
a solo piano, a pad, a pop song and a 303 alike. It led the answers' budget where no acid line
played, and `AcidRise.apply` turned the hue after the lead voice had given it away, which breaks
rule 12.

## Decision

**The reading says what the line does.** `ResonanceTravel` follows the most prominent peak of a
smoothed envelope (a sixth of an octave wide, 23 ms) and adds up how far it glides, in octaves a
second, as a mean over 4 s. A move of over 0.15 octave in one hop is a jump, and counts for
nothing. A glide counts once it has gone 0.3 octave unbroken, so vibrato and the beating of a low note's
harmonics don't. `SynthFeatures.acidHeardShare` is the resonance's share times the travel's (0.1
to 0.4 octave a second), and both the live answers and the course read it.

Mean of the course, share of the track over 0.3, and share present:

| Track | Before | After |
|---|---|---|
| Higher State (a 303) | 0.27, 0.34, 0.91 | 0.09, 0.12, 0.31 |
| C U Soon (piano) | 0.21, 0.18, 1.00 | no course |
| Billie Jean | 0.38, 0.62, 0.98 | 0.00, 0.00, 0.03 |
| Incandescent (pad) | 0.11, 0.00, 0.99 | no course |
| Delay Offset | 0.19, 0.19, 0.91 | 0.02, 0.01, 0.08 |
| Inner City Life | 0.25, 0.31, 0.99 | no course |
| Mystery Machine | 0.16, 0.08, 0.99 | 0.00, 0.00, 0.03 |

**The hue goes through the lead voice.** The acid line is a driver of the hue alone, after the
motif and before the melody, by how far it is heard, scaled by Acid Rise and its share of the
answers' budget. While it leads, the hue goes to its filter's. `AcidRise` keeps the texture, the
light and the path. At Acid Rise 0 it never leads and nothing else of it shows.

## Alternatives considered

- **Following the strongest FFT bin a hop**: rejected. The harmonics of a low note beat within
  one window, so a bass line and a piano travelled as far as the 303.
- **A test for piano or synth, by the sound names**: rejected by rule 18. A still tone comes out
  near 0 by degree.
- **A lower share for a heard second (0.3)**: rejected. It adds 6 points to the 303's presence
  and 3 to 4 times as much to Billie Jean and Delay Offset as they have now.
- **Before the motif in the order**: rejected. A motif holds for whole parts; the line comes and
  goes within them.

## Consequences

- Tracks with no acid line lose the finer flow and the little light it gave them: the flow's scale
  is 0.1 to 0.5 octave broader, and the light asked for 0.03 to 0.14 of a stop lower. The hue
  varies as much as before on six of the seven, and a little less on Inner City Life.
- The 303 is missed where its filter hardly moves, as in Higher State from 6:10 to 7:30.
- A few seconds of other glides are still heard as one: a wobble or a portamento is a glide.
- The swell's own pull on the hue in `AcidRise.apply` is still outside the lead voice.
