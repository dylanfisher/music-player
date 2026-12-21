# 0475. Toms and the clap, read live and answered

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Plan entry 17's drum kinds, after the crash (ADR 0471): toms, pitched low hits often in a
fill, and the clap apart from the snare. `DrumTracker` reads a kick, a hat and "a snare or
clap" from a mid body and a 2 to 8 kHz burst rising together; nothing read a tom or told a
clap from a snare. The live bands reach the director once a frame and fall over 0.3 s, too
slow for a clap's flams 10 ms apart, so the reading runs in the analyzer, every hop.

## Decision

**`TomClapTracker`** (Analysis), fed each hop beside `DrumTracker`, which is unchanged. It
adds `tom`, `tomPitchHz`, `tomStep` and `clap` to `DrumReading`.

- A tom: the 70 to 330 Hz bins rising over their own most from 4 to 10 hops back (a bin's
  envelope rides over the beating of toms ringing together in the 43 Hz bins), 10.5 dB over
  the band's resting level. Judged 0.1 s after its peak, or at the next tom: the envelope
  falls 5 to 60 dB a second (a snare's body dies faster, a held bass doesn't fall), the pitch
  holds 0.8 of itself (a kick's sweep falls out of the band), the 2 to 8 kHz noise rose under
  0.25 of the scale with it, and the pitch, the peak bin interpolated, lies in 75 to 320 Hz.
  `tomStep` is semitones from the last tom within 1 s.
- A clap: the samples' first difference in 64-sample blocks dips under 0.3 of its peak and
  climbs 4 times back three times within 35 ms, and the body (150 to 600 Hz) holds under half
  the noise band's power. Reported at the third flam, before the snare's report.

**Tom and Clap Answer** (default 0), through the snare's throw, forces and light only:

- A tom throws pieces of the body (`MomentAnswer.part`, a share growing over a run's first
  three), sized as a snare's at a whole kick. A run's first throws up; each next turns from
  the last by 0.12 rad a semitone, held to 0.35 to 1.2, clockwise as the pitch falls, so a
  fill rolls round through the body. While toms run, Moment Answer's fill beats give way.
- A clap lights the form's edges (`SnareParts.Part.edges`, 0.8 of them) at half a snare's
  size, spread every way, and a snare reported within 0.1 s after it is the clap's. Where no
  clap is read, the snare answers as before.

No camera move. At 0 nothing changes; the pinned hash holds with the marker left out.

## Alternatives considered

- **Reading from the 16 bands in the director** — rejected: a frame is 16 ms and the bands
  fall over 0.3 s, so neither a clap's flams nor a tom's decay show.
- **A new force for the toms** — not built: the snare's throw already takes a part, a way
  and a spread, and a new steer pass needs a GPU proof.
- **Holding the snare's report until a clap is judged** — rejected: it would change the
  snare at 0.

## Consequences

- The renderer starts no throw while one runs (0.45 s), so toms on 16ths throw one in three;
  the way still steps on every tom, so those thrown keep the roll's turn.
- Toms under 60 ms apart read as one. A plucked bass note can read as a tom. A snare
  reported before its clap throws, and the clap's light then waits for that throw to end.
- Set on generated drums only; unchecked on real tracks.
