# 0382. The mirror and the walls seen from outside on loud music

- **Date:** 2026-12-15
- **Status:** accepted

## Context

The owner's stills of the mirror's planes (ADR 0351) and the tunnel's walls (ADR 0352) on the
hard track (06) at 12 s showed the figure cut by the frame: the planes a lit band across the
top half, the walls a stretch at the right edge, the rest of the frame black. Measured with
`FigureInFrame` (`Note17Stills`, `figure.tsv`), the share of the form's outline inside the
frame was 0.86 for the mirror and 0.60 for the walls, spanning 1.31 and 2.76 frame heights.

Both showings on that seed drew the inside view (the mirror's among the strands becomes inside,
since it isn't a curve). A field form's inside and among views stand inside the form only as
calm comes in; on music that isn't calm, `View.radii(calm:)` stands them at the view along the
form, 1.1 of its radii, which its comment calls outside. For a curve it is. The mirror's planes
are discs 1.1 radii across and the walls run 1.3 radii along their axis each way, so at 1.1
radii the camera stood inside their reach (the treatment counted it 0.55 of the way in) and the
frame showed the stretch nearest it. This is the cause ADR 0302's fix round found for the knot.

## Decision

**A form that reaches past the view along it stands at the oblique view's radii, 1.5, when its
inside view meets music that isn't calm** (`ShapeKind.standsPastAlong`: the mirror and the
walls). Calm music still takes the inside view in, as the owner passed it on calm music; the
other views and the other forms are unchanged.

Stills in `.build/item11/framing/` (`before/`, `after/`), 06 at 12 and 30 s, seed 3619455446:

| frame | inside | span | offset | lit |
|---|---|---|---|---|
| mirror 12 s, before | 0.86 | 1.31 | 0.14 | 0.172 |
| mirror 12 s, after | 0.98 | 0.88 | 0.11 | 0.434 |
| mirror 30 s, before | 0.55 | 2.37 | 0.24 | 0.382 |
| mirror 30 s, after | 0.80 | 1.39 | 0.19 | 0.380 |
| walls 12 s, before | 0.60 | 2.76 | 0.13 | 0.149 |
| walls 12 s, after | 0.84 | 1.39 | 0.11 | 0.120 |
| walls 30 s, before | 0.46 | 4.27 | 0.33 | 0.422 |
| walls 30 s, after | 0.66 | 1.74 | 0.25 | 0.304 |

## Alternatives considered

- **Reading them whole** (`organicWhole`), as the knot and the strip are: one view, outside at
  1.9 radii, on any music. It drops the inside view the owner passed on calm music.
- **The outside radii for every form's loud inside view:** moves the sphere, the torus, the
  galaxy and the nova, which stand outside at 1.1 already.

## Consequences

- The frame's lit share falls where the form now fills less of the frame (the walls at 30 s,
  0.42 to 0.30); the figure is whole where it was a stretch.
- The walls at 12 s are framed now but still barely gathered: 6% of the flock within a tenth
  of a radius of their guide and 17% within a quarter, against 31% and 61% at 30 s, before and
  after alike. That is the walls' forces before 06's drop, not the framing, and stays open.
- `ShapeOrganicCameraTests.aFormReachingPastTheViewAlongIsSeenFromOutsideItOnLoudMusic` holds
  the inside view on loud music for the mirror, the tunnel and the sphere.
