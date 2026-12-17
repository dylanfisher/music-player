# 0436. An older revision's map stands in

- **Date:** 2026-12-17
- **Status:** accepted; the design decided by its builder for the owner to overrule
- **Amends:** [0249](0249-the-songs-map.md) (maps of an older revision were never read),
  [0274](0274-understanding-a-track.md) (the revision in each key),
  [0420](0420-mapping-the-next-tracks-ahead.md), [0427](0427-a-map-of-the-part-fetched-so-far.md)
  (what the director plans from while a map is made)

## Context

Phase 99, item 24. The owner, 2026-12-16: "lets make sure we try to get full track analysis
as fast as possible, since that determines the quality of the visualizer." Every stored map's
key began with `SongMapStore.analysisRevision` (`SongMapStore.key(path:stamp:)`), and
`map(path:stamp:)` looked only under this revision's key, so a bump of the revision made every
stored map a miss. After any change to the analysis the whole library was mapped again from
the share, and each track played with no map, live or from partial maps, until its new one was
done: minutes a track on the owner's slow link. The old maps sat on disk until the trim aged
them out.

## Decision

**An older revision's map is handed on at once** (`SongMapStore.olderMap`, in `Analysis`).
When the store has no map of this revision for a file, as its stamp describes it, the mapper
looks under the keys of the revisions before, newest first, and hands the first that decodes
to `first`, marked `SongMap.stale`, before it joins or starts the map of this revision. The ask
still returns only this revision's map. `stale`, like `partial`, isn't encoded.

**Only what decodes.** An older map is read with this revision's decoder, the strict one that
rejects a key it doesn't know (ADR 0274). One that doesn't decode, or has no deep map, is
discarded, as a damaged map of this revision is, and the next older is tried. Nothing converts
an older shape: pre-release, stored data has one shape (AGENTS.md). A revision bump that
changes only values keeps the old maps usable; one that changes the map's shape makes them
misses, as every bump did before.

**Three revisions back** (`keptRevisions`). A bump comes with each change to the analysis, and
a phase can bring several before a track is played again; three covers a phase's run of
changes at the cost of three missed file opens on a miss. A map more than three back is never
read and ages out under the trim. Its values may be further from this revision's, but the
director plans from it only until this revision's deep map comes, which beats playing live.

**The director plans from it as from a whole map**, then joins this revision's map the way it
joins a longer partial map (ADR 0427): `SongFollower` hears the older map first, its layers
too, and holds it while this revision's partial maps and first part come, which would plan
from less than it has; it takes this revision's map once its deep map is made, and its layers
after. The plan is made again following the old one (`SongPlan.init(following:)`), so events
already fired don't fire again and the beat count keeps its offset. The log says "map of an
older analysis:" and then "map of this analysis:". An older map that comes after one of this
revision is dropped.

**Mapping ahead still maps it** (ADR 0420). An older map is no hit: the follower's maps ahead
await the ask, which returns only once this revision's map is made and stored, so a track with
only an older map is mapped ahead as one with none is, and plays with its new map.

**The tuning panel's analysis line** says "analysis map of an older analysis, this one's being
made" while the older map stands in, whatever layers it has, and goes through its usual stages
once this revision's map arrives.

**Clearing.** When this revision's map of a file is stored, the file's maps of the kept older
revisions, for the same stamp, are removed (`CacheFolder.remove`, which reports nothing for a
file not there). Older maps of a file that isn't played again stay until the trim ages them
out, least recently used first, as before; reading one marks it used.

## Alternatives considered

- **Treat an older map as a hit and remap in the background with no one asking**: no map of
  this revision would come for a track until something else asked, and the ask's contract,
  this revision's map, would change for every caller.
- **One revision back**: a phase that bumps twice before a track is replayed would lose it.
- **Keep every older revision**: an old enough map is further from what the director expects,
  and the lookups on a miss grow with each bump.
- **Wait for this revision's map with its layers before replacing the older**: Music
  Understanding can take longer than the decode; the deep map is what the plan reads.

## Consequences

- After a revision bump each track plays with a plan from its first frame, from the old map,
  and the library is mapped again as its tracks are played or mapped ahead, one link fetch each,
  as before.
- For up to a few seconds on a local file, or the length of a fetch on a share, the director
  plans from the older revision's values: a drop the new analysis moves can fire at its old
  time; ADR 0312's outcomes log the change when the new plan comes.
- Until a file is mapped at this revision, the store can hold up to three older maps of it,
  each about 80 kB, within the store's 200 MB cap as before.
