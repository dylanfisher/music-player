@AGENTS.md

<!-- Claude Code-specific notes only. Everything shared with other agents
     belongs in AGENTS.md above, which this file imports. -->

- Permission allowlist lives in `.claude/settings.json`.
- **Secondary Mac (`mbp2021`):** When reachable over the network, `mbp2021` (M1-era Apple Silicon)
  is useful for offloading work that would otherwise contend for the primary Mac's GPU:
  - Running a second parallel agent or branch that executes `VisualizerTests`.
  - Running heavy GPU jobs (full `./scripts/check` with `.soak` tests, `VISUALIZER_CLIP=1`,
    `VISUALIZER_TRACK=1`, `VISUALIZER_PERF=1`) while keeping the primary Mac free for fast
    inner-loop edits.
  - Checking visualizer frame times and shaders on slower Apple Silicon hardware.
  - Not worth offloading a single agent's fast edit-test loop: local incremental builds (~3–4 s)
    and `--changed` runs (~36 s) on the primary Mac are faster than syncing and running remotely.
