# 0620. The steer without what songs seldom have

- **Date:** 2026-12-26
- **Status:** accepted, amended the same day (`voice` and the four after it); extends [ADR 0505](0505-steer-kernels-without-the-idle-features-code.md) and
  [ADR 0536](0536-forces-at-half-a-fast-displays-rate.md)

## Context

After [ADR 0618](0618-long-turns-in-real-songs.md) the steer was the dearest kernel of whole songs at 4M
on an M1 Max, 2.0 to 2.6 ms a frame. A kernel compiled with the frame's own uniforms written into it as
constants steps the same frame in 0.9 to 1.2 ms, and one with only its zeros written in takes 1.4 to
1.9. No single uniform holds the gain: code a frame never runs takes registers and time wherever it is.

The groups of ADR 0505 missed much of that code. The voice's figure, the spoken body and the stereo
sides' pull are off in all of three songs, but shared a group with the stereo image, which is always on.
A macro-event, a build's features, the filaments and the grain were in no group.

## Decision

- **`seldom`**, a new group: what the three songs never switch on.
- **`voice`**, a group added once a bench had a voice to hear: the voice's figure, its light and its puffs'
  room. A sung song has all three on throughout, and they brought the code of `seldom` in with them.
- **`columns`, `release`, `lumps` and `hues`** likewise, each on for minutes: two older formations, out of
  `seldom`; a drop's or a crash's release and a scheme's hues by heading, out of `builds`; the pulse's
  lumps, out of `rare`. A piano's lead no longer counts for `rare`: the steer has no code of it. The steer
  of "untitled12" went from 1.41 to 1.11 ms, and of "Billie Jean" from 1.70 to 1.43.
- **`builds`**, a new group: the second mass, the escape field and the speed particles take back for a hit.
- **`filaments`**, a new group: on in looks without shapes past 500,000 particles, off in the rest.
- **`rare`** takes the macro-event, and leaves what is off by default to `seldom`.
- While a lean kernel compiles, a frame takes the built one that leaves out the most of its idle groups,
  not the whole one.
- Eight groups' code is in helpers other kernels share. Their constants count as on where a kernel sets
  none (`SteerIdle.shared`), and `FlockRenderer.function` builds such a function with an empty set of
  values, without which Metal refuses it.

Whole songs, 60 to 150 s in, at 4M on an M1 Max at 3456x2234, mean / p95 / p99 in ms, and the frames
over 8.33. The tone pass's count of white pixels, now added up once a SIMD group, is in them too:

| | before | after |
|---|---|---|
| Beethoven, op. 74 | 9.14 / 11.56 / 12.20, 70% | 8.67 / 11.02 / 11.68, 57% |
| Caspa, Louder | 8.95 / 11.59 / 12.66, 63% | 8.39 / 10.93 / 12.07, 51% |
| Daft Punk, One More Time | 7.17 / 10.76 / 11.89, 25% | 7.00 / 10.53 / 11.54, 22% |

The perf lane gets a state `song`, with a mingle out of the helix, a flash, pigments, a drop's act, a
bass note, the lead and a rift at once: 6.24 ms at 4M.

## Tried and dropped

Kernels compiled as a song plays, with every uniform written in that had held still for ten seconds:
31 to 46% off the steer when one fits. In four minutes of a song 216 to 265 of the 638 words the steer
reads end such a spell. Played through those songs' recorded uniforms, one would have fitted 40 to 56%
of the steps at 65 to 91 compiles. With the zeros of the on and off switches alone it would have been
82 to 86%, at 35 to 48 compiles, for hardly more than the fixed groups win.

## Consequences

A lean kernel rounds otherwise than the whole one, now in most frames. The tests that held the two to
the bit over 300 steps hold one step from the same particles to 1e-6. Two bounds between whole kernels
grew: the sphere's, and the lights of a kernel pinned to the tunnel, 6 units in the last place from 2.

A song asks for some 35 to 65 steer kernels, from 25 to 50, each compiled once off the app's threads. With
the groups added since, "Billie Jean" asks for 68 in two minutes, from 48.

A new feature of the steer joins a group in `SteerIdle.init`, with its constant beside its test in the
shader. One that is off in most songs belongs in `seldom`.
