# 0328. A hit's own read, for answers that are forces

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, item 10. `HitResponse` reads a hit when the motion curve m peaks within −30 to +100 ms
of it at 1.5 times the quiet's median. Since the drums' answers became forces (ADR 0292, 0296),
they build over frames and peak 150 to 250 ms after the hit, so the window undercounts them: the
kick's waves read 0.45 on the generated bar with every lever on. `HitStills` added a wide window,
−30 to +250 ms, but on a bar of 16th hats every hat falls within 250 ms after a kick or a snare,
so the wide window credits a snare's sweep to the hats after it (the hats read 0.61 with every
lever on and 0.00 with the snare's sweep off), and raises every null.

## Decision

**The own read** (`HitResponse.ownAnswer`, `ownFigure`) asks the cause, not the time: a hit
reads as its own if m's peak within −30 to +250 ms is 1.5 times m's peak in the same frames of
the same run with that kind's answer off. What the other kinds' answers do is in both runs and
cancels; a late answer reads as long as it peaks within 250 ms. The null is as many random
times read the same way, which shows how often the answer lifts m anywhere, and how far two runs
part by chance alone.

The kinds' answers, off in their runs: the kick's wave, its thump, the light pump and the camera
punch (Kick Wave, Thump, Beat Pulse, Camera Punch at 0); the snare's sweep (Snare Twist 0); the
hat's sparkle (Hat Sparkle 0, ADR 0326). `HitStills` makes a run for each beside the run with
every lever on and writes the own-read table after the two old ones.

The old measure, its window, its bound and the corpus run's figures are unchanged. The own read
is a measurement for `HitStills`, not a test or a bound.

## Consequences

- Each own-read table costs a run of the generated bar for each kind.
- Two runs of one seed part as the flock's chaos grows, so a null well above 0 says the curve's
  noise, not the answer, sets the figure.
- Figures are in plan item 10's Result for slices 3 to 5.
