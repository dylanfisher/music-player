# 0233. Playback, analysis, tag reads, spectrum and Now Playing, faster with the same output

- **Date:** 2026-12-04
- **Status:** accepted

## Context

Phase 98's review found costs on the paths that open, analyze and show a track: work the
caller throws away, per-sample or per-field dispatch and copies, and views that redraw or
rebuild what they already show. Phase 98 keeps every output the same: samples, measures,
spectrograms, tags, warnings, pixels and UI text.

## Decision

- **Analysis.** Analyze Library calls `measureFile`, a pass that keeps only the power sum the
  cutoff reads, not the spectrogram's cells, folds and final log10 over every cell
  (`keepsSpectrogram`). The file view and Approve's origin check still run the whole pass. Row
  maxima take 7 strided `vDSP_vmax` calls in place of 512 `vDSP_maxv` calls of 8 bins; a
  maximum is exact in any order. Each decoder read asks for 32,768 frames (8 hops, 1 MB at
  8 channels, inside the 10 MB budget) and the pass still works a hop at a time, so progress
  and cancellation come at the same points; after a failed read it measures the hops read in
  full first, as a hop-at-a-time read did. A window whose channel is bit-identical to the one
  before reuses that channel's power.
- **Stated MP3 length.** Playback's `mp3StatedLengthFrames` walks the ID3v2 tag's frame headers
  without reading frames, so its size and every failure a whole parse throws outside one field
  are those of before: a tag that made the length unreadable still logs and leaves it unchecked.
  The first frame is looked for in the 2 KB past the tag, which usually lie in the tag's last
  16 KB read; the 64 KB search runs only when those bytes can't settle it the way the whole area
  would, or hold less than 64 bytes of the frame for its Xing/Info or VBRI header. The scan's
  parse shares the search. The review's leaner reading, the header's size alone, was rejected:
  a malformed tag would then give a length where it now gives none.
- **Tag reads.** A Vorbis comment is split without a copy, its key uppercased a byte at a time
  when ASCII and through `uppercased()` otherwise (ß becomes SS); a custom key is uppercased
  once. ID3v2 frame IDs are looked up as integers from the header's bytes. `Bytes.matches` and
  the MPEG sample rates allocate nothing per call. UTF-8 text keeps Foundation's
  `String(bytes:encoding:)`: matching it on a BOM and embedded NULs would have to be shown on
  macOS 12's Foundation too.
- **Render.** `HALRender`'s gain ramp and fade switch on the sample kind once per call through
  always-inline helpers given the kind as a constant. The double math, truncation and fade
  steps are unchanged; nothing new is called from the IO proc.
- **Spectrum.** The charts' top frequency, reference lines and spectrograms ask for a redraw
  only when they change. The spectrogram image is filled with one 32-bit store per cell.
- **Now Playing and settings.** The bar sets a label's text, tooltip or color only when it
  differs, and rebuilds the play button's symbol only when playing flips. `ConfigStore.isOn`
  answers a bool value directly; anything else still goes through JSON, which reads an integer
  1 as true.

## Alternatives considered

- **`OutputConverter` reading 32k frames a call** — not done: the converter would read further
  ahead of what it has output, moving the frames-taken count it reports, the first read before
  sound grows on a NAS (ADR 0078), and output across different input chunkings isn't shown to
  be bit-identical.
- **The dB scale drawn from a cached image** — not done: it draws only on a resize or uncover,
  and an image drawn into a frame off device pixels doesn't look the same as filled rects.
- **`TrackTags.set` without key paths** — not done: not a simple change.

## Consequences

Each change has a test against the old path or the same math: measures alone and a
hop-at-a-time read against the full pass on four fixtures, row maxima against a scalar loop, a
reused channel's power against a computed one, the stated MP3 length against a whole read on
the fixture library and frames around the 2 KB edge, key uppercasing against `uppercased()`,
the render's gain and fade against Swift's double math for every sample kind, the image bytes
against the old fill, and `isOn` against the JSON answer. Parsing the 44k fixture, fuzz and
tag-corpus files gave the same metadata and warnings before and after.
