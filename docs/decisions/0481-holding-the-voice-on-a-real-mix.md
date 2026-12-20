# 0481. Holding the voice on a real mix

- **Date:** 2026-12-20
- **Status:** accepted

## Context

The voice detector (ADR 0262, 0320) almost never holds a voice on a real mix, so the voice
figure (ADR 0321) rarely shows. Plan entry 11 asks for the cheap way first: feed the detector the
harmonic part of the spectrum (ADR 0463's split) beside `CentreMask`, so the drums stop breaking
a held voice, and let the map's voice layer (ADR 0279) lower the threshold inside the stretches
it calls present. The detector itself has no threshold; the figure's holds do (on over 0.6 for
0.5 s, off under 0.35 for 1 s), and the director has the map, so the lowering is the figure's.

## Decision

One switch, `VoiceHold.onTheMix`, off, named as `SpectrumSplit.inTheMap` is. On:
- `LiveAnalyzer` splits each hop's mid spectrum with a `SpectrumSplit` of the newest frame, its
  time median over that frame and the 0.1 s before it, and weighs the centre mask's mid and
  side by each bin's harmonic share, squared, before the detector reads them. Live and in the
  corpus's features alike; the map's pass and `TrackerRun` read no voice and never split for it.
- `VoiceFigure` comes on over 0.3 and goes off under 0.12 inside a stretch the map's voice
  layer calls present; outside, 0.6 and 0.35 as before.

Off, every value is as before: the split isn't made and the thresholds aren't read.

On a generated mix (a sung line in the centre over a centred four-on-the-floor kick, snare and
16th hats, the layer present where it is sung), the share of the layer's seconds the figure
holds: drums at three times their level 0% off, 91% on (79% with the split alone, 87% with the
thresholds alone); at twice 71% to 91%; at their level 91% to 91%. Drums alone outside the layer
are never held. In a debug build the split adds about 28 ms to each second of stereo audio
(1.4 s to 1.95 s for 20 s).

## Alternatives considered

- **The map's split, centred, 0.4 s** — rejected: it lags 0.2 s, and the centre mask's inputs
  would need delaying with it. Split at the newest frame instead, a 0.4 s median heard each
  sung note's first 0.2 s as percussive and held the line less than no split (28% from 71%).
- **Lowering a threshold in the detector** — it has none; its confidence goes to the figure,
  which steps where the map is.
- **A `Tune` lever** — the corpus measurement decides whether it goes on, as for the split's
  `inTheMap`; a lever the director moves would mean nothing here.

## Consequences

`./scripts/visualizer-corpus held [id...]` measures the held share before and after on the
corpus, in `voice-hold.md`; that share decides 99v0c2's stems (plan entry 23). Turning the
switch on changes every corpus feature cache's voice (the source hash moves with it). The
sound names' gate (ADR 0324) still applies inside the layer.
