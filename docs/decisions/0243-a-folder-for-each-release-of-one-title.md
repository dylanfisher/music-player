# 0243. A release whose album folder holds another release gets a folder of its own

- **Date:** 2026-12-07
- **Status:** accepted
- **Amends:** [0124](0124-drop-files-and-the-library-folder.md) (the layout is the artist,
  the album and the file's name), [0147](0147-moving-downloads-into-the-library.md) (what the
  Approve sheet says of a taken destination), [0164](0164-keep-files-organized.md) (where
  Organize puts a file)
- **See also:** [0143](0143-separate-releases.md) (the release id tells two releases of one
  title apart in the index)

## Context

The layout is `<artist>/<album>/<number title>.<extension>`, so two Discogs releases with one
artist and title share a folder. The owner's library held the 2013 `R.E.G.A.L.I.E.R.`
(release 4395882) as MP3s and a 2015 release of the same title (6623088) as FLACs in one
folder. The upgrade of the MP3s staged a `01 Vänern.flac`, the 2015 release has a
`01 Vänern.flac`, and Approve refused the album each time with "already in the library" and
the path. Two more upgrades were refused the same way. The owner asked on 2026-12-07 for a
folder for each release, and for a message that says what is in the way.

## Decision

**A folder of its own.** A file that carries a Discogs release id goes to `<artist>/<album>`
unless that folder holds a file tagged with another release id. Then it goes to the first of
these that holds no other release: `<album> (<year>)`, `<album> (<catalog number>)`,
`<album> (<release id>)`, each left out when the tags lack it, and to the last when they all
do. The year is the date's first four digits. The suffix goes through `safeName`, and the
album's name is cut to leave it room.

**Which files count.** The folder's audio files are read for their release ids, once a run and
only when a file is about to go there. A file with no release id, or whose tags don't read, is
of no release. An upgrade's old files don't count: the new files take their folder. The files a
run has already placed in a folder count, so one Organize or one drop keeps two releases apart
before either folder exists.

**A file already in one of its folders stays in it.** Organize renames it there if its name
changed, and never moves it between its folders. So a folder two releases shared before this
keeps both, a release in `<album> (2013)` stays when `<album>` empties, and no file moves
back and forth. The first release to arrive has the plain folder.

**A file with no release id** goes to `<artist>/<album>` as before.

**The message.** A first run that finds a destination taken reads the file there and says
what it is: tagged as another release of the album, with its id; tagged as this release and
not a file the download replaces; with no release in its tags; unreadable; or the path of two
of the download's files.

## Alternatives considered

- **A numbered file name on a collision.** Rejected in ADRs 0124 and 0147, and still: it
  would mix two releases' tracks in one folder.
- **The release id in every album folder's name.** Rejected: nearly every album has one
  release in the library, and its folder would carry a number nobody reads.
- **Asking the index which releases a folder holds.** Rejected: a drop's copy has no index,
  and the index lags the folder between a rename and its rescan. The folder's files are read
  only when a file moves into a folder that exists.
- **Moving the release already there to a suffixed folder too.** Rejected: an import would
  rename files nobody asked it to.

## Consequences

- The three refused upgrades go to `<album> (<year>)` beside the other release.
- The 19 folders that hold two releases stay as they are until the owner retags one.
- A move into an existing album folder reads each audio file in it once.
- Which release has the plain folder depends on which arrived first.
