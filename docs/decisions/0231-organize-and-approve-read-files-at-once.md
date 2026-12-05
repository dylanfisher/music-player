# 0231. Organize and Approve read their files several at once

- **Date:** 2026-12-04
- **Status:** accepted

## Context

Phase 98's review found that Organize Selected Files, Keep Files Organized and Approve read
files one after another. On the NAS each read is a round trip or more, so a large selection or
an album's staged files spend most of their time waiting. Phase 98 allows only changes that keep
what the user sees and what is written the same.

## Decision

- **Organize reads tags a window ahead.** `layoutMoves`, and `moveToLayout` with `checkingAgain`,
  read the tags of the next `filesReadAtOnce × 4` files `filesReadAtOnce` at a time
  (`TagsAhead`, through the new `readEach` in Metadata), then go on one file at a time as before.
  Every decision, listing, `exists` check, folder made and rename stays in the loop, in the same
  order. `filesReadAtOnce` is what the player's other reads for a waiting user use (the tag
  editor, Discogs's album reads); the scan's own concurrency tunes itself over a long run
  (ADR 0010) and has nothing to tune on a few hundred files.
  - The plan reads only a file that resolves inside the library folder, as `place` did, so a
    link out of it is still never read. `place` still resolves it itself.
  - A file whose read ahead failed is read again in its turn when a confirmed plan is checked
    again: an earlier rename of the same run may have put a file at its path since. A read that
    worked can't be stale that way, since a rename never goes over a file.
  - A stop leaves out the rest as before, but up to one window of them may have been read.
- **`safeName`** skips both colon replacements when the name has no `:` byte, and its character
  sets are built once. A colon a combining mark follows is no `Character` of its own, so the
  check is on the bytes; such a colon still goes through the old path, which leaves it. A test
  compares the old function's output over fixed and generated names.
- **Approve's check** reads the staged files' release id tags `filesReadAtOnce` at a time, and
  starts the lossy-origin check alongside rather than after. The results are the same.
- **Approve's library albums** come from a `LibraryAlbums`, which reads `discogsAlbums()` and
  each album's match keys once and again only when the index's `changeStamp` has moved. Its own
  connection only reads, so the stamp moves only with another connection's commit: an import,
  a scan, a sync. Approve Safe Matches Automatically keeps one for a run of jobs, dropped when
  the run finds no job left or stops; one plan built alone has its own, which its old files'
  placing shares. Checking the stamp rather than resetting after each import also covers a
  change from elsewhere between two jobs, which the old per-job read saw too.

## Consequences

A run of unasked approvals reads the whole library's albums once, not once or twice a job,
until an import changes the index. Organize and Approve wait on several files at a time instead
of one. Not done: Approve's moves (`LibraryFolderMove.plan`) still read each staged file in turn,
because each read follows checks that the file is the staged one and inside the staging folder,
and reading ahead would read before those checks.
