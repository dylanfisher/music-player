# 0236. Queries and the build, kept only where the bench shows a gain

- **Date:** 2026-12-04
- **Status:** accepted

## Context

Phase 98's review named four query costs and one build setting that only a measurement could
settle: the Album pane's year subquery (R5), indexes for the genre-only Album pane and the list
totals (R6), `PRAGMA optimize` after a scan (W6), the web remote sorting a whole track list for
each range (R4), and cross-module optimization. 98g ran alone on a quiet Mac, so each change
was benched against the build before it with `./scripts/bench`, alternating at least twice.
Phase 98 keeps every row, order and value the same.

## Decision

- **R5, the album year.** The Album pane and Albums by Year sort by the album's year with
  `NULLS LAST` instead of `IS NULL` then the year, which ran the correlated subquery twice a row
  (ADR 0143's order is unchanged: one with no year still comes last). The review's grouped join
  was slower: it reads every track's year for any pane, so a genre's Album pane took 9.7 ms
  instead of 1.5 ms and an artist's 9.3 ms instead of 0.06 ms; only the whole pane gained,
  about as much as `NULLS LAST` does. `NULLS LAST` is in SQLite from 3.30, before macOS 12's.
  A test compares both orders with the old SQL over 400 tracks with tied titles, tied years,
  dates with no year and albums whose tracks' years differ, with Separate Releases off and on.
  Browser pane query p95: 1.42, 1.44 ms before; 0.99, 1.01 ms after. Remote search per
  keystroke p95: 20.5, 20.4 ms; 15.9, 15.7 ms.
- **R6, the genre-only Album pane.** A `tracks (genre_id, album_id)` index in the index part,
  last among the tracks indexes: without stats SQLite takes the last of two indexes that serve
  `genre_id = ?` equally, and `tracks_genre_group_artist` serves it too. Database size 47.39 MB
  before, 48.00 MB after; scan and rescan rows unchanged (1.78 s, 0.52 s). Browser pane query
  p95: 0.98, 0.98 ms before; 0.94, 0.84 ms after.
- **R6, panes without joins.** The plan showed the index wasn't covering: SQLite leaves out
  `trackJoins`' unused joins but still reads each track's row for the columns they join on. A
  pane whose conditions are on tracks' own columns alone (no source, a search, or selections of
  columns read from a table) now selects from tracks without the joins, so it reads only an
  index. The joins are left joins on unique keys inside `IN (…)`, so they never changed the
  set. A test runs every such pane query with and without the joins over the fixture library
  and compares, and another checks the genre's Album pane plans a covering index. Remote whole
  Artists list p95: 3.87, 3.79 ms before; 2.55, 2.66 ms after; browser pane query unchanged.
- **R4, the remote's track ranges.** `sortedTrackIDs` keeps the last sorted list of a filter
  with no source, with its column, direction and the index's change stamp, and the remote
  slices each range from it and reads only those rows' names; the list's length is its total,
  replacing a count query. The change stamp moves with any commit on any connection
  (`data_version`) and with this connection's own writes, so a play, a rating or an analysis
  re-sorts it, as the Play Count, Last Played, Rating and measure columns need. A filter with a
  source isn't kept: a smart playlist's "in the last" rule changes with the time, Rediscover's
  and Threads' lists with albums kept in memory, and neither moves the stamp. Tests compare
  ranges of the kept list with the windowed query across filters, columns and directions, and
  check a play on another connection and a rating on this one each re-sort it. A new bench row
  scrolls the whole library sorted by artist, 50 ranges of 200: p95 76.1, 75.3 ms before;
  0.76, 0.77 ms after. The first range of a list still pays one sort.
- **Cross-module optimization.** Release builds of the Core and Primitives Swift targets pass
  `-cross-module-optimization` through `unsafeFlags`, which SwiftPM takes in a root package and
  `scripts/check` doesn't refuse; `swift build -c release` and the universal
  `./scripts/bundle release` both build. Over 22 rows, alternated twice, most moved within
  noise and none regressed; the sorting and search rows gained a few percent: re-sort through
  the browser model 44.0, 43.9 ms to 41.6, 41.6 ms; sort every track by each column 44.3, 43.9
  to 42.9, 42.9 ms; search keystroke sorted by artist 10.3, 10.3 to 10.0, 10.0 ms; browser model
  search keystroke 9.33, 9.32 to 8.89, 8.93 ms; a History timeline page 2.02, 2.08 to 1.91,
  1.93 ms. The arm64 release app grows from 26.4 to 27.5 MB; the universal one is 56.3 MB.

## Alternatives considered

- **`-package-cmo`** — not tried: it needs `-allow-non-resilient-access` as well and only
  reaches `package` declarations, which these modules don't use; plain cross-module
  optimization covers their `public` ones.
- **A covering index for the list totals** — not added. `trackTotals` keeps every track's size,
  length and album until the index changes, so its full read runs once per change; an index of
  `(album_id, length_frames, sample_rate_hz)` cut that read from 21 to 19 ms on a copy of the
  bench library, which no bench row shows, for 0.75 MB and another index for each scan to
  write.
- **`PRAGMA optimize` after a finished whole scan (W6)** — not done. On this Mac's SQLite it
  analyzes every table on its first run, so every query plan then follows `sqlite_stat1`, and
  macOS 12's older SQLite decides differently what to analyze, so the two Macs would plan
  differently. A plan change can change which spelling a caseless browser column shows for one
  entry, since `GROUP BY v COLLATE NOCASE` keeps whichever row it meets first. On a copy of the
  bench library with stats, the browser's pane queries timed the same as without (15.2 against
  15.3 ms for 16 genre Album panes, 4.13 against 4.16 ms for their Artist panes).

## Consequences

Opening a library built before this rebuilds its index part, since the part's SQL changed, and
the scans fill it again (ADR 0136). The remote's connection holds one sorted list of up to the
library's track count in IDs, about 350 KB for 43,000 tracks.
