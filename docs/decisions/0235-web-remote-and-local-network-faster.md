# 0235. The web remote and local network, faster with the same bytes on the wire

- **Date:** 2026-12-04
- **Status:** accepted

## Context

Phase 98's review found per-request costs in the web remote and the local network code:
compression and formatting redone for every request, buffers zero-filled before a read
overwrites them, allocations in the header parser and lookups, and copies of bodies. Phase 98
keeps every output the same, and every check on untrusted input accepts and refuses the same
inputs: auth, token checks, header limits and the DTD guard.

## Decision

- **Token hash.** `tokenHash` writes its 64 lowercase hex digits from a table, not with
  `String(format:)` per byte.
- **Gzip.** `RemoteReply.precompress` gzips a body ahead, under the same rule as before (not a
  picture, at least `gzipMinimumBytes`); the server sends `gzippedBody` only to a client that
  takes gzip, with the same `Content-Encoding`, `Vary`, `ETag` and length. `RemotePage` gzips
  its files once, at start. Every other reply is gzipped on its handler's task, not on the
  server's queue, which every connection shares. Setting a reply's body drops its gzipped copy,
  so a stale one never goes. `gzip` borrows its input without copying it.
- **File chunks** (ADR 0126 amended in how, not in what). A chunk is read into an uninitialized
  buffer that a short read drops whole. The next chunk is read while one sends, at most one
  ahead, so about two chunks are held. It is sent, or its short read reported and the
  connection ended, only once the chunk before has been taken, as when each was read in turn.
  The idle timer stays off from the body's start, as before. A read that finishes after the
  connection ended is dropped, and holds the file until it's done, as before. Under a file
  shrinking mid-send, the read ahead can see the file a chunk earlier than before, so the
  chunk it stops at can differ; every chunk before the short one still goes whole and the
  problem names the byte it stopped at.
- **`HTTPHead`.** Token bytes come from a 256-entry table built from the same set. A lookup
  compares an ASCII name to the stored, lowercased names byte by byte, folding A-Z, instead of
  lowercasing it; a non-ASCII name, or a non-ASCII stored name, is compared with `==` as
  before, since Unicode lowercasing can make ASCII of it (the Kelvin sign lowercases to "k").
  `RemoteRequest.field` shares it.
- **JSON and bodies.** The event loop keeps one `JSONEncoder`, with the same settings
  (`sortedKeys`, `withoutEscapingSlashes`), for its run, and builds each event in place. A
  reply's head and body are copied once into the `Data` sent. `HTTPSResponse.body` is the
  `Data` URLSession delivered, so the Discogs client decodes it without two copies.
- **DTD guard.** `XMLTree` looks for `<!DOCTYPE` and `<!ENTITY` in any ASCII case at every `<`
  in place, not in an uppercased copy of the document. It still runs after the first-byte check,
  so a BOM or leading whitespace is refused as before.

## Alternatives considered

- **`RemoteLibrary` answering `If-None-Match` before counting** — not done: the tag doesn't
  depend on the count, but a track list's offset past the count is refused with a 400 even when
  the tag matches, as the reply's query checks come first. Checking the tag first would answer
  that request 304.
- **One encoder shared by the whole hub** — not done: a cancelled loop can overlap the next
  one briefly, so the encoder belongs to one run of the loop.

## Consequences

Each change has a test comparing it with the old code or fixed output: the hex against
`String(format:)`, a reply gzipped ahead against one gzipped per request, every byte's token
class and name lookups in mixed case and non-ASCII against the old ones, the reused encoder
against a fresh one, and the DTD guard against the uppercased copy over fixed and seeded
documents. The file server's tests cover a range across chunks, a file shrinking mid-send and
a peer closing mid-body.
