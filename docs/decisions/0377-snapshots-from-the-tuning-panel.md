# 0377. Snapshots from the tuning panel

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Item 22 of phase 99's build order in [plan.md](../plan.md), the owner's request: while
watching the visualizer, keep the moment, with the settings, the look, the camera and a
screenshot, and a note of what worked or didn't, so that "review the latest snapshots" in an
agent finds them all. The marks (ADR 0274) record when the music changed, not what the
picture was; Copy Settings records the values, not the frame or the director's state; a
screen capture records the frame and nothing behind it.

## Decision

**Take Snapshot (K)** in the tuning panel's transport row, and **K** in the visualizer's
window, in a development build only. It pauses the song through the app's own Pause command,
keeps the next frame drawn, then asks for a note in a box over the visualizer's window, the
frame beside it, with **Save** and **Cancel**. Cancel writes nothing; neither starts the song
again. A snapshot saved says where in the director's log; one that fails to be taken or saved
shows why in a box, never only in the log.

**Only a development build takes them, and not under `--home`**, as the marks: the App hands
the visualizer the snapshots' folder only in a debug build started without `--home`. Anywhere
else the panel has no button and K says so in the director's log.

**The folder is `~/Library/Application Support/MusicPlayerDev/visualizer-snapshots/`**, beside
the corpus and the marks (ADR 0273, ADR 0274), outside the repository, every watched folder and
the sync folder. Each snapshot is a new folder named by the local time it was taken, to the
second (`2026-12-15T14-30-05`), with `-2`, `-3` and on after a name already there. The folder is
made with `mkdir`, which fails on a name already there, so no save ever writes into another's;
a folder whose files didn't both write is removed, so a reader never finds half a snapshot.
Saves run on one serial queue, off the main thread.

**`frame.png` is the frame drawn when K was pressed, before the box opens.** A capture waits in
the frames' inputs for the next frame drawn to the screen; that frame's tone pass also draws
into a target of its own at SDR, as a clip's second picture does (`FlockRenderer.secondTone`,
ADR 0273), which the GPU copies to a buffer; off the frames' thread it is drawn into 8-bit
Display P3 and written as a PNG at the drawable's size. Reading the drawable itself would need
the layer's `framebufferOnly` off, which costs every frame. The second tone at SDR has no room
for the HDR accents, so it never changes whether the screen's frame draws them: nothing the
screen shows changes. On an HDR screen the PNG is that frame mapped for SDR, as the clips' SDR
picture and `--snapshot-of visualizer` are.

**`snapshot.json`** (`VisualizerSnapshot`) holds the note; the time, with its offset; the
commit; the track's path, artist and title and the seconds into it; every tuning parameter
with its value, its default and whether the owner moved it, as Copy Settings writes them; and
what the frames held at the frame kept, in four groups of fields:

- `look`: the look on screen and the change that brought it (`LookStatus`): formation,
  palette, brightness law, camera move, orbs, why it came and how far it has eased in.
- `directed`: everything the director gave the frame (`Direction`): the field takeover's form,
  the look's shapes and their blend, the palette's colors, the ambience, the camera's cut.
- `camera`: the rig's pose (the camera's orientation and distance, the field of view, the aim,
  the view-projection), the rig, and with the director on the cuts' shot, the running sequence
  (its pattern is the row in force), the eased move, the stutter, the calm path, the tier and
  the cuts' frame.
- `reading`: the director's trace (`DirectorTrace`: intensity, the character with its calm, the
  tempo, the leads and the cast), the plan's section with its kind and intensity, and the
  track's reading.

**The fields are read by reflection** (`SnapshotValue.fields`): each name is a path of stored
properties as the source spells them, so a field added to one of those types is recorded
without a list to keep up, and a rename shows in the next snapshot rather than leaving a stale
name. A number that isn't finite is its text; an enum is its case, its payload under it. With
the director off, `look`, `directed` and `reading` are null. No camera move is held as a kind
(`ShotMove.Kind` is only a row of its table), so the move is its parts: the tween, the stutter
and the cuts' frame.

**The commit** is the `MusicPlayerCommit` key `scripts/bundle` writes into the bundle's
Info.plist, `git rev-parse HEAD` with `-dirty` when tracked files differ from it; the app reads
the key, never git. A build `scripts/bundle` didn't make has none, and the JSON leaves it out.

**`./scripts/visualizer-snapshots [<count>] [--since <date>]`** lists them newest first: the
time, the track and the time into it, the note, and the PNG's and JSON's paths. "Review the
latest snapshots" is that and a read of each.

**Amended 2026-12-17: a reviewed list.** The owner asked that a review never read a snapshot
twice. `--unreviewed` lists the snapshots not on `reviewed.txt` in the folder, and
`--mark <name>...` appends a snapshot's folder name to it once the review of it is written up,
in `docs/plan.md` or to the owner. The list is the script's only write; a snapshot is never
changed. "Review the latest snapshots" is `--unreviewed`, a read of each, the write-up, then
`--mark`.

## Alternatives considered

- **Read the drawable.** A copy of it needs `framebufferOnly` off on the layer, which changes
  how every drawable is allocated, or a toggle of it around one frame, which no test covers.
- **Draw an extra frame offscreen.** A frame with no step starts the trails' average over
  (`encodeFrame`), so the PNG would lack the trails on screen, and the next frame on screen
  would too.
- **A hand-written list of fields.** It would be a second copy of the director's state that
  rots as the types change.

## Consequences

The tests write to temporary folders: the JSON's round trip, a folder never reused, Cancel
writing nothing, and K pausing the song with a Save leaving both files, on a frame drawn by a
link the test ticks. The frame's capture is judged on one real snapshot. A snapshot's JSON is
about 50 KB, most of it the directed values.
