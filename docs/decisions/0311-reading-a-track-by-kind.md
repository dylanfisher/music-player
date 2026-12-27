# 0311. Reading a track by kind

- **Date:** 2026-12-13
- **Status:** accepted; the weights are unmeasured until the corpus's reading table is drawn
- **Amends:** ADR 0249 (the song's plan), ADR 0248 (the tags' families), ADR 0310 (the names)

## Context

Phase 99, build-order item 14, slice F, 99v0d. What there is to understand in a track depends
on its kind: a grid and its drops in dance music, the voice and its returns in a song, texture
in ambient music. Until now kind was two coarse things: `GenreFamily` from the tags, whose only
consumer is `SongPlan.dropLed`, and the four character traits. The deep map can't tell kinds
apart alone: on the corpus every rock song and an ambient track have no bars and read
`noPulse` throughout, and the rhythm names are wrong on real music (ADR 0274). SoundAnalysis's
names, in the map since ADR 0310, are what tell them apart.

## Decision

**`TrackReading`** (`Core/Choreography`): seven kinds, dance, breaks and bass, ambient, songs,
classical, jazz and live, and a solo instrument, with a weight each summing to 1, or the general
reading, an empty mix. One table, `Kind.row`: the sections a kind names, what counts as an event
in it, the values that matter, and whether its drops lead. A new way of reading is a row.

**Four sources, each with a confidence**, the evidence for each kind weighted by it and summed:
- the tags, 0.5: each family's kind, equally (`Kind.init(_ family:)`), since a tag may be wrong;
- the names, 0.8: the share of the track's seconds each group of labels is heard in, from
  `SoundLabels.heardScore` (`SoundNames.heardShare`): a voice with drums or an electric guitar
  is a song, strings without drums classical, a piano without drums, voice or strings a solo
  instrument, a jazz band's instruments or a crowd jazz and live, a synthesizer over drums
  with no voice dance, and none of those ambient;
- the deep map's bars, at their meter confidence, only where it is sure (`Phrases.leastMeter`):
  a half-time feel or a tempo doubled by the mids is breaks and bass, the rest dance. Without
  sure bars it says nothing, since rock songs have none either;
- the character the map measured, 0.3: calm and slow is ambient.

A kind under a fifth of the evidence leaves the mix. Nothing in the names tells breaks from
other drums, so that kind comes from the tags and the bars only.

**The one consumer is the drops' lead.** A plan's drops lead, prepared over twice the beats and
hit 1.4 times as hard (ADR 0249), where the tags name a drop-led family, as before, or where
the reading's drop-led kinds hold half its mix. With neither the names nor sure bars the
reading can't make a track drop-led, so a plan from the tags and the first part's map leads its
drops as it did. The preparation the director builds toward a drop eases to its target, so a
reading that changes it when the deep map comes mid-build moves nothing in a frame.

**Read again when the names come.** A track mapped while it plays gets its names with its sound
layers, after its deep map; the director plans again from that map, following the plan before,
and logs "names:" with the reading. A stored map has all of it at once. The log gives the
reading with every plan.

**The corpus.** The manifest gives each track the kinds it is expected to read as, from its
genre and why it is in, the first the most; the understanding report draws the reading of each
map, with no tags, as the corpus keeps none, beside them. It is a report, not a test: the kinds
are hints, as the owner's marks are.

## Consequences

- No stored data changes: the reading is made from the map each time a plan is.
- Whether the weights read the corpus right is the understanding run's reading table; the
  confidences and the fifth are guesses until then.
- The rows' sections and values are words only: the score (99v0e) is their consumer. The events
  but the drop, and six of the values, never had a reader and are gone (plan entry 38 D): the
  loops, the hits' figures and the parts' claims say the same as quantities.
- 6/8 reads as four (ADR 0274), so no kind gates on the meter beyond its confidence.
