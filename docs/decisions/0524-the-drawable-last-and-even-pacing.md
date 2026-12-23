# 0524. The drawable last, and even pacing over budget

- **Date:** 2026-12-23
- **Status:** accepted, unproven on screen

## Context

Read right (ADR 0423's amendment), 124 of the owner's 142 long frames waited for the drawable. A
frame took it before encoding, so the GPU sat with none of the frame's work. Apple: "Always acquire
a drawable as late as possible"
([Drawables](https://developer.apple.com/library/archive/documentation/3DDrawing/Conceptual/MTLBestPracticesGuide/Drawables.html)).
And a GPU over budget, 11.8 ms at 4M, showed frames 7 and 20 ms apart by turns.

## Decision

**All of a frame but its last pass is committed, then the drawable is taken, and the last pass goes
on a command buffer of its own** (`FlockFrames.draw`). The picture is the same bit for bit.

- **The size** is the layer's, read under main's resize lock; a drawable of another, or none, drops
  the frame. For 0.5 s after either the drawable is taken first, so a resize draws every frame; so
  too for a capture. The still image and a paused view draw as they did.
- **In flight:** the drawables still hold frames back, with one more scene on the GPU than before.
- **Latency:** a frame reads its music at its start, before the wait in either order. The wait and
  the scene's GPU time now overlap, so start to screen is no longer, and shorter when it waited.
- **Cost,** 4M at 5120x2880, load 1: 0.03 ms of GPU in hard music, 0.06 in calm.

**Over budget, frames are held an even interval apart** (`FramePacer`), by their own GPU time.

- **When:** an average over 1.15 refreshes for 1.5 s, or 1.0 on an adaptive display. Just over a
  refresh, one frame in seven misses, and half the rate would be worse. Eight frames in a row under
  0.9 of a refresh let go.
- **A try:** an idle GPU lowers its clock, so a held rate would keep itself. After 5 s the full rate
  is tried for 20 frames, then after twice as long each time it fails, to 40 s.
- **How long:** whole refreshes; on an adaptive display the window fills, "the highest rate your app
  can do so evenly" ([WWDC21 10147](https://developer.apple.com/videos/play/wwdc2021/10147/)).
  `present(_:afterMinimumDuration:)` (macOS 10.15.4) holds the frame before, and on a fixed display
  a tick in between starts no frame. With Halve particles when late on, nothing is held.

`VISUALIZER_DRAWABLE_LAST=0` and `VISUALIZER_EVEN_PACING=0` before `./scripts/dev` switch either
off; a dump's heading says which are on.

## Alternatives considered

- **The lock held from the size to the drawable:** main would wait on the encoding to resize.
- **`CAMetalDisplayLink`:** macOS 14 only.
- **Two frames in flight:** simulated, the same turns at 11.8 ms. Two drawables, taken first, even
  them but drop frames of 7.2 ms that fit.

## Consequences

If the first works, dumps against ones with it off show waits with 3 or more in flight where there
were 1 or 2, and fewer lone frames of 20 to 37 ms. A long wait that stays, `the one before up` 16 ms
or more, is the screen's. If the second works: `frames held 16.7 ms apart` after 1.5 s over budget
(the average and a tenth on an adaptive display), then frames of that length, each up as long, waits
near 0, and `frames back at the display's rate` once it fits or for 0.3 s at a try. Wrong would be a
hold while `own gpu` is under 8.3, or holds by turns within seconds.
