# 0427. A map of the part fetched so far

- **Date:** 2026-12-16
- **Status:** accepted; the design decided by the orchestrator on 2026-12-16 for the owner to
  overrule
- **Amends:** [0419](0419-fetch-a-track-once-then-map-it-locally.md) (the map waited for the
  whole fetch), [0249](0249-the-songs-map.md) (the director plans from a map of the whole
  track), [0274](0274-understanding-a-track.md) (a map arrives in two parts)

## Context

Phase 99, item 24, part 5: the cold case, a track started with no map and none made ahead.
Since ADR 0419 the map waited for the whole file to be fetched into its scratch copy, and the
director played live until then: on the 6-minute fixture, a 55 MB 16/44.1 FLAC, the first map
came at 56 s on a 1 MB/s link and about 4.6 minutes on 0.2 MB/s. The work after the fetch is
about 1.5 s whatever the link, so running the analysis beside the fetch alone saves at most
that. The "first part" of ADR 0274 is not an early part of the track: it is the whole track's
map without its deep map, handed on 0.1 s before the deep map. Something useful sooner needs a
map of part of the track.

## Decision

**The decode reads the copy as it is fetched.** The fetch runs on a thread of its own beside
the map (`ScratchCopies.reading`), and the decoder reads the scratch copy through AudioToolbox's
callbacks (`FileDecoder(url:sizeBytes:available:)`), each read waiting until the bytes it asks
for have been written (`ScratchFetch.available(through:)`) and failing once the fetch has
failed or was stopped. No format needs a case of its own: AudioToolbox opens FLAC, WAV, AIFF,
ALAC and AAC with the index first after reading their first 8 to 70 kB. **An MP4 whose index
(the `moov` atom) comes after its audio reads the whole file to open**, as does, it is likely,
an MP3 with no Xing header, whose length is found by scanning it: such a file waits for its
whole fetch, as before, and gets no partial map. Every .m4a among the fixtures, and what
`afconvert` writes, has its index first.

**Partial maps.** While the copy isn't whole, the decode hands on a map of the audio decoded so
far (`SongMap.partial`), a normal map whose `durationSeconds` is where the decode had come to:
the first at 30 s of audio (16 s since ADR 0529), then each 10 s more, never sooner than 5 s after the last nor than
20 times what the last took to make (`PartialMaps`). 30 s is enough for a beat grid and a
section or two; 5 s keeps the director from planning again more than every few seconds; the
cost bound keeps the partial maps under a twentieth of the decode's thread on an hour-long
track, whose map takes longer to make each time. A partial map has no deep map, so it is never
stored; the map of the whole track replaces it and is the only one stored. A local file, read
where it is, has none: its whole map takes a second or two.

**The director plans from a partial map only where it vouches for the music**: to 10 s before
its end (`SongPlan.covers(_:)`, `partialMarginSeconds`), since sections and beats found near
where the decode stopped are read from audio cut short. Past that it is the live director, as
with no map ("live, past the map so far" in the log). A longer map plans again from where the
track has played, the way the deep map does after a first part (ADR 0312's kept, nudged or
dropped events, an event already fired never fired again); after a stretch played live, that
plan joins the music as a plan arriving mid-song does (ADR 0299, ADR 0300), so the beat clock
hands over and doesn't jump (`SongPlan.rejoin()`). What needs the whole track changes as the
maps grow and is read again with each: the drops' ranks, the intensity's range, whether the
track leads with drops. Two values are held: a partial map has no ending (`Score.ending` is a
cut), so the director never winds down toward where the decode stopped, and no track length
for the looks. The follower hands on each partial map longer than the last, then the first
part and the whole (`SongFollower.took`); the tuning panel's analysis line says "map to 90 s so
far, the file being fetched".

**The layer readers** (Music Understanding, SoundAnalysis) still read the copy once it is
whole. The map is stored only after the fetch has checked the copy's size against the file's,
so a file that changed while it was fetched is still not stored (ADR 0419).

**Timing** (ADR 0418): the log and panel line gain "first partial at", seconds from the ask;
"reads" now includes the waits for bytes still coming in.

**The fetch has a thread of its own, and a reader's wait is bounded** (2026-12-17). The first
build queued the fetch on `DispatchQueue.global(qos: .utility)`. On `mbp2021` (10 cores)
`AnalysisTests` hung for hours at 0% CPU: a sample showed every reader parked in
`available(through:)`, eight of them on the tasks' pool at utility priority, and no thread in
the fetch at all. The fetches were queued behind the readers that waited for them, and the
system brought up no thread to run them. The fetch now runs on a `Thread` of its own, started
before `body` runs, so no number of waiting readers can keep it from running. A reader that
sees no bytes come for 120 s (`ScratchFetch.stallSeconds`) gives up: the fetch is stopped and
the map fails with an error naming the file, the bytes awaited and the bytes copied, rather
than waiting for ever on a share that hangs or a fetch that never started. The wait for the
fetch to end before the copy is removed is not bounded: a read the share never answers holds
it, as it held the copy before this ADR.

## Measured

The 6-minute fixture, a 55 MB 16/44.1 FLAC of noise (a FLAC of music is about 40 MB), on the
simulated link of ADR 0419 (4 MB reads, each 1 MB charged 1/speed seconds, a 50 ms open), no
layer readers, release build on this Mac. "Planned from" is when a 1x playhead started at the
ask first falls inside a map's cover; "covered" is the share of the track's 360 s it does.

| Link | First usable map, before | First partial, after | Planned from | Covered | Whole map, before | Whole map, after |
|---|---|---|---|---|---|---|
| 4 MB/s | 16.1 s | 2.2 s | 2.3 s | 99% | 16.2 s | 14.9 s |
| 1 MB/s | 55.8 s | 8.3 s | 8.3 s | 98% | 55.9 s | 54.6 s |
| 0.2 MB/s | about 268 s | 40.3 s | 120.7 s | 61% | about 268 s | 266.6 s |

The 0.2 MB/s "before" is the fetch measured after plus the 1.4 s the old map took past it; the
others were measured. At 0.2 MB/s the fixture's audio arrives at 1.3 times real time, in 4 MB
steps of 26 s of audio every 20 s, so the partial maps stay behind a playhead started with the
ask for the first two minutes and ahead of it from 121 s. With 1 MB reads (measured, not
built) the same link plans from 41 s and covers 84%: the simulation charges a 1 MB read no
more per byte than a 4 MB one, which the share may not; ADR 0419 chose 4 MB for the share.

## Consequences

- On a cold start the director plans from the music fetched so far within seconds on a link
  of a few MB/s, instead of playing live until the whole file has come; at 0.2 MB/s it plans
  from about two minutes in, against four and a half.
- The whole map comes about 1.5 s sooner: the decode no longer starts after the fetch.
- A partial map's events can change as the map grows: a drop ranked first at 2 minutes can be
  second at 4. ADR 0312's outcomes log each change; an event is never fired twice.
- The tuning panel's song strip draws a partial map across its whole width, as if the track
  ended where the map does.
- The simulated link charges each 4 MB read as it is made and doesn't share the link with
  playback's own streaming of the same file, which the real share does; the measured coverage
  of the playhead is an upper bound there.
