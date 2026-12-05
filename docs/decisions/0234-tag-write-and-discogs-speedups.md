# 0234. Tag writes and Discogs, with fewer reads, folds and allocations

- **Date:** 2026-12-04
- **Status:** accepted
- **Amends:** [0196](0196-faster-whole-file-rewrites.md) (files are read and planned one at a
  time), for planning only

## Context

Phase 98's review (98e) found costs in the tag writer and the Discogs import and matcher that
change nothing the owner sees: the same header read twice on each open, a batch's files planned
one after another on a NAS, every regular expression run on every name the catalog folds, and
buffers made again for each title, statement or hash. Each change below keeps the same bytes
written, rows, keys, scores and order.

## Decision

- **A file opened to plan a write, and one opened to read a write back, keeps what it read.**
  The tag reader and the writer's parser each walk the header through a `ByteReader` of their
  own, so each made the same reads. `MeteredSource` now serves a range inside a read it already
  made from memory, up to 16 MB, as much as one `ByteReader` holds. A FLAC or MP3 written in
  place makes 4 reads where it made 10, an MP4 9 where it made 16. The read-back still opens a
  new uncached descriptor after the write and reads the disk: only its own reads are kept, all
  made after the write. Recovery's region check keeps no reads.
- **A batch reads and plans its files four at a time** (`preparesAtOnce`), as the writes in
  place run four at once (ADR 0108). Their results are taken in the batch's order, so chunks,
  rewrites, progress, log lines and failures come in the order and for the files they did. A
  group of four is planned together, so a batch stopped by a full disk or a rewrite may have
  read up to three files it then doesn't write, reading only. A group ends before a path it
  already holds under another spelling (compared standardized), so that file is planned after
  the earlier one is written, against its new bytes, as before; hard links to one file under
  different paths aren't covered. ADR 0196 planned each file before reading the next; that
  part is amended.
- **The hasher keeps its 4 MB read buffer** across the ranges of one copy, where it made one
  per range.
- **`CatalogKey.fold` and `matchKey` fold ASCII text in one pass over its bytes,** as
  Foundation's case and accent folding only lowercases ASCII, and run the number-suffix pattern
  only on text ending in `)`, the edition-words pattern only on text with `(` or `[`, and the
  `&` replacement only on text holding one. The import folds every release's artists, title and
  labels. A test compares both against the old functions, kept in the test, over names with
  accents, other scripts, combining marks, odd whitespace, brackets, `&` and "The". The import
  folds a release's artist names once when no credit prints a name variation, where it folded
  them again for the variations.
- **The dump parser trims text without Foundation when it starts and ends with an ASCII
  character that isn't whitespace,** which covers its integers too. A batch is assembled into
  one `Data`, not three joined.
- **The catalog keeps its prepared statements,** and a title lookup folds the artist once for
  the title and all its variants, which are worked out once for all of the artist's names.
- **`TitleSimilarity` keeps its two edit-distance rows** between titles and remembers scores
  per folded title as well as per title. A test compares its scores with the old computation.

## Alternatives considered

- **One `ByteReader` for both parsers** — dropped: they'd share the step budget and warnings, so
  a hostile file could fail where it parsed before, and one window still rereads after a parser
  jumps to the end of the file.
- **Planning a whole chunk at once** — dropped: up to 32 files of plans, art included, held
  beyond the 64 MB a chunk allows. Four keeps memory near what it was.
- **The dump parser keeping its text buffer's capacity between elements** — dropped: Swift adopts
  `XMLParser`'s string when appending to an empty one, so a kept buffer would add a copy in and
  another for each value stored, and stored values would share an oversized buffer.
- **Remembering folds per name in `artistKeys`** — dropped: a credit rarely names an artist
  twice, and a dictionary costs more than folding one or two names.

## Consequences

`ByteReader.maximumRangeBytes` is visible to the package, as the kept reads' limit.
`CatalogKey`'s suffix and edition-words patterns are visible to the module, for the oracle test.
