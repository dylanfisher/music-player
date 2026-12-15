# 0373. No camera punch on a kick

- **Date:** 2026-12-14
- **Status:** accepted; changes the default of ADR 0246's camera punch

## Context

Phase 99. After the snare's shear was removed (ADR 0370), the owner said: "we cant have
anything that looks like the super quick and obvious lens style adjustment. the whole idea is
particles getting pushed around, and we don't want it looking like a cheap effect on top of
that". The camera punch is one more: each kick narrowed the field of view by about 6%, rising
in 40 to 100 ms and falling over 0.15 to 0.4 s.

## Decision

Beat camera punch (`Tune.cameraPunch`) defaults to 0, so no kick changes the field of view
unless someone raises the lever. A test sets the field of view's punch from the lever's default
and asserts it is unchanged.

## What stays

The lever, its range 0 to 0.2, its place in the director's orchestration and the code path
(`FlockRendererUniforms` into `CameraRig`). The thump, the kick wave and the light pulse are
untouched.
