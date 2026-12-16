# 0421. A skip doesn't waste the map

- **Date:** 2026-12-16
- **Status:** accepted
- **Amends:** [0249](0249-the-songs-map.md) (a map is cancelled with the task that awaits it),
  [0420](0420-mapping-the-next-tracks-ahead.md) (a change of track stops the maps ahead)

## Context

Phase 99, item 24, part 4. A map was cancelled with the task that asked for it, so a skip
threw away a fetch that had taken minutes on a slow link (ADR 0419), and coming back to the
track fetched it again. With maps ahead (ADR 0420), the track mapped ahead that starts playing
was asked for a second time while its first map ran, and that second ask mapped it again.

## Decision

**Asks for one file wait for one map** (`MapFlights`, in `Analysis`). A map being made is
keyed by the file's path and stamp; a second ask joins it, hears its latest part at once and
each part after, and gets its result. A map's work runs on a task of its own, not the asker's.

**The last ask leaving decides.** When every ask for a map has been cancelled:

- a map still fetching is cancelled, and the last ask waits for it to stop, so its scratch
  copy is gone when it returns, as before;
- a map whose fetch has ended and whose deep map isn't stored yet **runs on to its store** as
  a straggler: its layers' read stops at once, so it doesn't hold the readers' turn against the
  next track, the ask returns at once, and the map ends at its store, scratch copy removed;
- at most one straggler runs at a time (`Stragglers.most`); a second map left past its fetch
  is cancelled as above;
- a map whose deep map is stored, which only reads layers then, is cancelled, as ADR 0279
  says.

**Coming back** to a track whose map straggles waits for it to end, then finds the deep map in
the store and reads only the layers (a second fetch for a file on a share: the readers need
the bytes, and the copy was removed with the straggler).

**The track mapped ahead that starts playing keeps its map going.** `SongFollower` doesn't
cancel the map ahead of the track that now plays; its own ask joins it, and the loop ahead,
which belongs to the track before, ends once that map is done.

## Alternatives considered

- **Let a straggler read the layers too**, so coming back needs no second fetch: the layers
  are the longer part (Music Understanding), and a straggler then holds the readers' single
  turn against the track now playing.
- **Keep the scratch copy after a skip** for a later return: up to a gigabyte for a track the
  owner may never come back to, against the cap of ADR 0419.
- **Any number of stragglers**: a run of skips would decode each skipped track to its end on
  the CPU the track playing needs.

## Consequences

- A skip after the fetch costs the decode of a local copy, seconds, and saves the fetch.
- Prefetching (ADR 0420) and playing are one map, never two.
- An ask cancelled while others wait returns at once; nothing else changes for them.
