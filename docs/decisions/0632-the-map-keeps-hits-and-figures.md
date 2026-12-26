# 0632. The map keeps the hits and the bars' figures

- **Date:** 2026-12-26
- **Status:** accepted

## Context

The map's pass hears every drum hit and the bass's and the melody's pitch, and kept only hits a
bar and means a second. So nothing could land on a hit when it is struck, follow a section's own
rhythm, or tell a riff from a held note. Plan entries 35 B to D and 36 need the hits and notes
themselves.

## Decision

**`DeepMap.Hits`** holds each kick, snare, tom, clap and hat: when it struck, its strength and how
sure it is. A tracker tells a hit late, since it waits to know which drum it is, and each kept
time has that taken off; `DrumReading` now gives the tom's and the clap's lateness too. They have no
confidence of their own, so they are kept at `DrumReading.heard`, the least a hit needs. About 4
bytes a hit: a 16-bit step in milliseconds, a byte for the drum and confidence, one for strength.

**`DeepMap.Figures`** holds, for each bar `Loops` lists, a byte a 16th for the bass and one for
the melody: a MIDI key to half a semitone, or none. A step has a pitch where at least half of its
readings are sure and lie within half a semitone of their middle one.

Both are read back into plain arrays on decode. `Hits.from(_:to:)` gives a span as a slice, and
`DeepMap.figure(at:)` a bar. The hits are read by [0634](0634-hits-answered-when-they-sound.md);
nothing reads the figures yet, so they are internal, and their first reader makes them `package`. A map made before them has none. `analysisRevision` goes to
21, for this and [0631](0631-an-acid-line-by-how-far-it-travels.md) together.

On five corpus tracks every kept hit is one the live path heard, 6 to 14 ms before the 120 Hz
frame that reported it, less that frame's own lateness. A generated minute's map took no longer
to make than before.

## Alternatives considered

- **Hits in the 16 steps**: rejected. The steps lose the swing and the milliseconds an answer
  needs to land on the hit.
- **No hats**: rejected. 35 B needs them, and adding them later makes every map again.
- **A confidence for each step**: rejected. Unsure is empty, so a reader has nothing to weigh.
- **Only the hits over a confidence**: rejected. The reader decides how sure it must be.

## Consequences

- Maps grow with the hits: 14 kB for Billie Jean (143 bars, 2,230 hits), 27 kB for Higher State
  (260 bars, 4,338 hits), which had 55 kB, and under 1 kB for a piano with no bars.
- A note struck again on the same pitch reads like one held; a reader can tell them apart only by
  what else strikes there.
- The melody is sure in 3 to 10% of the steps on dance tracks, and in 72% on Inner City Life.
  A figure from it is often mostly empty.
- The kept hits are what the live path hears, so they carry its mistakes too.
