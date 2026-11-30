# 0227. The Community Rating column

- **Date:** 2026-11-30
- **Status:** accepted
- **See also:** [0205](0205-recommendations-in-the-player.md) (the Recommendations window's
  Rating column), [0206](0206-rediscover.md) (the profile sent unasked),
  [0207](0207-where-a-download-came-from.md) (a table keyed by release id)

## Context

The owner (2026-11-30): "can we add discogs community rating to track table headers as an
option?" music-recommender's community sync already stores each release's rating for the
releases the library profile names, and `POST /v1/community` answers the stored row for up
to 1,000 release ids a call (its `docs/api.md`, section Community values). The track table
sorts and pages in SQL, so a column's values have to be in the index to sort by them.

## Decision

**The column.** Community Rating is one more `TrackColumn`, offered in the header's menu
like the others and saved in the layout. It shows the track's release's rating as the
Recommendations window's Rating column does, `4.25 (87)`: the average to two places and the
votes. It's blank for a track with no release id, a release the service has no values for
(queued, gone, not queued), and a release nobody voted on, whose average of 0 isn't a rating.
It sorts by the average as a number; tracks without one sort as SQL's nulls do.

**Where the values live.** A new index part, `community`, with one table,
`community_ratings`: release id, average and votes, a row only for a release with at least
one vote. The track query joins it by release id as it joins `download_sources`, so sorting,
paging and the row cache work as for any column. It's a cache, like the Discogs cache: a
rebuild discards nothing a fetch can't get again, and it isn't synced, since every Mac can ask
the service.

**When they're fetched.** Only while the track table shows the column and the service's
address and token are set: when the column starts showing (at launch, or from the menu),
after a scan that changed the library, and every hour while it shows, since the sync fetches
a release some time after the profile that names it. A fetch reads every distinct release id
the tracks carry, asks the service for them 1,000 a call, one call after another, and then
replaces the whole table in one transaction, so a release that left the library or lost its
values loses its rating. One fetch is out at a time. The table reads its rows again after a
fetch, as after any change to the index. For a library of about 6,500 albums a fetch is 7
small calls.

**Failures.** A fetch that fails, reading the ids, any call, or the write, is logged and shown
in the status bar, naming the address and never the token, and stores nothing, so the ratings
from the last good fetch stay. A reply whose rows aren't the ids asked in order fails the
fetch, so no release's rating lands on another's tracks; a status the client doesn't know
fails it too, as the contract asks.

## Alternatives considered

- **Values in memory only.** The column couldn't sort in SQL with the rest of the table, and
  every launch would show blanks until the first fetch answered.
- **Keeping each row's status, to show `queued` or `gone`.** The Recommendations window shows
  them, but in a library column most cells would read `queued` for a while after the first
  profile; blank says the same with less noise. The status bar reports a fetch that failed.
- **Fetching only the rows on screen.** Sorting needs every release's value, and a call per
  scroll would ask the service far more often than a fetch an hour.

## Consequences

- The service must have the profile, which the app sends unasked at launch and after a scan
  (ADR 0206), and its sync must have fetched a release before the column shows its rating.
  Until then the cell is blank.
- While the service's address or token isn't set the column shows the ratings from the last
  fetch, or none, and nothing is asked. Setting them takes effect at the next hourly fetch,
  scan or launch.
- The timeline's own layout can show the column too, from the same rows; the fetches follow
  the track table's layout only.
