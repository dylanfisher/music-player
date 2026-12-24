# 0536. Forces at half a fast display's rate

- **Date:** 2026-12-23
- **Status:** accepted, its rate changed by [0558](0558-forces-thirty-times-a-second.md)

## Context

At 2M particles on an M1 Max at 3456x2234 the slow looks missed the 8.33 ms a frame at 120 Hz
has: lightning took 13.4 ms, hard music 11.6, a sphere 10.5. The steer and the passes after it took
seven tenths of that. Their time follows the instructions a particle runs, about 0.55 ms a thousand
at 2M, so cutting memory or merging passes no longer gains much.

## Decision

- **Half of the flock takes its forces each step** (`HalfSteer`), over the seconds of two steps.
  `packFlock` lists that half and moves the other half on at its velocity, so every particle moves
  each step. The halves are every other 32 particles in the sort's order. A push given as one
  step's acceleration is the mean of the two steps', so neither half misses any of it.
- Only at 1M particles or more, on a display over 90 Hz. The forces then step at 60 Hz, as they
  do on a 60 Hz display, where nothing changes.
- The steer reads the escape field once a particle. It read it up to four times, 32 hashes each.
- A kernel averages the hold field's levels. `generateMipmaps` took 0.8 ms of a 3D texture, and
  up to 5.3.
- Each group of `SteerIdle` is left out by its own features alone. Lightning and the formations
  kept code they didn't run.

Mean / p95 / worst, ms. Old and new are `PassTablePerfTests`, 120 frames, load 0.9 to 2.1. The
other two are the new code stepping whole and by halves in turns of 24 frames, a longer run:

| look | old | new | whole | halves |
|---|---|---|---|---|
| lightning | 13.4 / 15.2 / 21.1 | 7.4 / 8.5 / 20.7 | 11.6 / 15.1 / 15.6 | 8.5 / 12.0 / 14.6 |
| burst | 11.6 / 14.6 / 18.8 | 7.1 / 8.4 / 13.5 | 11.0 / 14.2 / 14.5 | 8.0 / 9.6 / 9.7 |
| hard | 11.6 / 14.6 / 19.8 | 7.1 / 8.5 / 13.7 | 11.0 / 14.2 / 14.5 | 8.0 / 9.7 / 9.7 |
| sphere | 10.5 / 12.3 / 15.2 | 6.8 / 7.8 / 12.9 | 10.5 / 12.5 / 13.1 | 8.0 / 9.0 / 12.2 |
| helix | 10.3 / 11.0 / 15.3 | 6.5 / 7.2 / 9.5 | 10.2 / 11.1 / 11.2 | 7.8 / 8.2 / 12.3 |
| cells | 9.3 / 10.4 / 16.9 | 6.2 / 6.7 / 20.3 | 9.5 / 10.9 / 11.4 | 7.2 / 7.9 / 11.3 |

## Alternatives considered

- **Halves by the particle's number** — rejected: the list then reads every line of memory for
  half its contents, 1.2 ms more. By blocks, a sort may move a particle to the other half, which
  skips or doubles 8 ms of its forces, by chance.
- **The whole flock every other step** — rejected: every second frame would be as slow as before.
- **What is the same for all particles worked out once a frame** — rejected: merged, the passes
  take only a tenth more instructions than apart, and that is the most it could save.
- **A shorter hash for the noise** — rejected: 1% fewer instructions, and every patch elsewhere.

## Consequences

The picture changes a little on a 120 Hz display: after 2 s the flock is 1 to 3% slower and up to 1%
narrower, and its light within 3%, about as far apart as two runs a sixth of a second apart. A new
push that gives each step its own share belongs in `HalfSteer.joined`. A new pass after the steer
moves places by `dt - u.dense.z`. Hits are still over at p95: the passes after the steer take
2.9 ms there. The worst frame is still 9 to 21 ms, its cause
not found.
