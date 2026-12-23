# 0463. A percussive and harmonic split in the map's pass

- **Date:** 2026-12-20
- **Status:** rejected on 2026-12-23 and deleted, after measuring it on five tracks (below).
  `SpectrumSplit` keeps the harmonic part of the newest frame alone, for the voice (ADR 0481)

## Context

Plan entry 11 (the owner, 2026-12-19): split each spectrum into its percussive and harmonic
parts, so the drum trackers hear less of the held notes and the chroma less of the drums.
Billie Jean's false kicks within 30 ms of a snare were the fault it was meant to help.

## Decision

Don't split the map's spectra. What was built and measured: FitzGerald's median filters a frame
at a time, each bin's median over 0.4 s of frames for the harmonic estimate and each frame's
over 700 Hz of bins for the percussive one, with Wiener masks. Behind a switch, off, `TrackerRun`'s
kick, snare and hats read the percussive part and the map's chroma the harmonic part, 0.2 s late.

On generated drums a kick over a held chord stayed 97% percussive at its onset and the chord
9.5%, but kicks over a held bass were heard 8 times of 14, from 13: their lows share bins with
the bass, and the drum tracker's thresholds were tuned on the whole spectrum.

## On real tracks

Measured on mbp2021 on corpus copies 01, 07, 09, 14 and 24, the drums over each one's first 4
minutes. Kicks, those within 30 ms of a snare, and snares, off then on:

| Track | Kicks | Near a snare | Snares |
|---|---|---|---|
| 14 Billie Jean | 378, 540 | 149, 198 | 320, 469 |
| 09 Gangsta's Paradise | 255, 658 | 28, 87 | 80, 210 |
| 01 Where 2D Meets 3D | 310, 697 | 98, 301 | 346, 448 |
| 24 One More Time | 323, 350 | 28, 120 | 38, 225 |
| 07 Beethoven Op. 74 | 0, 0 | 0, 0 | 14, 49 |

- **The added hits are mostly false.** Off the beats, Gangsta's Paradise has 442 kicks from 123.
- **Retuning didn't rescue it.** With the kick's least rise at 0.08, Billie Jean has 253 kicks,
  186 near a snare; the same change without the split gives 200 and 130. The kick on the whole
  spectrum and the snare on the percussive part is no better than no split.
- **The chroma is cleaner, and little the director reads improves.** The three strongest classes
  hold 0.77 of it from 0.69 on Billie Jean, and 0.03 to 0.08 more on the rest. The main key,
  which sets the home hue, stays the same on four of five tracks. On the fifth, hard techno, it
  goes from F♯ minor to D major, and nothing says which is right. Chord changes a bar rise on
  three tracks and a few section boundaries move, none of them checkable.
- **Cost.** The map's processor time doubles (Billie Jean 1.36 to 2.64 s). Splitting only the
  bins the chroma reads gives the same keys and sections for about 11% more (1.51 s).
- **The director never read the split's drums.** `TrackerRun` feeds only the corpus tools, and
  the live path can't wait 0.2 s.

The chroma alone would have stayed had it corrected a key or a section known to be wrong.

## Alternatives considered

- **The whole file's spectrogram, then the medians** — rejected: the map's pass hears the
  file a hop at a time.
- **Narrower percussive window (300 Hz)** — rejected: chords leak into the drums.
- **Kept for the chroma alone, in the cheap form** — rejected: a new revision of every map for
  values nobody can say are better.
