# 0279. The map's voice, drum and bass layers

- **Date:** 2026-12-11
- **Status:** accepted

## Context

ADR 0274 measured two system frameworks in the corpus tool only. SoundAnalysis's classifier
(`.version1`, macOS 12 on) reads a voice where there is one on the hip-hop, pop and sparse
tracks and none on the instrumental ones, but finds only a fifth to a quarter of the voice
under a dense rock mix, at 0.2 to 0.3 s a minute of audio. Music Understanding (macOS 27 on)
gives vocal, drum and bass activity, and finds two to three times SoundAnalysis's voice on the
rock tracks, at about 1.5 s a minute on an M1 Max. Its beats and boundaries disagree with the
deep map's on some tracks, and which is right is not settled. Its amendment put the adopt step
in order: its vocal activity as the map's voice layer, then its drum and bass activity, then
its beats where the deep map has none. Nothing in the deep map gives a voice; its trackers'
kicks, snares and bass notes are onsets on a grid, not whether the drums or the bass play.

## Decision

**The song map carries `layers: SoundLayers?`**, three optional layers, `voice`, `drums` and
`bass`, each with the reader it came from (`SoundLayers.Reader`):

| | macOS 27 and later | macOS 12 to 26 |
|---|---|---|
| voice | Music Understanding, `vocal` | SoundAnalysis, the strongest of its five voice labels |
| drums | Music Understanding, `drum` | absent |
| bass | Music Understanding, `bass` | absent |

A layer is a byte a second of the reader's strength, 0 to 1 (Music Understanding's activity
averaged over the second; SoundAnalysis's score from the window centered nearest the second,
as the corpus tool reads it), and the stretches the reader calls the part present (Music
Understanding's ranges, joined and cut at the track's end; for SoundAnalysis the seconds at or
over 0.3, the gate the corpus measured). A second a value suits the map's frames and the deep
map's dissonance, and the readers give no finer timing that was checked: SoundAnalysis's
windows are a second apart, and Music Understanding's activity at 20 a second was never
compared with a listener. The stretches keep each reader's own idea of presence, which no one
threshold on Music Understanding's activity reproduces (on Teen Spirit its vocal activity
inside its ranges falls to 0.19 and outside them reaches 0.25). About 1.8 kB for ten minutes
of three layers, beside the map's 24 kB and its deep map's.

**Absent is not silent.** A layer no reader on this Mac gives is nil and its key is left out
of the stored map; an instrumental track's voice from SoundAnalysis is a layer of zeros with
no stretches. The deep map's trackers are not turned into a drum or bass layer below macOS 27:
a kick or a bass note on a grid says where hits fall, not whether the part plays, and calling
it the same thing as Music Understanding's activity would be a second meaning under one name.

**Readers by availability.** `LayerReaders` holds one closure for each framework, nil where the
system lacks it; `system` sets Music Understanding's only under `#available(macOS 27, *)`, and
the first present wins. Tests pass written closures, so no test but one, which runs
SoundAnalysis on generated audio, touches a framework. Music Understanding is asked for
`instrumentActivity` alone. It stays weak-linked: its symbols are all `@available(macOS 27,
*)`, so the linker loads it weakly, and the app starts on macOS 12.

**One reading of each framework.** What both the corpus tool and the app read moved down to
`Analysis`: SoundAnalysis's request, its results' collector, the nearest-window rule, the
score's byte and the voice labels with their gate (`SoundLabels`); Music Understanding's run,
its JSON's coders, the decoded shape and its instruments (`MusicUnderstandingJSON`). The app
reads Music Understanding through the same JSON the tool stores, so one decoder, with its
check of each time's flags, reads both; encoding and decoding the activity alone is a small
part of the run. The tool's outputs are byte for byte as before.

**Where it runs.** `SongMapper` starts the reader on a task of its own, at utility priority,
beside the read of the file, so the cost overlaps the map's. When the deep map is made it is
handed to `first`, as the map's first part already is, so a slower reader never delays the
deep map; the whole map, with its layers, is returned when the reader is done.
`SongFollower` already takes a map with a deep map once and the whole later without planning
again, and it keeps a map with layers over the same deep map handed on late without them.

**Stored in two stages.** The map is stored as soon as its deep map is made, its layers not
yet read, and stored again once they are. A track skipped while its layers are read keeps
its stored deep map: the next play uses it at once and runs only the reader. A reader that
fails is logged and the map stored with `layersFailed`, which is neither layers nor "no reader
on this Mac", so the file isn't read again at this revision and the failure is logged once.
`SongMapStore.analysisRevision` is 2, so maps of revision 1 are never found.

**Cancelling stops the reader.** SoundAnalysis's analyzer is kept where the task's cancel
handler reaches it, which calls `cancelAnalysis()`; the analysis then stops within a window
and the reader throws `CancellationError`, not the windows read so far. Music
Understanding's session is cancelled the same way. The readers take turns in the mapper, so
the last track's reader has stopped before the next track's starts, and two never hold a core
each.

**Not taken in this step:** Music Understanding's beats, bars, tempo, key and sections. Its
beats agree with the deep map's on some tracks, sit half a beat off on 08 and 17, and its bars
start on another beat of the deep map's bar on 01, 10, 23 and 26; its boundaries reach more of
the owner's marks only by placing more of them. Until the sheets settle which is right, taking
them would change the director's plan on evidence that cuts both ways. The director reads no
layer yet.

## Consequences

- Every stored map is made again once.
- On a first play the mapper reads the file and runs a framework at once: on this Mac
  SoundAnalysis costs about 0.2 s a minute of audio beside the map. On macOS 27 Music
  Understanding runs about 1.5 s a minute (measured with every analysis on an M1 Max; the
  activity alone is not measured), on the Neural Engine and CPU, longer than the map, so the
  whole map arrives after the deep map there. Neither runs on the audio thread or the main
  thread.
- A track skipped before its layers are read keeps its deep map; only its layers are read
  again on its next play.
- A file a reader fails on has no layers until the next revision.
- The old Mac's SoundAnalysis cost is not measured.
- The benchmark rows of the song's map use no readers, so they measure the map as before.
