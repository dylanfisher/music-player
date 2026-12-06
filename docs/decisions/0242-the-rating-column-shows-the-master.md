# 0242. The rating column shows the master's rating

- **Date:** 2026-12-05
- **Status:** accepted
- **Amends:** [0227](0227-the-community-rating-column.md) (which rating the column holds)

## Context

The column showed the rating of the pressing a track is tagged with: `Super What?` read 4.45
(86), while its master's page on Discogs reads 4.46 of 1,157 ratings. The owner compares the
column with the master's page, which Open on Discogs opens by default (ADR 0238).
music-recommender now sends each `/v1/community` row its master's rating, the vote-weighted
mean over the master's 20 most-owned versions (its ADR 0038).

## Decision

**`community_ratings` holds the master's average and votes for a release whose row has a
`master`,** and the release's own only when `master` is null: the catalog has no master for
it. The table, the join, the sort and the smart playlist field are as they were.

A `master` without a vote keeps no rating. The service answers the release's own values in
`master` until the master's versions are listed, so a null there means the release has no vote
either, and the release's `values` aren't read as a second fallback.

## Alternatives considered

- **A second column for the master's rating.** Rejected: the owner asked for one rating, the
  one Discogs shows on the page the app opens.
- **Following the Open on Discogs setting.** Rejected: a setting for where a link goes
  shouldn't change a column's values and its sort.

## Consequences

- Every pressing of a master in the library shows the same rating.
- A master's rating moves while the service fetches its versions, from the most-owned
  version's to the mean.
- The votes are the sum over at most 20 versions, so a master with more can read a few votes
  under Discogs's count.
