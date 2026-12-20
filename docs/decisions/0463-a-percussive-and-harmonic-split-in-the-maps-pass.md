# 0463. A percussive and harmonic split in the map's pass

- **Date:** 2026-12-20
- **Status:** accepted, built off by default (`SpectrumSplit.inTheMap`) until measured on the
  corpus

## Context

Plan entry 10 (the owner, 2026-12-19): split each spectrum into its percussive and harmonic
parts, so the drum trackers hear less of the held notes and the voice, melody, chroma and
struck notes hear less of the drums. Billie Jean's false kicks within 30 ms of a snare
(entry 16) are the fault it is meant to help. Nothing in `Analysis` did it; `DrumTracker`
already takes each kick bin's 0.4 s median off its power, which is the harmonic half alone.

## Decision

`SpectrumSplit` does FitzGerald's median filtering a frame at a time: each bin's median over
0.4 s of frames is the harmonic estimate, each frame's median over 700 Hz of bins the
percussive one, and Wiener masks (each estimate squared over the sum of both squared) share
each bin's magnitude between the parts. Bins past either end reflect, so the lowest bins'
median isn't pulled to 0. Each bin keeps its window sorted and swaps one value a frame, so a
frame costs bins times window, with buffers made once. On a generated 4-minute track, in a
release build, the song's map took 0.51 s off and 1.18 s on, the trackers' run 0.81 s off and
2.44 s on (`measureTheMapsPassWithTheSplit`, with `ANALYSIS_PERF` set).

- **0.4 s**, as `DrumTracker.medianSeconds`: longer than a drum's ring, so a hit stands in
  under half the frames around it, and shorter than a held note. The parts lag by half of it,
  0.2 s: 34 hops of the live 1024-point analysis at 44.1 kHz, 4 of the chroma's 2048-sample
  steps. The map's times subtract it.
- **700 Hz**, 17 bins of the live FFT and 65 of the chroma's: wider than a held chord's
  partials with their Hann leakage. At 300 Hz a sawtooth A major chord kept 28% of its power
  in the percussive part, at 700 Hz 9%.

One switch, `SpectrumSplit.inTheMap`, the default of `TrackerRun`'s and `SongMapBuilder`'s
`splits`. On, the kick, snare and hats (`DrumTracker`, and `AccentTracker`, whose hat the
drums read) read the percussive part, and the map's chroma (`ChromaReader`) the harmonic part.
The stored map keeps its shape; only the chroma's values change. Off, every reading is what it
was: the off path runs no split.

## Why it is off

On generated drums it does what it should and still makes the drums worse. A kick over a held
chord stays 97% percussive in its lows at its onset, and the chord 9.5% percussive. But the
drum tracker's thresholds and its low-led shape check were tuned on the whole spectrum: with
the split, kicks on 1 and 3 over a held A1 bass with the chord were heard 8 times of 14, from
13, since the kick's lows share bins with the bass and go partly to the harmonic part, and
the shape check no longer sees the bass's harmonics rise. Snares with an 80 Hz bleed at 0.6
were heard as kicks 8 times of 14, from 11; at a bleed of 0.25, 4 times, from none. The
chroma gained a little: the chord's share of the classes under snares, 0.76 from 0.74.

## Alternatives considered

- **The whole file's spectrogram, then the medians** — rejected: the map's pass hears the
  file a hop at a time, and the frame-at-a-time split is the one the live path could take.
- **Narrower percussive window (300 Hz)** — rejected above: chords leak into the drums.
- **Melody, sweep and struck notes on the harmonic part** — not built yet: they read
  `StruckNotes`' 4096-point FFT every 512 samples, which needs a split of its own, at 2048
  bins times 82 a hop.

## Consequences

Turning it on waits for the corpus: false kicks, snares and hats, before and after, and the
kick's trust and shape check retuned to the percussive part. The live path can take it only if
0.2 s of delay fits the picture.
