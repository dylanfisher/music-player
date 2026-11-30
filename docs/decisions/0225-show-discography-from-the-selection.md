# 0225. Show Discography from the selection

- **Date:** 2026-11-30
- **Status:** accepted
- **See also:** [0217](0217-an-artists-discography.md)

## Context

Show Discography… always asked for a pasted Discogs address, even with a track selected, where
the track menu's item already knew the artist. The owner asked that it not need the artist
pasted again.

## Decision

- The command reads the first selected track's Discogs release, as the track menu does, and
  goes through the release's main artists: one opens its discography, several are chosen in the
  "Whose discography?" sheet. An album selected in the browser counts as the track menu's
  selection does: whatever `firstSelectedRelease` reads.
- With no selection, or a selected track without a release id, it asks as before.
- With a release the catalog doesn't have, only Various Artists, or an unreadable catalog, it
  beeps and says why in the Recommendations status line, as the pasted flow does, and doesn't
  ask: pasting would only reach the same release.

## Consequences

- A selection with no release id falls through to the sheet, so the command never dead-ends.
