# 0226. A folder for each snapshot

- **Date:** 2026-11-30
- **Status:** accepted
- **Amends:** [0142](0142-library-snapshots.md) (the name, the write, rotation, restore),
  [0181](0181-snapshots-keep-the-state-and-config-files.md) (the copies' names, the write's
  order), [0025](0025-threat-model.md) (row 75)

## Context

A snapshot was three files side by side in the snapshot folder:
`library-YYYY-MM-DD.sqlite.gz`, `state-YYYY-MM-DD.json` and `config-YYYY-MM-DD.json`. Eleven
snapshots made 33 files, and which went together was told only by the date in each name. The
owner (2026-11-30): "snapshot backups should put each set of files in a directory".

## Decision

- **One folder a snapshot.** The day's is `YYYY-MM-DD/`, one before a restore
  `YYYY-MM-DD-before-restore-HHMMSS/`, the names 0142 gave, without `library-` and the
  extension. It holds `library.sqlite.gz`, `state.json` and `config.json`, the copies named as
  the files they copy, so a copy can be put back by hand without renaming it. Settings lists
  the folders; a snapshot's size and date are its index file's.
- **The write.** Everything is written in a hidden folder of the write's own,
  `.snapshot-<name>-<token>.partial/`: the `VACUUM INTO` copy, compressed there and then
  deleted, and the state and config copies. Only then is the folder renamed to the snapshot's
  name, so the snapshot folder never holds a snapshot cut short under a snapshot's name, and a
  copy is never there without its index. `rename(2)` doesn't replace a folder with files in
  it, so a second snapshot the same day first moves the day's folder aside, under a partial
  name of its own, renames the new one in, then deletes the old; when the rename fails, the
  old one goes back. While the two renames run, the day has no snapshot for a moment, which
  only a listing at that moment sees. A file with no copy now is simply not in the new folder,
  so a snapshot still holds only what its own write copied. A partial folder an hour old is
  deleted whole, as a partial file was.
- **Rotation deletes whole folders, only snapshots'.** A snapshot is an entry named as one
  that is a folder, not a link, holding `library.sqlite.gz`; the snapshot folder's other
  entries are never listed or deleted. A folder rotation drops is deleted only when it holds
  nothing but the snapshot's three files and Finder's `.DS_Store`: its copies, then its index,
  then the folder by `rmdir`, which refuses one with anything else in it. A folder holding
  any other file is someone's own, so it's left whole and the rotation fails, which Settings
  shows. What rotation keeps is as 0142 says.
- **Restore… takes a snapshot's folder.** It must be named as a snapshot, be a folder and not
  a link, by `lstat`, and sit in a folder on a local volume; its index and copies must be
  regular files with one name, as before. The marker, and what the app says once the restore
  is in place, name the folder.
- **Flat snapshots are left as they are.** Stored data has one shape before the first
  release (AGENTS.md), so nothing reads the flat files: Settings doesn't list them, Restore…
  can't take them, and rotation doesn't count them. Nor does anything delete them: they are
  the owner's backups, the only copies of the days before this change, and the app deletes
  only what it recognises as its own. They stay in the snapshot folder until the owner deletes
  them, `library-*.sqlite.gz`, `state-*.json` and `config-*.json`; restoring one by hand means
  making a folder of its date and moving the three files in under the new names. A leftover
  `.library-*.partial` file of a write stopped partway is left too.

Rejected: swapping the old and new folders in one step with `renamex_np(RENAME_SWAP)`. It
isn't supported on every file system an external disk may use, and the moment without the
day's snapshot costs nothing a listing would act on. Rejected: moving the flat snapshots into
folders once at launch. It's a migration, which the pre-release rule leaves out, and it would
rename the owner's backups without being asked.

## Consequences

- The snapshot folder holds one entry a snapshot, 11 for a month of history, plus the flat
  files from before until the owner deletes them.
- A Finder window opened on a snapshot's folder doesn't stop rotation; a file the owner puts
  in one does, until it's moved out.
