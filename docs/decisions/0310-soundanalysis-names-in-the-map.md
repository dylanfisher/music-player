# 0310. SoundAnalysis's names in the map

- **Date:** 2026-12-13
- **Status:** accepted; the labels' worth on full mixes not yet measured on the corpus
- **Amends:** ADR 0274 (99v0c3), ADR 0279 (the sound layers' readers), ADR 0249 (the stored map)

## Context

Phase 99, build-order item 14, slice E, 99v0c3. `SoundAnalysis`'s built-in classifier names
what plays (a piano, a synthesizer, a crowd, rain) a few seconds at a time, on every macOS the
app runs on; Music Understanding, macOS 27 on, times the parts but names only voice, drums,
bass and "other". ADR 0279 read SoundAnalysis for the voice alone, and only where Music
Understanding wasn't there. 99v0d's reading by kind needs the names: only they tell an
orchestra, a solo piano or a club track apart.

## Decision

**One label list.** `SoundLabels.listed`, the 46 labels the corpus tool already measured (the
voice labels first, the instruments, a room and a crowd, field sounds, disc scratching,
silence and `music`), moves from the tool into `Core/Analysis`; the tool's `SoundScores.listed`
is it. The per-second scores are one function, `SoundLabels.codes`, which the tool's table and
the map both use: each second takes the window centered nearest it, a byte a label.

**Stored as `SongMap.sounds`** (`SoundNames`): the labels by name and a byte a label a second,
second by second, about 46 bytes a second, 28 kB for ten minutes, over half again a map with
its deep map; the store's 200 MB holds about 2,500 such maps. A stored list other than
`SoundLabels.listed` fails to decode (one shape; a map of another list is made again). A track
shorter than a window has none; a window missing a label fails the reading, which marks the
map's layers failed, as any reader's failure does.

**Read on every Mac.** `LayerReaders.sounds` (was `voice`) asks for every listed label, and
`read` now asks every reader the Mac has, Music Understanding first, then SoundAnalysis: the
layers stay Music Understanding's where it is there, the voice layer SoundAnalysis's below
macOS 27, and the names come from SoundAnalysis everywhere. On macOS 27 its voice labels are
kept in the names, the second opinion beside Music Understanding's vocals. No `#available`: the
classifier and its labels are the same on macOS 12 (the research's probe on the 2015 Mac).

**The revision** stays 4, shared with ADR 0301's bump: nothing at revision 4 has landed, so one
re-analysis covers both.

**Not done here:** the voice gate for the 99w3 detector below macOS 27 waits on 99w2 and 99w3,
which aren't built (build-order item 16); the voice layer below 27 is already SoundAnalysis's.
Nothing in the director reads the names yet: 99v0d's reading by kind (slice F) is the first.

## Alternatives considered

- **Label-major bytes,** one label's curve together, as the research note suggested. The tool's
  table is second-major and both read through one function; a reader of one label skips 46
  bytes a step either way.
- **Booleans over a threshold.** Raw scores let a reader change its threshold without mapping
  every track again; the thresholds are per window length and unmeasured.
- **SoundAnalysis only below macOS 27.** The names are what Music Understanding lacks, and the
  cost is small: 0.45 s for four minutes on this Mac, 3.1 s on the 2015 Mac.

## Consequences

- `SoundLayersTests.theNamesAreKeptASecondEach` holds the bytes, the coding and the failures;
  `SongMapperTests.theLayersAreReadBesideTheMapAndStoredAgain` the names stored with the layers;
  `theReaderIsTheFirstTheSystemHas` now has SoundAnalysis asked beside Music Understanding;
  `soundAnalysisReadsAGeneratedTrack` that this Mac's classifier knows every listed label.
- On macOS 27 a map's layers take SoundAnalysis's time as well as Music Understanding's.
- The corpus measure of the labels (`./scripts/visualizer-corpus understanding`) reads the same
  list, so what it reports is what the map keeps.
