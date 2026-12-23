# 0458. Layer returns, and the camera's tier read from the part

- **Date:** 2026-12-19
- **Status:** accepted

## Context

Round 5 of the owner's snapshots (plan entry 3) named moments the director missed: the kick
entering 32 beats into Gravitational Arch's main part (228 s), its drums falling out from 287
to 302 s, the bass line coming in on "Vacuum Boogie" (117 s), the drums back after Shiva's
breakdown (110 s). The map and the director read the pooled low band and the mixed intensity,
which a full mix saturates; the drums' and the bass's layers (`SoundLayers`, ADR 0279) show
each in their strength a second, which only the song strip read. The same round found the
camera cutting a 197 s intro at intensity 0.04 as hard music, as the tier read the track's
hardness alone.

## Decision

- **Layer returns** (`LayerReturns`, in Analysis, beside `BassReturns`): a layer held for 6 s
  under its stretch's most, then up at least 0.3 (about 80 of 255) within 2 s and holding half
  that rise for 4 s; a part that wasn't that strong in the 30 s before (an entry) must hold
  10 s. Read when the plan is laid, from the stored layers, so no map is remade.
- They are planned as bass returns (`SongPlan.layerReturns`) and answered on the same path:
  sized 0.8 to 1 by the rise, above a bass return's 0.35 to 0.7, as the part's own strength is
  surer than the low band's step. In a section of intensity 0.6 or more a light burst comes
  with it, 0.35 of a planned drop's, which resets the burst clock so rule 8 holds the camera
  and the other answers after it as after any burst. None near a planned event (a bar either
  side, or inside its 6 s low stretch) or over a stopped stretch; a bass return within a bar
  of one is dropped, the layer return answering it.
- **The camera's tier reads the part** (`PartReading`): the track's hardness times
  `smooth(energy, 0.3...0.65)`, the energy the map section's intensity times
  `smooth(drums / usual drums, 0.3...0.7)` (usual: the drums layer's upper quartile; no
  gate under 0.1 or with no layer), or with no map the director's 3 s intensity. The tier
  changes as before at a section's start, and also at once when the part crosses up into a
  harder tier, so the cuts start with the kick; it softens only at a section's start. The
  part's traits are one value, made where the camera reads them, for plan entry 4 to widen
  (pace, calm, the other readers of the track's hardness).
- **A rank-1 arrival after a breakdown** is planned on a track with drops too, at
  `lesserSize`, after the gesture budget, so it never shrinks a drop or becomes the top event.
  Since 2026-12-23 any such part is a small drop ([ADR 0527](0527-a-section-starts-on-the-musics-step.md)).

## Alternatives considered

- **A new deep-map moment kind** — rejected: it needs `analysisRevision` raised, remaking every
  map, for a reading the stored layers already give.
- **Lowering `BassReturns`' 0.15 step** — rejected: the low band saturates in a full mix (a
  0.12 step at 228 s), so a lower bar finds swells, not parts.
- **The section's intensity alone for the tier** — rejected: Gravitational Arch's main part
  reads 0.94 from 213.8 s, 14 s before its kick; the drums' layer marks the kick.
- **Re-deciding the tier on every frame** — rejected: a part that dips below the threshold
  for a bar would flip the camera between tiers; softening waits for a section as before.
- **A drop-sized burst on a layer return** — rejected: a return inside a part is a smaller
  moment than a drop, and the drop's look change and move would break the part's look.

## Consequences

- Tracks whose layers were read by Music Understanding (macOS 27) get the returns; others,
  with no drums or bass layer, plan none, as before.
- The 0.3 rise and the held seconds are untested on the named tracks: their maps are in the
  corpus folder, which builders don't read. Check them when the owner next plays them.
