# 0324. The voice gate from the map's sound names

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The voice detector's false alarms are centred instruments with vibrato, tremolo and arpeggios
(ADR 0320's stand-ins, all read as a voice). 99w3 planned a gate by `SoundAnalysis`'s singing
and rapping labels; item 14 now stores what `SoundAnalysis` names over a track in its map
(`SongMap.sounds`, ADR 0310), a score a label a second, read on every macOS the app runs on.

## Decision

**Where the map names its sounds, a second with no voice label is no voice.** While the
director plans from the map, `VoiceFigure` takes the map's highest score of
`SoundLabels.voice` (singing, rapping, speech, choir singing, humming) at the second heard; under
`SoundLabels.heardScore`, the score ADR 0274 set for a voice heard, the detector's confidence is
read as 0, whatever it says. Over it, the detector decides, and still times the figure's coming
and going and gives its pitch, which a label a second can't. With no names (no stored map, a
map read before item 14, a track shorter than a window) the detector is alone.

The gate is hard, not a weight: a soft one would let a sure detector bring a figure on over a
score of 0.2, which is the false alarm the gate is for.

## Consequences

- Test: `VoiceFigureTests.theMapsNamesGateTheDetector` (through the director: a map naming only
  music keeps the figure off under a sure detector; one naming singing, or none, lets it on).
- Not built: Music Understanding's vocals as the gate on macOS 27 (99v0c2); it waits on those
  results being stored in the map. `vocal.md` (ADR 0323) measures the detector alone; a run with
  the gate beside it, once the owner's spans exist, says what the gate takes away.
- Voice figure stays at 0 by default (ADR 0321) until that run.
