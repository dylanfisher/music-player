# 0301. Music Understanding's beats stored where they are on the beat

- **Date:** 2026-12-13
- **Status:** accepted for the stored spans; the director's use of them not built
- **Amends:** ADR 0279 (its amendment "Music Understanding's beats as a candidate grid, measured
  and not stored"), ADR 0249 (the stored map)

## Context

Phase 99, build-order item 14, 99v0c2. ADR 0279's amendment measured Music Understanding's beats
as a candidate grid and did not store them: steadiness and tempo agreement passed 16 of the 17
corpus tracks with a deep grid, but on three of them (17, 01, 26) the spans sat half a beat off
for long stretches, and nothing in the stored map could see phase, since its 10 Hz frames can't
place a beat. It answered the research note's question 3: keep a compact list of low-peak times
in the map, judge a candidate's phase against them the way `BeatGrid.find` fits a grid, and
store the candidate only once that check runs, in the same revision.

## Decision

**The map keeps its low peaks.** `SongMap.lowPeaks` holds the low band's peaks that can be beats,
`BeatGrid.peaks` over the deep map's low flux, the same peaks `BeatGrid.find` fits the felt grid
to, made once more at the end of the map (a pass over the hop flux, no new decode). Stored as
16-bit steps of 10 ms from the last, a step too long carried by `UInt16.max`s: 2 bytes a peak,
2 to 3 peaks a second, about 3 kB for 10 minutes. Every map has them, the first part too.

**Spans, then the phase check.** `BeatSpans` (Core/Analysis) moves the corpus tool's span cut and
tempo agreement out of `BeatCandidate`, which now reads them from there, unchanged. The gate is
the measured one: no spans at a calm of 0.4 or more, and none under a confidence (steadiness
times tempo agreement) of 0.5. Each remaining span is then checked against the low peaks inside
it: at least 16 of them, at least 30% within `BeatGrid.matchShare` of a beat of the span's beats,
and more than 1.25 times as many there as halfway between. A span half a beat off has its kicks
halfway, and fails. Only spans that pass are stored, as `SongMap.beatSpans`, with the track's
confidence.

**Read with the layers.** `LayerReaders` asks Music Understanding for `.rhythm` beside
`.instrumentActivity` in the one session, and `SongMapper.withLayers` makes the spans from the
same JSON when it adds the layers. Below macOS 27 no reader gives a rhythm and a map has none.

**The revision.** `SongMapStore.analysisRevision` goes from 3 to 4: every stored map is
discarded and made again on its next play, the layers read again with it (pre-release, one
shape, no migration). The corpus's feature cache keys on the source hash, so its maps are made
again on the next corpus run too.

**Not done here:** the director taking a span as its grid where the map has none, with its own
clock between spans. It needs `SongPlan.beat(at:)` to pick a span and the handover of ADR 0299
into and out of each span. The thresholds of the phase check are set from first principles, not
measured: the corpus run that measures them is the orchestrator's (the report names it).

## Alternatives considered

- **Peaks with their strengths.** Twice the bytes; a count of peaks on and off the beat is the
  check the amendment asked for, and a rolling bass between kicks falls on neither place.
- **A per-hop flux kept in the map.** About 40 times the size, for a check the peaks already
  allow.
- **The peaks in the deep map.** The deep map's builder is being changed on another branch; the
  map's own fields keep this slice off it, and the first part can carry them.

## Consequences

- `SoundLayersTests.musicUnderstandingsBeatsAreKeptOnTheBeatOnly` and
  `SongMapTests.theMapKeepsTheKicksAsLowPeaks` hold the check and the stored peaks.
- The cost of `.rhythm` in the session is not measured; ADR 0279's 1.5 s a minute was all six
  analyses.
- A map is about 3 kB larger for 10 minutes.
