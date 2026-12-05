# 0230. Library writes and the SQLite wrapper, with fewer locks and lookups

- **Date:** 2026-12-04
- **Status:** accepted

## Context

Phase 98's review (98a) found costs on the library's write path and in the SQLite wrapper that
change nothing the owner sees: work a scan does when nothing changed, a write lock every open
takes, SQL text hashed per stored file, and a statement cache that grows with every Rediscover
or Threads list. Each change below keeps the same rows, orders, files written and text.

## Decision

- **A scan that read, removed and moved nothing skips the TRUNCATE checkpoint and move
  matching, and deletes orphans only when the orphan mark is set.** Orphans come only from
  writes that store or remove tracks, but one killed (a quit, a power cut, a share gone) before
  its `deleteOrphans` leaves them for a scan that reads nothing. So each such write sets a
  one-row mark, `orphan_mark`, in its own transaction (a scan's batch, every file deleted, the
  files a share rewrite drops), and `deleteOrphans` clears it in its transaction. The mark is
  its own schema part, so adding it rebuilt no other part. `removeFiles(outside:)` and
  `relocate` delete the orphans they leave themselves, as the scanner's removals and Remove
  from Library already did.
- **An open reads the stored schema parts without a lock, and takes `BEGIN IMMEDIATE` only for
  a stale part,** where the rebuild reads them again under the lock as before. An open no
  longer waits up to 5 s behind a scan's batch, and an open during another connection's write
  transaction now succeeds where it failed with `SQLITE_BUSY`; only a connection in exclusive
  locking mode keeps it out, which the locked-launch test now uses. The index SQL is built once
  for each Separate Releases value.
- **The scanner's connection keeps SQLite's 2 MB page cache, as ADR 0075 says.** 98a gave it
  64 MB, and 98h's before-and-after run measured what that bought: a rescan after renaming
  every fixture file went from 4.85 to 4.56 s, no other scan row moved, and the memory a scan
  adds at its peak went from 28 to 47–61 MB, past its 50 MB budget. 16 MB added 10 MB and
  bought nothing, so 98h took the cache out.
- **The per-file statements are found by an enum's number, not by hashing their SQL,** and
  `knownFile(at:)` goes through that cache instead of preparing each call.
- **A statement run no longer resets and clears its bindings first.** Each run resets as it
  returns and binds every parameter, so neither did anything. Text is still bound with
  `SQLITE_TRANSIENT`: binding Swift's storage without a copy needs a closure per parameter
  spanning the steps, which costs about what the copy saves.
- **Statements whose SQL holds Rediscover's or Threads' album ids are prepared for one use,**
  and so is `showRediscover`'s and `showThreads`' title check. Each new list added statements
  to the cache for good.
- **Smaller ones:** `ListedAlbums` filters through a `Set`; `trackNames` reads a track's path
  only when it has no title; `track(path:)` uses a constant; the sync merge picks its next log
  in one pass and reads the wall clock once per batch; `SyncRoots` keeps its slash forms;
  the walk makes a relative path only when the folder has patterns; the removed-path check
  runs outside the pipeline's lock and skips the NFC conversion for ASCII paths; the snapshot
  gzip reads each chunk into one buffer, at the same level; `discogsAlbums()` changes its last
  album in place.

## Alternatives considered

- **Keeping a cache of id-list statements and evicting on a new list** — dropped: it needs the
  old list's SQL to find them, and a re-prepare of one query per view change is small.
- **Always deleting orphans, skipping only the checkpoint** — dropped: on 43k tracks the
  delete is five `NOT IN` passes over the tracks and a write lock that waits behind the
  window's writes, on every launch rescan of every folder.
- **Deleting orphans when a scan stops early** — dropped: it covers a cancel but not a kill.
  The mark covers both.
- **Reading the wall clock once per sync rather than per batch** — dropped: a long sync would
  judge a clock ahead by a stale time. Per batch, the comparison can differ only by the
  milliseconds a batch takes.

## Consequences

After a no-op scan the write-ahead log keeps what other connections wrote since the last
checkpoint, folded by their own auto-checkpoints, until a scan changes something. Orphans
left by `removeFiles(outside:)` and `relocate` go at once rather than at the next scan.
