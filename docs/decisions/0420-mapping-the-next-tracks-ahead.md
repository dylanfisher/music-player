# 0420. Mapping the next tracks ahead

- **Date:** 2026-12-16
- **Status:** accepted
- **Amends:** [0249](0249-the-songs-map.md) (the director half: which tracks are mapped)

## Context

Phase 99, item 24, part 3. Only the track playing was mapped, so on a slow link every new
track played its first minutes, or all of it, with the live director and no plan. The owner,
2026-12-16: "i wonder if we can be more efficient preloading the full track ahead of time to
do analaysis."

## Decision

**While the visualizer is open**, once the map of the track playing is whole and stored with
its layers, `SongFollower` maps the next tracks in the play queue, one at a time, at utility
priority, through the same `SongSource.map` (so a share's file is fetched once, ADR 0419, and
the map stored). At most two ahead (`mappedAhead`). Before each, it asks the queue again
(`SongSource.upcoming`, from `PlaybackEngine.upcoming(_:)`: what plays after the loaded track
in play order, wrapping under repeat all, never the loaded track again) and takes the first it
hasn't tried. A map ahead that fails is logged where it was asked for, and the next is tried.

**Never beside the track playing's own map.** Nothing is mapped ahead until the track playing
has its whole map, and a change of track stops the maps ahead at once. One map ahead runs at a
time.

**A queue change drops what no longer comes.** While a track is mapped ahead, each poll of the
position (four a second) also asks the queue; when that track is no longer among the next two,
its map is cancelled and the maps ahead start again from the queue as it is. A track already
mapped is then a store hit.

**Only while the visualizer is open.** The maps are for the visualizer, and with it closed the
link is playback's alone. Mapping every track played whether or not the window is open would
fetch a whole extra copy of each over the link the owner says is slow, for a window that may
never open. Opening it on a track not mapped still waits for that track's map.

## Alternatives considered

- **Mapping ahead with the window closed:** rejected above; it is one switch in the App tier
  if the owner wants it.
- **Mapping ahead beside the playing track's map:** two fetches would split the link, and the
  track playing matters more.
- **Following the queue's changes through `PlaybackEngine.updates()`:** the follower lives in
  the visualizer, which already asks the app four times a second; one more question to the
  engine's actor while a map ahead runs is simpler than a second stream.

## Consequences

- With the next tracks mapped, a track that plays in queue order starts with its plan from
  its first frame, from the store.
- A closed window's follower is dropped with it; a map ahead already running finishes and is
  stored, and no further one starts.
- Shuffle and Play Next change what is ahead; the poll catches them within a quarter second.
