# 0618. Long turns under a flash, a rift and a held flock

- **Date:** 2026-12-26
- **Status:** accepted; ends the exceptions left by [ADR 0612](0612-forces-at-20-a-second.md) and
  [ADR 0616](0616-long-turns-under-a-comet-or-a-burst.md)

## Context

The perf lane times fixed states. Real songs take far longer: at 4M on an M1 Max at 3456x2234, 60 to
150 s into five tracks of the corpus, the mean was 6.3 to 11.7 ms where the lane's `hard` state is 4.9.
They run what the lane doesn't, at the same time: a flash in 57 to 99% of the frames, a piano's rifts
in up to half, the flock's own time, a drop's act, the pigments, the lead.

Three of those shortened the forces' turns. A flash gave four parts in place of six. A rift gave four,
and two after a hit, and so did a slam, a chain, a collision or a snap in a flock held by its own time.
Two parts are a frame of 16 to 20 ms, and 92 to 100% of the slowest 5% in the songs with rifts.

## Decision

None of them shortens the turns.

- **A flash** is taken at the turns, 20 times a second.
- **A rift** is one of the passes a strike runs over the struck part (`AfterSteer.sudden`), and a note
  that opens one starts strikes as a kick does. Its push is the mean over the seconds a part's hits
  cover.
- **A held flock**: before those passes a strike notes each particle's share (`noteLocalTime`), and they
  give it that share of their push. Places stay as they are, as a strike's particles move on after it.

The pigments' vote also runs a thread for each particle whose turn it is, not for all of the flock, and
adds to the flock's four totals once a SIMD group: 0.36 to 0.12 ms, and their turn 0.14 to 0.04.

Mean / p95 / p99 / worst in ms, and the frames over 8.33:

| | before | after |
|---|---|---|
| Beethoven, op. 74 | 11.74 / 15.26 / 20.98 / 24.12, 98% | 9.14 / 11.56 / 12.20 / 15.19, 70% |
| Caspa, Louder | 11.12 / 14.96 / 20.86 / 24.55, 89% | 8.95 / 11.59 / 12.66 / 16.35, 63% |
| Daft Punk, One More Time | 8.63 / 13.13 / 14.11 / 19.81, 46% | 7.17 / 10.76 / 11.89 / 15.76, 25% |
| Ed Rush, Chubrub | 7.10 / 10.20 / 11.77 / 15.67, 23% | 6.37 / 9.40 / 10.44 / 13.07, 12% |
| Vapourspace, Steam | 6.28 / 8.95 / 9.66 / 12.55, 12% | 6.03 / 8.64 / 9.28 / 11.76, 9% |

Two flocks of the same seed, one with the event and one without, 65,536 particles, unsorted so that
nothing else parts them. The means of 16 seeds for the flash and 6 for the rift:

| | whole | before | after |
|---|---|---|---|
| flash: light added, peak | 7,084 | 7,099 | 6,851 |
| flash: 99.5th percentile of light, peak | 6.28 | 6.53 | 5.94 |
| flash: particles lit, peak | 3,363 | 4,076 | 3,583 |
| rift: 95th percentile of speed after 0.1 s | 0.0052 | 0.0052 | 0.0049 |
| rift: after 0.5 s | 0.0220 | 0.0251 | 0.0258 |

## Consequences

A flash is about 3% dimmer at its peak than it was. The front moves through a part three or four steps
after another, at most 1/20 s apart in place of 1/30: judge it live on a track with many of them.

A new pass that pushes suddenly belongs in `AfterSteer.sudden`, or it reaches a part up to 1/20 s late.
Only a kick's own travel (`kickTravel`) and the first step of a chain still shorten the turns.
