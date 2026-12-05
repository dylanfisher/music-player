# 0232. The browser, queue, palette and art do less per refresh, key and draw

- **Date:** 2026-12-04
- **Status:** accepted

## Context

Phase 98's review found work the main thread repeats without need in the queue panel, the
browser's lists, the palette and the art column. Phase 98 allows only changes that keep what the
user sees and what is stored the same.

## Decision

- **Queue panel.** A library refresh, every 2 s during a scan, read every row on screen again
  and laid out each one, about 40 ms. Now it reads the rows that have views again and reloads
  only those whose `QueueItem` changed or wasn't described. Rows off screen are forgotten and
  read when they show, as before. The reads stay on the main thread, one lookup each, as the
  model already did: a batch off the main actor needs a method on `LibraryReader` (Core/Library,
  which phase 98a changes at the same time) and would show the old tags until it returned.
  Bench row: "queue: library refresh with the whole library queued, panel open".
- **Pane type-to-select** folds a column's names on the first key after a reload, which every
  change of the entries makes, not on every key.
- **`TypeSelect.fold`** lowercases ASCII text itself. A test checks every ASCII character and
  mixed strings against Foundation's folding; any other text still goes through Foundation.
- **One selection change** reads `ids(ofRows:)` once and hands the IDs to the totals, the step
  Undo Selection keeps and the Threads seed. The seed is read as eagerly as before, and nothing
  is debounced.
- **A lookup of one track's row** (`rows(holding: [id]).first`) stops at its first index.
  `rows(holding:)` itself still scans the whole list: nothing proves a list's IDs are unique, so
  stopping once each is found could miss a second row.
- **Thumbnails.** On a store miss the loader returns the cover, then `ThumbnailStore` encodes
  and writes it on a serial utility queue. Quit waits for those pending, so the next launch finds
  what this one made. Two loads of one cover at once could each store it, as before; the write is
  atomic.
- **A cache hit** stats its file and sets its date with `utimes` only when the date is over an
  hour off. This amends ADR 0079's "a hit marks the file used": the trim's order is least
  recently used to within an hour, which over a store that turns over in weeks changes nothing
  that matters, and a hit no longer writes per cover drawn.
- **The art memory cache** marks a hit with a use count; only a load searches for the least
  recently used, among 40.
- **The track table** reads a row's album ID and path from per-page arrays in `RowCache` for the
  playing mark, the album lines and dragging, instead of copying the whole `TrackRow`, and a
  row's cells share the row read last. An album's art cells share one `NSImage` while any cell
  shows it, kept weakly, so the cache holds no image no cell does.
- **`TextCell`** makes its drawn attributes once per font, color and selection.
- **Palette rows** build their highlighted title once a show. Each row keeps the metrics it laid
  out at its width, and the controller keeps each row's height at the table's width until the
  results or the width change. The kinds' symbol images are made once.

## Alternatives considered

- **`QueueModel` comparing queue generations** instead of the arrays: skipped. The engine has no
  generation, and an unchanged queue compares in constant time already, since `Array.==` checks
  whether the two share storage first.
- **Debouncing the selection's readers or reading the Threads seed lazily** — rejected: both
  change behavior (phase 98's exclusions).

## Consequences

- A thumbnail made just before a crash may not be stored; the next launch reads it again.
- Folded pane names last until the next reload; anything that changes the entries without one
  would need to clear them.
