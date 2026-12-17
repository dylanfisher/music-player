# 0431. Playback reads the map's copy

- **Date:** 2026-12-17
- **Status:** accepted; the design decided by its builder for the owner to overrule
- **Amends:** [0419](0419-fetch-a-track-once-then-map-it-locally.md) (who reads the scratch
  copy, and the size of each read from the share), [0427](0427-a-map-of-the-part-fetched-so-far.md)
  (its measurements left playback's reads off the link)

## Context

Phase 99, item 24, part 6. With the visualizer open, a track on a share with no map was read
over the link twice: by playback, and by the fetch of the map's scratch copy (ADR 0419). On a
link near the file's own rate, as the owner's 0.2 MB/s, the two split it, so the map came late
and playback ran dry.

How playback reads a file today (`Sources/Core/HALOutput`): `DeviceOutput`'s control thread, not
the IO proc, opens each track with `ExtAudioFileOpenURL` (`Track.open`, `FileDecoder`), decodes
it in order in chunks of 32,768 frames into an 8 s ring buffer (`RenderStream.bufferSeconds`),
and refills it whenever it is half empty, so it reads 4 to 8 s ahead of the playhead, from the
share's own read-ahead. Every decode goes through the `TrackDecoder` protocol, so a decoder of
another source fits in without touching the ring buffer or the IO proc.

Three designs were weighed:

- **Playback reads the scratch copy** (chosen): one fetch feeds both.
- **The map is fed playback's decoded audio:** no second read, but the map can never get ahead
  of the playhead, so no plan for the part of the song not yet played. A fallback at best.
- **The fetch yields to playback:** keeps two reads; playback is protected, the map comes no
  sooner.

## Decision

**Playback reads the copy, and waits for it rather than read the share.** `ScratchCopies` lists
each copy, by the original's path, in a `LocalCopies` the app shares with `DeviceOutput`, from
when its fetch starts until the copy is removed. Each lossless track playback opens decodes
through `CopyFirstDecoder`, which, before each read, looks for a listed copy of its file, opens
it through the reader of ADR 0427, seeks it to the frame it has come to, and reads on from it.
Nothing asks for a copy for playback's sake: it exists only while the visualizer maps the
track, so with the visualizer closed playback reads the share as before.

**A read never blocks on the copy.** When the copy doesn't yet hold the bytes the decode needs,
and by the file's average rate they are at most two of the fetch's reads and 8 s of audio past
its end (`catchUpReads`, `catchUpSeconds`), the read throws `CopyFirstWaiting`; the refill ends
there, what is queued plays, and the next pass of the control thread, 10 ms on, tries again
once the copy has more bytes. Reading the share there instead puts the decode ahead of the
fetch, which then reads the same bytes behind it: on a link not much faster than the file the
two leapfrog for the whole track, and neither gets ahead (measured below: a first version that
read the share whenever the copy lagged ran dry for 164 s at 0.2 MB/s). The window covers the
track's start: playback reads its first megabyte or two from the share before the map is asked
for and the copy is listed, and then waits for the copy to pass it.

- **A seek past the window** reads the share at once, and the copy again once a seek comes
  back into it. After such a seek both read the link for the rest of the track, as before.
- **A nearly empty queue** (under `floorSeconds`, 1 s) reads the share rather than wait,
  unless the fetch has come in slower than twice the file's rate since it was listed
  (`slowRates`): on a fast link the share's bytes cost little and the copy soon passes them;
  on a slow one reading the share beside the fetch keeps the fetch behind for good. A fetch
  with no bytes yet isn't judged slow, so a track's first second, read before its copy is
  listed, plays from the share.
- **A fetch that fails or is stopped** (a skip, the visualizer closed, the share gone): the
  decoder logs an error with the frame it stopped at and plays on from the share at that frame.
- **The copy removed when the map ends:** playback reads on through the descriptor it has open;
  its bytes leave the disk when the track closes.
- **A track the output converts** (ADR 0071) doesn't wait: a converter loses what it made in a
  read that throws. It reads the copy when the copy holds the bytes, the share when it doesn't.
- **The next track decoded ahead of a switch** never waits either: a wait there abandoned the
  decode ahead as failed, and the switch decoded again. It reads the copy where it holds the
  bytes and the share where it doesn't; once the track is in the queue, it waits again.
- **A copy that can't be opened:** one that holds a fetch's read (1 MB, `openBytes`) or more and
  still can't be opened isn't waited for, since more bytes may not help: an MP4 with its index
  at the end opens only once the copy is whole, and plays from the share until then. One that
  can't be opened or read once whole is given up for the track.
- **A copy that isn't the file playback opened**, as when the file was replaced on the share
  between the two opens: its length in frames and its format are compared with the file's when
  it is taken, and one that differs is given up for the track.
- **A bound on the silence:** a track that has waited 2 s for its copy with nothing decoded
  since it opened or last seeked (`startLimitSeconds`) reads the share for the rest of the
  track, whatever kept the copy from serving, and logs that once. Waits after the track has
  played something aren't bounded: they are the copy catching up, and reading the share then
  is the leapfrog above.
- **A fetch that stalls** (ADR 0427's `stallSeconds`) reads as failed, so playback goes on from
  the share. A fetch stopped after it came whole, as when its map fails or is cancelled late,
  doesn't: a whole copy stays readable until it is removed.

**Only lossless files read the copy** (FLAC, ALAC, PCM): a frame decodes the same from either
source, so a switch between them is bit-exact. A lossy file is a quarter of the bytes and keeps
its one decoder.

**The fetch reads the share 1 MB at a time**, not 4 MB. Playback now waits on the fetch: at
0.2 MB/s a 4 MB read is 20 s, longer than the ring buffer holds, and 1 MB is 5 s. It is the
block `FileLatency` charges as the SMB client's request; ADR 0427 had already measured partial
maps planning sooner with it. With the shared link the whole map comes no later for it.

Nothing here runs on the IO proc, and nothing waits on the control thread that didn't before:
the list's lock is held for a dictionary lookup.

## Measured

The 6-minute fixture of ADR 0427 (a 55 MB 16/44.1 FLAC of noise; music is about 40 MB), no
layer readers, release build. The simulated link is now one link for every reader
(`FileLatency.link`, `SimulatedLink`): requests in the order asked, each 1 MB taking 1/speed
seconds, so playback's reads and the fetch's wait for each other. Playback runs through
`DeviceOutput` on a null device; the map is asked as playback starts, as the visualizer asks.
0.5 and 0.2 MB/s ran at twice real time, link and playback alike, so their analysis seconds
count double. "Planned from" is where a playhead started at the ask first falls inside a map's
cover (ADR 0427); "covered" is the share of the track's 360 s it does; underruns are the
silence playback played.

| Link | First partial | Planned from | Covered | Whole map | Playback silent |
|---|---|---|---|---|---|
| 4 MB/s | 2.6 → 1.6 s | 3.0 → 2.0 s | 99% → 99% | 14.5 → 13.9 s | 0 → 0 s |
| 1 MB/s | 10.1 → 6.1 s | 10.5 → 6.5 s | 97% → 98% | 64.2 → 54.3 s | 0 → 0 s |
| 0.5 MB/s | 20.1 → 12.1 s | 30.5 → 12.5 s | 92% → 96% | 134 → 109 s | 40.8 → 0 s |
| 0.2 MB/s | 50.1 → 30.2 s | 335 → 65.5 s | 7% → 77% | 335 → 270 s | 239 → 3.3 s |

Before, at 0.2 MB/s, playback and the fetch's 4 MB reads took turns on the link, and playback
was silent for four minutes in 14 underruns, and the map was whole only at 335 s. After,
playback reads one megabyte of the share, its first, then the copy; it is silent for 3.3 s in
all, in short underruns while the copy catches up with it.

Each half alone, at 0.2 MB/s: 1 MB reads with playback still reading the share leapfrog, as
above (silent 163 s, whole map at 530 s, never planned); playback reading the copy with 4 MB
reads waits 20 s at a time (silent 20 s, planned from 126 s, covered 56%). A first version that
read the share whenever the copy lagged, rather than wait, was silent 164 s.

Rerun after the copy-can't-serve and silence-bound fixes: 0.5 MB/s silent 0 s, first partial
12.1 s, planned from 12.5 s, covered 96%, whole 108.4 s; 0.2 MB/s silent 3.3 s in 115 short
underruns, first partial 30.1 s, planned from 60.5 s, covered 80%, whole 270.4 s. Playback read
one block of the share in each. The bound never fired: these waits came after the track had
played its first megabyte from the share.

## Consequences

- With the visualizer open, a cold track crosses the link once: on a link not much faster than
  the file, playback no longer runs dry because of the map, and the map gets the whole link.
- On a link of a few MB/s the map comes sooner by what playback's own reads took of the link,
  and the first partial map sooner by the smaller first read.
- A fetch that stops mid-track, as when the visualizer closes, is an error in the log, with
  the frame playback went on from on the share.
- A copy that can't serve costs at most 2 s of silence at a track's start or after a seek,
  then the share, with one error in the log.
- When the copy falls behind, playback goes silent until it catches up instead of reading
  the share: an underrun the log reports as for a slow share. On a link slower than the file
  it would run dry either way.
- Four times as many requests to the share per track. On a link with a long round trip that costs a
  round trip per megabyte; not measured on the owner's link.
- The next track reads its copy only while one is listed: a track mapped ahead (ADR 0420) has
  usually finished and removed its copy before it plays, so it reads the share once, as before.
  Keeping those copies for playback would hold more disk; not done.
