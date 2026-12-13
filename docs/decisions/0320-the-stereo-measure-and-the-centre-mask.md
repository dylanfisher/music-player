# 0320. The stereo measure off the live path, and the centre mask

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Item 16 of phase 99: 99w2 to 99w4, after 99w1 (ADR 0262) built the stereo tap, pan per band
group, width, onset bias and the voice detector. The live path reads them; the corpus's
offline path fed each file to the analysis as one mixed channel, so its timelines and stills
had no stereo, and the voice's centre cue read every file as centre.

99w2 asks for generated stand-ins that should fail, and 99w3 for a centre mask per bin
(Avendano) before the voice's cues. All figures below are from `VocalDetectorTests`' fixtures
at 48 kHz, 2.5 s each after a 0.8 s warm-up, mean confidence and the share of frames at 0.5
or over.

## Decision

**The offline path reads two channels.** `TrackFeatures` feeds a file's first two channels to
`LiveAnalyzer.addStereo`, through the tap's stereo decimator from 88.2 kHz up, as the live tap
does; a mono file stays on `add`. The corpus's cached features are made again (its sources'
hash changes), and every corpus timeline changes a little: the mid spectrum is built from the
two channels' FFTs, which differs from the mixed channel's in the last bits, and the voice's
centre cue now reads each file's side.

**The stand-ins, measured on the detector as 99w1 left it.** Each is a known gap, not a test,
since each reads wrong:

| Stand-in | Mean | At 0.5 or over | Reading |
|---|---|---|---|
| Centred sawtooth, 330 Hz, 6 Hz vibrato | 0.65 | 100% | false alarm |
| Tremolo tone, 330 Hz, 6 Hz, depth 0.6 | 0.55 | 100% | false alarm |
| Centred arpeggio, 8 notes a second | 0.50 | 51% | false alarm |
| Voice panned hard left | 0 | 0% | missed |
| Voice at 110 Hz | 0.35 | 0% | weak; pitch read 127 Hz |

A centre mask can't touch the first three, which are centred, nor the fourth, which it drops.
They are what the gate by `SoundAnalysis`'s labels (99v0c3) or Music Understanding's vocals is
for, and what 99w2's measure over the owner's marked passages will count.

**The centre mask is Avendano's, soft.** `CentreMask` weighs each bin's mid and side power by
Avendano's index, twice the geometric mean of the channels' powers over their sum, through a
smoothstep from 0.5 to 0.9, before the voice detector reads them. A mono input skips it, so
its readings are unchanged. Measured before choosing, with a mid and side index that also reads
phase ((mid − side) / (mid + side) a bin) and a hard gate at 0.7 beside it:

| Signal | No mask | Avendano, soft | Phase, soft | Phase, gate |
|---|---|---|---|---|
| Voice and a sawtooth panned hard left at 1× | 0.41 | 0.99 | 0.95 | 0.92 |
| … at 2× | 0.006 | 0.86 | 0.74 | 0.65 |
| The sawtooth alone at 2× | 0 | 0 | 0 | 0 |
| Voice over the wide pad at 0.7× | 0.28 | 0.27 | 0.66 | 0.65 |
| … at 1× | 0.06 | 0.10 | 0.54 | 0.48 |
| The wide pad alone | 0.0001 | 0.0004 | 0.27 | 0.25 |

The phase index finds a voice under a wide bed, which Avendano's can't, since the bed's two
sides are of one level. But it lifts the bed alone from nothing to a quarter: where unrelated
tones happen to line up in phase their bins pass, flickering, and the flicker reads as the
syllables' modulation. The detector's risk is false alarms (Lee, Choi and Nam's 15%), so the
mask that adds none is kept, and the wide bed is left to the detector's own centre cue, which
holds a voice over the pad up to about 0.35×. Soft over a gate: the gate is worse on every row
it changes, its bins switching in and out.

Cost: on this Mac in a debug build, the analysis takes 0.50 ms a hop mono and 0.56 ms stereo
with the mask, of which the mask is 0.04 ms, against a hop's 5.3 ms at 48 kHz. It runs on the
analysis thread, never the IO proc, and allocates nothing after its buffers are made.

## Consequences

- Tests: `FeatureCacheTests.aFileReadsItsStereoImage` (same samples in both channels read no
  width, one channel alone its side, an anti-phase pair wide; at 44.1 and 96 kHz);
  `theCentreMaskKeepsTheCentreBinByBin`; `aVoiceBesideAHardPannedInstrumentReadsAsAVoice`.
- Not built: 99w2's tool over the owner's marked passages, the gate (it waits on that figure
  and on the labels stored in the map), the slow, gap-holding confidence, pitch from the
  salience on the centred signal, and 99w4's voice figure.
