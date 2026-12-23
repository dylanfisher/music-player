# 0524. The drawable last, and even pacing over budget

- **Date:** 2026-12-23
- **Status:** accepted, unproven on screen

## Context

Read right (ADR 0423's amendment), 124 of the owner's 142 long frames were a wait for the
drawable. A frame took its drawable before it encoded anything, so the GPU got none of the frame's
work until the screen gave one back: 1,630 of 4,162 waits over 12 ms at 4M ended with only 1 or 2
frames on the GPU. Apple: "Always acquire a drawable as late as possible; preferably, immediately
before encoding an on-screen render pass"
([Drawables](https://developer.apple.com/library/archive/documentation/3DDrawing/Conceptual/MTLBestPracticesGuide/Drawables.html)).

## Decision

**All of a frame but its last pass is committed, then the drawable is taken, and the last pass
goes on a command buffer of its own** (`FlockFrames.draw`, `FlockRenderer.encodeScene` and
`encodeTone`). Only the last pass draws into the drawable, and one queue runs its buffers in the
order they were committed, so the picture is the same bit for bit (`FlockFramesTests`).

- **The size** is the layer's, read under the lock main resizes it under. A drawable of another
  size, or none, drops the frame.
- **The drawable is still taken first** for 0.5 s after a new size or a dropped frame, so a window
  being resized draws every frame as before; and for a capture, whose blit goes with the frame
  and whose conditions want its wait. The still image and a paused view draw as they did.
- **Frames in flight:** the layer's drawables still hold the frames back, one frame later: a
  frame's scene may be on the GPU while the frames before it hold every drawable, so up to one
  more than before.
- **The GPU's times** add up both buffers' and leave out the gap between them.
- **Latency:** what a frame shows is read at its start, before the wait in either order. The wait
  and the scene's GPU time now run side by side, so from start to screen a frame takes at most
  what it did, and less by the shorter of the two when it waited.
- **The cost,** 4M at 5120x2880, 120 frames each by turns, load 1: GPU 6.44 to 6.47 ms in hard
  music, 5.05 to 5.11 in calm. The CPU's didn't change.
- `VISUALIZER_DRAWABLE_LAST=0 ./scripts/dev` takes it first again; a dump's heading says which.

## Alternatives considered

- **The lock held from the size to the drawable:** main would wait on the encoding to resize.
- **The last pass into a drawable of another size:** it reads the scene's pixels one for one, so a
  frame's edge would be black or cut.
- **`CAMetalDisplayLink`** hands the drawable over with a deadline, from macOS 14 only.

## Consequences

If it works, the owner's next dumps show, against ones with the switch off: waits with 3 or more in
flight at commit where there were 1 or 2; `own gpu` as before; fewer frames of 20 to 37 ms in an
otherwise even stretch, or the same ones with the wait now overlapping the GPU's work and `shown
at` earlier. A long wait that stays, with the frame before up for 16 ms or more, is the screen's.
