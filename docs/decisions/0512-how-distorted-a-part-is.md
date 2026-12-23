# 0512. How distorted a part is, in the map

- **Date:** 2026-12-22
- **Status:** accepted

## Context

Plan entry 18 asks for distortion and saturation by section, from spectral flatness and how
squashed the peaks are. Each alone misleads: hiss is flat, a mastered track is squashed, and
neither is distorted. The map's pass is near its time goal.

## Decision

**A course of the distortion** (`DistortionReader`, `DeepMap.distortion`), each second's mean of a
product of three, each 0 to 1:

- the flatness of 100 Hz to 3.5 kHz, each bin weighted by its frequency, from -20 to -8 dB, so
  music's fall with pitch doesn't count and harmonics filling the gaps between notes do;
- the crest of the 1024-sample window, whole at 4.5 dB and nothing at 10;
- the mids' share of the power over 100 Hz, from 0.25 to 0.55, which leaves hiss out.

It reads the window and the spectrum the pass has already, every second hop. That is about 8 ms
for 10 minutes of sound on the M5 Max, the reader timed alone. `SongMapStore.analysisRevision` is
12, so maps are made again.

**Grit answer** (`GritAnswer`, default 1) reads the section's mean against the track's own range,
eased over a bar. The most distorted part takes up to 1.4 times the swarm's noise, a force, and an
edge up to 0.6 of the way to the hard wall; the cleanest 0.75 times the noise and an edge a quarter
of the way to soft. No light. A track that is one way throughout has a narrow range, so nothing
moves.

**One lead on the noise** (rule 12): where the course has a range, Arc answer's roughness gives
its noise way to the grit, and keeps its other leans. The grit gives way to a synth swell, which
moves the noise and the edge with the sound. Edge hold's hard edge comes after both.

At 0, or with no map or no course, nothing changes.

## Alternatives considered

- **Under Arc answer or Space answer** rejected: Arc is the track's pacing and harmony, Space
  its reverb. Turning either off would take this with it.
- **Flatness times crest, no share of the mids** rejected: hiss with limited peaks reads full.
- **An absolute scale** rejected: a noisy record would be rough from end to end, and the owner
  wants parts told apart.
- **Harmonics counted against the tracked notes** rejected: chords and drums hide which
  harmonics belong to a note, and the notes are read only where one is sure.

## Consequences

- A bright sawtooth line reads partly distorted (0.65 to 0.75 for one note), since it is as
  full as a clipped tone.
- A clean mix clipped as a whole reads low (about 0.3); a distorted guitar or bass in a mix high.
- The constants come from generated sound. No real track has been read, and the sizes of the
  answer are guesses the owner hasn't judged.
