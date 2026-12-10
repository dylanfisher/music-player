# 0265. The display stays awake while the visualizer shows

- **Date:** 2026-12-09
- **Status:** accepted

## Context

The owner asked that the display not sleep while the visualizer is on. Nobody touches the keys
while it plays, so the idle timer would blank it mid-song. `SleepAssertion` already wraps the
IOKit assertion for UPnP ([ADR 0197](0197-staying-awake-while-a-renderer-plays.md)), but it
lived in `UPnPOutput`, which a feature must not pull in for one type.

## Decision

`SleepAssertion` and its stand-in calls moved to their own core module, `SleepAssertion`, and
take a `SleepAssertionKind`: `.systemIdle` (UPnP, unchanged) or `.displayIdle`
(`kIOPMAssertPreventUserIdleDisplaySleep`, which keeps the Mac awake too). `Visualizer` holds a
display assertion through `DisplayAwake` while its window is open, not minimized and not fully
occluded, the same state `VisualizerWindow.update()` already hands the view. The test stand-in
`FakeSleepAssertions` moved to `Fixtures` so both modules' tests share it.

## Consequences

An assertion is held only while the window is seen, so a covered or minimized visualizer lets the
display sleep as usual. Closing the window releases it.
