# 0230. Library writes and the SQLite wrapper, with fewer locks and lookups

- **Date:** 2026-12-04
- **Status:** accepted
- **Amends:** [0075](0075-sqlite-connection-settings.md) (no larger page cache), for the
  scanner's connection only

## Context

Phase 98's review (98a) found costs on the library's write path and in the SQLite wrapper that
change nothing the owner sees: work a scan does when nothing changed, a write lock every open
takes, SQL text hashed per stored file, and a statement cache that grows with every Rediscover
or Threads list. Each change below keeps the same rows, orders, files written and text.

## Decision

- **A scan that read, removed and moved nothing skips deleting orphans and the TRUNCATE
  checkpoint.** Orphans come only from stored or removed files, so such a scan has none to
  delete, and its log holds only its finished-scan row. Two other paths relied on the next
  scan to delete orphans and could now be followed by one that reads nothing, so they delete
  their own: a scan that stops early after storing files (cancelled, root gone, root empty,
  a file listed twice), and `removeFiles(outside:)` and `relocate` when they dropped files.
  A scan that throws while storing leaves its failed batch unstored, so the next scan reads
  those files again and deletes the orphans then, as before.
- **An open reads the stored schema parts without a lock, and takes `BEGIN IMMEDIATE` only for
  a stale part,** where the rebuild reads them again under the lock as before. An open no
  longer waits up to 5 s behind a scan's batch, and an open during another connection's write
  transaction now succeeds where it failed with `SQLITE_BUSY`; only a connection in exclusive
  locking mode keeps it out, which the locked-launch test now uses. The index SQL is built once
  for each Separate Releases value.
- **The scanner's connection keeps a 64 MB page cache.** A first scan touches more of the
  files, paths, tracks and search indexes than the 2 MB default holds. ADR 0075 found no gain
  for the window's queries, which this leaves alone.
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
- **A flag in the database that orphans may exist** — dropped: the early-stop paths cover the
  same cases with no new stored state.
- **Reading the wall clock once per sync rather than per batch** — dropped: a long sync would
  judge a clock ahead by a stale time. Per batch, the comparison can differ only by the
  milliseconds a batch takes.

## Consequences

After a no-op scan the write-ahead log keeps what other connections wrote since the last
checkpoint, folded by their own auto-checkpoints, until a scan changes something. Orphans
left by a cancelled scan go at the cancel rather than at the next scan.
