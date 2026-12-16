# 0419. Fetch a track once, then map it locally

- **Date:** 2026-12-16
- **Status:** accepted
- **Amends:** [0249](0249-the-songs-map.md) (how a map is made), [0279](0279-the-maps-voice-drum-and-bass-layers.md)
  (where the layers' readers read)

## Context

Phase 99, item 24, part 2. On a miss the map of a track read the file from the share three
times at once: `mapFile` through AudioToolbox (`FileDecoder`, 32,768 frames a read), Music
Understanding by opening the URL itself, and SoundAnalysis (`SNAudioFileAnalyzer(url:)`) after
it, each in the reads its framework chose, all beside playback's own streaming read of the
same file. The owner's link runs below real time at moments ("written 28.3 s of audio in
37.1 s"), so a 60 MB track read three times is minutes of waiting, and the readers' small
reads keep the link waiting on round trips between them.

## Decision

**On a miss, a file on a network volume is fetched once** (`ScratchCopies`, in `Analysis`)
into a scratch file in a folder of the app's own, `Song Map Scratch` in its Caches folder,
beside `Song Maps`, in 4 MB sequential reads, checking for a cancel between them. The map's
decode, Music Understanding and SoundAnalysis then read the scratch file. The scratch file is
deleted when the last of them ends: after the layers are stored, on a cancel, on a failure of
the copy or of any reader. The folder is swept of what a quit left behind, at launch and before
the first copy. At most two scratch files exist at once (the track playing and one more); a
third ask waits. The copy is named `.<UUID>.<extension>`, hidden, with the original's extension
so the frameworks know its type.

**The original is only read**: opened read-only, never written, renamed, moved or deleted. Its
cache key is still its own path, size and modification time; a file whose size changes while it
is copied fails the copy (`ScratchCopyError.changedWhileCopied`), and nothing is stored.

**A local file is read where it is.** `URLResourceKey.volumeIsLocalKey`, as the scanner and the
snapshots ask: a file on a volume the system calls local is not copied. A volume it doesn't
answer for is copied, which costs a local disk only time.

**A failed fetch is a failed map**: the error is thrown to the visualizer, which logs it and
says "no map of the track" as for any map that fails, and the scratch file is gone.

**Timing** (ADR 0418): the panel's line gains "fetch", the seconds the copy took; "reads" is
then the local decode.

**This is a new place the app writes a copy of a music file's bytes.** AGENTS.md's Boundaries
sentence gains the clause.

## Alternatives considered

- **SoundAnalysis on decoded buffers** (`SNAudioStreamAnalyzer`), fed from the map's own
  decode: no scratch file for that reader, but Music Understanding takes only a URL, so the
  scratch file is needed anyway, and the stream analyzer needs its own resampling and window
  timing to match what `SNAudioFileAnalyzer` gives today. Not simpler.
- **Read the share in memory, no file**: a 48-minute 24/96 FLAC is over a gigabyte, and both
  frameworks take a URL.
- **Copy into the page cache by reading the original first** (`F_RDAHEAD`, `cat > /dev/null`):
  the SMB client keeps no cache across opens the readers make on their own.

## Consequences

- The share is read once a track, in large requests, instead of three times in the readers'
  own sizes, and the readers no longer compete with each other on the link.
- The map starts after the whole file is fetched, so its first part waits for the fetch; before,
  the decode ran as the bytes came. The fetch is the same bytes the decode read, so the first
  part is no later on a slow link, and earlier when the layer readers no longer share it.
- Disk: up to two tracks' bytes in the Caches folder while they are mapped, a gigabyte or more
  for long hi-res files. A full disk fails the copy, and the map, loudly.
- The simulated NAS in the benchmarks charges per 1 MB block read for the first time, so it
  shows the copy's cost for the decode alone, not the readers' second and third reads, which
  read the URL outside it.
