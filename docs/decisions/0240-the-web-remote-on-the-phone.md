# 0240. The web remote on the phone: the Mac picker, sliders, places and swipes

- **Date:** 2026-12-05
- **Status:** accepted
- **Amends:** [0215](0215-the-web-remote-page.md) (the strip of Macs is one picker; Browse's
  kinds stay shown at every level) and [0219](0219-the-web-remote-icons-scrubber-and-volume.md)
  (the scrubber's steps, and the receiver slider while the receiver has no volume)

## Context

The owner (2026-12-05), using the remote on an iPhone, asked for: one Mac picker in the header
that opens a menu, the chosen Mac first; a volume slider that drags every time, which often it
didn't, apparently when the Denon receiver was coming and going; no text selection and no
double-tap zoom; every screen keeping its place when the owner comes back to it, such as the
"R" part of Artists after Back; a scrubber that slows with less sideways travel and shows its
speed; and a swipe to go back that feels like iOS's.

## Decision

**The Mac picker.** The header holds one button: the chosen Mac's dot and name, "Auto" while
the page chooses, and a chevron. A tap opens a menu under it: the chosen Mac first, with a
check, then the others in `/api/instances` order (`macMenuOrder` in `logic.js`), each with its
dot and "Pair" or "Offline" where it applies, then Automatic, checked while nothing is picked,
when there's more than one Mac. Picking works as 0215's strip did. A touch outside the menu
closes it. The picker and the menu are drawn again only when what they show changes, since
state events come several times a second and a row replaced under a finger loses its tap.

**Sliders.** On iOS a range input moves only from its thumb, so a touch a few pixels beside it
did nothing. Each slider (position, the app's volume, the receiver's) is now a taller strip
whose range takes no touches; a drag anywhere on the strip moves the value by how far the finger
moved, from where it was. A touch alone changes nothing, so a stray tap can't set the
receiver to its loudest. The state stops moving a slider from the touch, not from its first
move. The receiver says no volume for a moment whenever its connection starts again, and the
slider was disabled then, which ended a drag under the finger; it now keeps the last volume,
dimmed, and stays draggable.

**No selection, no double-tap zoom.** Every element is `user-select: none`, without the long
press callout, and `touch-action: manipulation`, which turns off double-tap zoom; the search
and pairing fields still take text. The viewport sets `maximum-scale=1`, which also stops
Safari zooming in on a focused field.

**Places.** Now Playing, the queue and the search results keep where they were scrolled as they
scroll and get it back when their tab shows again; the queue keeps it across the reloads a
change of queue makes, unless the Mac changed. In Browse each level has its own list element,
kept while the level is in the stack or is the one Back last left: Back shows the level below
as it was, scrolled where it was, without reading it again, and Forward reopens the level Back
left until another level is opened. Each kind's top keeps its place too, for the next time
that kind is chosen. The kinds stay shown at every level, the chosen one marked, so going back
to a top doesn't move the list under it; tapping a kind goes to its top. Back from a level a
search result opened goes back to Search.

**Swipes.** A drag across Browse's list that starts mostly sideways (past 10 pixels, 1.2 times
more across than up or down: `swipeAxis`) goes Back to the right or Forward to the left. The
list follows the finger, with a shadow, over the level it goes to, which moves from 30% to the
left as iOS's does. On release it goes on past half the width or with a flick its way faster
than 0.3 pixels a millisecond, and springs back otherwise (`swipeCommits`). The lists scroll
only up and down (`touch-action: pan-y`), so a scroll cancels the pointer and a swipe never
scrolls. The jump bar and the scrubber don't start one. The whole list swipes, not only its
left edge, since the jump bar is on that edge.

**The scrubber's speed.** The steps are 12, 40 and 80 pixels left of the strip, not 32, 96 and
160, so an eighth of the speed is a short reach for a thumb. The label beside the finger shows
four bars, one fewer per halving, and the speed's name.

## Alternatives considered

- **A native `<select>` for the Macs** — rejected: its options can't hold the state dots, and
  it lists them in a fixed order, not the chosen Mac first.
- **A slider that jumps to the touch** — rejected: a tap on the receiver's slider could set any
  volume at once.
- **`history.pushState` per level, for Safari's own back swipe** — rejected: a web app on the
  home screen has no back swipe, and Safari's swipe shows a picture of the last page, not the
  live list.
- **Rebuilding a level on Back, scrolled to where it was** — rejected: a list read by ranges
  shows placeholders until its ranges come again, and a swipe would have nothing to show under
  the list it moves.

## Consequences

A level kept for Back or Forward isn't read again, so a library change while it waits shows
when it's opened anew; a kind's top is read again each time the kind is chosen. How the swipe
and the sliders feel on the owner's phone is checked by the owner.
