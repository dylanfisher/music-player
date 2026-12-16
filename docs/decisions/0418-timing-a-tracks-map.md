# 0418. Timing a track's map

- **Date:** 2026-12-16
- **Status:** accepted
- **Amends:** [0249](0249-the-songs-map.md) (how a map is made and kept)

## Context

Phase 99, item 24. The owner, on 2026-12-16: "i want to prioritize figuring out why track
analysis takes so long. on my current connection it can take 5 minutes or more to do it. lets
make sure we try to get full track analysis as fast as possible, since that determines the
quality of the visualizer." The library is FLAC on an SMB share, sometimes over a slow link.
Nothing recorded how long a map took or where the time went: the map's CPU work is seconds
(ADR 0249's costs), so minutes are the share, but nothing showed which read.

## Decision

**Each map is timed** (`SongMapTimings`, in `Analysis`) on a steady clock the mapper is given,
so a test steps it: the file's size; whether the map came from the store; the seconds inside
the decoder's reads (the bytes coming in from the share and AudioToolbox decoding them) and
inside the analysis of what they gave, summed over the hops of `mapFile`; the seconds from the
ask to the first part, to the whole map with its deep map (stored then), and to the end with
its sound layers; and the seconds inside Music Understanding's read and SoundAnalysis's.
`mapFile` takes the clock and hands its two sums on; `LayerReaders.read` times each reader.

**Where it shows.** At the end of each ask, `SongMapper` logs one info line, "mapped <path>:
41.2 MB, reads 38.2 s, analysis 1.9 s, first part at 40.5 s, …", or "was stopped" or "failed"
after so many seconds with the times so far. The path stays private in the unified log, as
every path does (ADR 0118); the times are public. The ask is a "song mapping" signpost interval
(ADR 0080). The mapper keeps the times of the last eight files asked for, and the tuning
panel shows those of the track playing as a line under the analysis status, as far as they
have come, and in Copy Settings' readout line. `SongSource` carries them to the visualizer
beside the map and the position.

Rejected: keeping the times in the stored map. They describe one ask, not the file, and a map
from the store would show times from another day's link.

## Consequences

- The owner reads in the panel which step took the minutes: "reads" near the whole is the
  share; "analysis" is the CPU; Music Understanding or SoundAnalysis after the whole is the
  layers' readers, which read the file again on their own (item 24's next slice).
- The reads' seconds include AudioToolbox's decoding, which is a second or two for a long
  hi-res file from the page cache; the rest is waiting on the share.
- A track skipped mid-map logs its times so far, so a skip that wasted minutes shows too.
