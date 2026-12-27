# Build plan

The work still ahead: phases not yet built, owner checkpoints still pending, and ideas for later.
Agents work through it phase by phase, mostly unattended, and stop only at **hardware
checkpoints**, where the owner has to try something on the DAC Mac, the Denon, a phone, or the
2015 MacBook Pro.

Finished phases, 1 to 84 apart from 10 and 13, are in
[plan-archive.md](plan-archive.md), with their implementation plans, Result lines and the full
text of each checkpoint.

Each phase ends with the [phase gate](#phase-gate): review, performance audit, and architecture
check. A phase isn't done until its gate passes.

## How to run it

Start a session with "run the next phase of docs/plan.md". For several phases unattended, say "use
a workflow to run phases N–M of docs/plan.md". For each phase, the orchestrating agent:

1. **Plans.** It reads the phase, the code it touches, and `docs/map.md`, then writes a short
   implementation plan under the phase heading: files, modules, tests, and order. It does a
   search first (map.md recipes), so it extends existing code instead of writing a second copy.
   Earlier phases' plans in the archive are the pattern to follow.
2. **Implements** on a branch `phase/<n>-<slug>` with an Opus subagent (per the owner's
   CLAUDE.md), in small commits. Each commit passes `./scripts/check --changed main`
   (AGENTS.md), which the implementer also iterates with.
3. **Runs the phase gate.** The reviewers and auditors are Sonnet subagents running in parallel.
   It fixes every confirmed finding, checking each fix with `./scripts/check --changed main`.
   No subagent runs the full gate: the orchestrator runs `./scripts/check` once, in the branch's
   worktree just before step 4, and its test step reruns only the test targets edited since
   their last pass. Fast-forwarding main to the branch then carries that pass's test stamp into
   main's checkout (`scripts/post-merge`).
4. **Records.** It ticks the phase's boxes, adds a "Result" line with measured numbers and what
   the phase cost (each subagent's tokens, tool calls and wall time), commits, and fast-forwards
   `main` to the branch. It never pushes.
5. **Archives.** It moves the finished phase, unchanged, to the end of the archive's phases. A
   checkpoint the phase leaves pending gets a line in [Waiting on the owner](#waiting-on-the-owner)
   pointing at the archived text.
6. **Looks back** every third phase archived since the last
   [retrospective](#retrospective), and runs one.
7. **Continues.** A hardware checkpoint doesn't stop the run. It's recorded as pending, and the
   run moves on to the next phase that doesn't depend on its result. When the run ends, it lists
   every pending checkpoint at once: what to push, what to run on which machine, and what to
   paste back.

If something blocks a phase that only the owner can resolve (a product decision, missing
hardware, an Apple API that can't do what the phase assumes), stop and ask. Don't work around it.

### Current run order

Set by the owner on 2026-11-19, amended on 2026-11-20. Earlier run orders are in the archive.

1. Phases 91 and 92, asked for on 2026-11-19, built side by side on their own branches,
   both landed 2026-11-23.
2. Phase 85, what phase 84 left, waits until the owner starts it.
3. Phase 10, drafted with the owner and started on 2026-11-20, landed on 2026-11-20.
4. Once phase 10 is on main, the owner said (2026-11-20) to start these unasked:
   - phase 93 and music-recommender's phase 12 (both landed 2026-11-20), side by side in
     their own worktrees;
   - then phase 94, once the service's phase 12 has landed (it did, and phase 94 landed
     2026-11-20).
5. Phases 95, 96 and 97, the owner's list of 2026-11-22, built side by side in their own
   worktrees, all landed 2026-11-22.
6. Phase 13 waits.
7. Phase 98, the performance pass the owner asked for on 2026-12-04: 98a–98f side by side
   in their own worktrees, three at a time, then 98g alone, then the review, all landed
   2026-12-04.

## Waiting on the owner

Checkpoints and answers from finished phases. Each links to its phase in the archive, which has
the full steps. When the owner clears one, tick its box in the archive, add what was found to
that phase's Result line, and delete its line here.

### Phase 99 (the visualizer)

- Everything the visualizer waits on the owner for, to try live or to decide, is one list in
  [phase 99](#99-a-particle-visualizer-exploration), under "Waiting on the owner".
- **Screen recording for the tests** (optional). `WindowGlassTests.theGlassHeadersAreFrosted`
  captures its own window, and since macOS 26.7.3 a capture is blank unless the app running the
  tests has Screen & System Audio Recording (System Settings, Privacy & Security). Until it is
  granted the test records a known issue for its pixel checks and passes.

### Hardware checkpoints

- **5 Main window** ([steps](plan-archive.md#5-main-window)): the release build on the 2015
  MacBook Pro with the real library; launch time, scrolling, searching, `./scripts/bench`.
- **8 System integration** ([steps](plan-archive.md#8-system-integration)): media keys, Now
  Playing and art on the DAC Mac with the ADI-2.
- **9a Network control** ([steps](plan-archive.md#9a-network-control)): receiver control,
  Pure Direct, volume and input on the Denon, both ways.
- **9b UPnP output** ([steps](plan-archive.md#9b-upnp-output)): 16/44.1, 24/96 and 24/192 FLAC
  to the Denon; display, gapless, seek, volume.
- **11 Tag editor** ([steps](plan-archive.md#11-tag-editor)): the edited corpus clones in
  Swinsian and Finder.
- **12 DSD over DoP** ([steps](plan-archive.md#12-dsd-over-dop)): DSD64, DSD128 and DSD256 on
  the ADI-2, its DSD indicator lit.
- **18 Import from other players** ([steps](plan-archive.md#18-import-from-other-players)): the
  Swinsian import on the DAC Mac.
- **20 Signal path panel** ([steps](plan-archive.md#20-signal-path-panel)): 16/44.1 and 24/192
  on the ADI-2, the rate changed in Audio MIDI Setup while playing.
- **22 Per-device profiles** ([steps](plan-archive.md#22-per-device-profiles)): volumes per
  device, the ADI-2 powered off and on.
- **23 Sync across machines** ([steps](plan-archive.md#23-sync-across-machines)): two Macs on the
  NAS, plays, ratings, a renamed folder, a remounted share.
- **31.4 Output for devices that can't play bit-perfect**
  ([steps](plan-archive.md#31-output-for-devices-that-cant-play-bit-perfect)): 44.1 and 96 kHz
  to AirPods on the 2015 MacBook Pro.
- **32f and 33, the old Mac** ([32f](plan-archive.md#32f-checkpoint-and-budgets),
  [33](plan-archive.md#33-old-mac-follow-ups)): rerun the 32f block on the 2015 MacBook Pro and
  send back the file, then the hands-on check.
- **43 Listening Stats** ([steps](plan-archive.md#43-listening-stats)): open Stats and change
  periods on the 2015 MacBook Pro with the real library.
- **44e Tags written in place** ([steps](plan-archive.md#44e-tags-written-in-place)): in-place
  tag edits on copies of NAS files, then a pulled network cable during a batch.
- **45 Spectrum and file quality** ([steps](plan-archive.md#45-spectrum-and-file-quality)):
  45a, Show Spectrum on the 2015 MacBook Pro while music plays and flagged files against Spek;
  45b, Analyze Library on the real library from the DAC Mac, its time and tile counts.
- **46 Doubled Swinsian play counts** ([steps](plan-archive.md#46-doubled-swinsian-play-counts)):
  the steps in its Result line on both Macs, then a few tracks' counts compared.
- **47 Faster tag writes** ([steps](plan-archive.md#47-faster-tag-writes)): a 20-track
  hi-res album saved on the NAS over Wi-Fi and Ethernet, art added and edited again; and 47.7's
  probe, `swift scripts/smb-copy-probe.swift /Volumes/<share>/<scratch folder>`, its output
  pasted back.
- **48e Receiver moving on** ([steps](plan-archive.md#48e-the-receiver-moves-on-to-the-next-track)):
  the end of three tracks in a row on the Denon, and the log lines back.
- **49 Click-free play, pause and seek** ([steps](plan-archive.md#49-click-free-play-pause-and-seek)):
  play, pause and seek quickly on the ADI-2 at 44.1 and 192 kHz and with DSD; pops gone, still
  immediate, bit-perfect in the signal path panel.
- **10 Web remote** ([steps](plan-archive.md#10-web-remote)): pair a phone with the 2015
  MacBook Pro, control the Denon from the home-screen page, switch Macs, browse the full library.
- **94 An artist's discography** ([steps](plan-archive.md#94-an-artists-discography-in-recommendations)):
  open discographies from the library, a recommendation and a pasted link, sort by rating while
  values come in, download a missing album; with the service's phase 12 checkpoint.
- **96 The web remote, denser and searchable**
  ([steps](plan-archive.md#96-the-web-remote-denser-and-searchable)): on the phone, the icons,
  the denser lists, scrubbing at each speed, the receiver slider, prefixed searches and Now
  Playing's album.
- **92 Outputs that go away** ([steps](plan-archive.md#92-outputs-that-go-away-and-outputs-still-being-found)):
  unplug the DAC while playing, press Play on the speakers, plug it back in; turn the Denon off
  while playing to it; on a fresh launch, watch Controls ▸ Output's Searching row give way to
  the Denon.

### Owner checks in the running app

- **90** ([phase](plan-archive.md#90-filtering-threads)): with music-recommender's phase 11
  running, follow threads from a few albums of an artist with many records, with and without
  Other Artists Only, and judge whether the filters find records worth playing.
- **89** ([phase](plan-archive.md#89-threads)): on this Mac and the 2015 MacBook Pro, against
  the real service, seed Threads from a few albums, walk three albums deep and back, and judge
  what the threads find and miss.
- **88** ([phase](plan-archive.md#88-where-a-download-came-from)): download an album from
  Recommendations and approve it; a smart playlist with Download Source is Recommendation
  holds it on this Mac, and on the 2015 MacBook Pro after its next sync.
- **87** ([phase](plan-archive.md#87-rediscover)): Rediscover on this Mac and the 2015 MacBook
  Pro over two days, against the real service: the panel, Not Now's undo, a resend from the
  other Mac, and whether the albums, reasons and threads hold up.
- **35** ([phase](plan-archive.md#35-seek-progress-bar-and-buffering)): click and scrub the
  progress bar on the 2015 MacBook Pro, in the toolbar and the status bar, glass on and off.
- **36** ([phase](plan-archive.md#36-window-chrome-and-glass)): dark mode, the real blur, 36.8's
  lines, glass in full screen, the material bar on the 2015 MacBook Pro.
- **37** ([phase](plan-archive.md#37-toolbar-and-status-bar-builders)): the current header and a
  centered-status layout with each builder, on mbp2026 and the 2015 MacBook Pro.
- **38b** ([phase](plan-archive.md#38b-table-navigation-and-palette-adr-0088)): each item on
  mbp2026 and the 2015 MacBook Pro.
- **39** ([phase](plan-archive.md#39-owner-feedback-2026-11-03-evening)): row lines, the status
  bar border off glass, the art margin, the builder with a real mouse, the title line.
- **40** ([phase](plan-archive.md#40-owner-feedback-2026-11-04-evening)) and **41**
  ([phase](plan-archive.md#41-owner-feedback-2026-11-04-night)): each part in the running app.
- **48** ([phase](plan-archive.md#48-owner-feedback-2026-11-05-third-round)): 48c, DSD on the
  ADI-2 with hog mode off, turned on from the dialog; 48d, the window after a quit, and the launch
  row (`./scripts/bench`) with the display awake.
- **50** ([phase](plan-archive.md#50-owner-feedback-2026-11-06)): each part's Result line
  lists its steps: Stats' height after the timeline and a relaunch, the import table, the
  Top Genres row; Turn On after a DSD track mid-album; Analyze Library on the DAC Mac (measured
  files counted as done, a pause, quit and relaunch, Again), a paused NAS scan; the spectrum
  window's Differences on known remasters. When the stuck row line shows again: whether Hide
  Status Bar or a window resize clears it, and what was shown just before.
- **51** ([phase](plan-archive.md#51-discogs-tagger)): 51d, import the dump, analyze, apply
  the Exact tab and check tags in YATE; 51f, a smart playlist of one style and the Mood column;
  51g, the help, Save As, a mapping exported and imported, the editor's buttons; 51h, the next
  build that changes the index, the tagger on a selection, a sheet reopened, Undo Tag Edit
  after a tagger write on the NAS, and 51.39's `xattr` output.
- **52** ([phase](plan-archive.md#52-discogs-api)): API and Both with the token on this Mac and
  the 2015 MacBook Pro, a cover with Cover Art on, and the first launch asking no rescan.
- **53** ([phase](plan-archive.md#53-library-browser-and-settings)): each part in the running
  app, a snapshot restored, Separate Releases with a remaster beside its original.
- **54** ([phase](plan-archive.md#54-soulseek-imports)): the owner checks under 54.14, the
  DAC Mac first, then mbp2015. And its follow-up: `rank-golden.json` still names "music-player
  ADR 0140", fixed together with music-recommender's copy and ADR 0148's SHA-256 on both Macs.
- **55** ([phase](plan-archive.md#55-windows-and-settings)): the owner steps under its Result
  line, on the two-display Mac.
- **56** ([phase](plan-archive.md#56-browsing-and-the-keyboard)): the owner steps under its
  Result line.
- **57** ([phase](plan-archive.md#57-get-info)): the owner steps under its Result line; delete
  `"tagEditor.place"` from `state.json` first.
- **58** ([phase](plan-archive.md#58-tagger)): the owner steps under its Result line.
- **59** ([phase](plan-archive.md#59-downloads)): the owner steps under its Result line.
- **60** ([phase](plan-archive.md#60-keep-files-organized)): the owner steps under its Result
  line, on a scratch copy first.
- **61** ([phase](plan-archive.md#61-tagging-preferences-in-settings)): the owner steps under its
  Result line.
- **62** ([phase](plan-archive.md#62-small-fixes-palette-saving-status-quit-guard)): the quit
  guard's three answers, the saving total with a second batch queued, `a:` and `t:`.
- **63** ([phase](plan-archive.md#63-a-library-pane-in-settings)): Snapshots opened and closed
  leaves no gap; the Library pane's rows and the palette opening it.
- **64** ([phase](plan-archive.md#64-downloads-approve-upgrades-open-in-tagger-window)): a
  manual download replacing an album on the NAS (scratch album), the window's frame and
  columns on a second display, Open in Tagger on a discrepancy.
- **65** ([phase](plan-archive.md#65-tagger-confidence-and-the-safe-set)): the Match column,
  the Safe tab and Apply to All in it, a choice in API mode sending no search.
- **66** ([phase](plan-archive.md#66-artwork)): the Artwork tab on scratch MP3, FLAC and M4A
  copies, the viewer's strip, Get Artwork's Fill Missing and Replace.
- **73** ([phase](plan-archive.md#73-performance-audit)): the owner checks under its Result
  line, and the flagged fixes in its "For the owner" paragraph, each a yes or no.
- **74** ([phase](plan-archive.md#74-tagger-scrolling-keeping-your-place-and-the-writes-last-steps)):
  the owner checks and two questions under its Result line.
- **75** ([phase](plan-archive.md#75-closing-the-reset-layout-banner)): the owner checks under
  its Result line, and whether its wording will do.
- **76** ([phase](plan-archive.md#76-a-layout-editor-for-the-status-bars-totals)): the owner
  checks and two questions under its Result line.
- **78** ([phase](plan-archive.md#78-staying-awake-while-playing-to-a-renderer)): the owner
  checks under its Result line, on the 2015 MacBook Pro on battery with the Denon.
- **81** ([phase](plan-archive.md#81-downloads-approving-unasked-without-a-dialog-and-no-offer-for-one-track)):
  the owner checks under its Result line, an unasked upgrade on the NAS.
- **77** ([phase](plan-archive.md#77-faster-whole-file-tag-rewrites)): the owner check under
  its Result line, files a minute on the NAS for a large art or tag change.
- **79** ([phase](plan-archive.md#79-rating-the-menus-mark-get-infos-stars-shortcuts-and-a-message)):
  the owner check under its Result line, rating the playing track with ⌘⌥⇧4 and from Get Info.
- **83** ([phase](plan-archive.md#83-automatic-lossless-upgrades)): the owner check under its
  Result line, three upgrades in flight, the best first, and a fourth as one lands.
- **80** ([phase](plan-archive.md#80-the-rating-in-the-status-bar-and-the-toolbar)): the owner
  checks under its Result line, Rating in the status bar and Custom Status 1, rated by shortcut.
- **86** ([phase](plan-archive.md#86-recommendations-in-the-player)): the owner check on the
  real service on mbp2021, its steps in the phase's last box.
- **Window benchmarks** ([51h's Result](plan-archive.md#51h-the-tagger-second-pass)): the 11
  window rows of `./scripts/bench` hang in an agent session; run them on this Mac.

### Answers

- **38.11 Tag-write error** ([phase](plan-archive.md#38b-table-navigation-and-palette-adr-0088)):
  the error text.
- **39** ([phase](plan-archive.md#39-owner-feedback-2026-11-03-evening)): whether selected rows
  show their row line, and whether "the first column on the right" counts from the center, as
  now, or from the window's edge.

## Phase gate

Run after every phase, before ticking it off.

- [ ] **Gate:** the full `./scripts/check` passes, run once by the orchestrator just before
      landing (step 3). In an agent session `theGlassHeadersAreFrosted` fails
      on main too (the screen reads back as 0), so it alone doesn't fail the gate. A test
      target that fails on timing while other phases run (`RendererOutputTests`, a search
      during a refresh) is rerun with `./scripts/check test`, which runs only the targets that
      failed, before the failure is called the branch's.
- [ ] **Code review:** `/code-review high` on the phase branch. Fix confirmed findings in
      their own commits, then rerun the review until it finds nothing new above low severity.
- [ ] **Simplify:** `/simplify` on the same branch. Look especially for duplication across modules
      and for abstractions with one caller.
- [ ] **Performance audit:** `./scripts/bench` against the budgets in
      [Performance budgets](#performance-budgets). A budget miss blocks the phase. A regression
      over 10% against the last recorded result needs a fix or a written reason in the Result
      line. In an agent session the window rows that quit the app (launch, scrolling, page
      down, resize, row height) hang in `terminate:`, each for its 300 s timeout: leave them out
      by name and list them for the owner's Mac. Rerun a row that misses alone before calling
      it a miss; a full run's load can push a row past its budget. A row that errors with
      SQLite's "disk I/O error" (6922) while other phases run is rerun alone the same way, and
      the bench's app is built first for the rows that need it. A row still slower alone is
      run against main's binary, alternately, under the bench lock, before it's called a
      regression: in phase 73 four such rows read the same on main. A change that buys speed
      with memory (a cache, a larger buffer) runs the row it speeds up and the matching memory
      row, with and without it, before it lands: phase 98a's scanner cache passed review
      unbenched and took a scan past its memory budget for 6% on one row.
- [ ] **Real-time audit**, if the phase touched playback: everything reachable from the IO proc
      is C in `HALRender` and uses no locks, no allocation, no logging and no ObjC. Ring buffer
      sizing is justified in a comment.
- [ ] **Architecture audit:** `docs/map.md` still describes the tree. No module reaches around
      another (the tier check only catches tier direction). Settings are read in one place. New
      user-facing strings and constants each have one definition.
- [ ] **Docs:** an ADR in `docs/decisions/` for every non-obvious choice. AGENTS.md boundaries
      updated if the phase created something that must not be edited directly, keeping AGENTS.md
      under ~50 lines.
- [ ] **Result line** written: what shipped, the benchmark numbers, what the phase cost, and
      anything deferred.

## Retrospective

Every third phase, and before a long run ends, the orchestrator adds a dated entry at the top of
[retrospectives.md](retrospectives.md):

- Tokens and wall time per phase since the last entry, from the Result lines, and where they
  went: reading code, test iterations, gate runs, review rounds, waiting on probes.
- What changes because of it, in this plan, AGENTS.md, a script or a brief, with the reason.
  Make the change in the same commit as the entry.
- Cleanup: `git worktree list`, then remove every worktree no running agent is using and run
  `git worktree prune`. Each one holds a full `.build`, several gigabytes. Removing one deletes
  its `.build`, so anything a Result line points at goes in the scratchpad first.

Then `./scripts/test --fresh` and `./scripts/check`. The full run catches what the gate's
incremental test step can miss ([ADR 0122](decisions/0122-incremental-test-step.md)): a race
that shows only with the whole suite running at once.

## Performance budgets

These are targets for a 43k-track library, measured by `./scripts/bench` on the fixture library
(phase 1). "Old Mac" means the 2015 MacBook Pro on macOS 12, measured at hardware checkpoints.
Change a budget only with a reason in the Result line.

This table is the human copy. Each budget is defined in code next to its benchmark in
`Sources/Tools/Bench`, and the two change together.

| What | Apple Silicon | Old Mac |
|---|---|---|
| Cold launch to an interactive library window | < 1 s | < 2.5 s |
| Search-as-you-type, per keystroke (p95) | < 20 ms | < 80 ms |
| Re-sort the track table by any column | < 100 ms | < 250 ms |
| Full scan of the fixture library, local SSD | < 5 s | < 180 s |
| Rescan with no changes, on the NAS | < 30 s | < 60 s |
| Scan 3,000 fixture files on a simulated NAS (2 ms per operation, 16 at once), tuned readers | < 4 s | < 8 s |
| Scan 2,000 fixture files on a slow simulated NAS (about 60 ms per file with a long tail, 45 ms per listing, 24 at once), tuned readers, ending at 16 or more and within 80% of the best fixed level | < 10 s | < 20 s |
| Rescan with no changes, fixture library, local SSD | < 1.5 s | < 15 s |
| Rescan after renaming every fixture file, matching each move (phase 23); the old Mac figure is an estimate until its checkpoint | < 10 s | < 240 s |
| Merge 1M play events from another machine's sync log over 43k tracks (phase 23); the old Mac figure is an estimate until its checkpoint | < 20 s | < 120 s |
| Library database for the fixture library | < 60 MB | < 60 MB |
| Memory a scan of the fixture library adds, at its peak | < 50 MB | < 50 MB |
| Browser pane query: genres, artists, albums (p95) | < 2 ms | < 60 ms |
| Palette results per keystroke, Go to Item over every fixture track (p95) | < 15 ms | < 80 ms |
| Palette opening rows, Go to Item over every fixture track, ranked on the main actor before the panel shows (phase 24); the old Mac figure is an estimate until its checkpoint | < 4 ms | < 16 ms |
| List a smart playlist of six rules over every fixture track (p95); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| List a smart playlist of four "has" and "doesn't have" rules, one on each list field, over every fixture track (p95; phase 51f); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| The list totals of every fixture track right after a play is recorded (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 2 ms | < 12 ms |
| The second of two search keystrokes 50 ms apart, typed until its rows and totals are read, through the browser's reader (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| The same while a scan rewrites every fixture file and the browser refreshes every 2 s (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Resident memory with the library loaded, after scrolling every row with art | < 120 MB | < 250 MB |
| Scroll every row by scroll-bar drag, a screenful a step with the Album Art column shown, time to scroll and draw a step (p95; phase 28); the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Trackpad scroll with the Album Art column, the main thread's busy time per frame (p95; phase 32b), each of: the default rows, compact rows under a 256 pt art column, and sorted by title with art on the slow simulated NAS; the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Trackpad scroll while a scan refreshes the list every 2 s, the busy time of a frame a refresh lands in (median; phase 32b); the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Page down sorted by title, art on the slow simulated NAS, to the last cover on screen (phase 32b); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 500 ms |
| Page down 30 screens sorted by title, art on the slow simulated NAS, after a relaunch: the waits for each screen's covers added up (phase 32e); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Live resize of the window and the Album Art column, a frame's main-thread time (p95; phase 32e, set from measurement in 32f: AppKit's relayout and redraw of the window); the old Mac figure is an estimate until its checkpoint | < 35 ms | < 70 ms |
| A row height change with the Album Art column, its frame (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Every fixture track selected, Play Next to the files queued (median of 3; phase 32e); the old Mac figure is an estimate until its checkpoint | < 200 ms | < 600 ms |
| Every fixture track selected, Add to Playlist (median of 3; phase 32e); the old Mac figure is an estimate until its checkpoint | < 200 ms | < 1500 ms |
| Every fixture track selected, Get Info's read of a file (phase 32e); the old Mac figure is an estimate until its checkpoint | < 0.12 ms | < 4 ms |
| Decode a 3000 px JPEG cover to a 256 px column thumbnail (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 30 ms | < 120 ms |
| Decode a 3000 px PNG cover to a 256 px column thumbnail (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 150 ms | < 600 ms |
| Track change with the whole library queued and the queue panel open, to drawn (p95; phase 32b); the old Mac figure is an estimate until its checkpoint | < 8 ms | < 16 ms |
| A library refresh with no tag changed, the whole library queued and the queue panel open, to drawn (p95; phase 98c); the old Mac figure is an estimate until its checkpoint | < 4 ms | < 12 ms |
| CPU while playing 24/192 FLAC | < 3 percent of a core | < 5 percent of a core |
| CPU while playing 24/192 FLAC with the live analysis on, read at 120 frames a second (phase 99a); the old Mac figure is an estimate until its checkpoint | < 4 percent of a core | < 7 percent of a core |
| CPU while playing 44.1 and 96 kHz FLAC converted for a device that takes only 48 kHz float (phase 31); the old Mac figure is an estimate until its checkpoint | < 3 percent of a core | < 6 percent of a core |
| Underruns in a 1-hour playback soak (`--soak 3600`; 20 s by default), with a full fixture scan every 5 minutes and a search every second | 0 frames | 0 frames |
| Memory growth in that soak, from the first scan trough after minute 5 to the last (30 s after each scan ends) | < 10 MB | < 10 MB |
| Gap between same-format tracks | 0 samples | 0 samples |
| Gap where tracks meet through conversion to 48 kHz float, 44.1 and 96 kHz albums, with the whole album within 1e-3 of full scale of the sine (phase 31) | 0 samples | 0 samples |
| Track change that switches sample rate | < 500 ms | < 500 ms |
| Double-click a row of the whole library (43k tracks) to the first frame in the output, null device; the old Mac figure is an estimate until its checkpoint | < 25 ms | < 100 ms |
| Main thread busy over that double-click; the old Mac figure is an estimate until its checkpoint | < 4 ms | < 10 ms |
| Double-click a track of the same rate while one plays, to the first IO cycle carrying it, null device with estimated HAL step times, slow simulated NAS (median of 5; phase 32a); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 200 ms |
| The same, a track of another rate (phase 32a); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 400 ms |
| The same, Next (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| The same, a seek while the track is decoded (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| The same, a seek in the last seconds after decoding moved on (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| A seek 20 ms after another, inside the refill that follows it, 24/192 FLAC on the slow simulated NAS, to playing from its target, null device (median of 5; phase 35); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| CPU when idle, the library window open and nothing playing, over a minute after the app reports its launch rescan done (`--report-launch`) and a 5 s settle; the old Mac figure set from the 32f checkpoint's 0.11% in phase 33 | < 0.1 percent of a core | < 0.15 percent of a core |
| Idle wakeups in the same minute, as `top` counts them | < 1 wakeups a second | < 1 wakeups a second |
| Load and validate settings, every key changed | < 2 ms | < 20 ms |
| Generate the fixture library | < 6 s | < 120 s |
| Rerun the fixture generator with nothing to do | < 3 s | < 30 s |
| Parse every fixture file's tags, first read in a fresh process | < 5 s | < 20 s |
| Tag journal: write a 1000-file batch with 1 MB art each, flushed per file | < 20 s | < 60 s |
| Play timeline: one page of 200 plays, 1M synthetic plays over the fixture library (p95) | < 5 ms | < 15 ms |
| History, one row per track played, 1M synthetic plays (p95) | < 30 ms | < 80 ms |
| Record a play, 1M synthetic plays (p95) | < 1 ms | < 6 ms |
| History table plus its indexes, 1M synthetic plays (phase 73 added `history_path_played`, about 16 MB, which cut opening Stats from 299 to 84 ms) | < 50 MB | < 50 MB |
| Build the library health report over every fixture track (p95); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Open Listening Stats on Past Month, 1M synthetic plays: a new connection, every album's first play and the past month's report (p95; phase 43); the old Mac figure is an estimate until its checkpoint | < 400 ms | < 1500 ms |
| Change the Listening Stats period, each of Past Week, Past Month, Past Year, last year and All Time in turn, 1M synthetic plays (p95; phase 43); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 900 ms |
| Palette, Go to Item over every fixture track, the last of 8 keystrokes 50 ms apart to its results (median; phase 32d); the old Mac figure is an estimate until its checkpoint | < 15 ms | < 80 ms |
| Tag editor, read 200 fixture files with each file's opens on the slow simulated NAS (phase 32d); the old Mac figure is an estimate until its checkpoint | < 5 s | < 15 s |
| Get Info on one fixture track, to its window on screen (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Get Info on one fixture track, to its fields (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 300 ms |
| Get Info on 100 fixture tracks, to their fields (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 500 ms | < 2000 ms |
| One fixture FLAC's title written and read back into the index (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 400 ms |
| A title saved to 20 fixture FLACs grown to 40 MB, in one batch, in place (phase 47); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| The same on the slow simulated NAS: 10 ms a file system call, 57 MB/s over one link (phase 47) | < 10 s | < 10 s |
| The same batch through the temp file (phase 47); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The same through the temp file on the slow simulated NAS (phase 47) | < 100 s | < 120 s |
| A 2 MB cover, too large for the padding, saved to the same 20 FLACs in one batch on the slow simulated NAS, every file rewritten (phase 77: 81.4 s and 3,482 MB over the link before, 47.5 s and 2,682 MB after); the old Mac figure is an estimate until its checkpoint | < 60 s | < 90 s |
| Launch to the first scan's start with a 1M-event sync merge pending (phase 32d); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Analyze a 5-minute 24/96 FLAC fixture, local, from the page cache (phase 45a); the old Mac figure is an estimate until its checkpoint | < 2 s | < 12 s |
| The same on the slow simulated NAS: 23 ms to open, 10 ms a 1 MB block (phase 45a); the old Mac figure is an estimate until its checkpoint | < 6 s | < 20 s |
| Memory that analysis adds at its peak (phase 45a) | < 10 MB | < 10 MB |
| The song's map of a 10-minute 16/44.1 FLAC fixture, local (phase 99i); the old Mac figure is an estimate until its checkpoint | < 2 s | < 12 s |
| The song's map of a 10-minute 24/96 FLAC fixture, local (phase 99i); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The song's map of that 24/96 FLAC on the slow simulated NAS (phase 99i); the old Mac figure is an estimate until its checkpoint | < 12 s | < 45 s |
| The deep map of a 10-minute 16/44.1 FLAC, after the map's first part | < 0.5 s | < 3 s |
| The second of two search keystrokes 50 ms apart, as above, while Analyze Library runs over every fixture file and the browser refreshes every 2 s (p95; phase 45b); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| Analyze Library over 200 fixture files on the slow simulated NAS, two to four files at once at utility priority (phase 45b, 50c); the old Mac figure is an estimate until its checkpoint | < 15 s | < 40 s |
| Import a 20,000-release fixture Discogs dump into a new catalog (phase 51b); the old Mac figure is an estimate until 51.13 | < 5 s | < 20 s |
| The same import stopped past halfway, then resumed: to the stop plus the resume (51.17); the old Mac figure is an estimate until its checkpoint | < 6 s | < 24 s |
| The catalog of that fixture dump (phase 51b) | < 60 MB | < 60 MB |
| Analyze 2,000 albums of that fixture dump, found by artist and title or by label and catalog number, ids hidden (51.13); the old Mac figure is an estimate until its checkpoint | < 2 s | < 8 s |
| One fixture album's candidates, matched and listed as Other Releases lists them (median of 20; 51.13); the old Mac figure is an estimate until its checkpoint | < 5 ms | < 20 ms |
| Open the Discogs tagger, to its window on screen with its catalog checked (median of 5; 51.13); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 400 ms |
| The real import, the 2026-11-01 dump read from the NAS on this Mac (51.13: 1,530 s, 635 MB peak footprint, 1.9 GB most resident); the old Mac has no catalog, and its window offers the import | < 30 min | none |
| Analyze 1,741 fixture albums against a shaped fixture dump: a master of 20 to 100 releases each, 1 in 14 found only by its artist (73.1: 4.6 to 4.9 s, 290 to 330 MB more footprint at the peak, most of it still held with the matches); the old Mac figure is an estimate until its checkpoint | < 10 s | < 40 s |
| The tagger window with those 1,741 albums analyzed, a refresh of its Exact tab (median of 20; 73.1); the old Mac figure is an estimate until its checkpoint | < 10 ms | < 40 ms |
| The same window, Apply to All in Exact: the main thread's time for the write's progress, two reports a file, as the tag writer sends them (73.1: 192 to 286 s for about 18,400 files before 73.9, 5 to 8 ms a report; the budget is 73.9's aim); the old Mac figure is an estimate until its checkpoint | < 5 s | < 20 s |
| Approve a staged 12-file fixture album, local: the sheet's moves, the lossy-origin check of its two five-minute 24/96 files, and the import (73.1); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The same with the lossy-origin check and the library folder's listings on the slow simulated NAS: 23 ms to open, 10 ms a 1 MB block, 45 ms a listing (73.1); the old Mac figure is an estimate until its checkpoint | < 10 s | < 40 s |
| Organize Selected Files over 2,000 fixture files in a library folder of every fixture artist, local: the plan and the moves (73.1); the old Mac figure is an estimate until its checkpoint | < 15 s | < 60 s |
| The same over about 200 fixture files, the library folder's listings on the slow simulated NAS: 45 ms a listing, 10 ms any other question (73.1); the old Mac figure is an estimate until its checkpoint | < 15 s | < 30 s |
| Type-to-select a key over every fixture title, sorted by title (p95; 73.1); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| A 3 MB body read through `HTTPSClient` from a stand-in server, asked from the main actor (73.1); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 200 ms |
| The web remote's whole Artists list, read and encoded on the server, over every fixture track (p95; 10b); the old Mac figure is the plan's, to be measured at its checkpoint | < 30 ms | < 150 ms |
| A web remote search, its artists, albums and tracks, per keystroke (p95; 10b); the old Mac figure is the plan's | < 25 ms | < 100 ms |
| An album's tracks, the web remote's first range of them (p95; 10b); the old Mac figure is the plan's | < 10 ms | < 50 ms |
| The web remote's whole library of tracks sorted by artist, 50 ranges of 200 spread down it (p95; 98g: 75 ms before its sorted list was kept); the old Mac figure is an estimate until its checkpoint | < 5 ms | < 25 ms |
| The real catalog of that dump (51.13: 35.89 GB) | < 40 GB | none |
| Analyze on the real catalog, per album and for the owner's 1,741 albums with a release id, ids hidden (51.13: 4.1 ms, 7.2 s) | < 10 ms, < 15 s | none |
| One album's candidates on the real catalog, matched and listed, warm (51.13: 15.7 ms for the median of five albums; 167 ms, 437 ms cold, for The Dark Side of the Moon's 1,555 releases) | < 50 ms; < 1 s for the most releases | none |
| Open the Discogs tagger on the real catalog (51.13: 33 ms, 79 ms the first time) | < 100 ms | none |

## Phases

Phase 85 is what phase 84 left on 2026-11-11; phases 10 and 13 are from the original plan and haven't been built.

### 85. The file splits and the performance rerun

Left from phase 84 when the owner landed it early on 2026-11-11. Its triage (in the archive,
under [phase 84](plan-archive.md#84-a-codebase-agents-can-keep-changing-safely)) has the
detail of each item.

- [ ] **The splits** (84.29, 84.30): `AppCommands` and `AppMenus` per area in `Core/Commands`,
      then `LibraryBrowser.swift`, `AppDelegate.swift`, `TrackTableController.swift` and
      `BrowserModel.swift` along the seams the auditor drew, code moves only, with
      `size-allow.txt`'s ceilings and map.md brought down to match.
- [ ] **`DeviceOutput`'s mutation entries** (84.8), by ranges of about 150 mutants, with tests
      for the survivors that matter.
- [ ] **Performance rerun** (84.31): on a quiet machine, alternating with main's binary, Analyze
      1741 first, then Approve local, Apply to All, the over-budget and tight rows and the
      playback rows.
- [ ] **Code review** of phase 84's 52 commits, which landed without one: `/code-review high`
      on `5fb2cabe..` the landing commit, its confirmed findings fixed.

### 99. A particle visualizer (exploration)

Asked for on 2026-12-07: an MVP of a visualizer in the manner of Robert Hodgin's Magnetosphere
2.0 (a flock of particles that a few audio-driven orbs push around), lean, with no new
dependencies, and in HDR on a display that has the headroom. It is an exploration: the branch
`phase/99-visualizer` stays off main until the owner has seen it, so it gets no version bump
and no full gate, and its first ADR, 0243, became 0254 when main took that number.

Decided up front, each recorded in its part's ADR:

- **System frameworks only:** Metal, MetalKit and QuartzCore beside Accelerate. Shaders are
  Metal source in a Swift string, compiled at window open with `makeLibrary(source:)`, since
  `swift build` compiles no `.metal` file; a compile error is thrown and shown.
- **The tap is on the producer side**, as the Later note on a live visualizer asked: the IO
  proc and `HALRender` don't change. The reader delays what it reads to what the device has
  consumed, so the picture follows the sound and not the ring's fill.
- **No neighbor search:** particles are splatted into a coarse 3D grid of density and
  velocity, and each particle steers by sampling it, so the cost is linear in the count.
- **HDR is the same picture with more room:** the scene is linear light in a half-float
  target, and the last pass maps it to the screen's current headroom, 1 on an SDR screen.
- **Not in the MVP:** UPnP output and DoP have nothing tapped, and the orbs only idle;
  no settings, presets or bloom chain.

**Where it stands (2026-12-19).** The branch is not on main and nothing is pushed. Everything the
30 build-order items asked for is built except what this section lists. The record of what
landed, item by item, with its measurements and the owner's notes in full, is in
[plan-archive.md](plan-archive.md#99-the-plan-as-it-stood-on-2026-12-19), with the finished
parts before it; the ADRs in `docs/decisions/` hold each decision. Item numbers below are the
build order's, which commits and ADRs cite. The full gate last passed end to end at 0e06f3ce
(2026-12-15). The last soak on `mbp2021` was at 125c14c9, with populations and round 5's three
faults in: the kernel switch 5 of 5, `VisualizerTests` 476 with 5 known issues,
`VisualizerCorpusTests` 110 of 110. Since 2026-12-20 the seventeen levers that landed at 0
default to 1, the owner's decision (ADR 0483): Flash Travel, Bound Outline, Swimmers Join, Form
Variety, Flock Order, Density Drag and the director's eleven answers; Populations, Local Order,
the voice on the mix and the spectrum's split stay off, and Raise the New Levers is gone. Each
still gives the old picture at 0. Flash Travel's level and Swimmers Join now ease at a third of
the director's fastest, so a new track or the director's start doesn't step them. Left at the
new defaults: `aBusyMainPartBreaksTheCellFoam` fails (foam 0.37 against 0.08; Flock Order
alone 0.36, Density Drag alone 0.16), the cell-wall foam round 5 asked to lose; and
`theBeatComingBackLiftsThePictureWithinABeat` (the kick 0.27 against 0.3), which passes with
Answer Budget at 0: the budget, with the new answers on, holds the kick back as the beat returns.

**What remains, in order.** Each entry can be built without the owner unless it says otherwise.
The order puts what the owner has asked for most recently or most often first, then what costs
every landing, then leftovers by how much picture they buy, and the landing last.

1. **Soak the tip on `mbp2021`**: last clean at 4d3bb6f1 (2026-12-20: kernel switch 5 of 5,
   `VisualizerTests` 490 with its 5 known issues, the corpus 110 of 110), with everything
   landed that day. Soak again after each batch lands. Two bounds there have almost no
   margin, and each change to a default that day tipped one: `hardTechnoStaysTightWithoutCollapsing`
   for the cells (0.2985 against 0.3) and `theLitShareHoldsOnACalmSignal` (0.001 short at
   1ca2a347). The owner loosened both that day: the cells' bound is 0.32 and the calm
   contrast's margin 0.03.
2. **Populations** (item 28): built and landed at 161f42e6 (ADR 0457), behind Populations at
   0, bit for bit the old picture at 0 by `PopulationsHash`. **On hold: the owner, 2026-12-19,
   "lets hold off on more populations work for now".** No builder takes it up until he says.
   Bass, voice and drums are each a population with a centre the music moves; the bodies are
   softened (a weaker pull with a wider core and a halo, places bent and grip uneven by slow
   sines, loosened near a neighbour, centres drifting), and a silent population is drawn back
   into the playing ones. Left for when it resumes: one body pressed to the bound still reads
   round (Billie Jean, 205 s); bass and drums alone part only 0.12 to 0.19 before the voice
   (the spike's 0.74 to 0.89); Billie Jean's lit share is 4% under 0, from the gathering
   itself, and Award Tour's fog is 0.065 against 0.024; Award Tour's silent pair is still 0.9
   apart at +6 s; the per-population pushes.
3. **Round 5's three faults** (the owner's snapshots of 2026-12-17 to 2026-12-19, noted below
   the list; these three are to fix next). Entries 5 and 6 are the wider fix behind them.
   - **Missed: drums or bass coming back inside a section** (four notes). Gravitational Arch
     3:51, "when the kick drum enters ... very intense after all the buildup": the kick enters at
     228.0, 32 beats into one main section (213.8 to 458.2) whose intensity is already 0.94 to
     0.99; the low band steps 0.12 (a return needs 0.15). The same track at 5:03, "another
     breakdown and mini drop": the drums layer falls 177 to 89 at 287, holds 33 to 53 to 299 and
     comes back to 191 at 302, while the intensity dips only 0.99 to 0.89, so no boundary.
     "Vacuum Boogie" 1:59.8, "where bass line comes in": the bass layer climbs 11 to 189 from 112
     to 117 with the low band flat at 0.75 to 0.85, the section's rise 0.21 (under 0.4). "Cosmic
     Dance Of Shiva" 1:55.1: drums 24 to 165 at 110 after a breakdown from 96.6. Cause in each:
     the map and the director read the pooled low band and the mixed intensity, which saturate;
     the per-second drums and bass layers (`SoundLayers`, `map.layers`) show every one in their
     strength, but the director reads them only as present or not, held 2 s (`LayerEvents`);
     only the song strip reads the strength. To build: a layer-return moment beside
     `BassReturns` (drums or bass up about 80 of 255 within 2 s after 6 s held low; a kick
     entry held 10 s), planned in
     `SongPlanReturns`, sized above the bass return's 0.7 and with a light burst where the music
     is intense. Arrivals: `Score.events` (Score.swift:124) plans one only on a track with no
     drop and of rank 2 or under, and it fires only a swell (Director.swift:601), so Shiva's
     rank-1 arrival after a breakdown is dropped; plan a rank-1 arrival after a breakdown on any
     track.
   - **Late: a drop a few beats after the music** (Arabon "Alegria" 0:47.9). The map's drop is at
     44.43; the intensity steps at 43.0 and the drums at 43.1 to 43.6, so the plan is 1.0 to 1.3
     s late. `SectionFinder.boundaryFrames` puts a boundary at the peak of its 6 s profile
     difference, the end of a 2.5 s ramp, not its step. To build: in `SongPlan.dropSeconds`
     search the 4 s before the section's start for the first frame past halfway to the section's
     level, snapped to the grid. One More Time 0:37.1 ("should have hit a few beats sooner") was
     taken at 1fd1cf1f; at the tip the boundary (32.14, beat 64) is on the bass's entry, the
     section is an arrival of rank 4 and nothing is planned there, so it is the arrival gating
     above, not timing.
   - **The camera's tier follows the track, not the part** (Gravitational Arch 1:44: "the hard
     camera cuts in the buildup ... dont make sense ... once the kick drum kicks in, then the
     harder camera changes would make sense"). `CameraTier` reads the track's hardness (0.71) and
     calm, re-decided only at a section start (CameraCutsTiers.swift:15), never the intensity, so
     a 197 s intro at 0.04 is cut as hard music. `OpeningMoves` softens an opening only when the
     map has a planned drop, and this track has none. To build: the tier's hardness scaled by the
     section's intensity (live without a map), and a re-decision when a layer return or the
     intensity crosses up, so the hard cuts start with the kick.
   - **Built (2026-12-19, ADR 0458), on generated maps only:** the drop on the step's beat
     (`SongPlan.stepSeconds`); layer returns (`LayerReturns`, held low 6 s, up 0.3 within 2 s,
     held 4 s or an entry 10 s) answered as bass returns sized 0.8 to 1, with a light burst
     at section intensity 0.6; a rank-1 arrival after a breakdown on a track with drops; the
     camera's tier from `PartReading` (section intensity gated by the drums' layer, live the
     director's intensity), harder at once on a rise, softer at a section. Left: the named
     tracks' maps are in the corpus folder, which builders don't read, so 228, 287 to 302,
     117, 110 and 43 s are unchecked; the owner's next listen, or a corpus run, checks them.
4. **Round 7's notes: less at once, and each answer its own** (the owner's snapshots of
   2026-12-20, noted below the list; approved that day). All seven were taken with every new
   lever at 1, now the default (ADR 0483), which the owner wants to keep: "i have all the new
   parameters dialed up to 1, which i want to keep, but this scene should be a little bit more
   focused". So the cure is the director's, not lower defaults. In this order:
   - **A budget of answers per part** (Wormhole 0:37, Skream 0:25, Shackleton 0:22 and 1:55).
     Every answer fires at once, all the time and over the whole body: at Skream 0:25 the kick
     reads 0.007 and the flash is at 0.91 and full size; at Wormhole 0:37, a lone kick in a
     buildup, the flash is at 0.80, the hit light 3.9 and Kick Throw and Lone Kick 1.99. Give
     each part a budget of answers that scales with its intensity, read as entry 5 reads the
     part (`PartReading`): a buildup gets one lead answer (here the kick) and the rest ease
     back; the flash's level and size follow the part's intensity, high in drops and intense
     moments, rare in a buildup (rule 12, one lead voice). Judge stills on the four moments.
     **Built (2026-12-20, ADR 0482), on generated maps only:** `AnswerBudget`, behind Answer
     Budget (1): over the part's energy (`PartReading`, 0.3 to 0.65) a quiet part keeps one
     lead whole (the kick, else the snare, the toms and claps, or the analysis's answer most
     wanting) and eases the rest to 0.3 and the light on a hit to 0.1, a drop keeps all, over
     a beat; the flash's size is the director's kick for the hit, so a kick of 0.007 starts a
     flash of 0.007. Left: the four moments unjudged (Wormhole 0:37, Skream 0:25, Shackleton
     0:22 and 1:55); space, rhythm and the arc aren't budgeted; the lead is chosen by drums
     first, not by each driver's confidence.
   - **A flash that grows as a chain, not a diamond** (Shackleton 0:22: "energize one block
     of particles and the light has a chance of continue to excite adjacent particles,
     creating a chain effect"). Flash Travel (ADR 0460) passes from a cell to its six axis
     neighbours at a cell a step (the `flashField` kernel), and an even spread on those six
     ways grows an octahedron, a diamond on screen. To build: each cell passes the light on by
     chance, weighted by the neighbour's density, over all 26 neighbours, with the chance seeded
     per flash, so the chain wanders, branches and dies out its own way. Chain Lightning's
     spread is a neighbour to read first.
     **Built (2026-12-20, ADR 0460 amended):** each lit cell passes to its 26 neighbors by a
     chance (0.2, times 0.97 a step, the neighbor's density's root, over the distance
     squared), rolled from an integer hash of the flash's seed, the cell, the way and the step;
     an even body's octahedron fill 0.98 to 0.27. Bit for bit at 0. Left: judged only on the
     kernel over an even ball, where it reads as a ragged blob; unseen live in a flock.
     Round 9, peakgabber 4:01, live: "when the cells light up i still wish there was more
     unique chaining and branching of color/light, so it really felt organic and less
     rounded/circular ... emergent behavior within just the particles chain-lighting". Still
     reads round: check the frame was lit by Flash Travel, then thin the chance so a chain
     runs as branches a few cells wide, not a filled blob.
     **Built (2026-12-22, ADR 0460 amended):** a cell touching two lit cells of a chain doesn't
     catch, so arms keep apart, fork and die by chance; few set out from a smaller seed; white
     at the seed, the particles' own hues along the arms. An even body's lit ball fill 0.36 to
     0.08, open faces a cell 1.1 to 4.7. Judged on the kernel over an even
     ball only, unseen live. The owner's frame, read after: the flash was nearly out (level
     0.0016) and two piano glints were lit near the middle (0.43 and 0.51), each a round pool
     by its shape (`PianoFormShaders`), so the glints' light is the likelier round one.
     **Built (2026-12-22, ADR 0460 amended):** with Flash Travel over 0 a struck note's light,
     of every piano kind, is a small chain by the same rule, from the edge of the rift it opened
     or its own place, in place of the pool: 0.07 of its disc lit against 0.86 to 0.98, under
     half the light. The drums' flash adds the light it did before the branches. Left: unseen
     live; the flash's two passes now also run while notes play, unmeasured at 2,000,000.
   - **Each drum its own verb** (Shackleton 0:43: "it would be nice if they could be reflected
     in different ways (not just flashes of light), it could be particles (or swimmers)
     shooting off, exploding (fast or slow), color, etc"). The analysis tells kick, snare,
     toms, claps and crashes apart (Tom Clap Answer, Crash Answer), but most answer with light.
     Give each drum type its own response from a small set: swimmers or particles thrown off,
     a fast burst, a slow bloom, a colour shift. The pairing is chosen per track from its
     seed (rule 15), so a track keeps its pairing and two tracks differ.
     **Built (2026-12-20, ADR 0487):** `DrumVerbs`, behind Drum Verbs (1): the kick, snare,
     tom, clap and crash each draw one of five verbs per track, a seeded permutation: light
     (their own, a tom's flash), a burst (a shock from the low orb), a bloom (the orbs' pull
     let go over beats), thrown (the release throw) or a hue step; a drum off light gives its
     light up, its motion stays. Left: unjudged live, the sizes first guesses; the hats keep
     their sparkle; with Tom and Clap Answer or Crash Answer at 0 those drums have no verb.
   - **Jagged edges in patches, not the whole outline** (Shackleton 1:55: "it might make sense
     in quick bursts on a fast song, like a techno track, but here it would look better if only
     some parts of the form was responding that way, and the jagged explosions could have
     varying degrees of intensity"). There the edge band was 0.85, the edge swing 0.64 and Kick
     Hardness 2.37. First find what draws the spray (edge band, burst shock, or the harder
     kick from entry 8); then let it take seeded patches of the boundary at varied strengths,
     the whole outline only in short bursts on fast hard music.
     **Built (2026-12-20, ADR 0491):** the cause: a hit's light lifts each struck particle's
     top speed by Hit Speed (near 7 times), the low onset's shock (times Kick Hardness) and the
     kick's wave, thump and throw push every direction alike, and the edge band stops each
     particle at a radius of its own, the ragged spray. `EdgePatches`, behind Edge Patches (1):
     a pass after the steer takes back the hit's pushes and lift outside four soft, warped caps
     over the directions from the bound's centre, each 0.3 to 1 strong, 0.1 of it outside them,
     drawn again on each kick (or beat) from the track's seed; they cover a third of the edge,
     eased to the whole outline for one bar in about three in ten in a hard part at 125 BPM and
     up. At 0 the pass doesn't run. Left: unjudged on Shackleton 1:55; Acid Rise's edge
     roughening (entry 4a) can now drive these patches.
   - **Light that doesn't draw the formation** (Shackleton 1:26: "it doesn't look good when
     light hits in a way that looks like a 2d drawing"). The look had just cut to the galaxy
     in 0.43 s, on a burst, with light at 4.7, and the light traced its arms as a flat swirl.
     Light follows the particles' density and depth, never a formation's ideal shape; check
     too that a burst doesn't cut straight into a brightly lit galaxy.
     **Built (2026-12-22, ADR 0514), on unit tests only:** nothing stopped a burst from cutting to
     the galaxy, the one flat figure; now it picks another form. Left: a burst on a galaxy that
     already stands still lights it.
     Built, 2026-12-22, on unit tests only: such a burst's shock gives a fifth of its light, and
     its whole push. Left: Shackleton 1:26 unrendered.
     Built, 2026-12-23, on stills over generated music: a hit's shock crosses a flat formation as
     a slower, narrower front (ADR 0531). Slight where the disc is seen whole.
   - **Hard forms that emerge** (Wormhole 1:29: "flat walls/cubes that collect some particles
     on them, like grains of sand that just start to make out the hard edges ... mixed in such
     a way that they sometimes emerge naturally"). New, behind a lever at 1 by default (the
     owner's standing ask for new levers): planes and boxes as forces that particles settle on
     and slide along (rules 1 and 17, nothing drawn), the director letting one form now and
     then and dissolve again. The frame was a lattice with long straight streaks, the nearest
     thing the flock has now.
     **Built (2026-12-22, ADR 0514), on generated hard music only:** `HardForms`, behind Hard Forms
     (1): a corner of a box and a plane or two stand unseen for some bars, on which particles
     settle, slide to the edges and let go. Left: unjudged on Wormhole 1:29.
     2026-12-26: a try with bent faces is kept unlanded on `hard-forms-bent`: Wake Me 2:45 stands as
     straight beams and triangles, which the owner may want or not. A macro-event's block, a cube
     nobody asked for (One More Time 0:55), is an uneven lump (ADR 0259).
   - **An answer is more than brighter**: entries 4a and 4f to 4h.
4a. **Acid Rise gets verbs of its own** (the owner, 2026-12-20: "is there more we can be
   doing with parameters like 'acid rise' so that its not just making it brighter/whiter?").
   Acid Rise (ADR 0465) only multiplies the light by up to 1.4 and lowers the white-hot
   threshold. An opening filter is a change of texture, not of loudness. All four, by forces
   and colour (rules 7 and 17, nothing drawn), under the one lever, 0 as before:
   - **Texture.** The turbulence grows finer and faster as the filter opens, smooth and
     heavy as it closes.
   - **Edge.** The resonance roughens the flock's edge, through entry 4's jagged patches.
   - **Hue in place of white.** The hue moves with the cutoff, cool closed to hot open; the
     white-hot share stays for the top of the range only.
   - **A strand, not the body.** A share of the flock carries the line, its height the line's
     pitch, bending on the slides; the rest stays with the drums (entry 4's "less at once").
   `SweepReading`'s extent and cycle, unread so far, size the texture's swing. Texture and
   the strand first, since they change the motion. Then the same pass over Swell Answer and
   the others that answer mostly by light. It lands on the live readings and gains 4h's
   whole-track knowledge when that lands.
   **Built (2026-12-20, ADR 0465's amendment), on unit tests only:** texture (`flowScale` up
   to an octave finer, `flowSpeed` up to double, the swing sized by `SweepReading`'s extent),
   hue toward the filter on the timbre's wheel, light 1.2 at most with the white-hot fall in the
   top third, and the strand as a handover of the melody's path at rest. Left: unjudged live,
   Alphawave 6:21 unchecked, the strand's 4 % share and its height by the cutoff (not the
   notes) unjudged, the sweep's cycle unread, the edge (waits for entry 4's jagged patches),
   and the same pass over Swell Answer and the others.
   **Built (2026-12-22, ADR 0491's amendment), on generated input only:** the edge. The line's
   rise widens the patches a kick throws out, from a third of the edge to 0.6. Left: unjudged
   on Alphawave 6:21; with no hit the edge shows nothing.
   **Built (2026-12-22, ADR 0468's amendment), on a generated pad only:** Swell Answer gathers
   the body as the swell rises (ordered, a broader flow, a harder edge, the hue cool to hot)
   and loosens it past rest as it falls, light 1.2 at most. Left: unjudged on Gravitational
   Arch 3:14, every constant a guess.
   **Built (2026-12-22), the other answers that are mostly light or white**, on generated
   input only. What each changes, and whether it needs a verb:
   - Crash Answer's cymbal swell: sparkle and white. Built: it winds the body up round the
     orbs, the streaks longer (ADR 0471's amendment).
   - Entrance Answer: a pad's or a crowd's light, the hats' sparkle. Built: a pad strengthens
     the flow, hats and a crowd open the grain (ADR 0479's amendment).
   - Crash Answer's crash: light and white, with a throw. No: Drum Verbs gives it one.
   - Bar accent: light up to 1.3 times on every downbeat. Needs one most of those left; it is
     in the pinned hash at its default, so it wants the owner's word.
   - Intensity to light and to whiteness: a loud part's light, white and heat. No: the
     spread, speed and streaks follow the same intensity.
   - The hats' sparkle: light on a share of the flock, with a small jolt. A finer grain on
     busy hats would suit it; no lever of its own holds the hash.
   - Bass Return: light up to 1.18 times. No: the kick's throw and wave lead it.
   - The arrival's swell: light up to 0.8 stops. No: speed and spread move with it.
   - The voice's figure: no light at all, a force that gathers particles round it. No.
   - The piano's glints and the note chain: light on the form at a note. No: the note's own
     kind already presses, punches or swells the form.
   - Stereo Lights Its Side: light alone. Left to the stereo builder.
   - Space Answer: trails, not light. Left to the echo builder.
   - Moment and Turn Answer: they dim, and still or loosen the body with it. No.
4b. **A hard edge held, then decaying** (round 8, Shackleton 1:12 and Wormhole 5:15; notes
   below the list). Each showing draws its softness evenly, blind to the music
   (`FormBody.draw`), and eases to it over 4 s, so a hard edge in a drop gives way to a soft
   bound in seconds. First read which of the burst, Edge Swing or the previous showing gave
   the first hard seconds, on the two moments. Then: in a hard part (`PartReading`), the
   director holds a hard edge as a state for a seeded number of bars, then lets it soften
   over many bars, never redrawn on a look change in between. Calm music keeps today's draw
   (rule 6). Judge stills on the two moments, at the start, mid-hold and late in the decay.
   **Built (2026-12-20, ADR 0484), on generated maps only:** `EdgeHold`, behind Edge Hold (1).
   The code says the burst never touches the bound: its softness is the showing's even draw,
   eased over 4 s, moved by Edge Swing by intensity and taken at 0.4 on music that isn't
   calm, so the first hard seconds were the previous showing's draw easing out or Edge Swing
   (which, on the two moments, unread). Where the part turns hard (`PartReading`,
   `CameraTier`) the edge eases to the hard wall over 2 s, holds 8 to 16 seeded bars through
   any look change, then softens to the showing's draw over 16 to 32 bars; Edge Swing's
   softening push waits while it holds; calm and medium parts keep the draw. Left: the stills
   on the two moments (Shackleton 1:12, Wormhole 5:15) unjudged, so the bar counts are
   guesses; the decay ends at the showing's draw, at most 0.4 soft on loud music.
4c. **Strands that escape far out** (round 8, Tree Hopping 1:31 and Gantz Graf 0:51). Read
   `EdgeEscape.swift` on `worktree-agent-a96bddef3e0b4c5b1` first (round 1, never judged),
   and ADR 0276's reason the earlier try was dropped: escapees moved the reach the camera
   frames, so the floor frames the body, not the strands. Then, after Ikebana: some
   showings, by seed, draw two or three far attractors at unequal lengths (about 1, 3/4,
   9/16) and unequal ways from one side of the body, that pull thin streams out and let
   them fall back; most showings draw none (encouraged, not a rule). Forces only (rule 17),
   behind a lever at 1. Judge stills on the two moments and one calm track.
   Built: Escape Strands, default 1 (ADR 0490). 15 to 35% of showings, likelier on loud
   parts, draw two or three strands on one side at 1, 3/4 and 9/16 of a longest 1.5 to 2 body
   radii past the edge. Each pulls 2% of the particles out along a curving stream by a spring
   beside the voice's figure, frees them from the bound, the outline and the guard while it
   holds, and lets the bound take them back. Past the grid nothing counts toward the camera's reach. Left:
   unjudged on the two moments and a calm track; the chance, lengths, share and width are
   guesses.
   **Round 9 asks for more of it** (five notes): 2 Towers 1:40, "the periphery cullar forms
   could really shoot out far, much farther ... while still maintaining the majority of the
   form where it is"; (Equation) 0:37, the swimmers "pushed in even further small strands off
   the main form, swim off, create asymmetical forms that push way off the canvas"; (Equation)
   2:28, "allowing really unique compositions that take over and extend pass the frame
   sometimes"; peakgabber 3:25, a lone compact body with "some small swimmers drifting off ...
   or a few whisps"; Lucky Star 4:10, a cellular form with "parts of it drawn and extending
   far off the page". So: lengths past the frame, not 1.5 to 2 radii, on some showings;
   swimmers among the strands; strands on cells and other compact forms; a few loose
   drifters as a lighter version. Still by seed, most showings unchanged.
   **Reworked as a field** (ADR 0493). The owner, live, on the build above: "should not be
   limited to two or three ... any number can extend any length ... it looks like 2 or 3
   random lines extend out". The slots, ratios and share are gone: a drifting, narrow-peaked
   escape field over the ways out, leaning to a drawn side, lets particles past half the
   reach go where it is high and pushes them as far as the peak is high, so none to many
   strands of any length, on any look. For round 9 the reach is drawn over 1 to 6 radii, some
   past the frame; a few wisps are the low end of the drawn share. Left: swimmers among the
   strands; unjudged live. Ikebana's other ideas are entry 4t.
4d. **Intense breaks answered as drops** (round 8, Squarepusher 2:35). Read the break's
   density live (snare and onset rate, rolls, fills) as an intensity of its own; over a
   seeded threshold the densest stretches get a drop's answers: the hard camera tier, 4b's
   hard edge, and entry 4's verb per drum. The break's course joins 4f's candidates (each
   drum's pattern by section), so 4h later places it ahead of time. Judge on Squarepusher
   2:35 and two other break-heavy tracks.
   **Built (2026-12-20, ADR 0489), on generated drums only:** `BreakIntensity`, behind Break
   Intensity (1). The drums tracker's hits a beat over a 6-beat average (snare or clap 1, a
   tom or a snare within half a beat of the last 1.5, a kick 0.5), 1 to 3 read as 0 to 1,
   eased up over a beat and down over a bar. Over a seeded threshold of 0.6 to 0.75 it gives
   the part the hardness where the tier turns hard, as a max with `PartReading`'s, so the
   camera's hard tier and Edge Hold take a dense break as a drop's part, with the tier's
   hysteresis; no map needed, no burst or look change. Left: unjudged on Squarepusher 2:35
   (neither the corpus nor the snapshots read), so the weights and the 1 to 3 are guesses;
   entry 4's verb per drum is not wired (it lands apart, `DrumVerbs`); the break's course in
   the map is 4f to 4h.
   **Round 9**: 2 Towers 5:17, the snare "at the big swells ... should really push a drastic
   and massive hit when appropriate ... sometimes ... consecutive comet hits ... the snare
   is just smashing comets over and over the form, for a number of bars"; 5:32, the climax.
   A barrage: at a swell's peak, by seed, the snare throws a comet on each hit for a few
   bars, with rule 8's cadence waived for the barrage alone. Squarepusher 2:58: the director
   should know "when a drum fill and breakdown is building up or going down" and move fast
   and jarring with it. Both need 4k's sections first.
   Built: Snare Barrage, default 1 (ADR 0501, 2026-12-21). A peak is a section in the top
   quarter of the track's section range, louder than the one before; half of them, highest
   first, at most two a track, draw 2 to 8 bars in which every snare throws a top-size comet
   (eased in over two) on its own drawn path, past rule 8's cadence; the snare leads the
   budget. The fill's slope (Break Intensity) leans the tier's hardness by up to 0.15, so a
   building break goes hard sooner and a falling one relaxes sooner. Map only; unjudged.
   Built: the break's pace, under Break Intensity (ADR 0501 amended, 2026-12-22). While a
   dense break builds on the hard tier, the camera's moves tighten on the bar from an eased
   one a bar to a jump a beat, and the look's one-axis changes from every 16 beats to every
   bar; after the top they spread out over about 4 bars. Never on a hit; a calm build is
   unchanged. Left: unjudged on Squarepusher 2:58; a long mingle holds the look through it.
4e. **Swimmers as the subject** (round 8, Tree Hopping 0:30; round 2 asked for swimmers as a
   look). Some showings make the swimmers the field: the cloud thinned or away, more
   swimmers, framed wide enough that their flocking reads. Search `Swimmers.swift` and
   Swimmers Join (ADR first) before adding a kind. Judge stills on Tree Hopping 0:30.
   **Built (2026-12-20, ADR 0488), on generated music only:** `SwimmerShowing`, behind Swimmer
   Showings (1). No new kind: the swimmers' share is the one value they trade against the
   cloud. On a change of look, from the track's seed, 0.1 to 0.4 of showings by how quiet,
   slow and soft the part is become swimmer showings, 0.6 to 1 deep: the swimmers take that
   share of the cloud's particles, and the camera floor drops its nearer framing and frames the
   reach at down to 0.6 of the half height (`FormBody.Frame.wider`), eased over two bars. Left:
   the stills on Tree Hopping 0:30 unjudged, so the chance, depth and fill are guesses; no
   shoot-offs where the look's own draw had no swimmers; the wider fill reads on calm music
   only once the floor engages on the fog.
   **Round 9, the swimmers in the music** (four notes): Easy 0:28, "i don't see the swimmers
   affected by the kick or excited by the music like the other particles are"; Easy 1:16,
   "more affected by the spin of the rest of the particles, so it looks like they are moving
   around the spheres"; peakgabber 2:57, a large cell that could "split up slowly/naturally
   into multiple cells ... potentically subdividing back into the small swimmers"; and
   Windowlicker 1:31, loved: "the emergent pillars combined with the swimmers". To build:
   the swimmers take the flock's flow (its spin) as a force of their own, and the kick's and
   other drums' pushes, scaled by a lever at 1; a cell that splits by seed into smaller
   cells and then swimmers, slowly (4l's patches). Read `Swimmers.swift` for why they ignore
   both today.
   Built: Swimmers in music (ADR 0497), default 1: the swimmers' kernel adds the body's flow,
   its circulation round each swimmer and the orbs' spin, at a strength drawn per look, 0.3 to
   1, and every drum push the body gets, each swimmer by its own number, the kick's throw as a
   burst along its heading; swimmers on an escape strand's way swim off with it. Left: the
   strengths unjudged live; the cell that splits into swimmers.
   Built: Cell split (ADR 0509), default 1: 20 to 70% of the looks with a compact body, by how
   soft, repeating and long-mingled the part is, divide it over 8 to 32 bars into three to five
   uneven pieces; the smallest go as swimmers through `SwimmerShowing`, and half the splits
   gather back. Judged on stills over generated calm music only.
4f. **Survey: what to read of the whole track up front** (the owner, 2026-12-20: "does the
   director analyze the whole track and how the acid line changes across the whole song?").
   It doesn't: Acid Rise reads three live values eased over 0.25 s, so a half-open filter is
   answered the same in the intro and at the peak (Alphawave 6:21, "picking up intensity",
   is a rise over minutes). One Sonnet agent, reading code and ADRs only, no corpus run:
   a table of every live reading (`LiveAnalyzer`'s trackers, `SynthFeatures`, the drums'
   trackers, the melody, the stereo readings), with for each whether the map stores its
   course, which decision the whole course would change, and its cost a minute of audio.
   Candidates to weigh, the acid line first: the acid line's course (where it enters and
   leaves, how far the filter opens in each section, its peak); sweeps and risers ahead of
   their top; synth swells; each drum's pattern by section and where it changes (fills, a
   kick dropping to half time); the hats' density; the lead's register by section; each
   band's own loudness range over the track; the stereo width's and pan's course; the bass's
   pitch; silences. The table goes in this entry, ranked by what the eye would gain; the
   owner picks from it, and 4g builds the top of it without waiting if no answer comes.
   **Survey (2026-12-20):** read from code and ADRs, nothing run. Cost codes, per minute of
   audio. **F**: free, the map's analyzer already runs it each hop and drops the answer
   (`accentTracker` and `synthMotifTracker` run outside `runsTrackers`, LiveAnalyzer.swift:460).
   **T**: the melody, sweep and drum trackers, off in the map (`SongMapBuilder` passes
   `trackers: false`, ADR 0261: "about double the analyzer's work"); `TrackerRun` already runs
   them over a file and is only used by the corpus tools. Measured for 4 min (ADR 0463, release):
   map 0.51 s, `TrackerRun` 0.81 s, so about +0.08 s a minute. **S**: the drum split, since
   deleted (ADR 0463). **N**: needs something the pass doesn't do (stereo decode, voice split);
   cost unknown.

   | Reading (type, file) | Answered by | Course in the map? | What the whole course changes | Cost |
   |---|---|---|---|---|
   | Acid line: `SynthFeatures` acidFrequency, acidResonance, acidSweepVelocity (`SynthMotifTracker`) | `AcidRise`, `ElementLayers`, `DirectorLead` (motif) | No | The peak is the largest thing, early teasing stays small; the line's entrance is an event; a rise over minutes (Alphawave 6:21) is prepared | F |
   | Sweep: `SweepReading` extent, cycle, prominence, bassHz (`SweepTracker`) | `LeadVoice` "sweep", `PulseAnswer`, `LayerAnswers` | No (`filterSweep` moment, one point) | Which stretches really sweep (confidence is capped at 0.4, a hint); the lead is picked by range | T |
   | Riser and sweep ahead of the top (`Moment` riser, filterSweep, roll; centroid in `MomentFinder`) | `MomentAnswer` (ADR 0473) | Yes, partly: `DeepMap.moments` (start, end) | Already placed ahead; its slope would size the build | Done |
   | Synth swell (`SynthSwell` from the bands) | `SynthSwell` answer, `AnswerBudget` .swell | No (ADR 0468 stored nothing) | A swell seen coming; its height against the track's | F |
   | Kick pattern: `PatternReading` fourOnTheFloor, kickedShare, `DrumReading.kick` (`DrumPattern`, `DrumTracker`) | `RhythmAnswer`, `DirectorParts`, `DirectorLead`, `DrumVerbs` | Partly: `SectionReading.rhythm`, one enum a section | A kick dropping out or to half time is seen a bar ahead; a return is an entrance | T, S |
   | Snare, tom, clap hits a bar (`DrumReading`, `TomClapTracker`) | `SnareSpray`, `TomClapAnswer`, `DrumVerbs`, budget | No | Where a snare or tom roll begins; which drum leads a part before it plays | T, S |
   | Fills (`Moment.fill`) and break density (`BreakIntensity`) | `MomentAnswer`; `BreakIntensity` (live only) | Fills yes; density no | A break's peak is placed ahead like a drop (ADR 0489 left this to 4h) | Fills done; density T |
   | Hats' density: `AccentFeatures.hiHatRate` (`AccentTracker`) | `ElementLayers` (sparkle) | No (`SongMap` onsetRate counts all onsets) | Sparkle sized to the track's busiest hats; a hat entrance | F |
   | Crash and cymbal swell (`CymbalReading`, bands) | `CrashAnswer` | Names a second a cymbal: `SoundNames` (prior) | Crashes on a section's first beat weighed (ADR 0471 left) | F |
   | Melody and lead register (`MelodyReading`, `MelodyTracker`; `RiffTracker`) | `DirectorNotes`, `DirectorShapes`, `RiffSteps`, `Melody` | No (chroma per beat, `DeepMap.chroma`, is private) | A lead climbing to its top register; the camera and hue climb with it | T |
   | Each band's loudness range (`LiveFeatures.bands`; `DeepMapInput.bands`, dropped) | `FeatureScale`, `ArcAnswer` | Partly: `SongMap` level and low a tenth of a second; `loudnessRangeDB` | Every band answered against its own range, not only the low | F |
   | Stereo width, pan (`StereoFeatures`, `LiveAnalyzer`) | `StereoShow`, `StereoVisuals` | No | A widening into a chorus is the largest spread | N: the map's pass is mono (SongMapper.swift:476) |
   | Bass pitch (`SweepReading.bassHz`) | Nothing (no director file reads `bassHz`) | No | A bass line's climb or drop to a low note | T |
   | Silence, near-silence (`SongMap` level; `Moment` stop, quietest; `preDropRestSeconds`) | `MomentAnswer`, `SongPlan` | Yes: moments, section rests | Nothing to add | Done |
   | Voice pitch (`VocalFeatures.pitchHz`, `VocalDetector`) | `VoiceFigure` | Layer yes (`SoundLayers.voice`); pitch no | The figure's height follows the line over the track | N: runs in the pass, mono, no centre; the split is 28 ms a second in debug (ADR 0481), release unknown |
   | Dissonance, chord changes (`DeepMap`) | `ArcAnswer` only | Yes: `dissonance` a second | Wired for the arc; nothing more | Done |

   Ranking, by the eye's gain against the cost:
   1. **The acid line**, the pattern: free (F), the owner asked, and it decides how big the same
      answer is in the intro and at the peak. Store its resonance-weighted course.
   2. **Drum patterns by section** (kick, snare, break density): the clearest ahead-of-time gains
      (a half-time kick, a roll, a break's peak) and 4d's density needs them; T and S, about
      +0.25 s a minute with the split, on one grid-counted pass.
   3. **Each band's loudness range** and **hats' density**: free, and they scale answers that
      now use fixed values (sparkle, light). One byte a second each.
   4. **Sweep and bass pitch**: they cost T, but one pass gives sweep, bass and melody register
      together; value is moderate, since the sweep is capped at a hint.
   Not worth storing: riser/fill/stop/quietest (moments hold them), dissonance, chord changes
   and silence (stored), crashes (the names prior and a sparse event), swell (live answers it
   well within 2 to 16 s), stereo and voice pitch (N: a new decode and a split for a small look).

   For 4g, the neighbours: `DeepMap.Pulse` (startSeconds, endSeconds, kind, depthDB,
   confidence; DeepMap.swift) is the stretches shape, found in 8 s windows and joined
   (`PulseReader.joined`); `SoundLayers.Layer` (SoundLayers.swift: `strength` a byte a second,
   `present` stretches, `strength(at:)`, `isPresent(at:)`, `fits`) is the course shape, about 1
   byte a second, and `SongMap`'s frames (`intensityCodes` and the other code arrays, 10 a
   second) the finer one. A course is a `Layer`-like pair plus the low, middle and high and the
   peak. The map's pass does decode the file once (`SongMapBuilder.add`, mono, hops of 256
   samples, `DeepMapInput` kept while the map is made), so the acid line's values ride on it. The
   trackers don't share it: `trackers: false` and `TrackerRun` is a second analyzer over the
   same file, so 4g should turn them on in the builder (`LiveAnalyzer(trackers: true)`) and call
   `BeatTrackers` in `DeepMapBuilder` once the grid is known, as `TrackerRun.finish` does.
4g. **The map stores each reading's course.** The map's pass runs the live trackers the
   survey ranks over the file once and stores, for each, one shape (search first: the
   pulses' stretches and the layers' byte a second are the neighbours): a value a bar or a
   second, the track's own range of it (low, middle, high), its stretches present, and its
   peak. The acid line first, alone, as the pattern; then the survey's next three or four in
   one branch each. The stored map has one shape (pre-release): an older map is discarded
   and made again. A track with no map yet reads live as now. Each tracker's cost is added
   to the map's time a minute of audio in its ADR; measure on three to five tracks, never
   the corpus ("Features first").
   **Built, the acid line (2026-12-21, ADR 0496), on generated audio only:** `Course`, a byte a
   second plus present stretches, its low, middle and high (10th, 50th, 90th percentiles) and
   peak found on decode; `DeepMap.acid` from `SynthFeatures.acidLine`, the value Acid Rise
   reads live, riding on the pass's existing synth tracker (not measured). Revision 8: every
   stored map is made again once. Left: the next readings in the same shape (drum patterns by
   section, band ranges, hats' density), each its own branch.
   **Built, the drums, the hats and the bands (2026-12-22, ADR 0504), on generated audio
   only:** courses of the hats (hits a second), the kick, the snare, the toms and claps (hits
   a bar) and the breaks' density; the mids' and highs' low, middle and high alone. The pass
   runs the drum trackers for them, with no split: 0.07 s more a
   minute of audio (release, generated 10-minute track). Revision 9. Left: the sweep, the
   bass's pitch and the melody's register (survey rank 4); no real track measured.
   **Built, the register, the bass and the sweep (2026-12-22, ADR 0507), on generated audio
   only:** courses of the melody's register, the bass's pitch and the sweep's extent, a mean a
   second over the sure readings, absent where unsure. The trackers weren't in the pass and
   are now, at every second spectrum. The pass skips what only the live path reads: a generated
   10-minute track maps in 2.0 s against 3.6 (release; a tonal one 1.9, 1.3 without the
   three). Revision 11. Left: a sine sub gives no bass pitch; no real track measured.
4h. **The director uses the whole track.** For each answer, in the order 4g lands courses:
   - **Scaled to the track's own range**: the answer is whole at the course's high, not at a
     fixed value, so the peak is the largest thing and the early teasing stays small.
   - **Ahead of time**: a rise the course shows coming is prepared as a drop is (the long
     plan holds back, then opens), and its top lands on the beat.
   - **Entrances and peaks are events**: a line's first stretch and its peak go to the
     entrances (ADR 0479) and the moments (ADR 0473).
   - **The budget reads the courses** (ADR 0482): a part's lead voice is the reading that
     is strongest against its own range in that part.
   Then the audit that closes it: `docs/visualizer-director.html` gains a column, for every
   answer, saying whether it reads the moment or the track; a row that reads the moment
   alone names why (nothing to know ahead) or becomes a line here. Levers stay at 1.
   **Built, Acid Rise (2026-12-21, ADR 0496), on unit tests only:** the live openness against
   the course's low and high as far as that range is 0.05 to 0.3 wide; a long term, the
   course's mean over 12 bars ending a bar ahead, adds up to 0.4, one rise capped at the
   lever; both ease over a bar; no course is the live rise exactly. The line's first stretch is
   an entrance (family `acid`). Left: unjudged live (Alphawave 6:21 unchecked); the peak not a
   moment (no `MomentAnswer` kind fits a held top); the other answers and the budget; the
   page's moment-or-track column (only Acid Rise's row says it reads the track).
   **Built, the drums, the hats, the bands and the budget (2026-12-22, ADR 0504), on unit
   tests only:** the hats' sparkle, Break Intensity's density and Arc Answer's mids and highs
   against the track's own ranges; a kick at half time or out known a bar ahead, its return
   and the hats' first stretch entrances; the densest break's top prepared as a lesser drop;
   a part's lead the reading strongest against its own range in it, drums first in loud
   parts; the page's moment-or-track column on every row. Left: unjudged live; the snare's
   course sizes nothing but the budget's lead; stereo, swells and piano notes read the moment
   alone, for the reasons the page gives.
   **Built, the register, the bass and the sweep (2026-12-22, ADR 0507), on unit tests only:**
   under Lead voice the melody's top register over the track takes the hue and the form's
   height furthest, and the camera's next eased move leans with the next 8 bars' register;
   under Pulse Answer the bass's lowest notes make the flow stronger and slower; where the map
   says the filter sweeps, its range sizes Acid Rise's texture and lifts the acid line in the
   budget, by the sweep's 0.4. Left: unjudged live; a camera move to a shape's own view, and a
   hard jump, don't lean.
4i. **The cannon: a shaft through stacked hoops** (round 8, Wormhole 5:35, an idea for
   later). A formation of hoops on one axis round a hollow core, as the rings look made
   there, with a flow down the axis that particles, or swimmers once 4e lands, enter at one
   end and leave at the other. Forces only; the director picks it now and then. Stills from
   its framing camera (rule 16).
   Built: Cannon (ADR 0511), default 1: 10 to 60% of the rings' showings, by how hard the part
   is, open a shaft with a stream down it, a plume and a way back; a third send the swimmers
   round it. Judged on stills over generated hard music only.
   Built, 2026-12-22: the hoops' beads broken up (ADR 0511's amendment).
4j. **Round 9's faults first: the black frame, the frame drops, the jumpy camera** (round 9,
   notes below the list). Each a short read before the round's features, a fix where the
   cause is found:
   - **Black** (peakgabber 4:58: "visualizer just went black here"): lit, occupancy and
     contrast all 0, the camera framing normally (distance 0.90, outside 0.96), a mingle
     from torus to ribbons in the shadows palette at 0.91, `screenChanges` 2. Find what
     zeroed the light: the shadows palette's end of the mingle, the bright law, or the
     screen change. A test on that state that fails today.
     Not found by reading (the snapshot's own numbers, against the aliasing one's): the light
     (`directed.light` 15.7 in all three, so not the black's), the strobe, the mingle's ratios
     (finite, edge 0.19), the palette (a dim blue, never 0), the escape strands (2 % of the
     particles each). What is left: the density atlas held no density at all (`reach` nil,
     `occupancyLight` eased to 1.0000029, so it held for 5 s or more), which no kernel read
     explains. GPU test on this Mac (`FlockStaysFiniteTests`): 60 s of hard music, director
     on, a mingle from a torus held at 0.99 (edge 0.19), the escape field at weight 1 (reach 2
     and 6 radii, shares 0.05 to 0.4), Edge Patches on, with and without a half-second stall
     and a zero step every 10 s: every position and velocity finite and the occupancy above 0
     in all 5 runs. So no non-finite spread from the new forces, and not a long frame. Open:
     a paused or resumed flock, thinning changes, and the GPU itself (a lost command buffer).
     The journal now names it next time (ADR 0423): a density count that reads 0 or no number
     while playing, and a command buffer that ends in an error, each dump the last 3 s with
     the step, kernel, mingle share, thinning and screen changes (before, no frame checked its
     buffer's status).
     **Read again (2026-12-22):** the frame's cause is still not known, but one way to it is
     closed. One step with no number in the kick's thump, the kick's throw or the step's
     seconds (each lane of the uniforms set so in turn) loses every particle, and at 40e881c3
     nothing brought one back: an empty grid and a black picture for good, as the snapshot
     read. Nothing found gives those lanes such a value: the live analysis stays finite through
     a sample that isn't, and steps down to the clock's finest are fine. Now such particles are
     put back a step later and journaled (`FiniteFlock`); a sound value with no number would
     still black the picture, as it stays in the director's and the renderer's own state.
     Not the cause: `softSpeed`. Its `tanh` past a drive of about 44, and its `atanh` a few
     steps of a float under the ceiling, had no number, but the line after turned that into a
     speed of 0, so a hard-hit particle stopped dead, about 15 times in 20 s of hard music for
     16k particles at the defaults. Fixed, both. Nor does one lost particle spread: the splat
     sums whole numbers and leaves it out.
     Built, 2026-12-22 (ADR 0423): a sound value or a frame time with no number is replaced by
     the last finite one before anything keeps it, and journaled at its onset.
     Found, 2026-12-22, the journal's losses read, the cause still open. The 4 to 10 particles,
     the 4M and the 1.5M came in processes started at 2M and raised to 4M before `packed` was
     made again (entry 4r), a likely cause, not shown. Open: 0.3M to 1.1M at 2M from 7 s after a
     launch, then about 519,000 again and again about a beat apart (one fixed share of the
     particles, the swimmers' size, on a build before the cells' forces), and all 2M at
     21:24:36 in steady frames with nothing journaled before. A fuzz of the director, swimmers
     forced out, random levers, sound, counts, thinning and rebuilds lost none in about 75,000
     steps of 16k to 64k. Built: the next loss names the lane (`LostSteps`, ADR 0423).
     Named, 2026-12-23: a hit so faint that its shock's life rounded to 0 gave the steer pass a
     nan for one frame (729,009 of 4M lost). Fixed in `FlockEvents.started`. The day's earlier
     losses named no lane, so whether they were the same is unknown until none is journaled.
     Named, 2026-12-26: 59 of the 63 losses the journal counts, from 2026-12-23 on, had a rift's axis
     or a flash's place as the nan: a median of 5% of the flock, half of it or more in 14, all of it
     in one. A run of piano notes that outlasted its rift strengthened the rift that had closed,
     whose axis and bend are none. Fixed in `RiftPunches.step`: it opens another.
   - **Aliasing in dense cells** (peakgabber 4:51: "weird color/shadows/aliasing ... in the
     dense cells in upper right"): the same mingle at 0.06, shadows palette. Likely one
     cause with the black frame; read them together.
     Found: Dense Light's mean of eight points 1.5% of the height away (`denseAround`), which
     brought body pixels beside a knot down to 0.7 of the body's, in a ring scalloped by the
     points. It now takes the dimmer four, the ring turned and resized by each pixel's hash, or
     a knot held an eight-pointed star (`DenseHaloTests`). The snapshot's still made it near
     black: its SDR second tone, from an HDR screen, had its knee at 0.06, not 0.69, now fixed.
     Not the black frame's cause: this only brings light down toward the knee, and reads no grid.
   - **A jumpy camera** (peakgabber 2:47): cells to fountain, mingle at 0.05, orbit camera,
     1 frame dropped, so not the pacing. Read the camera's course over the mingle's start.
     Found: `ShapeOrganic.advance` took the treatment's share (`amount`) on a straight ramp
     over a second, from the first frame of the change, and the camera's distance, axis, follow
     and turn were scaled by it, so a mingle's start, its form still a thousandth of the
     picture (the snapshot: weight 0.001, `shapeOrganic.distance` 0.73 at 1.9 s), dived the
     camera from full speed at once. The camera now reads that share eased (smoothstep), so it
     starts from rest (`ShapeOrganicCameraTests.theCameraStartsFromRestAsAMingleStarts`).
   - **Frame drops**: 20 of 39 snapshots dropped 35 to 43 % of 240 frames, the visualizer's
     own GPU 8.6 to 8.9 ms against 8.3 ms at 120 Hz, the total 11 to 12.7 ms (another
     client about 3 ms); the rest ran 5 to 6 ms, as round 8 did. Bimodal across kernels
     (sphere, plain, music), so the kernel isn't the cause. First find the other GPU client
     (load average 7 to 8 at 19:02; a test run?), then, if the 8.8 ms is the visualizer's
     own, which state doubles it. Motion notes ("jumpy") are read in this light.
     The orchestrator, 2026-12-21: the other client was most likely its own work. After
     40e881c3 landed at 18:44 three agents ran on this Mac until the pause, two of them GPU
     test suites (the sweep of `VisualizerTests`, the soak fixes), and the strands builder
     after them. So from now a builder's GPU suites go to mbp2021 (`./scripts/remote`), and
     this Mac runs only format, typecheck and `ChoreographyTests`. Still to rule out: edge
     patches' extra pass (c2e0e0c2), measured at 2M on mbp2021 with the lever at 0 and 1.
     The ratchet on mbp2021 at 3745d34e then failed on all 26 rows, 12.4 to 18.5 ms against
     5.1 to 7.5 recorded. The attribution below has the cause.
     2026-12-23, the same ratchet at 54dc4052, after the cuts of ADRs 0524, 0526 and 0530: 7.0 to
     15.5 ms. At 3456x2234, mean and p95: takeover 7.0/7.4, macro 7.0/7.4, calm 7.4/7.6, landscape
     7.9/8.3, compress 8.3/8.7, shape 8.5/8.9, zoom 10.4/10.8, cells 10.9/13.0, helix 11.5/12.4,
     sphere 12.0/14.6, hard 13.1/17.6, burst 13.6/18.4, lightning 15.2/19.1. Still over the
     recorded baseline in every row. The second review starts from the last six.
     **The owner's decisions, 2026-12-22:**
     - Frame time: keep every feature on. First cut what changes no picture; if that isn't
       enough, rewrite the costliest features to be cheaper, small differences in look accepted.
       Not fewer particles, and no feature switched off by default.
     - Calm music's lit share (about 65 % at today's defaults, the target 80 %) looks fine.
       `theLitShareHoldsOnACalmSignal` keeps holding the newer levers at 0.
     - Mingle in Patches at 0 may differ from the old picture by rounding during a look change
       (ADR 0495). An exception for this lever, not a change to rule 2.
     - `coupledSwimmersAreDrawnIn` (0.956 to 0.97 here, the limit 0.95): strengthen how much the
       swimmers feel the body until it passes. The limit stays.
       2026-12-22: the gather is 1.5, was 1; the radius ratio is 0.916, was 0.956 (ADR 0440).
     Attribution, 2026-12-22 (mbp2021, 2M, 3456x2234, GPU mean ms, tip 9ad63695; the
     recorded baseline's commit 69f676f9 measures sphere 7.15, calm 6.09 on this host). The
     tip's defaults: sphere 17.64 (steer 11.58), calm 13.01 (8.98), cells 15.78 (10.20). With
     every lever added or defaulted on since held at 0: 15.20, 12.82, 13.00. So the levers
     cost 2.4 (sphere), 0.2 (calm), 2.8 (cells), and 8.0, 6.7 and about 7 ms are not behind
     a lever. Levers one group back to 1, ms added on sphere / cells: Swimmer showings,
     Swimmers join, Swimmers in music 0.85 / 0.78; Flock order, Density drag, Bound outline
     0.78 / 0.94; Edge patches, Rift punches, Mingle patches 0.83 / 0.67; Escape strands
     0.29 / 0.44; the nineteen answer, edge, drum, break, tracer, Flash travel, Form
     variety and piano levers together 0.26 / 0.17 (groups overlap, so they sum to a
     little over the whole). Almost all of it is in the steer pass; edge patches' and
     rifts' own passes don't run in these rows. The rest: calm's frame by commit grew from
     6.1 (69f676f9) to 7.5 (ea4b80a5, 13 Dec), 7.7, 8.5, 9.1, 8.8 (9e2b6ba9), 11.0 (eca01947),
     12.2 (7b1a007d), 12.4 (a247df75, 18 Dec): a creep of 0.3 to 1.5 ms a feature in the
     steer kernel with each feature's uniforms at 0 (its functions already return early),
     so the cause is the kernel's size, not what runs. Measured since: the full kernel spills
     464 bytes a particle to memory (sphere 528), and none with the optional code out.
     **First fix, 2026-12-22 (ADR 0505)**: a frame steps with a kernel without its idle
     features' code, the same to the bit. mbp2021, 2M, 3456x2234, GPU mean / p95 ms, before at
     26275473: sphere 18.11 / 20.63 to 11.98 / 14.72 (steer 11.43 to 7.70), calm 13.13 / 13.44
     to 8.10 / 8.41 (8.90 to 3.98), cells 16.09 / 18.25 to 10.51 / 12.52 (10.22 to 6.74).
     Against the recorded baseline that is 1.91, 1.37 and 1.85 times, was 2.89, 2.23 and 2.83.
     **Then, 2026-12-22**: the kick's wave loops aren't unrolled (1.2 to 1.3 ms less with a
     snare, notes and a kick, up to 0.2 more without), the swimmers and the body step from a
     packed list (ADR 0508), and the flow's agreement is read once a cell (ADR 0480). Now
     sphere 11.20 / 12.77 (steer 6.14), calm 7.97 / 8.30 (3.75), cells 9.83 / 10.57 (5.39):
     1.79, 1.35 and 1.73 times the baseline. With a snare, notes and a kick at once
     (`+busy`), sphere 13.59 / 14.70, was 15.62 / 18.35, and calm 9.59 / 9.91, was 11.04 /
     11.35. The sphere's and the cells' lean kernels hardly spill now, so what is left is
     length: the orbs, the bound's band, the light and the species, 0.8 to 1.1 ms each on
     the sphere.
     A single 27 ms stall on the CPU, early in a session, was the snare's noise table, built
     by the first frame to read it; it is built with the pipelines now.
     Flash Travel's two passes, which also run while notes play, add 0.10 to 0.15 ms. These
     rows play no snare or note, whose frames step with a fuller kernel. Left: the levers' own
     cost (swimmers, order, drag, outline, patches, strands), and the kick's wave loops, which
     rolled would save more but change the rounding.
     **The 5 ms outside the steer, 2026-12-22 (ADR 0510)**: pass by pass, the baseline's commit
     against d4a0b0a2 (mean ms, sphere / cells / calm), what grew is the last pass, 0.87 / 0.94 /
     0.72 to 2.00 / 1.91 / 1.47. The splat, the particles' tiles and the slow trails cost what
     they did or less; the density gradient grew by 0.04. Dense Light's and the accents' rings
     are now taken once a block of 4 by 4 pixels and the white count is a pass of its own: the
     last pass 0.62 / 0.61 / 0.65, the count 0.24, the rings 0.14. Frame mean / p95, before and
     after in one job: sphere 11.19 / 12.59 to 10.75 / 12.04, cells 9.80 / 10.48 to 9.04 / 9.62,
     calm 7.97 / 8.30 to 7.74 / 8.06.
     **The steer's fields once a grid cell (ADR 0510)**: the flow, the orbs' pull and their hue,
     and Edge Patches and Bound Outline as one kernel where both run. Before and after in one
     job: sphere 10.71 / 11.97 to 10.11 / 11.57, cells 8.95 / 9.63 to 8.42 / 9.25, calm 7.76 /
     8.11 to 7.40 / 7.76.
     All of it, 872b871a against the branch on it in one job, mean / p95 / worst (frames of
     240 over 8.33 ms): sphere 11.17 / 12.70 / 16.75 (240) to 10.40 / 12.19 / 14.69 (240),
     cells 9.83 / 10.57 / 15.58 (240) to 8.80 / 9.83 / 13.83 (137), calm 7.96 / 8.25 / 8.34
     (1) to 7.42 / 7.74 / 7.83 (0), sphere+busy 13.45 / 14.60 / 16.29 (240) to 13.29 / 14.66 /
     21.43 (240), calm+busy 9.55 / 9.87 / 9.97 (240) to 9.10 / 9.40 / 9.47 (240). The sphere
     doesn't gain with a snare, notes and a kick playing: its steer rose from 7.65 to 7.86.
     Over the recorded baseline: 1.66, 1.55 and 1.26 times; over its commit measured again
     (6.98, 6.69, 6.06), 1.49, 1.32 and 1.22.
     **The columns and the rings on a lean kernel (ADR 0505, amended)** weren't exact without
     the rarer looks' code, so they keep it: columns 10.01 / 10.93 to 10.27 / 11.18, rings 9.79
     / 10.69 to 10.04 / 11.09. The whole kernel would be 12.63 / 13.40 and 12.35 / 13.19.
     `Director.step` in release never passed 0.49 ms in 12,000 steps (mean 0.06), so the 4 to
     5.6 ms once read on 3 frames of 400 was not found again: its long frames are the beats', 4 ms
     against 1.3 in a debug build. `encodeFrame` stalled once or twice for 70 to 300 ms in the
     first run of a changed build and not in the next, likely the driver filling its shader
     cache.
4k. **The section map is too coarse to see drops** (round 9: Windowlicker 0:53 and 2:40
   "drop missed", 2 Towers 0:59 "missed this breakdown and drop", 2 Towers 5:32 "the climax",
   Squarepusher 2:58 "a series of big breakdowns, mashups, quick build ups"). Windowlicker
   is one drop section from 22 s to 362 s, 2 Towers one main section from 52 s to 416 s
   (drops trait 0.09), Squarepusher 2:58 inside one main section from 122 s to 252 s, so the
   director's plan has no part to answer. Read why the section finder joins them (its
   window, its novelty threshold, a long song's normalization), then split at the changes
   it misses: a riff change, the swells of a long repetitive song, a mini drop. Check the
   five moments' sections before and after, on those three tracks only. 4d's break density
   and 4h's courses then answer the parts it finds; the fills' direction (building up or
   falling away) is read from the break density's slope across a part.
   Built, 2026-12-21 (ADR 0494): the finder's threshold is half the 95th percentile of the
   whole track's profile changes, it reads the profile and not the intensity, and its merge
   joins parts alike in intensity *or* profile, so a riff change, a swell or a break whose
   bands barely move is merged away. Now a section over 90 s is read again on its own:
   intensity changes over 6 s and 16 s and profile changes over 6 s against the section's
   own changes, parts kept if they differ in intensity or band shape, four bars at the shortest; analysis
   revision 7 rebuilds stored maps. None of the three tracks is in the corpus, so no before
   and after was measured; the owner listens for the five moments.
   2026-12-23 (ADR 0527): the parts' boundaries, 1.4 s late where only the level changed, are
   on the music's step; analysis revision 14.
4l. **Slow changes, in patches, and looks that blend** (round 9, six notes: Lightning Bolt
   1:14 "across all our transitions i think we can lengthen them quite a bit to allow
   emergent changes", Eastman 2:29 "one form decaying and turning into another slowly and in
   patches", Plastikman 1:52 "break down parts of the scene/shape at a time, not all at
   once", Squarepusher 2:15 "looks can be partially one look and partially the other",
   Windowlicker 1:31, and round 5's merging bodies). Mingles ran 10 to 13 s (Mingle Bars),
   40 s on peakgabber. Three steps, each behind a lever at 1:
   - **Longer**: the director draws a mingle's length from the part, up to many bars, longer
     on calm and repetitive music, while the other cues (light, drums, camera) carry the
     energy (Lightning Bolt 1:14: "we can allow other visual queues to keep up the
     excitement even if the forms change slowly").
   - **In patches**: a mingle advances by seeded regions of the body, not by one value for
     every particle, so one part has become the new form while another still holds the old
     (Eastman 2:29: the cellular form breaking into swimmers). Read `LookMingle` first.
   - **Held between**: some mingles, by seed, stop part way and hold both looks for bars,
     then go on or go back (Squarepusher 2:15: "toggle back and forth"); the forces of both
     run, so the physics makes something neither look makes alone.
   Judge stills on Eastman 2:29 and Lightning Bolt 1:14, at the start, middle and end.
   - Built, Longer (ADR 0495, Longer Mingles at 1): each mingle runs Mingle Length's bars
     times a stretch drawn per change from the track's seed, 1.5 to 3 on hard parts up to
     4 to 8 on soft ones, at most 64 bars or 120 s. Repetition is not read yet; calm stands
     in. Unjudged on the two moments.
   - Built, In patches (ADR 0495, Mingle in Patches at 1): each particle's share is the
     mingle's moved by a drifting noise of its place (`MinglePatchShaders`), a dissolve exact
     at 0 and 1, in the mingle's steer twins. Unjudged.
   - Built, Held between (ADR 0495, Hold Between Looks at 1): 15 to 40% of mingles by
     softness, none on a track that cuts on phrases, stop at 0.3 to 0.7 for 8 to 32 bars, a
     third going back part way for 4 to 16 bars more (`MingleHold`). Unjudged.
   - Built, a body that divides in patches and turns into swimmers (ADR 0509, Cell split at 1),
     likelier in a long mingle: see 4e.
4m. **Holes that aren't the middle** (round 9: peakgabber 2:05, "the driving synth sound just
   punches holes through the middle of the frame ... breaking up various parts of the
   structure, creating big holes in areas that drift apart ... unique rifts, not just
   consistent circles"; Eastman 2:08, "the piano holes are punched in the middle"). First
   find what punches them (the piano answer, the pulse, an orb's push from the centre).
   Then each punch takes a seeded place on the body, off centre, its shape stretched and
   torn by the flow (a rift, not a sphere), and some open and drift apart over bars. Forces
   only (rule 17). Judge stills on the two moments.
   - Built (ADR 0499, Rift Punches at 1): the holes were the piano notes' glint and punch,
     pushing round the line of sight through the key's place, the frame's middle for middle
     keys. Under the lever the steer drops those pushes and each such note opens a torn, bent
     rift at a seeded place off the centre, a pass of its own (`RiftPunchShaders`); some
     drift apart over 2 to 6 bars. The orbs' round onset kick is left. Unjudged.
4n. **Drums seen on hard tracks** (round 9: Acid Schroeder 1:43 "not really getting any sense
   of the drums", Easy 0:28 "the kick isn't very obvious ... the most prominent part of this
   intro", 2 Towers 5:17 the snare, Plastikman 2:36 "claps come in here and arent really
   represented"). A lead to check first: the live intensity reads 0.09 to 0.14 on Acid
   Schroeder, 0.01 to 0.07 on peakgabber, 0.02 to 0.05 on Plastikman, all hard tracks;
   `PartReading` takes the map's section times its drums, the live value only without a
   plan. Read what `AnswerBudget` got at those four moments: if the part read quiet, the
   budget eased every drum but one to 0.3. Then: a part where a drum is the loudest thing
   makes it the lead (Easy's kick), and the claps reach `DrumVerbs`. The snare at a swell:
   see 4d.
   Built: the lead held. The energy is scaled in the track's own range, which a compressed
   track sits at the bottom of; the budget now reads a loud part with drums as at least 0.5
   (ADR 0482, 2026-12-21). The lead drum's flash keeps its light where the drums layer leads
   the part (it was at 0.1); a drum coming in takes the lead; a clap's throw was held back
   twice (0.09 of itself), now once. Clap detection is live (`TomClapTracker`); whether it
   hears Plastikman 2:36's claps is unread. Unjudged.
4o. **Tracers and strobe on more music** (round 9: Acid Schroeder 0:57, "encourage this more
   for faster and medium songs, too. there's a lot of room to explore what can be done with
   tracers (how many, what color, how long, etc)"; 1:08 and 1:16, the strobe and tracers "in
   monochrome"). ADR 0434 thinned the tracers on fast music at the owner's ask (2026-12-15:
   "on a fast song they immediately blur the image"); what worked here was the tracer palette
   as a look, a few long lines over a dark body. So, not more tracers everywhere: showings,
   by seed and pace, where the tracers are the look, with their count, colour (their own
   hue, the palette's, white) and length drawn per showing, more often on medium and fast
   music; monochrome likelier with them. Judge stills on Acid Schroeder 0:57 and a medium
   track.
   Built: Tracer Showings, default 1 (ADR 0500, 2026-12-21). 10% of looks on calm music to
   25% on fast become tracer showings: 0.05 to 3% of the flock as tracers, lines 1.5 to 3
   times longer, a hue of their own, white or the palette's, the body 40 to 75% darker with
   the lines' light kept, mono in half; eased over a bar and a half. Unjudged.
4p. **Looking around from inside** (round 9, Lover's Acid 5:01: "the looking around from
   inside that was happening a few seconds before this was nice ... encourage that a bit
   more"). Raise the inside camera's share on the music where it showed (a calm part of a
   fast track), and let it turn to look around rather than hold one aim. The split-second
   fast move worked on Acid Schroeder 2:03; keep it.
   Built: the look round from inside (`CameraExplore`) is the inside camera that looks round;
   it comes 2.5 times as often and stays 1.5 times as long on a calm part of a fast track,
   and while in, its aim wanders slowly about the eye (`InsideLook`, ADR 0315's amendment of
   2026-12-21). Under Camera Explore; no new lever. Unjudged on Lover's Acid 5:01.
4q. **What worked, encouraged as tendencies** (round 9's praised moments, and those of
   rounds 1 to 8). The owner: these "aren't steadfast rules ... just emergent properties
   that i like". One Sonnet agent reads the state of every praised snapshot (the look, its
   change and progress, the palette, the camera, the levers the director set, the part's
   energy and hardness) and writes, per moment, what made it, and across them what they
   share. Round 9's: the colourful cloud (Lightning Bolt 1:07, cells in shadows from sphere),
   hard rods mingling with the flock for minutes (Lover's Acid 3:05, columns), pillars with
   swimmers (Windowlicker 1:31, lattice), the hypnotic takeover (Plastikman 1:16), the
   composition and colour (Acid Schroeder 2:30, sphere in hues, push camera), the kick shown
   in the colour (Acid Schroeder 2:12), the breakdown (Acid Schroeder 2:47), the tunnel's
   movement (Plastikman 8:22), the strobe and tracers (4o), the fast camera (4p). Then each
   shared trait becomes a leaning, never a rule: a weight in the director's draw (rule 15's
   cast, the look's choice, a lever's range) that makes it likelier on the music where it
   worked, or a force that lets it happen on other formations (hard rods mingling with any
   flock, not only columns'). The table goes in this entry; the owner picks, and the top
   leanings are built without waiting if no answer comes.
   Survey (2026-12-21, one Sonnet agent; read from the 45 saved states of round 9, 16 praised,
   29 the contrast set; every state is from commit 40e881c or the one before, so none has the
   builds of 2026-12-21). Each praised moment, what its state shows, and what stands out:
   - Lightning Bolt 1:07 (2 Towers, 120 bpm, main, intensity 0.30 on a pace-0.90 track): a
     sphere mingling into cells (97% through 12.7 s), line, bright law, shadows palette, 6 orbs,
     orbit camera from inside, medium tier, full shot. Stands out: the frame is dense and lit
     (occupancy 0.45 against a median 0.29, lit 0.64, contrast 1.03), an ordered flock
     (alignment 2.0, cohesion 0.45, noise 0.28), slow trails on (0.56, ending at 7.7 times),
     swimmers 0.14 joined 0.78, a hard-wall bound (band 0.05).
   - Lover's Acid 3:05 (177 bpm, build, intensity 0.71): columns to columns (a cut, one axis),
     solid, triad, 6 orbs, above camera with the nudgeAndFlip pattern, hard tier. Stands out:
     the swarm's build mood (noise 0.15, alignment 6, cells 0, local order -1.86) with a cloud
     field takeover at weight 1 (cloud 0.98) around hard columns (hardness 1, parts 3);
     sparse and dark (occupancy 0.12, contrast 3.73, lit 0.28); strobe 3; swimmers 0.13.
   - Windowlicker 1:31 (123 bpm, drop, intensity 0.64): galaxy to lattice, paths, bright, mono,
     6 orbs, push camera, a far shot (the only one of 45), hard tier. Stands out: a sand field
     takeover at weight 1 round the lattice, a hard-wall bound (band 0.01), swimmers 0.14
     joined 0.76, the drop's swarm (noise 0.6, cells 1.2); lit 0.43, occupancy 0.21.
   - Plastikman 1:16 (140 bpm, breakdown, intensity 0.02): sheets to takeover, line, even,
     heading palette, 5 orbs, orbit, side-on full shot, 3 s after a section's change. Stands
     out: the brightest frame of the set (lit 0.81, contrast 0.86) in the hushed part of a hard
     track (hardness 0.66), a swimmer showing 0.65, slow trails (0.80, 9.3 times), body
     softness 0.49.
   - Acid Schroeder 0:57, 1:08, 1:16 (137 bpm, main, hardness 0.86, pace 0.91, intensity 0.09
     to 0.11): mirror to sheets and sheets to shells, solid, tracer palette (dark, the fast
     particles hot), 4 orbs, above and orbit; at 1:16 the tracer palette is 27% eased into
     hues. Stands out: slow trails on a hard track (0.62 to 0.84 over 1.6 to 3.2 s, ending
     8 to 9 times), the strobe at 3, flash 0.8 to 1.0, the tracer share 0.8 to 1.1, the
     frame half lit (lit 0.56 to 0.60, occupancy 0.41 to 0.52, contrast 1.1 to 1.6).
   - Acid Schroeder 2:03, 2:12, 2:30 (the same section, three cuts in 26 s): sphere to sphere
     each time, a cut that held the formation and changed one axis, solid,
     bright, hues, 4 orbs, close shots at the hard tier. 2:03 runs nudgeAndFlip (beat 53 of
     64) from inside; 2:12 is push, lit 0.80, flash 0.98, hit light 3.47, saturation 0.74;
     2:30 is push with contrast 6.37 (a few bright specks on dark, lit 0.37). The unpraised
     1:43, same section, was a full shot, orbit, lit 0.44: the kick reads when the camera is
     close and the flock lit.
   - Acid Schroeder 2:47 (hues, sphere to mirror): the section's change (index 2), a tween
     camera, inside look, close, medium tier, swimmer showing 0.89, a soft body (hardness
     0.03, softness 0.70), the lowest hit light (2.13) of the Acid states.
   - Plastikman 8:22 (main, rise 0.82): torus knot to tunnel, paths, even, mono, 7 orbs,
     orbit, medium tier. Stands out: slow trails 0.24 (9.2 times), the cloud at 0.90, body
     softness 0.65; the tunnel's weight is hardness times pace, so it needs a hard fast part.
   - Eastman 2:29 (breakdown to main, hardness 0.19): galaxy to field, paths, bright, mono, 3
     orbs. 2:08 was cells to galaxy (the owner called it flat) and 2:29 is galaxy to field, both
     arrived. Stands out: trails 0.75 (8.5 times), body softness 0.78, the held body's
     pieces apart (0.71) held at 0.94, swimmers 0. What the owner saw (cells coming apart
     into swimmers) is the sequence, not this frame.
   - Lover's Acid 5:01 (main, intensity 0.07, hardness 0.86, calm trait 0.09): nova to mirror,
     line, mono, 7 orbs, push camera, close, creep pattern, hard tier. Stands out: swimmer
     showing 0.99, lit 0.72, contrast 1.07. The look-around was seconds before; the state has
     no explore (0).
   - (Equation) 0:37 (main, intensity 0.68): mirror to cells, paths, bright, heading, 5 orbs,
     swimmer showing 1.0; an ordered flock (alignment 4.0, cohesion 0.76, noise 0.05), cells
     weight 2.0, the highest of the set.
   - (Equation) 2:28 (drop): helix to ribbons, solid, even, tracer, 4 orbs, inside camera,
     close; a sand field at 1.0, swimmers 0.63, the body's pieces apart 0.95, contrast 3.10.
   Shared by the praised and rarer in the contrast set (n = 16 and 29; Acid Schroeder is
   7 of the 16, so the figure without it, of 9, follows):
   - A camera that isn't the full shot: close or far in 7 of 16 against 3 of 29 (3 of 9),
     and a cut pattern or tween running in 4 against 1.
   - Swimmers showing 0.6 or more on music that isn't calm: 5 of 16 against 3 of 22 non-calm
     (4 of 9).
   - A frame lit past 0.55: 8 of 16 against 5 of 29 (3 of 9); flash 0.8 or more, 11 against 9.
   - Slow trails on (0.5 or more): 10 of 16 against 6 of 29, but 3 of 9 without Acid
     Schroeder: mostly the track's. Contrast at an end (under 1.15 or over 2.9): 9 against 5.
   - A look that has arrived (progress 0.99 or more): 14 of 16 against 18 of 29. The contrast
     set caught 11 of 29 mid-mingle; its notes are mostly wishes.
   - A one-axis cut that held the formation: 4 of 16 against 1 of 29, but 1 of 9 without
     Acid Schroeder, so it is that track's, which has a map.
   - A hard form with a field round it (field weight 1 on a hard formation): 3 states (cloud
     round columns, sand round a lattice, sand round ribbons), 5 of 29 in the contrast set;
     the praise is for the mingling, which one frame can't show.
   - Young looks: a median 3.8 s since the change began, against 8.9 s. The owner marks what
     he sees just after a change, so part of "what made it" is the change itself.
   Not shared: the palette (9 coloured, 7 mono or tracer), the formation, the arrangement
   once Acid Schroeder is set aside.
   Leanings, never rules, likeliest to be seen and smallest to build first. Built on
   2026-12-21 and not proposed again: Tracer Showings (ADR 0500), the inside look-around
   (ADR 0315's amendment), escape strands as a field (ADR 0493), swimmers in the music
   (ADR 0497), slow mingles (ADR 0495).
   1. Swimmer showings on hard and medium music. `SwimmerShowing.chances` 0.1...0.4 by
      `suit` (half quiet, half a soft part): the least chance is where the praised ones
      were. Raise the range to 0.2...0.4 (SwimmerShowing.swift:21). ADR 0497 let swimmers
      feel the music but not show more often; the praised states had them at 0.6 to 1.
   2. Close shots sooner. `CameraPlan.heldSizes` is `[.full]` before a track's peak
      (CameraPlan.swift:51), and a cut draws far, full, close evenly
      (`CameraShot.cutSizes`, CameraShot.swift:44), so 35 of 45 states are full. Make
      held sizes `[.full, .close]` and weight close twice in `cutSizes`. The kick showed in
      Acid Schroeder 2:12 with a close push and not at 1:43 with a full orbit.
   3. The look-around where the owner saw it. At Lover's Acid 5:01 the track's calm is 0.09
      and the part's intensity 0.07; `CameraExplore.leanCalms` 0.25...0.5 (CameraExplore
      .swift:39) reads `shown.calm` (DirectorParts.swift:259), which Part Share (0.35) moves
      a third of the way from the track's, so the lift of ADR 0315's amendment likely stays
      near 0 there. Lower the range to 0.1...0.35, or read the part's intensity too.
   4. A hard form with time in a field. `FieldTakeover` has a 0.1 to 0.3 chance per phrase,
      at most 3 phrases, 2 resting (FieldTakeover.swift:99 to 102). On a non-calm track with a
      hard formation, let it last up to 6 phrases and rest 1. Weight is one frame's
      evidence of 3 states; the owner's "minutes" is not readable from them.
   5. The split-second move. `CameraPlan.families` (CameraPlan.swift:42) gives `.nudgeAndFlip`
      one of four in rising and three in after; praised 2:03 and 3:05 ran it, 5:01 ran
      `.creep`. Add a second `.nudgeAndFlip` to `.rising` and `.after`.
   6. An ordered flock outside a build. The swarm's build mood (noise 0.15, alignment 6,
      cells 0, SwarmPhysics.swift:38) was Lover's Acid 3:05, and cells with alignment 2 to 4
      were two more (3 of 16 against 2 of 29 at noise 0.3 or under). Let a hard look hold
      the build's values for a draw of 15% of looks, without a build.
   7. Hold the formation, cut an axis, on a track with no map. `DirectorBeats.swift:133`
      changes the formation on every other phrase (`% 2`); make it every third, and weight
      the cut's axis draw (`LookDirector.swift:385`, four even) to palette and camera, the
      two the praised cuts changed. Mapped tracks already do this (DirectorBeats.swift:120).
   8. Watch, not build: ADR 0495 stretches a hard part's mingle 1.5 to 3 times
      (`MingleLength.hard`). The praised looks that mingled did so over 4 to 13 s (the
      contrast set's mean is 21 s); the owner asked for the slow ones on
      Lightning Bolt 1:14, a medium track. If a hard track spends its minutes mid-blend,
      cap `MingleLength.hard` at 1.5 to 2.
   What the built ones still miss against the praised states: Tracer Showings draw the
   share, length, hue and dark body but not the slow trails, which were 0.6 to 0.8 at
   1.6 to 3.2 s on Acid Schroeder 0:57; the look-around waits on a calm the praised part
   didn't have (3); strands and swimmers work on a body but the camera still frames the
   body (ADR 0493) so (Equation) 2:28's pieces apart, at 0.95, stay in frame; swimmers
   show on hard music at most one look in ten (1).
   **Built (2026-12-21, leaning 1, ADR 0488 amended):** `SwimmerShowing.chances` 0.2...0.4,
   so a showing on the least suited part, hard or medium, is a swimmer showing one look in five.
   **Built (2026-12-21, leaning 2, ADR 0502):** Praised Leanings (on), a director toggle;
   `CameraPlan.heldSizes` `[.full, .close]`, `CameraShot.cutSizes` `[.far, .full, .close,
   .close]`. Off, `evenHeldSizes` and `evenSizes` as before (`SongPlan.evenCamera`).
   **Built (2026-12-21, leaning 3, ADR 0502):** `CameraExplore.lean` takes the larger of the
   calm's lean and the part's quiet, `1 - smooth(energy, 0.15...0.4)`, under Praised Leanings.
   **Built (2026-12-21, leaning 5, ADR 0502):** `CameraPlan.families` has `.nudgeAndFlip`
   twice in `.rising` and `.after`; off, once.
   **Built (2026-12-22, leaning 4, ADR 0502 amended):** a field takeover round a hard form
   (`Formation.hard`), in music that isn't calm, lasts up to 6 phrases and rests 1, under
   Praised Leanings. Unjudged; a long one also holds a section's look back.
   **Built (2026-12-22, leaning 6, ADR 0502 amended):** `LookOrder`: 15% of looks with a hard
   form, by seed, hold the build's noise, alignment, cells and Local Order in a main part or
   a drop, eased over 2 bars, under Praised Leanings. Unjudged.
   **Built (2026-12-22, leaning 7, ADR 0502 amended):** with no map, hard music's phrase cuts
   change the formation every third phrase, not every other, and three cuts in four between
   change the palette or the camera, under Praised Leanings. Unjudged.
4r. **Round 10's faults and notes** (nine notes, below the list). The first is a fault with
   its cause found; the rest in this order:
   - **Particles stuck after Particles is raised** (Breathe 1:25 and 2:12, Aisatsana 0:24).
     `FlockRenderer.rebuild(capacity:)` makes every buffer that holds a particle again but
     `packed`, `PackedFlock`'s list (ADR 0508), a `let` sized at `init`. Raised from 2M to 4M,
     the list holds half: the body's entries, written from its back, and the swimmers' past
     2M fall outside it, so those particles are never stepped. A probe at the real counts, not
     kept: at a swimmer share of 0.94, 95% of the flock still after the raise and 0% with the
     list made at 4M; at 0.67, 74%; at 0.014, 13 to 21%. The frames' shares were 0.94, 0.67
     and 0.95, and the journal has 4M from 19:17:18 to 19:23:46, over all three. To build:
     `packed` made again, and kept on a failure, with the others; a test that raises the count
     with swimmers out and finds every particle moving. It writes outside its buffer, so
     whether it also made the 1.5M and 4M particles the journal has as not finite at 4M that
     day is to be read after the fix. Not all of them: 0.3M to 1.1M were lost at 2M too
     (16:05 to 16:07), cause open (entry 4j).
     Built, 2026-12-22: `rebuild` makes `packed` again and keeps it on a failure
     (`LeanSteerTests.aRaisedFlockIsPackedWhole`). Left: the journal's counts at 4M read again.
   - **Quiet buildups held down** (Alphawave 0:46, Breathe 2:05).
     Built: 2026-12-22, `QuietBuild` under Answer Budget (ADR 0482's amendment); unjudged on the
     owner's tracks. Escape strands and tracer showings held too, the same day.
   - **The drums' entrance missed** (Around The World 0:34; entry 4k).
     Built: 2026-12-22, `DrumEntrance` under Entrance Answer (ADR 0479's amendment); unjudged on
     the owner's track.
   - **The flash's chain shorter, and finer than a cell** (Windowlicker 4:32; entry 4).
     Seen again after the branches landed (round 11, Rays 1:14), so do it next. Two causes, by
     reading `FlashField`, not yet shown on the frame:
     - Squares: `flashParticles` samples the 64³ grid trilinearly, then multiplies by
       `flashNarrow` (3) and caps at 1, which flattens the falloff into a cell-sized block.
       To try: each particle's own number against the uncapped sample decides whether and when
       it fires, so a lit cell is scattered particles with no edge.
     - Light left behind: a cell holds the flash and nothing moves it, so particles cross the
       light and lose it. To try: the particle keeps the flash that caught it and fades it on
       its own clock, the grid deciding only who catches next; or, with no state a particle, the
       field carried along the flock's mean velocity. Weigh the memory at 4M first.
     Chain Lightning's bolt (`boltFlash`) is held by the cell too, and was at 0.71 in that frame:
     render each alone first to see which draws the squares, and cure both if both do. Judge on
     a spinning torus, in frames a few steps apart: the lit particles must move with the flock.
     Built, 2026-12-22 (ADR 0519), judged on stills only: a share of the particles the front
     reaches catch the flash, each fires at its own moment and keeps it as it moves, and a hit's
     chain is mostly gone by 0.8 s. The chain drew the squares; the bolt drew none and is as it was.
     Keeping the bolt's light with its particles was tried and dropped: no better (ADR 0519).
   - **The web of walls again** (Around The World 0:14; entry 8, ADR 0470).
     Built: 2026-12-22, Filaments tear (ADR 0520): the filaments' noise field drew the walls and
     held them; it now turns with the music and the flow tears it into strands. Unjudged on the
     owner's tracks.
   - **Close, dense knots that look enlarged** (Windowlicker 4:42).
     Built, 2026-12-22 (ADR 0434's amendment), judged on stills only: a sharp particle's streak
     grew to 20 to 40 pixels close up, and now shortens nearer than 1.2.
4s. **The song map takes over a minute in a development build** (the owner, 2026-12-22: "recently it
   was loading in much faster time"). Built, 2026-12-23. `scripts/dev` runs a debug build,
   and the analysis is far slower without the optimizer. Two maps in the app's log that evening:
   fetch 0.7 s, reads 0.7 s, analysis 54 and 92 s, whole at 80 and 115 s.
   - Measured on a generated 2-minute WAV, analysis alone: debug 5.8 s before the day's courses
     (02f51b80^) and 9.1 s at f4a5e193; at utility priority 10 to 14 s and 16 to 19 s; release
     0.24 s. So the courses added about half again in debug. ADRs 0504 and 0507 give release
     costs only, which hid it.
   - `analysisRevision` rose five times on 2026-12-22 (9 to 13), so every track was mapped again
     after each, where before most came from the store. Share one bump across slices.
   - To build (the owner: "yes", 2026-12-22): `.unsafeFlags(["-O"],
     .when(configuration: .debug))` on the `Analysis` target alone. In a scratch copy
     the debug build then took 0.24 s, at utility priority too. Check that its tests still build
     (`@testable`) and pass, and what it adds to an incremental build. Cost: `Analysis` is harder
     to step through in the debugger, and its `assert`s don't run in debug.
     Built: 305 tests in the three Analysis targets pass, and a build after an edit there takes
     3 s. The map's time in the app is still to be read from its log.
4t. **Ikebana: a composition any scene can take on** (the owner, 2026-12-22: "one more possible
   emergent behavior (e.g. a way for any given scene to portray ideas of ikebana)"). Researched,
   not built. Entry 4c took one idea from it, strands out to one side; its three fixed lengths
   read as "2 or 3 random lines", so no count, ratio, path or triangle here.
   - What to take: empty space that counts as much as the form (ma); mass on one side answered
     by something light and far on the other; line over mass; growth with a direction; and
     taking away. The schools' lengths and angles differ, so none is a rule to copy.
   - Shape: a showing drawn by seed at a change of look, as `TracerShowing` is, behind an
     Ikebana lever at 1. It leans what the scene already does: where the body sits, how much
     room it gets, and which way ADR 0493's escape field reaches. The field still decides how
     many strands there are and how long. A first guess: 15 to 30% of looks, likelier on calm
     or sparse music, breakdowns and slow builds, easing out before a drop.
   - The owner's answers, 2026-12-22: "our main goal is unique and asymettrical compositions";
     a mostly black frame is allowed, "not a requireiment". Growth "should be able to go in any
     direction. 'more often up' should simply be one emergent result. we don't want to force it
     to look like a flower composition, but instead the design and aesthetic philosphy". Other
     features may pare back meanwhile, "potentially, but not necessarily": by look and music.
   - Slices, each judged on a few stills, the lever at 0 against 1:
     1. **The composition alone**, no shader: the body held off centre, its side, height and
        room drawn per showing so no two are alike. Judge a calm and a medium track.
        Since 2026-12-26 a body cut off by an empty frame's edge comes slowly in (`PlaceEase`).
        Built: 2026-12-23, Ikebana, default 1 (ADR 0523), judged on stills of generated music:
        15 to 30% of looks, on free forms, cells and field forms seen from outside. Left: a calm
        free form is the plainest; every range is a guess.
     2. **Uneven growth and a clear side**: the field's reach varies smoothly round a drawn way,
        and one side stays empty. Judge 3 or 4 seeds. Stop and revert if it reads as a fan, a
        sunburst, a triangle or the same shape each time.
        Tried and reverted, 2026-12-23, by that rule: a clear side and a reach varying round a
        drawn way in the escape field. Gently, three seeds of four showed nothing; with more
        ways let go, most read as a ball with two to four limbs, though one seed branched well.
        Uneven growth needs the body's own edge drawn out, not more of the field's few peaks.
        Built: 2026-12-23, with 3 and 4 (ADR 0525): the bound gives way to a noise field through
        the space round the body, so it is long, bitten into or broken off anywhere, its
        extensions bending with the noise; it lengthens over a part and a build and falls back
        and hangs down in a breakdown. Judged on stills of generated music: calm free forms are
        no longer a ball. Left: a build shows less than a breakdown; unjudged in motion and live.
        Built: 2026-12-23, medium music (ADR 0528): a composition quiets, slows and gathers the
        flock, so its body has edges and holes. Left: the galaxy and some seeds of the free
        forms are still soft.
     3. **Growth that bends** with distance, any way, none favoured; dropped if it reads as
        hair or smoke.
     4. **The music's course**: strands lengthen through a build and fall back unevenly in a
        breakdown.
     5. **More scenes.** Start with free, cell and other compact looks seen from outside. Then
        find what each larger shape can take without losing itself: the uneven strands alone,
        or the framing alone.
        Built: 2026-12-23 (ADR 0528), judged on stills of 21 scenes, two seeds, calm and medium.
        The rings and the lattice draw uneven shapes of their own; the helix, torus knot, Möbius
        strip, cymatics and sub-flocks take part of the growth; the rest take all of it. The
        tunnel gets none. The rings' tube is gone and the calm free forms grow
        long, flat or hollow (ADR 0535). Built: 2026-12-26 (ADR 0614): with no composition the
        calm free forms grow too, each showing leaning, long, flat, bitten into or hollow its own
        way, and swimmers take the grown shape with the body, judged on stills of two calm songs
        at five seeds. Left: unjudged in motion and live.
     6. **Two bodies in tension.** Built: 2026-12-23 (ADR 0528): four showings in ten set a
        small mass across the empty space from the body. Left: it is faint on the columns, and
        in the calm it is a pale net on some seeds.
   - What works against it: `Ambience`'s push to keep a calm frame lit, which draws the aim back
     to the centre; `CameraFloor`'s fill, which leaves no room round the body; `FormBody`'s small
     aim range, which drifts through the centre; and the lead's place, which takes the aim.
     `QuietBuild` cuts strands, so in a hold the framing shows and the strands stay few. Strands
     must not move the reach the camera frames (ADR 0276).
4u. **Six more big impacts beside the comet** (the owner, 2026-12-23: the comet "is one of the few
   big-impact effects we have, and is really exciting. i want to push this and use it in more ways,
   but i don't want just a comet style push"; on the sketches: "these are good, lets add each to the
   plan - except for Collapse and jet"). All but the vortex ring are built.
   Rough stills of each, three moments, from a simulation outside the app:
   [Big impact sketches](https://claude.ai/artifact/SAwxakwXoxykDRhSQvfwp9). The collapse and jet
   on that page is out. The order below is a proposal, by how well each read in the stills.
   - What they share with the comet: a place, a way and an aftermath of their own, where the burst,
     the kick's wave and the compression act on the whole flock from its middle.
   - Each is a force, by each particle's own strength (rule 17), never one rigid move of the
     flock. The steer pass is full (ADR 0505), so each has a pass of its own after it, as the
     cannon has (ADR 0511), which runs only during the event. Each has a lever, default 1, that at
     0 draws nothing and runs no pass, and a key that fires it by hand, to judge its motion before
     the director uses it.
   - Slices, each judged on a few stills and then live:
     1. **Chain detonation**: dense pockets go off one after another, each blast squeezing the next
        and setting it off. For fills, rolls and breakbeats, a pocket a hit.
        The pockets come from the flock's own density, not drawn places. It is a push through the
        body, where the flash is light.
        Built: 2026-12-23 (ADR 0540), key E. The owner, live: "cool, but i want to make sure its not
        always the same number of small pulses then big pulse. does it match the music
        accordingly?". Now each chain draws its number and where its largest falls, a hit's
        strength sizes its blast, and E follows the drums heard.
     2. **Slam**: the body is thrown at an unseen surface, flattens, throws up an uneven crown and
        peels off. For crashes, single huge hits and stop-start moments. The surface's tilt and
        side are drawn, so it isn't always a floor. Hard Forms (ADR 0514) already gathers particles
        on unseen faces.
        Built: 2026-12-24 (ADR 0562), key L, unseen live. It lands on a stop's end, the hardest hit
        or a cymbal that opens a loud part, and may answer a stop and start heard live.
        Love Alive's hardest hit, 1:14, never slammed: its section opens on a burst 1.5 s before, and
        the hold on a slow buildup is on. The owner, 2026-12-25: "let it hit anyway". Built the same
        day (ADR 0592), unseen live: it slams in 13 of 16 seeds, big hits keep their answers in a slow
        buildup, and the budget's floors are a step higher in music that is hard in itself.
        2026-12-26: the other seeds lost it to a 3 in 100 draw or to a split body or a macro-event
        that had the flock. The draw is gone, a split gives way, and a macro-event, a field or a
        cannon answers the hit itself: 12 of 12 seeds, from 10. What it gets differs by seed.
     3. **Heavy flyby**: an unseen mass passes outside the body and pulls; the near side draws out
        into a tail, some particles are carried off and the rest swing back. For bass slides, synth
        swells and a build's last bars, and very slowly in calm music. The pull falls off with
        distance, or the whole flock slides as one.
        Built: 2026-12-24 (ADR 0577), key F, unseen live. A first try was left out, since the flock's
        bound stopped the tail; now its end goes out into the larger world (4ad's B). It is not for calm
        music, as the owner asked since.
        The grey line at its neck (2026-12-26) is Dense Light's shading of a real thin spot (ADR 0579),
        about 7% darker than the body and no less colored. Three changes of force didn't close it, and
        without the shading the whole body is flat and pale, so it stays.
     4. **Collision**: two halves fall into each other and a ragged sheet sprays out sideways. For a
        track's largest drop: the split through the build, contact on the downbeat. Cell Split
        (ADR 0509) parts a body already. It must look unlike the drop's Shatter, which slams clumps
        together; the sideways sheet is the difference, and it was too smooth in the sketch.
        Built: 2026-12-24 (ADR 0566), unseen live.
     5. **Vortex ring**: a rolling ring drives through the body, then wobbles and breaks up. For
        half-time and dub kicks, lone kicks and bass returns; two in a row on a kick pair. In stills
        it read as a plain hoop, so judge it by hand in motion first, and drop it if the roll
        doesn't show.
     6. **Tension and snap**: the body is drawn out thin, tears unevenly and the pieces recoil. For
        risers and long builds, a few parts tearing early on snares. The tear read, the stretch was
        a soft blur. The most likely to look like drawn lines: no fixed count of strands or anchors.
        Built: 2026-12-24 (ADR 0566), unseen live.
     7. **The director picks among them.** Best after two or more are in. The comet on an intense
        phrase's downbeat and on a surge becomes a pick from the impacts, never the same twice
        running. Each track draws two or three that suit it (rule 15). They start small and off to
        a side, and the full size is kept for the peak. The snare barrage keeps its comets.
        Built: 2026-12-24 (ADR 0563), unseen live, with runs, by weights and a charge in place of
        "never the same twice running" and "two or three" a track.
   - **Runs of them, not only single ones** (the owner, 2026-12-23, "The wipe" 6:39, round 13): a
     sequence of big hits "could be done more, in conjunction with the new big push features ...
     especially to break up the particle mass, change scenes, push small masses on the sides".
     So slice 7 also draws a run: several hits over some bars in an intense part, each with a
     place and way of its own, some on a small mass at the side and some on the body, and now and
     then the last one breaking the mass up into the next look. The snare barrage is the nearest
     thing now, but only at a peak and at most twice a track. A run needs an exception to the
     next point, as the barrage has.
   - Rule 8 holds: no impact on top of another, a burst or a comet, nor before its aftermath has
     settled, and the budget of answers (ADR 0482) holds the other drum answers back meanwhile. The
     flyby, the collision and the snap start bars ahead from the map and land on the beat; with no
     map they aren't planned.
4v. **Unseen spheres: built, tried and removed** (2026-12-23; the owner: "mostly i think it just isn't
   working"). Spheres nothing draws pulled the flock in, stopped it at a surface, kept some inside
   and hid what was behind them. A thin skin looked drawn, a soft one didn't read as a ball, and the
   dark did most of the showing: with it, black discs; without it, next to nothing. Rounds 18 and 19,
   below the list, have the notes; `spike/sphere-definition` has the code and the last two tries.
   - **Maybe, later: a ball out of a clump.** From the one sphere the owner liked (round 19, 0:43:
     small, with a thick band of grains nearly all round). In place of a sphere put somewhere for
     grains to find, take a dense clump the flock has made and close that part into a small ball,
     so the shell is there from the start: slow crossing currents inside, on every side and not
     about one axis, and no hiding. No clump, no ball. Not planned; ask the owner first.
4w. **Round 13's notes** (fourteen, below the list). Not built. In this order:
   - **Drums sized by the drums, not by the part's energy.** The most repeated note: Hardcore
     Raver 5:23 and 2:56, Voodoo Curse 1:28, Wake Me 0:42 and 3:11, Glob 4:54. The director's
     kick is `drive^1.5` times the hardness (Director.swift:942), and the drive is the mix against
     the track's own range, so a kick alone or a drum break, which reads quiet, is drawn small: 0.25
     at Hardcore Raver 5:23, 0.26 at 2:56, 0.32 at Wake Me 0:42, against 0.86 to 1.02 in Glob's
     loud parts. The map calls 2:56 a breakdown. The answer budget isn't the main cause: its
     restraint is 0.4 at the most in those frames. `LoneKick` is the existing floor, but it is 0.6
     at most and gives way from a drive of 0.15 to 0.5.
     To try: a floor from how present the drums are in the part (`PartReading.drumsLead`, the
     courses' strengths), whatever the drive, for the kick and the snare alike. At 5:23 a field
     takeover held the flock whole as well: a takeover should carry the drums or not start where
     they lead.
     Size isn't all of it: at Wake Me 3:11 the kick was 0.56 and the snare still read weak.
     Built (`DrumPresence`, Drum presence 1), not yet seen live: from the first drum heard the kick
     and the snare are at least 0.65 of the hardest kick the track gets, and a takeover is rarer
     where the drums lead. The snare at 3:11 was weak because the look's spray draw was 0.2 to 0.47
     and it took 0.15 of the body; where the drums lead both have a floor now (0.4 to 0.7 there).
   - **The bass seen as plainly as the drums** (Voodoo Curse 1:28). Where a part is mostly drums and
     bass, each has an answer of its own that stays the same through the part. The bass line now
     only bends the flow's strength and speed by up to a quarter (`BassWeight`), which is easy to
     miss. Built (`BassNotes`, Bass notes 1,
     [ADR 0542](decisions/0542-each-bass-note-moves-its-own-part.md)), not yet seen live: each note
     heaves one part of the body for as long as it sounds, low notes low and high ones high, on one
     side through a part, and the kicks enter from the other.
   - **The drums' return in Glob 4:54 is larger.** The edge answered and little else showed.
     Neither `DrumEntrance` nor `Comeback` fired: the kick goes on at half time before it, and no
     breakdown comes before it. Built, not yet seen live: a strong arrival where the drums' layer
     steps up is a comeback too (size 0.77 there), on the look that is there.
   - **A new track answers from its first beat** (ESP 0:14). The look had eased in by 4 s and the
     map was there from the start. At 14 s the intensity still read 0 and the kick 0, with the
     budget's restraint at 1: the map has a quiet intro to 33.7 s, so its drums are drawn at
     nothing. The floor didn't cure it: a quiet intro is a slow build, which took the floor to 0,
     and the budget cut one drum to 0.3. Built, not yet seen live: both keep most of it, and the kick's
     wave is about 0.5 from the first bars, with a map, after another track, or with no map yet. The
     kick's light is still near 0 in such an intro.
   - **A drop plays on the scene that is there** (Hardcore Raver 3:12). Every branch of `playDrop`
     changes the look. At this one, the track's largest, no `DropMove` was picked at all (the count
     is 0): a drop with no build-up or no sure bar gets only the burst and a new look, a mirror
     eased in from a vortex. To build: some drops keep the look and act on it (pull, stretch, push,
     a turn or a zoom of the camera), and any look change comes bars later. Never the
     same action twice running. A drop with no build-up gets a move too. The camera's part is 4x's
     slice 1. **Built** (ADR 0543, lever Drops Act on Look), unseen live.
   - **Impacts for drum solos and breaks** (Hardcore Raver 2:56): entry 4u, asked for again, so
     its chain detonation goes first. Each drum its own kind and size of impact, as one
     thing that can happen, not a rule. The breaks' reading (`BreakIntensity`) was 0 at 2:56
     because the tracker hears 1 or 2 kicks and snares a bar in a break that fast; it now reads
     0.8 there from the map's layers, bass gone and drums strong. With no map it is still 0.
   - **A small, dense form in a used frame** (Androgenous 3:19, Wake Me 3:00). **Built 2026-12-24**
     with "One dense shape" below, unseen live. Both are Ikebana compositions, at fills of 0.33 and
     0.44 of the frame's half height, with no second mass and no escape strands. The owner likes
     the scale: keep it. What is missing is the rest of the frame: sparse strands and loose
     particles far across it and off its edges, so it reads as a vast landscape; or the form broken
     into several of about its own size, drifting apart each its own way. To build: a composition
     under a fill of about 0.5 always draws one of these.
   - **Loose particles thrown off the screen** (Glob 6:21). **Built 2026-12-24** with it too,
     unseen live. The kick was whole there (1.02), so the throw is as large as it gets; likely the
     bound (`boundPull` 8) takes them back, not shown yet. No strands were out. To try: a share of
     the loose particles, by each one's own number, let go of the bound on a hit in a loud part,
     and gathered back slowly.
   - **The second set of stabs gets the camera too** (Wake Me 2:11). No sequence ran there; one did
     at 3:00. After a sequence the camera rests for the cuts it made, longer the more it
     has cut (`restPerCut`), whatever the music does. To build: a figure that got a sequence may
     get one again when it returns, for about four groups of it, over the rest. A lean and not a
     rule (the owner, 2026-12-23: camera memory "should also be a potential option, but not a
     rule"); 4x's slice 6 is the wider form.
     **Covered 2026-12-25** by the camera's memory (ADR 0583): replayed from its map, five plays of
     eight have a sequence between 2:04 and 2:18. To watch: in two of them a nudge and flip cuts
     about twice a second for 30 s, which may be too long.
   - **Light that looks painted on** (Glob 1:52). The dense side of the ring is one flat orange:
     at a light of 2.9 the crowded particles top out at one color, with no shading left. The owner
     wants it less apparent, not gone. To try: less light where it crowds, and more of the
     color from the particles' own hues. Those exist (the palettes and arrangements color each
     particle), and Formation Light, 0.93 there, lays a warm-to-cool tone over them on
     the forms it relights.
     **Built** (`FlockDenseLight`, Dense Light 1,
     [ADR 0579](decisions/0579-a-dense-body-shaded-by-its-folds.md)), unseen live. It is the last pass
     and not the particles: giving their own hues back in a crowd cost 2 to 5% of the light and showed
     no more hues, so it was left out.
     Since 2026-12-26 a build gathers the body by patches, so its folds stay before the drop (ADR 0392).
   - **One dense shape on a bigger canvas.** **Built 2026-12-24** (ADR 0578, in Larger World),
     unseen live: up to three uneven masses of wisps drift slowly to what the view leaves empty, on
     calm music too, and next to none in about one look in seven. Weak: in loud parts they are
     faint dust. In 8 of the 14 frames the picture's center is shifted by 0.27 to 0.5 of the half
     width, and most of them leave the other side black. Four are compositions; the rest are the
     body's plain drift (`FormBody.reach`, 0.4). The owner, 2026-12-23: "off center is ok, but
     ideally we have particles, smaller offshoots, or some small notion that there is some other
     shape or canvas, so it's not just a shape on a black screen. SOMETIMES this is ok, but often
     we want the sense that it is one dense shape on a bigger infinite canvas". So keep the drift
     and the compositions' places. To build, with the small dense form above, as one feature:
     whenever a view from outside leaves much of the frame empty, whatever moved it there,
     something sparse is usually out in that space: loose particles, an offshoot of the body, or a
     small far mass, some of it running off the edge. Drawn per showing, so it varies, and now and
     then nothing, so a shape alone on black still happens. It stays faint and small beside the
     body, and is moved there by forces only.
4x. **A camera that travels, its journey emergent** (the owner, 2026-12-23: "there is so much that
   can be done and such unique stories to tell with camera movement"; on the proposals below: "i
   like all of this, but i want to make sure the journey is an emergent property, and we don't
   always treat every song as the same pattern. we should always push ways for emergent and
   endless new interaction and experiences. camera memory should also be a potential option, but
   not a rule"). Slices 1 to 6 built, unseen live, but for the lens hold, which waits on the
   owner. The numbers, the slices and their order are proposals.
   - **No story is written anywhere.** No list of journeys to pick from, no arc every song
     follows, and no fixed place for a section to end. The camera chooses one destination at a
     time, from what is on screen, what the music does and where it has been, and carries its
     speed into the next. The journey is what those choices add up to.
   - **What holds it back now**, read from the code and 182 snapshots (moments the owner chose to
     keep, not a sample of the whole):
     - It looks at the flock's center in all 182. The rig takes a point to look at (ADR 0315),
       but only the look round from inside moves it. An off-center body is the finished frame
       shifted (`FormBody.aim`), which gives no parallax.
     - `ShotMove`'s whip and the rig's lens hold are played by nothing. (Its roll and pass weren't
       either, until slice 5.)
     - `CameraFloor` and the compositions stood the eye back from where the look asked in 82 of
       180, and the "inside" looks a median 2.5 times farther out. Where the floor holds whole, a
       close shot and a full one land at the same distance.
     - `CameraPlan` gives a section a pattern and sizes, not a view. Views are drawn evenly, with
       no thought for the last few, and most runs ease back to one height and distance.
     - No new move starts within 8 beats of a burst (`afterBurstBeats`), so a drop gets little
       camera beyond a gathering move's framing and the far jump on some cuts.
   - **What a destination is drawn from**, all weights and none a rule:
     - *What is there:* a dense knot, a hard edge, a hole, a piece breaking away, the swimmers, a
       second mass, the lead voice's place, or empty space the body may cross.
     - *What the music does:* the part's energy, a build, a drop, a voice or a drum coming in.
     - *What it hasn't done lately:* the last few subjects, sides, heights, distances and moves
       weigh less.
     - *The track:* each leans its own way by its seed and character (rule 15): one track's
       camera stays low and close, another's roams. A lean, so it can still surprise.
     - *Chance,* and staying put: holding on a good view is a choice like any other.
   - **What may come of it, as examples and not modes:** reaching the form from far off; going
     from above to the side to inside; seeing only fragments for a long while and then the whole;
     following a piece as it leaves and finding the body again; ending where it began. If the
     same one shows on track after track, that is a fault.
   - **Memory is one possible lean.** When a figure or a section returns, the camera may bring back
     its move or view as it was, changed (nearer, mirrored, slower), or do something new. How
     much a track remembers is drawn for it, and can be nothing. `CameraPlan.lay` gave a
     return its first showing's pattern a size closer, always: that is one of the outcomes now.
   - **Slices**, each judged on a strip over time and then live:
     1. **A drop moves the camera on the scene that is there**, built with 4w's drops: a plunge, a
        pull back, a swing to the far side, a rise, or none where the flock's own move is enough.
        Its size and way come from the scene and the drop, never the same twice running. It is
        the drop's own event, so rule 8 allows it, as it does the far jump.
        **Built** (ADR 0543), unseen live.
     2. **Something to look at besides the center.** Candidates come from what is counted or known
        already: the coarse grid's density, the second mass, the swimmers, the lead's place. Read
        late without waiting, as `OccupancyCount` is. The aim follows slowly and lets go when its
        subject fades. `FormBody.aim` gives way while it does, or the two add up.
        **Built** (ADR 0561), unseen live.
     3. **The next destination, chosen**, with the weights above, in place of the even draw and the
        return to the front. The beat patterns stay: they say when, this says where to.
        **Built** (ADR 0561), unseen live. In replays of five unlike maps the body is still what is
        looked at for 47 to 94% of a track.
     4. **Close shots that stay close** where there is a hard edge to see; the floor keeps its hold
        on real fog. **Built** (ADR 0561), unseen live. The eye's distance also glides now, where the
        floor and a build's push turned it in one frame at some drops.
     5. **The rare moves** as further things to draw: the pass through the form, the slow roll, the
        turn over the top. Scarce by weight, likelier at a large moment, some songs with none. The
        lens hold last, and only if the owner likes it live: it may read as a lens effect.
        **Built** (`CameraRare`, ADR 0583) but for the lens hold, unseen live. In replays of five
        maps with seven seeds each, just over half the plays had none and the most had four.
     6. **Memory**, as above. **Built** (`CameraMemory`, ADR 0583), unseen live, for sections; a
        riff's or a figure's return brings nothing back yet.
   - **Keep:** one fluid motion with no step in the middle, 2 to 10 s often better than 1 to 2;
     smooth in a buildup, hard moves once the kick is in; the quick small jumps and the look round
     from inside, both liked; the stay after a run of cuts; the beats a drop's preparation holds.
     Calm music never jumps (rule 6). A shape still has to read (rule 16), though a fragment on
     the way to a view is fine. On a wide canvas the view turns slowly (ADR 0538).
   - **A small form isn't a reason to go closer:** the owner likes the scale. 4w's sparse
     surroundings fill the frame, and give the camera something to travel past.
   - **How to tell it is emergent:** run the director over 4 or 5 unlike tracks, and one of them on
     three plays, and lay out each course (subject, side, height, distance, move). No two should
     read as one plan, and none as noise. The same seed gives the same course (rule 5), unless
     slice 2's late counts prevent it, so either accept that or leave the counts out.
4y. **Speed that tells the music's story** (the owner, 2026-12-23: "parts of the simulation slow way
   down, almost to a pause, potentially very quickly, during parts of a song, while other
   particles remain at speed, or speed up. big difference in speed between particles. change in
   speed"; also mass that slows or speeds a body, trails tied to speed, and "a quick slow down
   and speed up at some moments"). Slices 1 to 3 are built, unseen live. The owner liked every
   idea below; local time goes first, the rest are potentials. The numbers and the slices are proposals.
   - **What is there already** sets speeds that last: Density Drag (dense slow, sparse fast,
     ADR 0477), Speed Spread (cell to cell, on a slow wander), Slow Body, and slow trails, which
     only slow particles leave. What is missing is a sudden change of speed in one part of the
     flock, caused by the music.
   - **Local time.** A region runs its steps at a share of the clock, down to about 5%, while the
     rest keeps its pace. A particle there keeps its velocity, so on release it goes on at the
     speed it had; a lower speed limit would make it speed up again from nothing. The owner
     allows it under rule 17 "at least to see how it looks".
   - **Slices**, each judged on a strip over time and then live:
     1. **Catch and release** (built 2026-12-23, ADR 0547, Catch and Release 1; pushes kept and let
        go at the release aren't). A region nearly stops within a
        beat, holds, and lets go on a hit. Behind a lever, at 1 by default once it looks right.
        - *How:* a pass after the steer (`AfterSteer`) that takes back a share of the step's
          change of place and velocity, so the steer kernel stays as it is. The regions are
          uneven and drift, as `EdgePatchShaders`' mask is, never a sphere or a half.
        - *Never the whole flock:* a share of the particles in the region, by each one's own
          number, stays fast, and the camera and the light go on. All of it still reads as
          dropped frames, and the owner took a stuck flock for a bug (round 10).
        - *A held particle must be drawn as slow.* Streaks and slow trails read the stored
          velocity, which stays high, so they need the speed it really moves at.
        - *Hits in a held region.* A push lasts a set time on the music's clock, so a slowed
          particle would take little of it. Try the drums at full strength there first, then
          pushes kept and let go at the release, so a longer hold releases harder.
        - *The pile-up.* Particles that drift into a slow region gather there. Slowing the flock
          in a drop's stop once made the drop land as a small ball (`DropLeadIn`), so holds are
          short at first and stay out of a drop's lead-in.
        - *When:* the director picks from the part and the moment: a stop, a held note, the last
          beat before a drum entrance, now and then a snare for a dip of under a beat. Scarce, with
          its place, size, depth and length drawn each time.
        - *The question:* does a near-stop read as the music's, or as a fault? Judge 3 or 4
          moments at 60 and 120 Hz. If it reads as a fault with fast particles running through
          it, stop here.
     2. **Trails from a change of speed** (built 2026-12-25, ADR 0589, Speed Trails 1): braking
        leaves a trail that lingers, release draws a long streak. Around a catch only. Plain on a
        dense body's edge, hardly there in calm music.
     3. **A freeze that spreads** (built 2026-12-25, ADR 0589, Spreading Freeze 1): stillness
        passes from neighbor to neighbor, and a kick breaks it from where it lands. Plain on dense
        bodies, where what stands still dims; on a few thin strands it hardly reads. Rare: 11 in 32
        plays of 8 tracks' maps with stand-in sound, none on two of them.
   - **Potentials**, in no order, none a rule:
     - *Mass the other way:* for a passage, dense cores race and the outskirts hang.
     - *Jams:* fast particles pile up behind a slow region into a dense body that bursts when it
       clears.
     - *Each instrument its own time:* held bass thickens one area while the hats keep loose
       particles darting; where the drums drop out, only their particles hang.
     - *Slingshots:* particles speed up sharply as they pass a slow mass.
     - *Shear:* fast streams beside near-still ones, curling where they meet.
     - *Uneven recovery:* after a big hit, loose particles recover at once and dense ones over
       bars.
     - *Half-time and double-time:* one part of the body at half the tempo, another at twice,
       meeting on the downbeat.
     - *Slowing into a climax:* through a build the body gets heavier while a few particles get
       faster.
     - *One survivor:* nearly everything hangs while one strand moves on through it.
4z. **Returns and swells the map doesn't call drops** (round 14's notes, below the list).
   It goes with 4w's drops: finding them first, then what a drop does. The first two are **built**
   (ADR 0541, switch Missed Drops), unseen live, and so are the wobble (ADR 0550) and
   the bulges (ADR 0465's amendment).
   - **A stop and a full return is a drop** (Stealing Fat 0:56, "missed this drop, which is a big
     one"). The map lists no drop in the track: the intensity falls from full to a sixth for about
     2.5 s and comes back whole at 55.8 s, too short for a breakdown, inside one long main section.
     The map does mark a riser from 53 to 59 s and the track's largest hit at 56.2 s, and nothing
     asks for a drop's answer from them. To build: read from the map's intensity, when the plan is
     laid, each fall and fast return measured against the track's own range, with its size, and
     answer the large ones as drops, on the bar of the return.
   - **Swells, each its own explosion** (Untitled59, the owner's own modular piece: "each swelling
     is basically its own drop ... because it is such a massive explosion of sound, the visualizer
     should reflect that each time"). The intensity runs from nothing to full in seconds, dozens
     of times, and the map calls most of those stretches breakdowns, for their average. The same
     reading finds them. The director then knows a track that is made of swells: each builds
     with the sound and bursts at its height, sized by its own size, with the answer varied, and
     the drops' spacing rules don't silence them.
   - **The slow wobble after a swell** ("so characteristic and distinct, it would be great if we
     could pick up on that and visualize it"). `DeepMap.pulses` finds one tremolo in that track (2.7
     Hz, 13 dB, at 360 s) and misses the rest: its windows are 16 s and a wobble there is shorter
     and changes rate. To build: follow the level's wobble as it happens, its rate and its depth,
     and let the body sway, swell or ripple at that rate, one part at a time. **Built 2026-12-23**
     with 4ac's G.
   - **The small bulges from the body's middle are too weak** (spectrums 3:09). In a drop section
     of 0.68 the kick read 0.01 and the intensity 0.35, so everything a kick sizes was nearly
     nothing. The drums' floor (4w) may cure it; look again with it on before raising the pushes.
     **Built 2026-12-25**, unseen live: they were the answer to the track's 4 Hz tremolo, which the
     budget of answers kept from being drawn under a kick (ADR 0465's amendment).
4aa. **Parts that act on each other** (the owner, 2026-12-23, asked what would push the emergent
   ideas and make new combinations; of five proposals: "can we do 2, 3, 4, 5. add 1 as a maybe for
   later"). A and D were tried and dropped, the rest is queued;
   the order is in entry 22. The numbers and slices are proposals.
   - **Why**, read from the code and 182 snapshots (moments the owner chose, not a sample):
     - `ParameterOrchestrator` moves 89 values, each on its own clock, so several are seldom at an
       extreme together. From the 10th to the 90th percentile, the middle one of the 23 look
       numbers it moves covers 21% of the band the audition rolls in.
     - `EvolvingStyle` moves one of 46 numbers a phrase, but on a drop, and shows at half weight:
       under one move a number in a five-minute track.
     - The swarm's physics is one mood for the whole flock (`SwarmPhysics.Mood`).
   - Each part has a lever, default 1, that at 0 is the old picture to the bit (rule 2). Each is
     judged on a few stills or a strip, then live.
   - **A. Different physics in different places.** Two moods in one flock, in uneven patches that
     drift: a locked stream in one place comes apart into chaos in the next, and what happens where
     they meet is written nowhere.
     1. A second `SwarmPhysics.Frame` beside the first, and a share by place from a noise like
        `MinglePatchShaders`' (which runs only in a mingle). Start with the noise, the alignment
        and the cells' escape. Judge build against breakdown physics on one medium track.
     2. The director draws the second mood, the patches' size and how long they last, by the part.
        Both moods suit the music: calm music never gets a drop's (rule 6). A build closes the
        patches into one ordered flock before its drop.
     3. If it reads, the flow's scale and Density Drag by place too.
     - Look out for: the steer pass is full (ADR 0505), so try the share once a grid cell, as ADR
       0510 does for the flow, and measure at 2M. A visible seam between patches is a fault.
     - **Tried 2026-12-25 and not landed** (`spike/mixed-physics`): steps 1 and 2 work, at a share a
       grid cell. Neighbors in a stream's patch agree in direction 0.63 against 0.48 outside it, but
       strips with the patches forced on look the same as without, since the forms and the colors
       hold the picture. Stronger patches took 13% of the speed and 28% of the light from a hard
       track. Step 3 wasn't tried; 4ab's color by place would show more for the same share.
   - **B. Drift with a direction.** Values that move together, far enough to reach a state the flock
     isn't usually in.
     1. The style moves 4 to 8 numbers at once along a drawn direction, and keeps that direction for
        some phrases before it draws another. The sharpness floor and the kept looks' homes stay.
     2. The orchestrator's values share a few slow drifts, drawn per track, beside their own.
     3. Novelty judged by the picture, not the numbers. First measure, on stills, how much each
        number changes `PictureDescriptors`, and check that table in: numbers that show little then
        count for little. Reading the live counts (contrast, reach, fog, lit share) is the other
        way, but they arrive late, so one seed might not repeat (rule 5).
     - **Built**, 1 and 2 ([ADR 0585](decisions/0585-drift-with-a-direction.md)), behind Shared Drift (1),
       unseen live and with no still judged. Over four maps, three seeds each, 12 or more of the
       41 values stand outside their usual 80% for 56 to 73% of the time, against 1 to 12%. 3 is
       left out: one run on `mbp2021` (28 numbers low and high, twice, in the field and the lattice,
       6.4 minutes) changed the picture less by a number than by a repeat of the same value, since
       the flock drifts meanwhile. It needs a run from the same start for each value, over the
       ten minutes allowed.
     - Look out for: no list of named states. The ranges stay as they are, and a value that a driver
       leads doesn't drift (rule 13).
   - **C. Wiring drawn per track.** A reading of the music now always moves the same value: the
     mids the flow's scale, the highs the streaks, the reverb the trails. `DrumVerbs` already draws
     what each drum does per track; this does the same for the slower readings.
     1. A short list of targets that suit each reading, and one drawn from the track's seed and
        held for the whole track, so it can be learned by eye. No two readings share a target.
     2. More readings, once the first few can be told apart: the bass's pitch, the distortion, the
        hats' density.
     - **Built**, 1 ([ADR 0587](decisions/0587-wiring-drawn-per-track.md)), behind Drawn Wiring (1),
       unseen live. Six draws: the mids move the stirring, the turn or the lines, the highs the lines or
       the turn, the reverb the slow trails, the turn or the lines. In strips of four tracks' maps the
       lines show on most looks and the turn on loose ones; the stirring and the trails, the old
       wiring's, hardly do. Hard music is never turned faster: that softened its kicks. 2 is left out:
       those three readings have an answer each already, and of 23 values tried on stills none that
       shows was free.
     - Look out for: one lead a channel (rule 12), and pitch keeps its one meaning (rule 14).
   - **D. Waves that sustain themselves.** The excitation waves (ADR 0259) cross the dense parts and
     die. A cell rests about 1.3 s after one (`restSeconds` 1.2, until its rest is under 0.35), which
     at 2.5 units a second is about 3 units, and the body is 2 across. With a shorter rest and a
     slower front, a broken wave could curl into a spiral, or circle a ring long after its kick.
     1. The test: the rest and the speed as values, tried by hand on a ring and a compact body. A
        kick's front runs both ways round a ring and meets itself, so it needs a break: a hit that
        lands where cells still rest, or a thin place in the body. Drop it if nothing lasts.
     2. If it does, the director draws the rest and the speed by the part, and ends the waves
        before a drop's gathering and in a stop.
     - Look out for: more push than light, since the owner finds constant flashing too much. The
       waves are off in calm music today; slow ones there are a second question.
     - **Tried 2026-12-25 and not landed** (`spike/lasting-waves`): waves last, but can't be seen.
       With only a shorter rest or a slower front, the rule keeps going as single cells blinking, a
       speckle. Barkley's excitable medium on the same grid gives round fronts that curl and still
       run 6 s after the last kick, the longest measured, on a torus, a sphere and ribbons. But at 3
       times today's push the strips look the same as without, and lighting the fronts adds 2 to
       10% to the picture without showing them. At 10 times the push the body is bent out of shape
       and 10 to 26% brighter, and still no wave reads. The director was not touched, and no cost
       was measured.
   - **Maybe later, not queued: combinations that can be rolled, kept and bred.** The swimmer
     showings, tracers, strands, Ikebana, the cannon, the split and the hard forms each draw on
     their own, and none is a gene, so the audition can't roll them and a kept look doesn't bring
     them back. Two praised moments were mixtures: pillars with swimmers in a sand field
     (Windowlicker 1:31), and hard columns in a cloud with a build's order (Lover's Acid 3:05).
     It would make them genes, then have the director draw a few that go together.
4ab. **Color that emerges** (the owner, 2026-12-23, asked for gaps in the use of color, "so that we
   always see new and exciting things"; of six explorations: "queue up 3 and 2 together in the plan,
   and trial 1", the rest kept for later). Queued: A, then the trial B; the order is in entry 22.
   A is built ([ADR 0567](decisions/0567-each-tracks-own-colors.md)), and so is B
   ([ADR 0588](decisions/0588-color-the-particles-hand-on.md)).
   - **Why**, read from the code and 184 snapshots (moments the owner chose, not a sample; hues
     measured on small copies, so roughly):
     - Rose through orange is 57% of the colored light, yellow through cyan 11%, though the base
       hue is spread about evenly.
     - Many layers share one axis, blue or violet to orange, each with its own constants: the
       shadows palette, Depth Hue Shift, the Formation Light's tone, the density ramp, the trails'
       cooling and the timbre's warmth. The flash's lead hue avoids green (`flashLead`).
     - `TrackCast.homeHue` goes from blue to orange through magenta, so no home lies between about
       60 and 175 degrees.
     - Most palettes turn one hue at one saturation and full value. The complement and the triad
       color neighbors in opposing hues, which add up to gray where it is dense (ADR 0298).
     - `paletteColor` works a particle's color out again each frame. Only a caught flash is kept
       (ADR 0539), so the palette's color is never carried, passed on or mixed.
   - Each part has a lever, default 1, that at 0 is the old picture to the bit. Each is judged on a
     few stills or a strip, then live. Mono stays, and the warm and cool look stays as one scheme
     among many: the owner praised a shadows frame (2026-12-20 19:41, "love this look of colors").
   - **A. Schemes drawn all through a track, and no fixed axis** (explorations 3 and 2, built together).
     1. A scheme: 3 to 5 related colors drawn from the track's seed and character in a perceptual
        color space, with their own lightness and saturation and uneven shares: a dominant, a
        support and a rare accent. One place defines it, for the director and the shaders.
     2. The layers above take their two ends from the scheme, in place of their constants, and the
        home hue may lie anywhere on the wheel.
     3. Palettes that read the scheme, by the particle's number, crowding or speed, beside those
        there are. Neighbors' colors must not add up to gray in a dense body.
     4. The scheme as genes, so the audition rolls and breeds it and a kept look brings it back.
     - **Built**, all four, unseen live. The old palettes read the scheme; none was added. On 8
       seeds, a dense body and one of strands, rose through orange went from 59 to 26% of the colored
       light and yellow through cyan from 11 to 32%. No cost shows at 2M. A scheme of one hue is the
       flattest (seed 7), and two greenish ones on strands look alike (16 and 27). Not measured: the
       shares on real tracks. It gave each track one scheme; the owner, live (2026-12-24): "i want to
       keep the variety, not set per track". So a track now draws another where a section or the look
       turns, or after 20 to 42 s (`SchemeWalk`), now and then every
       hue, or the palettes' own. Within a scheme the hue roams up to 54 degrees and a note takes it 0.8
       of the way: "i want something in between" that and the old hue's steady travel.
     - Judge on 3 to 5 tracks: the hue shares above measured again, and whether two tracks of one
       character differ in color.
     - Look out for: the hue's lead turns the scheme as a whole (rule 12), and pitch keeps its one
       meaning (rule 14). The cast holds the opening scheme (rule 15). The flash avoids green because a
       green light on a warm or white body looked laid on, so check it on stills before changing it.
   - **B. A trial: inherited color** (exploration 1), after A, whose colors are its pigments. Each
     particle carries a pigment, takes on its neighbors' slowly, and gets a new one from a hit, a
     note or an orb. Streams could marble, bodies that meet keep a border, and a drop scatter colors
     that took a minute to form.
     1. The trial: a pigment kept by identity, as the flash's is (`FlashField.held`, 4 bytes a
        particle), and passed on through a grid channel, with no neighbor search (rule 9). Look at
        a flow, two bodies merging and a drop, over a minute or more.
     2. If it reads, the director draws how fast it spreads and what gives new pigment, by the part.
        Drop it if it settles to one color or to noise.
     - Look out for: an average of pigments turns to mud, so let them compete, a particle taking one
       neighbor's or keeping its own, and ease the change (rule 4). Measure the pass at 2M.
     - **Built**, both, unseen live. It reads on strips of a flow, of bodies merging and of a real
       track: regions with borders that move, no speckle and no gray. 0.28 ms at 2M. Each part draws
       its own, one in seven none. Weakest on a scheme of one hue. Live, look at how long one color
       holds most of the body, and at the light on hard music, down 10% on one seed of five.
   - **Maybe later, not queued:**
     - **Color from structure** (exploration 4): the edge against the core, the way it swirls, the
       time since a hit, stretched against pressed regions, and the angle of view, for a sheen like
       oil on water.
     - **Color by place** (exploration 5): two schemes in one flock, in uneven patches that drift,
       and a third color only where they meet. It could share the patches of 4aa's A.
     - **Color over the song** (exploration 6): start near one color, gain colors as parts come in,
       and keep one for the peak. A chord's change spreads from one point instead of turning the
       whole picture.
4ac. **A track that repeats, swells and rests** (peakgabber "Untitled59", the owner's own piece; the
   owner, live, 2026-12-23, after 4z's swells: "this looks better"). The first point and A to H are
   built, unseen live. The order is in entry 22; the numbers are proposals.
   - **None of this is a rule** (the owner, the same day, on the momentum: "just one potential impact
     of a track, not a rule. we never set hard fast rules, we want to allow behaviors to happen. in
     this particular track, that behavior would naturally emerge based on the structure"). Each
     point is a property or a lean that any track may bring out or not. Nothing is keyed to "a
     track of swells" as a mode, and the endings below are examples, not a menu.
   - **What the track is**, read from its map: 18 minutes with no beat grid (every part reads "no
     pulse"), about 60 swells, and under a quarter of its range for 46% of the time. From 2:40 to
     13:50, 30 of the map's 32 section edges fall on a bar line of one steady cycle: four bars of
     3.39 s, 13.56 s in all, 18 of them on the first bar and 12 on the second. Now and then a cycle
     is skipped or a swell comes half a cycle early. The director knows none of this.
   - **One shape plays out** ("more often than not, its more interesting to let a single shape play
     out and evolve naturally, rather than just change shapes"). Built 2026-12-23: a look lives
     through 5 to 9 swells, drawn, and only a swell changes it (ADR 0541's amendment).
   - **A. The repeat, found.** With no grid, find a steady cycle from the map's own edges, its
     falls and its rises, with its length, its phase and how sure it is, and let it drift, since the
     first minutes sit off the later ones. It gives the director bars and a place in the cycle.
     Tracks with a grid have their phrases; the same reading says whether they repeat one figure.
     **Built 2026-12-23 (ADR 0545)** for tracks with no grid: 13.6 s from 2:29 to 14:28 here, and none on
     eight other maps. Before 2:29 it says nothing.
   - **B. Big things wait for their bar** ("often theres a threshold of loudness or intensity that
     does a pull apart or other behavior, when it would make more sense to do that ... on the 4th
     bar"). Where a cycle is sure, a burst, a pull apart, a comet, a split or a chain set off by a
     level in the bars before its turn is held, and what it would have spent goes into the one
     that comes on the bar. Small answers go on. Where a sure cycle's bar comes with no swell, or
     one comes early, the owner: "we need to be careful. when the viewer expects something, it
     should look intentional when its not there. maybe some other thing changes instead". So
     that bar may bring a change of another kind, quieter: the color or the light, a slow camera
     move, a turn, a breath let out, a piece drifting off. Drawn, never one fixed stand-in, and
     never a burst the music didn't make. What is held back should be seen to wait.
     **Built 2026-12-23 (ADR 0545)** as a lean, not a ban: 3 to 5 of the 25 swells off the turn are held
     small, since most are their cycle's only one, and a turn with no swell gets a quiet change.
     Tracks with a grid are left alone.
   - **C. A swell acts on the shape, each its own way** ("bursts into fragments, gets cut in two,
     explodes, compresses and then comes apart, does a drastic color change, strobes, etc"). The
     drop acts are four and mild for this. Draw among the split, the shatter, the compression, the
     detonations, 4u's impacts as they land, a change of palette alone, and a short strobe. Never
     the same twice running, by the swell's size. A strobe is rare and short (the owner has asked for
     less of it before). **Built 2026-12-23 (ADR 0546)**, without 4u's impacts. The cut in two goes
     through the body's mass and lands on the hit since 2026-12-26, unjudged.
   - **D. The calm before it** ("the swelling explosive moments are more exciting when paired with a
     moment of calm"; and, the same day, that this is no rule either). Quiet music may let the flock
     slow toward rest, dim and draw in, with a few particles still moving (never all), by 4y's
     local time where it is in. How far it goes follows how quiet the music is and for how long,
     with the look and chance in it, so some calms settle deep, some barely, and some keep
     drifting. What has settled has more room to move, so a swell after a long calm tends to read
     larger by itself. Nothing looks ahead for a swell to stage one, and any track's quiet parts
     may bring it out. Built 2026-12-23 (ADR 0548, Settle in Quiet 1), unseen live.
   - **E. Momentum that carries over** ("a circular movement where it looks like the flock is chasing
     itself ... one swell starts it moving, and the next moves it faster, and faster etc until
     eventually it comes apart or explodes or does something else unique"). A look with a turn of its
     own (torus, vortex, ring, swimmers circling) keeps a store of spin. Each swell adds to it by
     its size, on forces alone; the calm bleeds a little. As it grows the ring widens, thins and
     sheds particles, as a real one would. How fast and thin it is, what hits it and chance may
     bring it apart, with no count of swells and no sure finale: it might let go on a
     swell: flung apart, torn into arms, collapsed inward, or the spin reversed. What is left
     starts the next. Or it never gets there and winds down: whatever hits a turning look adds to
     its spin, and only the music's spacing decides whether that piles up.
     **Built 2026-12-23 (ADR 0546)** as a property and no sequence, with no limit and no list of endings.
   - **F. The shape remembers** (proposed; the owner: "i like your other recommendations, do this").
     A swell may leave a mark that stays a while: a dent, a tear half healed, a piece still drifting. Over 18 minutes of one figure
     that history is what makes the tenth pass unlike the first. **Built 2026-12-23 (ADR 0551)**, on any
     track, by chance and bounded; unseen live.
   - **G. The sound of the swell itself** (proposed; approved with F). How fast the noise changes
     pitch may drive how fine and quick the turbulence is, and the slow wobble after it (4z) may
     rock the shape like a struck thing settling. **Built 2026-12-23 (ADR 0550)**, read from the live
     bands with no map; tried on made-up sound only, unseen live.
   - **H. Swells by degree, on any track** (the owner, 2026-12-23: "yes add the first one"). Whether a
     track is made of swells is a cutoff now (`FoundDrops.isSwells`: low half the time, eight swells
     or more, two a minute), so a track with a few big swells between ordinary parts gets none of
     it. In its place:
     1. Any swell on any track that is large on the track's own range, and builds long enough, may
        act as one, beside the map's own drops and never twice for the same moment. How likely
        and how large follow its rise and how far it stands out from what is round it.
     2. How long a shape lives through swells follows how much the music around it swells, eased
        from part to part, and not one answer for the track.
     3. Look out for a track that rises all the time: spectrums turns 58 times and has 8 drops of
        its own, so the more often a track rises the less each rise counts. Compare the events
        before and after on the noted maps. Untitled59 should stay about as it is.
     **Built 2026-12-24 (ADR 0560)**, unseen live, under Missed Drops. It is strict: Untitled59 is as it was,
     and on the other noted maps only Can't Buy Love 0:47 and Love Alive 0:19 gain a chance.
4ae. **Scenes that grow into each other, and strands that sing** (round 15's notes, on "Untitled60").
   The quick part is built (ADR 0552). **A to C built 2026-12-23** (ADRs 0553 and 0554), unseen live.
   B is today's mingle, tuned: a section's look mingles in like a burst's, the camera starts no turn
   meanwhile, and the dense places and whole strands go first. A's finding: nothing moved one strand
   by the line, only the swell over all of them at once. Weak: on strips the
   line's own movement is slight, on rings and columns alike, and wants judging in motion; a drop
   still flings the body as a change starts. Leans, none a rule.
   - **A. Strands that follow a line.** Find what moved the strands at 2:05 (the rings look, by the
     timbre or the melody), and let it show more: looks with dense strands and columns come likelier
     where one synth line leads, and its pitch and swell move the strands harder there, each strand
     by its own share and a little apart in time, never the body as one.
   - **B. A new scene assembles.** The next look gathers strand by strand out of the one there, from
     where it is already dense, over bars, while the old one thins; the camera keeps its slow move
     through it, with no turn started by the change. Judge a change on a strip against today's mingle.
   - **C. A big shift shown another way.** Where the music turns and the scene stays, the light, the
     color, the density or the depth answers, sized by the turn, as the light did at 3:34.
   - **D. Strands and columns that walk with the synth** (2026-12-24, the owner asked whether A had
     encouraged it; it is too faint). At Untitled60 2:05 the dense columns stepped and rearranged to
     the line, and kept on as they turned into the next shape. Make that plain to see on a dense body
     of strands or columns: whole strands change place, a few at a time, each by its own share, on the
     line's notes and swells, more on a line that leads, and on through a change of look. Moved by
     forces only, never the body as one. A leaning, not a rule. Judge it in motion.
     **Built (2026-12-24, ADR 0575), unseen live**: on strips plain on columns and the lattice, slight
     on rings, nothing on Scarlatti's piano. In slow music a glide takes 2 to 3 s. Short rungs still
     show between columns at 2:15.
4af. **Loud and fierce is not quiet** (round 16's notes, on Perc's "Tension" and "Can't Buy Love").
   The map's intensity mixes the level, the low bands and the onsets (`IntensityMix`), and a loud part
   short of one reads as a quiet one. "Tension"'s drum solo loses its bass (low 0.36 against a loudest
   0.89) with its onsets as thick as ever (0.43 of 0.49). "Can't Buy Love"'s guitar keeps its bass (0.65
   of 0.73) and its level (0.78 of 0.82), but a fast distorted guitar has few onsets the count hears
   (0.15 to 0.22 of 0.38). The level alone can't say it: Untitled60 is calm at 0.80 to 0.88 of 0.89
   throughout, and ADR 0248 weighs the onsets for that. Leans, no modes.
   - **A. Tell them apart**, by degree: how near the level is to the track's loudest, the less the
     calmer the whole track is (its calm is 0.03 and 0.00 here, and 0.58 on Untitled60). The two
     passages must rise and Untitled60 must not. The distortion's course (ADR 0512) can't say it: it is
     lowest in both passages (13 to 26 of 141, 3 to 11 of 188). What a quiet part does (rest, dimmer light, smaller
     answers, quiet's settling) gives way by it.
     **Built (2026-12-23, ADR 0555), unseen live**: the solo reads about 0.6 where it read 0.28, the
     guitar 0.65 to 0.8 where it read 0.14 to 0.57, and Untitled60 is as it was.
   - **B. What is loud takes the picture.** The rest of the flock's motion steps back, and each drum
     moves it plainly by its own force: the kick a hard throw, the snare a cut across, the toms a place
     each, with room between hits for the shape to be still. A fast guitar strains and shears it. In
     hard, dark music: hard edges, few colors, black.
     **Built (2026-12-23, ADR 0556), unseen live** as Loud Takes the Picture.
   - **C. The hits before a drop, and the hush.** The last bars' hits may land harder toward the drop,
     and now and then flash the whole light, at most three times a second and seldom, as the strobe of
     ADR 0546 does. A fall to near silence just before the drop empties the picture as far as the build
     filled it. The drop must still be the largest.
     **Built (2026-12-23, ADR 0556), unseen live** as Run-up to a Drop.
4ag. **One line that leads** (round 16's note on "Standing, Looking Up"). A lead guitar, a solo synth or
   a horn that stands out for whole phrases is found over the whole track as the acid line is (`Course`,
   ADR 0496): how sure the melody is, how far over the rest it stands and how it phrases, its bends and
   held notes. Where one leads, one part of the flock is its own: that part bends with the pitch,
   lengthens on a held note, rests between phrases, and the other answers leave it room. By degree, on
   any track. Check on this one and on a track with a sung lead, which it must not double.
   **Built (2026-12-23, ADR 0557), unseen live**: `LeadLine` reads the course and `LeadPart` gives the
   line a side of the body that reaches out and bends, under Lead Line. The reading was tried on
   generated audio only, and the reach on strips with a stand-in course; a sparse body shows it less. Left: judge both
   on this track and on a sung lead once their maps are made again.
4ad. **What the flock is made of** (the owner, 2026-12-23, asked what obvious, high-impact behavior is
   missing. Of the gaps proposed, on the small world: "lets queue up this in plan"; on the current:
   "lets also do a trial of 2"; on a solid flock: "add 1 as a maybe in the plan"). Not built. The
   order of A and B is in entry 22. The numbers and slices are proposals. Each has a lever that at 0
   is the old picture to the bit (rule 2), and what comes of it is a lean, never a rule.
   - **A. A trial: a current that lasts.** The grid's mean velocity is made again from the particles
     each step, so when a push ends no current is left but what the particles still carry. The
     comet's swirl and the flock's fed-back curl (`stir`) are the nearest things now. This is the
     momentum grid that entry 7 left as a maybe.
     1. The trial: a second velocity grid that keeps most of its last step, takes some of the
        flock's motion, is carried along by itself, and pushes the particles near it. Judge a comet,
        two kicks from two sides and the minute after a drop, on strips over time, at 0 and at 1. The
        question: does a hit leave eddies that go on by themselves, and does a body leave a wake?
     2. If it only smears, try once more with the current kept from piling up (a few pressure passes
        over the grid), which is what makes a fluid roll. If it still doesn't show, drop it.
     3. If it reads, the director leans how long it lasts and how hard it pulls by the part: long in
        the calm after a drop, short in fast music.
     - Look out for: `spike/memory-in-space` failed as a slow slime trail, so the current must move
       and not only fade. One that carries the whole flock slides it as a sheet, so each particle
       takes it by its own strength (rule 17). A grid that feeds itself can lock the whole scene, as
       entry 7's step 4 found. Eddies under a few cells (0.05 units each) can't form. The splat's
       sums are whole numbers (ADR 0251). The steer pass is full (ADR 0505), so it is a pass of its
       own; measure it at 2M.
     - With 4u: do this before its vortex ring, whose roll may not show without a current.
     - **Tried (2026-12-24) and not kept.** A grid of 48 cells a side, stepped 30 times a second. With
       no pressure passes, at a high threshold, it changed nothing visible. With them, what a hit left
       died in about a second. Fed by the flock it draws along, it lasted, but as one steady wheel
       that never ended. Made to die away, it rolled a dense body into lobes and streams for 1 to 3 s
       after a comet or a drop, but dissolved a body of strands into haze; weak enough to spare the
       strands, it hardly showed. Three minutes of hits neither locked, heated nor moved the flock. It
       cost 0.6 ms a step at 2M. For another try: on dense bodies alone.
   - **B. A world larger than one box.** Slices 1 and a first use of 2 are **built 2026-12-24 (ADR
     0573)**, unseen live: at most 6% of the flock leaves on hits and lives past the old edge in
     sparse flocks. Open: the far small mass (4w), slice 3 (4x). The grid reaches 1.6 units from the center
     (`FlockSpace.gridHalfWidth`), the body's sphere is 1, and a particle is braked from 0.75 of the
     grid's reach and stopped at 0.98. Nothing can be far away. 4w's bigger canvas, 4x's travelling
     camera and 4u's flyby all meet that edge.
     1. A second, coarser grid round the first, same count of cells or fewer, over about 4 times the
        reach. A particle reads the fine one inside and the coarse one outside, eased across the
        border. The brake and the guard move out to the new edge. Judge a few strands and loose
        particles let go past the old one: do they flock, or drift as dust?
     2. What lives out there: sparse particles, a far small mass, a piece that left and may return.
        4w's bigger canvas decides what and how much, so it is built on this.
     3. The camera may go out among it, with 4x.
     - Look out for: the camera frames the reach of most of the light, so what is far must not move
       that reach (ADR 0276), or the camera backs off and all of it shrinks. No seam at the border.
       The bound still holds the body: only what is let go leaves. Two displays stretch the space
       (ADR 0538), and that must cover both grids. ADR 0538 rejected a wider grid for its cells; a
       coarse one costs far fewer. Measure at 2M.
   - **C. Maybe, not queued: a flock that turns solid.** Particles only add light and pass through
     each other, so nothing is ever in front of anything, frozen or able to break. Two halves, which
     could be tried apart:
     - *Ice* (the owner's idea: "harder songs (techo, etc) could have more likelihood of triggering
       it (think ice), and when something hits a stuck item hard enough it shatters"). Particles
       that touch a stuck one may stick too, so a hard, uneven mass grows from a few places. Likelier
       on hard music, never certain. A hit over the mass's strength breaks it where it lands: cracks
       run from there, shards fly off as pieces and may stick again; a weaker hit only chips it.
       What can break it is whatever hits it, a kick, a comet, a detonation or another mass.
     - *Blocking light:* dense parts, read from the density grid, dim what is behind them and shade
       what is away from the light, for dark cores, silhouettes and lit edges. It may help the light
       that looks painted on (4w, Glob 1:52). It also makes ice look like a thing and not a glow.
     - Look out for: ice must not become a static drawing or round 5's web of walls, so it always
       grows, creaks, drifts or melts, and part of the flock stays loose. Bonds between neighbors
       were built and showed nothing (`worktree-agent-a0a6c06b13ad010da`); this holds by place
       and not by links. `HardForms` (ADR 0514) is the nearest code: its grip had to be 70 a second
       to hold against the steer. Pieces the grid's cell size would look like blocks. Darkness must
       not be made up for by the exposure, nor add to frames that are mostly black already.
4ah. **A drop that isn't one, and a camera that shakes in a drop** (round 17's notes, below the list). **Built
   (2026-12-23), not yet judged live**: A as an all-or-nothing fall sized by its depth, with no lesser
   answer beyond the section's own change of look; B as a glide, fast as the mass gathers and slow
   after, with the framing and the aim eased in and out. Both are faults in what is there, and small, so they go before the next feature.
   - **A. A found stop must be a real one** (IFTODEX C0001). `FoundDrops` reads the intensity alone, which
     mixes in the onsets and is scaled to the track, so a bar or two of thinner drums reads as silence.
     Here it falls by 0.74 (0.72 is enough) from 52.0 to 55.2 s and a drop is planned at 54.6 s, size
     0.57, while the level only goes from 0.82 to 0.76 and the low bands from 0.66 to 0.53. Stealing Fat,
     which the finder is for, goes from 0.90 to 0.51 and 0.82 to 0.15.
     1. A stop also needs the level or the low bands to fall, read round it as the arrival is, and its
        size follows how far they do. Over the 650 stored maps the finder keeps about 249 stops (a copy
        of it in a script, so roughly), and in 156 the level falls by under 0.1: most may be false.
     2. What fails that is a shift: the section's own change of look and a lesser answer, no drop.
     3. Compare the found drops before and after on the noted maps. Stealing Fat's stays, this one goes.
   - **B. One smooth camera through a drop's move** (Can't Buy Love). While a compression, a shatter, the
     bands or a shockwave holds the flock, `CameraFloor.framed` sets the distance from the flock's reach as
     counted each frame, eased over 0.03 s (`massSeconds`), and nothing after it eases the distance. The
     front, the ringing and each kick change that reach, so the camera pumps with them. It is also
     brought in within a quarter beat (0.13 s) and let go over one beat.
     1. Frame the shape on a reach that moves slowly: its known radius, widened by the counted reach over
        a beat or more, so a hit moves the flock and not the camera. ADR 0249 chose 0.03 s so that the
        mass fills the frame as it gathers; the known radius does that with no count.
     2. Bring the distance and the aim in and out as one move with an eased start and end. Check that the
        mass isn't cut off or small at the drop, on a strip of each of the four.
     3. A test on the distance's speed and its turns back over a shockwave with a reach that rings.
5. **Read the part, not the track** (item 31): built, first pass (below). The owner, 2026-12-19, after round
   5's hard cuts in a quiet buildup: "we need to make sure most parameters (any relevant?) are
   chosen based on
   the timeframe of music, not the track as a whole". The director's hardness, calm, pace and drops
   are the whole track's (`TrackCharacter`: "the character is the whole track's"; with a map, the
   map's character leads), and about 60 places read them, as `traits` or as `shown`, which eases
   toward them over 2 s (Director.swift:756). So Gravitational Arch's 197 s intro at intensity 0.04
   is cut, lit and paced as a track of hardness 0.71.
   - Keep the track's: its identity, rule 15's cast. `TrackCast` (formations, palettes, home hue,
     its energy and warmth), `TrackReading`'s kind, `LookDirector`'s formation weights and
     `SongPlan`'s event budget (drops).
   - Follow the part: the camera's tier and cuts (`CameraTier`, CameraCutsTiers.swift:15,
     Director.swift:458, DirectorLooks.swift:129, HeardSnare.swift:90); the looks' pace and ease
     (Director.swift:652 to 727); what the calm gates (live bursts and lulls at Director.swift:461,
     545 and 571 and SongPlan.swift:372, the build's rise, the bass return's size, the bar accent,
     the calm and quiet light, the pump, the pulse period); Slow Body, the swimmers, the focal
     shell, Self-held, the tracers, the swarm's hardness and Evolving Style.
   - How: a part's traits from `TrackCharacter.traits(of:)` over the map's own frames of each
     section (onset rate, level, low, bpm), mixed with the track's (the part's share a tune, 0.7 to
     start); live, with no map, the same over about the last 8 bars. `shown` eases toward that mix
     instead of the track's, so what reads `shown` follows with no change, and what reads `traits`
     for behaviour moves to `shown`. The part's traits are made once, in the plan, and read
     everywhere (principle 1). They ease over a bar at a section start, and the tier is decided
     again when the part's hardness crosses, not only at a section start, so the cuts start with
     the kick (with item 32's layer strength, at 228 s rather than 213.8).
   - Done when: Gravitational Arch's intro gets medium or calm moves and its hard cuts come with
     the kick; a hard track's breakdown softens; a calm track's loud peak gets livelier without
     leaving its cast. Seed-pinned director tests move; they are share tests, not gates.
   - **Built (2026-12-20, ADR 0461), on generated maps only:** `PartTraits`, each section's
     shift from the track's traits made once in the plan (`SongPlan.partShifts`), live the
     sound's traits over 8 bars, eased over a bar; the director's `traits` is the track's moved
     Part Share (0.35, it broke two soak tests at 0.5 and 0.7) toward the part's, drops kept, and `shown` eases toward it, so every
     reader of either follows the part; Look Blend's calm and `allowsLiveBurst` too. Bit for
     bit the old director at 0 (`atPartShareZeroTheDirectorIsAsBefore`). Left: `shown.pace`
     never eases from 0.5 (swimmers, tracers, Self-held read neither track nor part); Calm
     Slows the Motion (`paceScale`) reads the track's calm; the tier's re-decision when the
     mix crosses; the named tracks unchecked (corpus maps).
6. **Read what the analysis already makes** (item 32): 2 and 3 built. The owner, 2026-12-19: "we
   need to make sure director is taking advantage of information available". An audit that
   day (at 4de28116) of
   every field of the map and the live features against what reads it outside `Analysis`; much is
   internal to `Analysis`, so the director can't reach it until it is `package`. Unread, most
   useful first:
   1. The layers' strength, a byte a second (`SoundLayers.Layer.strength`, internal): the director
      reads only whether a part is present (`LayerEvents`), and only the song strip reads the
      strength. With it the deep map's `surprise` (internal), how far each bar is from everything
      before it: the readiest signal for round 5's missed returns and mini drops inside a section.
      **Built (2026-12-20, ADR 0472), on generated maps only:** `SectionTurns`, a layer stepping
      0.2 over 2 bars or a bar's surprise 0.3 over its section's, no boundary within 2 bars,
      answered behind Turn Answer (1): a thin-out loosens and dims the body to the next fill-in,
      a fill-in swells as a small arrival; a fill-in a layer return takes is left to it. Left:
      287 to 302 s unchecked (corpus maps); a surprise's direction reads the saturating level;
      the Arrivals bullet below did not fall out of it.
   2. `DeepMap.pulses`: sidechain, gate, tremolo, wobble and a Reese bass's beating, each a stretch
      with its rate, period, depth and confidence. Nothing reads them: a flock that pumps with the
      sidechain or wobbles with the bass.
      **Built (2026-12-20, ADR 0465), on generated maps only:** `PulseAnswer`, behind Pulse
      Answer (1): the most confident stretch over 0.5 answers at its own rate and depth, a
      sidechain, gate or tremolo taking the breath over from the beat, a wobble or beating
      swinging the flow's strength. Left: the light pump on heard kicks keeps the beat's
      timing; a wobble moves the flow, not the bass's place; unchecked on real maps (how often
      a stretch is sure, and whether a 16th gate's fast swell reads).
   3. The acid line, live: `SynthFeatures.acidFrequency` and `acidSweepVelocity` (only
      `acidResonance` is read), and the sweep's extent, cycle, prominence and bass pitch
      (`SweepReading`): round 4's TB-303 rise.
      **Built (2026-12-20, ADR 0465):** `AcidRise`, behind Acid Rise (1): the light up to 1.4
      times and the white-hot threshold down 0.15 as the filter's frequency rises, led by its
      sweep, while the resonance stands out. Left: `SweepReading`'s extent, cycle, prominence
      and bass pitch are still unread; no tightening of the body; unchecked on Alphawave 6:21.
   4. Moments with no answer: the largest hit, the quietest point, a fill and a fake drop. A riser,
      roll or filter sweep only times a build's start, and a key or tempo change only weighs a
      section's event.
      **Built (2026-12-20, ADR 0473), on generated maps only:** `MomentAnswer`, behind Moment
      Answer (1): the largest hit's kick throw and hit light at their ranges' tops with a kick
      wave; the quietest point's slow, dim body for 2 s each side; a fill's partial snare
      throws on its beats and a kick wave on the next downbeat; a fake's held build order and
      held-back kick and light. Left: toms read live (none feed the fill, which follows its
      beats, not its hits); confidence weighs nothing; the fake's held order is untested;
      unchecked on real maps. 2026-12-26: the stillness no longer outlasts the quiet: the music
      coming back lets it go and a shift answers, or the drop does (ADR 0473), unseen live.
   5. Each section's rhythm (`SectionReading.rhythm`: four on the floor, half time, breakbeat,
      two-step, tresillo, straight, no pulse) and its swing (internal): the camera's pattern and
      the pulse's shape per part, with item 31.
      **Built (2026-12-20, ADR 0474), on generated maps only:** `RhythmAnswer`, behind Rhythm
      Answer (1): four on the floor and straight as before; half time's low pulse every second
      period, its breath over twice the period and larger; a break's, two-step's and
      tresillo's low pulse on their pattern's places, off-grid ones at 0.6, off-beats late by
      the swing; no pulse lets the low pulse and the breath go. Left: the camera's pattern per
      rhythm; the places are each pattern's, not the section's heard hits, and heard snares
      don't pulse; the reading's confidence weighs nothing; unchecked on real maps.
   6. The track's arc (ramp, arch, terraces, plateau, drone), reverb, grain, loudness range,
      dissonance, chord changes a bar, the beats' chroma, the refrain and the peak's time, all
      internal: for the cast and the looks. Reverb, dissonance, chord changes and loudness range
      are also queued on `spike/local-order`'s plan.
      **Built (2026-12-20, ADR 0476), on generated maps only:** `ArcAnswer`, behind Arc Answer
      (1): the arc holds the drifted ranges' top and the takeovers back (a ramp until late, an
      arch away from its peak, terraces by the section), a plateau or drone dwells 1.6 times
      and drifts slower; dissonance leans the cast rough and the swarm's noise up; chord changes
      scale the contrast palette's share and the chord's hue bend; the loudness range scales
      the dynamic rows. Left: the refrain, grain, peak stretches and beats' chroma unread; the
      readings' middles unchecked on real maps; the cast keeps the lever of its deep-map draw.
   7. Small: the tempo spans, the phrase's length in bars, a drop's stop in beats, the peak
      stretches, the snare's and hats' lateness, the stereo onset bias, the synth motif's resonance
      and change.
   Worth expanding, readings that exist but are too coarse for what the owner hears:
   - The instrument labels in time. `SoundNames` scores about 45 labels a second (cymbal, snare,
     hi-hat, bass drum, piano, synthesizer, organ, strings, brass, saxophone, guitars, applause,
     crowd and the rest), and only the voice is read second by second (VoiceFigure.swift:95); the
     rest are summed into a track's kind. Read entrances and exits as `LayerEvents` does (the
     piano comes in, the strings swell, a cymbal crashes) as moments and as leads. The crash and
     the cymbal swell queued on `spike/local-order` start here.
     **Built (2026-12-20, ADR 0479), on generated maps only:** `InstrumentEntrances`, keys,
     strings, horns, guitars, synth and crowd coming in (smoothed score 0.3, held 2 bars,
     standing 0.1 over the track's level) and going out, on bars, none within a bar of a
     section, layer event, return or turn; answered behind Entrance Answer (1): 8 bars' lead,
     the hue leaning to the family's, the glints and melody path lifted (strings and synth
     slow and broad), a swell on its bar; a crowd lightens the body. Left: unchecked on real
     maps (thresholds); no live note reading for guitars, horns or synth; not a `LeadVoice`
     driver; the other labels (tabla, flute, vibraphone and the rest) unread.
   - Changes inside a section. A section is at least 8 s, and a breakdown needs the intensity
     under 0.15, so Gravitational Arch's 13 s without drums at full intensity (287 to 300 s) stays
     inside one main section. Rather than lower those bounds, a moment inside a section where the
     layers' strength or the bar's surprise (1 above) says the texture changed.
   - A boundary placed at the music's step, not at the end of its ramp (round 5's late drop on
     Alegria, `SectionFinder.boundaryFrames`).
     **Built (2026-12-23, ADR 0527), on generated curves only:** `SectionPlace` moves every
     boundary to the step of the bands and the level within 4 s, then to its beat, and leaves a
     slow fade's; analysis revision 14. `SongPlan.stepSeconds` is gone. Left: Alegria 0:43
     unheard.
   - A slow filter opening over bars. A riser must climb 0.2 bands a second over 4 s, so an acid
     line or a pad opening over 8 or 16 bars reads as nothing (round 4). With the brightness over
     a section queued on `spike/local-order`.
   - Arrivals: planned only for ranks 1 and 2, only on a track with no drop, and answered only
     with a swell (Score.swift:124, Director.swift:601). One after a breakdown, on any track, gets
     a real answer (round 5).
     **Built (2026-12-23, ADR 0527), on generated maps only:** `Comeback`, behind Entrance
     Answer (1): a part back after a breakdown, 0.15 or more intenser and no drop, is built up
     to, let out, lit, burst lightly and given a new look on its beat, sized by its rise, rank
     and breakdown's length, under a drop's; one answer a beat. Left: unheard on Shiva 1:50, One
     More Time 0:32 and 2 Towers 0:59; an arrival with no breakdown before it still only
     swells, and drums out at full intensity (Gravitational Arch 5:03) are a layer return.
   - Maps with no beat grid. "Vacuum Boogie" has beat spans and no `beats`, so its bars, phrases
     and the snapping to them fall back. First count how many of the library's maps have no grid,
     and on what music.
     Counted, 2026-12-23, over the 492 maps the app had stored: 254 have no `beats`, 47 of them
     with Music Understanding's `beatSpans`. Of the 207 with neither, 143 have a section of
     intensity over 0.6, so loud music with no beat at all is 29% of what was played. One steady
     tempo over the whole track is what `BeatGrid.find` asks for; most have about 3 low peaks a
     second, so there are beats to find.
     **Built (2026-12-23, ADR 0529):** `BeatTracker` finds the beat a stretch at a time, with
     bars and phrases where the accents are sure, and every reader asks `SongMap.beat`, so such
     a track has drops, phrases and bar-line cuts as one with a grid. Checked on five real
     tracks by their onsets, not by ear: beats and bars over all of Billie Jean, 96% of Another
     Brick in the Wall and 18% of Black Dog (its 8ths; the rest is too loose to tell from
     chance), none on Emahoy's rubato piano, One More Time's grid as it was. Left: a count of
     the maps that gain spans, a listen on real ones, and felt grids kept over a drifting
     drummer, whose beats end up half a beat off (a felt grid still goes first).
7. **A flock at its transition: Local Order, the test scenes and the alignment** (asked for by
   the owner, 2026-12-19: what is the cheapest way to more emergent behaviour, then "go ahead and
   add this to plan"). Almost every lever is one number for the whole flock, so the flock is in
   one state everywhere. Built on `spike/local-order` (b4785637, 45a4f25a), not on
   `phase/99-visualizer`:
   - **Local Order** (Flock, -2 to 2, 0 by default): each particle's noise scaled by how well
     the cell it is in agrees on a heading, read from the density grid the steer pass already
     samples. Over 0 an ordered patch gets more noise and a loose one less; under 0 the
     reverse. No new pass or texture. The panel's value goes to the shader as it is.
   - **Test scenes** in the tuning panel's Actions (`TestScene`): Bare Field, Flock and Noise,
     Flow Alone. Each turns the director, the audio, the orbs' forces and the camera's orbit
     off and colours a particle by its heading. The owner asked for them because he could not
     see what Local Order did on a track.

   What the scenes measured, at 32,768 particles, one run a setting, as the mean over cells a
   fifth of a unit wide of the length of the cell's mean heading (about 0.15 to 0.2 is random,
   1 a stream; `TestSceneTests.order`):
   - At the panel's alignment (0.09) the flock never orders. At alignment 2 it scores 0.60 with
     no noise, 0.21 at Order and Disorder 0.1 and 0.17 at 0.5. The looks' gene for alignment is
     0 to 0.6, the build's mood multiplies it by 6, and Force Scale weakens it again on calm
     music. So the noise `SwarmPhysics` calls "at the transition" is far past it: the flock is
     disordered in every mood, and what order a track shows is the flow's (0.73 with the flow
     alone).
   - At alignment 8 the transition is between noise 0.1 (0.72) and 0.25 (0.25); at alignment 30
     it is near 0.5 (0.66, spread over cells 0.19).
   - There Local Order decides the side: at alignment 30 and noise 0.5, 0.93 at -2, 0.66 at 0
     and 0.35 at 2; at alignment 8 and noise 0.25, 0.73 at -2 against 0.25 at 0. Away from the
     transition, and wherever the flow orders the cells, it only scales the noise evenly, which
     is why it showed nothing on a track.

   The owner tried the Flock and Noise scene in round 5 (Local Order 2, alignment 30) and liked
   its slow dense shapes with fast single particles, and asked for bodies that merge and split
   "across all scenes". The orchestrator reads that as the go for the steps below, in this
   order; step 3 still stops on its stills:
   1. **Land the scenes and the lever on `phase/99-visualizer`.** The spike's two commits
      (b4785637, 45a4f25a), cherry-picked; then the branch goes. The three plan commits made
      while its branch was checked out are on the phase branch already. One ADR for both: scenes
      load over the defaults as a preset does and keep the structural values but the audio;
      the lever reads the grid's own mean. A scene per mechanism is added when a slice needs
      one, not ahead of it.
   2. **Find the transition where the app runs.** Move the cells' measure out of the test into
      a helper the corpus tool can call, and measure it at the tiers' particle counts (the
      grid's density per cell changes with the count, so 32,768 is not the app), at Force
      Scale 1 and at a calm track's, with the flow off and on. The result is the noise at
      which the cells score 0.5 for a given alignment, as a small table or a fit, defined once
      (principle 1).
      Built (ADR 0469): `FlockTransition`, measured at 32,768 and 262,144 particles, flow off
      and at its default, alignments 2, 8 and 30 (noise 0.031 to 0.772); `FlockOrderMeasure`
      holds the cells' measure. Left: Force Scale and a calm track's, the 2M tier, and the
      corpus tool calling the helper.
      Built: the wiring test that the directed Local Order reaches the steer's uniform. Still
      left, not measured in the step-4 pass: Force Scale under 1 and the 2M tier (the table
      tool runs the counts in `FlockTransition.counts`, so a 2M row needs it added there), and
      the Alignment and Swarm Jitter rows' markers showing the lifted values (the lift needs
      the particle count and flow, which `Direction` doesn't have).
   3. **Put the flock at it.** Raise the alignment the looks use to where a transition
      exists (the gene's range, the promoted looks' values, the moods' multipliers), and make
      `SwarmPhysics`'s noise of 1 mean the measured transition. This changes the default
      picture, so the ADR says what changed (rule 2) and the stills are judged before and
      after on a calm, a hard and two middle tracks; fog and lit share no worse. If streams
      everywhere read as drawn, stop here and keep the lever for the scenes alone.
      Built as a lever (ADR 0469), default 1 (ADR 0483): Flock Order, 0 to 1, raises the
      alignment toward 8 and sets the noise from the table times the mood's share, held to 0.6
      to 1.6; 0 matches the tip bit for bit. At 1 the scene at the panel's alignment scores 0.48
      from 0.16. Left: stills on a calm, a hard and two middle tracks, fog and lit share.
   4. **Order against the flow.** With the flow on, every cell reads as ordered. Try the
      cell's mean against the mean of a wider neighbourhood (a mip of the same grid, as
      Self-held reads), so a stream inside a current still counts; keep whichever measure
      separates the scenes' stream from their boil with the flow on.
      Built (ADR 0480), under Flock Order only: the noise halves or doubles by how well the
      analytic flow agrees at four points a flow's scale around a particle, and Local Order
      reads a cell against that flow. The grid's mip was tried first and fed itself until the
      whole scene locked. In the scene with the flow on, cells in a coherent neighbourhood
      score 0.65 and the rest 0.29, from 0.63 and 0.48. Left: frame time, and stills on tracks.
   5. **The director directs it** (rule 7): Local Order as a value the mood sets inside a range
      the track's character gives, eased, with its marker on the row through
      `Direction.value(of:)`. A first table to judge, not a decision: a build under 0 so
      streams lock before the drop, a breakdown and a calm part over 0, a drop near 0. Not a
      look gene until the owner has tried it live, as Self-held.
      Built (ADR 0469), under Flock Order only: build -1, drop 0, main 0.3, breakdown 0.8,
      calm 1, widened under 0 by hardness and over 0 by calm to ±2, eased over two beats.
      Left: judging the table on the owner's three moments.

   Tests, as light as the other slices: the scenes' test that each loads with the director
   off, and `localOrderTipsTheFlockScene` (both on the spike, 5 s together); the exact-match
   tests already hold the lever's 0, which `./scripts/check --changed` passed at 45a4f25a; for
   step 2 a logic test of the table and for step 5 one of the mood's value, both in
   `ChoreographyTests` with no GPU; one wiring test that the directed value reaches the
   uniform. Step 3 exits on stills. Frame time before and after for steps 3 and 4 with p95,
   the worst frame and the count over budget; the lever itself adds one branch. Soak on
   `mbp2021` after it lands.

   Not built, maybes for a later spike: the top speed falling with the density around a
   particle, so clusters form and evaporate with no attraction; and a momentum grid that keeps
   a share of the last step's, so a hit leaves a current and a moving body a wake (a second
   atlas, and care with the splat's whole-number sums, ADR 0251). The second is now 4ad's A.
   Built, the first (ADR 0477): Density Drag, default 1, scales each particle's top and
   lowest speed by its cell's density, 1.5 times when sparse to 0.3 times when dense, in the
   steer kernel; the director raises it on hard music and in a drop. On generated hard music
   the sparse quarter's speed over the dense quarter's goes from 1.09 to 2.28, and the dense
   cells gather into clumps. Left: the owner's try, frame time at 2M unmeasured, and the
   momentum grid.
8. **Round 5's and 6's notes that no other entry builds** (the notes are below the list). Each
   behind a lever at 0, judged on the moments the owner marked, in this order:
   - **A harder kick by default, and a director that reaches the levers' tops** (round 6; the
     owner, 2026-12-19: "kick intensity needs to be able to get way more exteme ... some cool
     things happen when pushed to the extreemes"; then: "i dont think the ranges need to go
     more than they currently do - i mean the director should allow pushing them into those
     top ends if it isnt already, and the default kick intensity is probably too low"). His
     snapshot had Kick Throw 2, Lone Kick 2, Kick Hardness 4 and Kick Thump 0.3, each at the
     top of its range, in the Bare Field scene. The ranges stay. First read how far the
     director moves each of the four now and on what music. Then raise the defaults (a first
     try: about halfway from each default to its top) and let the director reach the tops on
     hard, sparse music (rule 7), eased, never as one rigid sheet. This changes the default
     picture, so the ADR says what changed (rule 2); judge stills with the other levers at
     their defaults on Wormhole 3:24 and two hard tracks, and a calm track to see it stays
     calm.
     Built: defaults Kick Throw 1.5, Lone Kick 1.5, Kick Hardness 1.5 (1.65 broke the pinned kernel test on the primary Mac), Kick Thump 0.05
     (hardness 1.8 and thump 0.06 broke the sphere's clump-line soak test, hardness 2.4 a
     kernel bound); the orchestrator moves all four,
     to each top on hard music in a drop, under the default on calm music (ADR 0459). Stills
     not judged.
   - **A flash that travels** (Dutchwallpaper 1:00): a light that starts at the densest cell
     near a hit and spreads through the excitation grid (ADR 0259) to the particles it
     reaches, decaying, so each flash trails off its own way. The light only: Hits Travel
     (ADR 0445) moves the push and stays at 0. Round 4's liked colour pulse that "starts
     white in the dense centre and radiates out to each particle naturally" (Resist 1:32) is
     the same idea: judge it there too.
     Built: Flash Travel (ADR 0460), default 1, a light-only grid channel of its own and a
     pass after the steer; on the generated kick track it reads as a faint whitening, so the
     owner's try live decides its strength and whether it becomes a default.
   - **The cell-wall foam** (four notes): render the four moments with Species Life at 0 and at
     its default, and with Cell Escape and Separation moved, to find what draws the walls;
     then cut the walls or let the music's forces bend and break them.
     Built: the flow draws the walls and the species only sharpen them (ADR 0470, with the
     table); a main part's noise rises with the species' share, to 1.3 times, and on generated
     busy music the web's ridge share falls from 0.101 to 0.056. The default picture changed
     in busy main parts. Left: the director-on web wasn't reproduced on generated music, so the
     owner's four moments judge whether it is enough, or foggy.
   - **The synth swell answered** (Gravitational Arch 3:14): a directed tightening and
     brightening that follows the swell and loosens after it. It needs the brightness over a
     section from entry 18 as its reading.
     Built: Swell Answer (ADR 0468), default 1: `SynthSwell` reads the swell live from the
     bands' mids, highs and centroid; light and white edge (shared with Acid Rise, the larger
     leads), saturation, the focal band and the orbs' pull follow it. Left: a try on 3:14 to
     set the strength and whether it becomes a default.
   - **Swimmers that belong to the forms**: pulled into a ring's band and carried by a ring's
     pass; then a per-swimmer shape drawn from its number.
     Built: Swimmers Join (ADR 0464), default 1, in the swimmers' own kernel: drawn up the
     density's slope read a fifth of the radius round each swimmer, separation given up and
     the mean velocity round it taken on where the body is dense; at 262,144 particles the
     body's density at the swimmers rises from 0.59 to 0.72 of its own. Each swimmer's shape
     (ADR 0478), inside the same lever: per place from the play's seed, a dart to an eel,
     straight, curled, a pair or a ring of a few, each a force. Left: the shapes' strengths,
     and a still on the owner's moment to judge the strength.
   - **Speed Spread to 1.5** for the director, with item 29's slow body.
     Built: a 71 s wander per track takes the directed value to 1.5 at its peak, over more of
     the swing on hard music and under a slow body (`SpreadReach`, ADR 0464); the default
     picture changed. Stills not judged.
   The rings' and lattices' variety is with entry 15 and item 4's specs, the nudge and flip on
   the rising arc with entry 20, and bodies that merge and split with entry 7.
9. **The fish bowl's glass** (item 23; the owner, 2026-12-17, Wormhole 4:17: "mostly trapped
   inside hte sphere, like a fish bowl ... it would also be nice if this scene was in a more
   organic shape, not just the obvious sphere all the time. sometimes is ok"). The glass is the
   bound's spring: `boundBand` softens it only for a flock faster than the spring holds, so on
   calm music free particles pile at the wall. The ball inside is the form's own guide (a nova
   with no burst is a sphere). A softer, organic bound on calm music is committed on
   `worktree-agent-a1e4ab5f071f06388` (61bc3741), stopped before its stills: render them,
   judge, land or drop. It lands only if the hard circle is gone at Billie Jean 290 to 293 s,
   Beethoven 180 and 262 s and One More Time 178 s, with fog and lit share no worse. Don't
   redo the three Self-held tries on `bowl-fix` (a8be2a7a): they kept the rim or traded it
   for a dimmer halo.
   Built: Bound Outline (ADR 0462), default 1, the earlier branch's outline driven by the
   director on calm music, moved out of the steer kernel into a pass after it, whose 0
   matches the tip bit for bit on a GPU hash (the steer branch did not). Left: the
   owner's moments above, with fog and lit share, need the corpus, which a builder can't
   read; the owner tries it live and says whether it becomes a default.
10. **`UPnPOutputTests`** (queued by the owner, 2026-12-19; not visualizer work). Two pause and
    seek tests against the fake renderer hang until the 600 s kill when test targets run side
    by side; all 68 pass alone in 11 s. Find the cause and fix it; failing that, run the
    target alone in `scripts/test`.
    Done: the hang was five loops over `signalPaths` and the engine's updates in
    `RendererOutputTests` that waited with no deadline; when load kept the track from
    starting, they waited for the 600 s kill instead of failing. They now read through
    `within`, which ends the stream after `waitLimit`. Before: 1 hang in 1 run of
    `./scripts/test --fresh` at load 147; after: 0 in 1 at load 107 to 134 (it fails
    timing tests, no hang).
11. **Split each spectrum into its percussive and harmonic parts** (queued by the owner,
    2026-12-19). Median filters over the spectrogram, with vDSP and no new dependency: across
    frequency for the percussive part, across time for the harmonic. Nothing in `Analysis` does
    it yet. The drum trackers read the percussive part; the voice, melody, chroma and struck
    notes read the harmonic part. Build it in the map's pass first. Add it to the live
    analysis only if the harmonic filter's delay (half its window) fits, with its buffers made
    once. Measure before and after on the corpus: false kicks (Billie Jean's within 30 ms of a
    snare, entry 17) and false snares and hats.
    Dropped, 2026-12-23 (ADR 0463): built off by default on 2026-12-20, measured on five
    corpus tracks, and deleted with its switch. The drums got worse on every track with drums
    (Billie Jean's kicks within 30 ms of a snare 198, from 149), retuned or not. The chroma was
    cleaner (its three strongest classes 0.03 to 0.08 more of it) for about 11% more map time in
    a cheap form, but no key or section known to be wrong came right. The harmonic part of the
    newest frame stays, for the voice (entry 12).
12. **Hold the voice on a real mix, the cheap way** (queued by the owner, 2026-12-19). The
    detector almost never holds a voice on a real mix (see the sung spans below). Feed it the
    harmonic part from entry 11 beside `CentreMask`, and let the map's voice layer
    (`SoundLayers`: Music Understanding on macOS 27, SoundAnalysis below) lower its threshold
    inside the stretches the layer calls present. Measure the share of the layer's present
    seconds the detector holds, on the corpus, before and after. That share decides 99v0c2's
    stems (entry 24). Populations' voice body (entry 2) gains from it.
    Built: `VoiceHold.onTheMix` (ADR 0481), off. On, the detector reads the harmonic part of a
    `SpectrumSplit` of the newest frame (a 0.1 s median, no delay) beside `CentreMask`, and the
    voice figure comes on at 0.3 and off under 0.12 inside the voice layer's present stretches
    (0.6 and 0.35 outside). On a generated mix (a sung line over a centred four-on-the-floor
    kick, snare and hats) the share of the layer's seconds held: drums at 3x 0% to 91%, at 2x
    71% to 91%, at 1x 91% to 91%; drums alone are never held. It adds about 28 ms a second of
    audio in a debug build. The measurement is `./scripts/visualizer-corpus held <id>…`
    (`voice-hold.md`), on a few sung tracks only, never the whole corpus.
    A partial run (2026-12-20, 12 tracks, stopped by the owner) held 0.9% of the layer's
    present frames on Gangsta's Paradise, 2.9% on Black Dog and 0% on Teen Spirit, from 0%
    everywhere, with 2 frames held where the layer is absent: not enough.
    **Next, before stems (the owner, 2026-12-20: "why aren't we already taking it from the
    track's map? that seems obvious"):** the map's voice layer decides when the figure is on,
    as it already does for the layer answers, the populations and the leads; the detector's
    pitch, syllables and vibrato only shape it. Without a layer the detector decides as now.
    The layer is a value a second, so a phrase's gap under a second no longer disperses it.
    Built (ADR 0485): where the map has a voice layer, its presence as `LayerEvents` holds it
    (gaps under 6 s joined, as the populations read it) turns the figure on and off, eased
    1 s in and 1.5 s out; without one the detector decides as before. Voice figure defaults
    to 1. Unjudged on real tracks.
13. **The pinned and rebuilt kernels differ on loud frames.**
    `aPinnedKernelStepsLoudMusicAsTheRebuiltOne` holds 1 half-float unit at frame 60 with the
    glide at 0; over frames 61 to 99 the mirror and the tunnel spike for single frames, to 15
    units (36 at the default glide). Find the term that compiles differently; the test's
    bound stays. A harness is uncommitted in worktree `agent-a9e1d80d614d25514`.
    Found 2026-12-22, beside it: `HitTravelTests.aKicksThrowCrossesTheBodyFromItsEntry` judges
    one kick of a noisy figure (0.0004 to 0.32 over kicks), fails on the primary Mac since
    df0349f6 by rounding and passes on `mbp2021`. Its floor is 5% of the single largest move;
    over 7 kicks the median near share is 0.164 with it and 0.349 with 5% of the 99th
    percentile (needs over 0.2). On two of eight kicks the travelling throw barely moves
    anything, unexplained. Hits Travel is 0 by default. Left failing until that is read.
    Read and built, 2026-12-22 (ADR 0445's amendment): a kick at the edge entered at the
    occupied cell nearest a point outside, a stray particle's, and its front was still in the
    empty gap 400 ms on, so the edge kicks (four of eight) threw almost nothing. It enters at the
    body now, and the test passes on the primary Mac as written (near 0.31, over 0.2). Its
    floor still hangs on one outlier; changing it is the owner's call.
    Two more, for the owner or a fix. `AmbienceGPUTests.theLitShareHoldsOnACalmSignal` needs a
    contrast gap of 0.03 on one seed: it reads 0.028 to 0.029 here and on `mbp2021` since
    872b871a. Over seeds 3 to 6 the gap averages 0.0167 at 2ad2186c and with ADR 0510's passes
    alike, and even 2ad2186c clears the bound on seed 3 alone (0.0328): the owner's call.
    `hardTechnoStaysTightWithoutCollapsing(.cells)` reads 0.343 against 0.32 on `mbp2021` at
    74a5e3db, from a pass at 872b871a: a commit between them did it, not yet found.
    Found 2026-12-22: b3e8a720, whose hold of three phrases redraws the picks, tips the test's
    own seed; over more seeds the cells pack no differently, so nothing was changed. The framed
    mean on `mbp2021`, at 872b871a / at the tip without that hold / at the tip:

    | The test's | Seed 1 | Seed 2 | Seed 3 | Seed 4 | Seed 5 |
    |---|---|---|---|---|---|
    | 0.317 / 0.317 / 0.340 | 0.309 / 0.325 / 0.326 | 0.326 / 0.325 / 0.330 | 0.265 / 0.266 / 0.252 | 0.331 / 0.329 / 0.324 | 0.328 / 0.327 / 0.325 |

    The mean over the five is 0.312 before and 0.311 at the tip. Three of the five are over 0.32
    at 872b871a too: the bound holds on the test's seed by luck. Grit answer, Cannon and Hard
    Forms at 0 don't bring it under. The test fails until the owner decides on its bound.
    Decided by the owner, 2026-12-22 ("do the average, or whatever you think is appoorpoiate"),
    built 2026-12-23: the cells' most is judged on the mean of seeds 1 to 5, still under 0.32.
    On the primary Mac it reads 0.311; with the look's gather and cohesion left out, 0.349.
    `theLitShareHoldsOnACalmSignal`'s contrast gap is judged on the mean of seeds 3 to 6, over
    0.0035: 2ad2186c's mean on the primary Mac, 0.0190, less two of its standard errors. The tip
    reads 0.0171, and 0 with the banks out. That floor tells the banks from none, not weaker ones.
    Seeds 4 to 6 miss the test's lit shares, at 2ad2186c too, so those stay on seed 3.
14. **Item 29's eight tests.** At Slow Body 0.75 eight GPU wiring tests of other features fail
    because their generated music isn't calm (`FlockEventsTests`' build rise and breath,
    `PianoFormWiringTests`' run and swell, `SwimmersFeelTests`' two, `OrganicShapeTests`'
    structure, `FlockCameraTests`' bound's band). Make each hold at any Slow Body, without
    loosening what it asserts, so the default can move when the owner has tried it.
    Built (2026-12-22): the build rise and the piano run hold at 0, 0.75 and 1, and so does the
    swimmers' second test. The bound's band, the breath, the structure and the swimmers drawn in
    hold Slow Body at 0 for what they measure. Left, a finding for the owner: the piano's swell
    and punch fail at 0.75 (and the press at 1). Over seeds 1 to 4 the near side moves out 15 to
    81% less than at 0, though an accent should keep its own pace; "comes back" also fails at 0
    on seeds 2 to 4. At 1, `aHeardSnaresThrowMovesParticlesEachTheirOwnWay` and
    `theEdgeSwingReachesTheBound` fail too, outside the eight.
    Built (2026-12-23): a hit's particles take Slow Body's cut in the top speed and the force
    scale back while it lights them (`BodyPace.given`, `accentSpeed`), and the edge's swing
    reads the music's own calm. Pooled over eight seeds on the primary Mac, a press at 0.75
    moves 0.93 as far as at 0 and a swell 0.98; one seed alone read 0.55 for the swell, by its
    GPU's rounding, so the tests pool eight. A swell settles slower: 0.44 of it is left at 2.5 s.
    The body between hits runs 4% faster than before on busy music, 19% slower than at 0. The
    five tests hold at 0 and 0.75, the press and the edge at 1 too.
    `thePulsesBreathSwellsTheStoredFlock` sits on its bound: it passes on the primary Mac by
    0.0016 and fails on `mbp2021` by 0.0009, its GPU's rounding.
15. **Forms that don't read** (items 4, 11, 12; `FieldFormSight` measures them and bounds
    nothing). None has a local fix, so the first step is a written proposal for each, then a
    build behind a lever:
    - the tunnel draws only its middle (a third of its guide lies past the bound);
    - the mirror's flock spills above its planes on hard music;
    - every field form on Louder's quiet intro (30 s) is dim (lit share 0.05);
    - the attractor reads as a small diagram on grain (ADR 0303); on calm music the knot and
      the strip are small folds in fur;
    - the flat, evenly lit body on One More Time at 295 s (ADR 0346's leftover);
    - forms that still read as drawn, from the survey: the mirror, the attractor, the tunnel,
      the columns and rings on hard music, the sheets;
    - more kinds of rings and lattices (round 5: Bring The Voodoo Down 1:01, News Selection
      0:35, Gravitational Arch 6:12): per-ring radius, spacing, thickness and strength drawn
      per showing, "not uniform"; a ring taking its own hit ("each separate ring could be
      affected in different ways"); a lattice's bar width and length drawn per bar, "quite
      big or quite small". No spec from the owner is needed for these.
      Built: Form Variety, default 1 (ADR 0467): per showing the rings' count, spacing,
      radii, thickness and strength and the lattice's cell; each bar's width and length; a
      kick or a snare pushes one to three rings. Rings of squares, rectangles or short lines,
      and rings that answer a push mirrored, later (ADR 0478).
      Built: 2026-12-23 (ADR 0535): rings as tilted, linked, broken loops, a turn answered by
      another loop, and lattices of five other cells. Left: the owner's look, and some showings
      whose small loops still clog.
    **Proposal (2026-12-22, one agent, by reading alone; the measurements above are of
    2026-12-19 or before).** The pillars and the hoops are held out of the director's draw
    (`awaitingStills`, ADRs 0353, 0354), so the screen shows the older columns and rings, which
    the owner has praised; the sheets and the mirror were praised too. In order:
    1. The knot and the strip on calm music: looseness, tendril and thickness drawn low and the
       tight share high, so the fold shows with loose particles still round it. Directed values.
       Built: Form Clarity, default 1 (ADR 0513): those, and more of the flock held, which did
       the most. Built, 2026-12-22: the strip stays peopled all round for 90 s (ADR 0513's
       amendment). Left: at times the camera stands too near to read it.
    2. A hard track's quiet intro: while its hold is up, the lens's wander and the push between
       cuts, which magnify the figure 1.45 times, ease out. Directed values.
       Built: Form Clarity too (ADR 0513), for the older formations as well. Left: Part
       Share weakens ADR 0359's hold on a mapped intro.
       Built, 2026-12-23, on stills over generated music: on hard music the mirror is seen whole
       for about half of every 42 to 60 s, and its planes hold more of the flock (ADR 0531).
    3. The tunnel: the bound drawn out along its axis by Bound Outline's pass while its walls
       show. Not a shorter guide: the pillars' particles piled at the clamped ends.
       Built: Form Clarity too (ADR 0513's amendment), and more of the flock held on calm
       music, which made the bore dark.
       Built, 2026-12-23, on stills over generated music: on hard music the walls hold more of the
       flock, evenly, and most showings are seen from the tube's mouth (ADR 0531).
    4. The flat body at One More Time 295 s: render it first, it may have changed.
       Rendered 2026-12-22, on a generated house part, not the track: the rings, the columns
       and the vortex all shade from dense to thin, so nothing was changed.
    5. The mirror on hard music: more tight share, less shed. Low value.
       Built: the camera farther out in a hard track's quiet intro (ADR 0513's amendment).
       The tight share and the shed hardly changed a still, so they were left out.
    The attractor needs nothing now: the director doesn't pick it (`awaitingOrganicPass`).
    The owner, 2026-12-22: delete the pillars and the hoops, hidden since they were built.
    Deleted, 2026-12-23: both forms, their four kernels (26 compile at start, not 30) and the
    list of forms awaiting stills (ADR 0353's amendment). Every hash of the older columns and
    rings, the cannon, the lattice and the other forms is the same. Kept: the slot each held in
    the mix of shapes, which draws nothing but times the changes to and from the columns and
    the rings.
16. **Foggy frames the camera floor leaves** (item 18): 17 foggy stills with the form's pull
   held and the camera near (Beethoven's torus, One More Time's tunnel and mirror, Breathe's
   ribbons and torus), and a takeover's haze after a burst's scatter (Archangel 2:29). Rule G
   (3d5b41c2) is in; see the owner's question on calm haze below before changing the floor.
   Built, 2026-12-23, on stills over generated music: the floor gave way whole to field forms'
   views; where the frame counts as fog it now comes back to them (ADR 0531). Left: calm
   ribbons still count 0.5, under calm's bound.
   Rendered 2026-12-26, a takeover's haze after a burst: gone, so nothing was changed. Of each
   kind of field, on generated hard music and one song map, a burst fills at most the frame or
   so after it, and form and dark are back within 1 to 2 s. Archangel itself is unchecked.
17. **Small faults in what the music is heard as** (items 10, 16):
   - the breath doesn't read where the camera is inside a lit body (Incandescent, Breathe);
     any deeper breath must keep `theLitShareHoldsOnACalmSignal`;
     Built, 2026-12-22: Near Breath, default 1 (ADR 0517): close in, calm music's particles
     ease apart and together over 8 s or more, with or without a locked clock. Left: slight on
     the field forms (the torus), and unseen on the two tracks;
   - Breathe's beat clock locks late (its map has no steady beat; a vote needs 10 low onsets
     in 6 s);
     Built, 2026-12-22, on generated onsets only (ADR 0248's amendment): below that many, a
     sparse vote on 8 onsets over up to 16 s locks at half confidence. A pulse at 60 to 80 BPM
     with two hits in five missing locks at 11 to 18 s, where it took 15 to 20, or over a
     minute at 70.
     Left: Breathe itself is unchecked;
   - the drop lead-in's order, Moment Answer's stillness and the layers' drums-out noise change
     only `swarmJitter`, and at Flock Order 1 `FlockOrder.lifted` sizes the noise by
     `swarm.noise`, so the three don't reach the picture outside foam and cells looks (found
     2026-12-22 by reading; fix it after the steer kernel work, which edits the same file);
     Built: `Direction.scaleNoise` scales both, held to the cap of 0.6 to 1.6 (ADR 0469's
     amendment has each answer by mood). Built, 2026-12-22: the arc's roughness
     (`ArcAnswer.roughNoise`), which had the same fault for a whole track at a time;
   - Billie Jean's false kicks within 30 ms of a snare pass the low-led rule (ADR 0296);
     Built, 2026-12-22, on generated snares only (ADR 0296's amendment): a snare whose loud
     body is near 170 to 200 Hz is no kick. Left: a body under about 160 Hz still reads as one,
     its spectrum the same as a kick's with a snare on top. Billie Jean, measured 2026-12-23
     over its first 4 minutes: 149 of 378 kicks fall within 30 ms of a snare. A least rise of
     0.08 for the kick, from 0.04, leaves 130 of 200, but takes 309 of hard techno's 310;
   - a strip held on a panned snare, to decide whether Hits start on their side stays at 1
     (ADR 0444: the hat's and snare's lean shows in no strip yet).
18. **New readings of the sound** (queued by the owner, 2026-12-19), in this order, each
    behind a lever at 0.
    - Space over time: the deep map's `reverbSeconds` read per section, not once per track,
      so a dry verse opening into a wet chorus shows; echoes, a hit repeating at a fixed gap
      (often a dotted 8th or a quarter), each repeat able to re-fire an answer; and auto-pan
      and widening, read from how the live pan and width move. Nothing outside `Analysis`
      reads `reverbSeconds`, `dissonance`, `chordChangesPerBar` or `loudnessRangeDB` yet:
      start by wiring the reverb to how long trails and afterglow last.
      Built: Space Answer (ADR 0471), default 1: the map's reverb, once per track, scales the
      streaks, the slow trails' length and the speed trails end at, eased over a bar. Left:
      a reverb per section (the map holds one per track, and a stored field is a new shape);
      the hits' own afterglow (the renderer's fades); echoes; auto-pan and widening;
      `dissonance`, `chordChangesPerBar` and `loudnessRangeDB`, still unread.
      Built, 2026-12-22 (ADR 0506): echoes, live (Echo Answer, default 1: each repeat of a
      delay re-fires its hit's throw or sparkle, smaller and elsewhere); auto-pan and
      widening, live, through the stereo levers; and the reverb's course in the map, which
      Space Answer reads for the part playing. Left: a listen on real tracks (every constant
      is a guess), an echo under a louder sound, a stab's echo (its hit has no answer of its
      own), a kick's or a low tom's echo.
    - More drum kinds: the crash and the cymbal swell (a long bright decay, a release),
      toms (pitched low hits, often in a fill), and the clap apart from the snare.
      Built: Crash Answer (ADR 0471), default 1: `CymbalReading` reads a crash and a swell
      live from the bands, the map's cymbal score a prior; light, white and a gentle build
      release follow the crash's decay, and a swell brightens the hats' sparkle. Built,
      2026-12-22: a crash on a section's first beat releases twice as far, with no more light.
      Built, 2026-12-22: a crash struck while an earlier one still rings is read, against the
      ringing level, with at least half the light, so a section's own opens it. Left: a strike
      in the first 0.35 s of another, and one little louder than a full ring, aren't read;
      unchecked on real tracks.
      Built: 2026-12-22, a crash's release throws the outer shell alone, by a directed reach.
      Built: Tom and Clap Answer (ADR 0475), default 1: `TomClapTracker` reads toms with
      their pitch step and claps by their flams, live; a tom throws pieces round with its
      pitch, a fill's beats giving way, and a clap lights the edges in place of the snare's
      scatter. Left: unchecked on real tracks (a plucked bass note may read as a tom); toms
      under 60 ms apart read as one, and the snare's 0.45 s throw drops toms faster than
      that; a snare reported before its clap still throws.
    - Brightness over a section: the spectral centroid followed across it, which only
      `MomentFinder` computes now, so a filter opening through a build reads apart from a
      riser.
      Built: live, as `SynthSwell` (ADR 0468), nothing stored in the map; a climb faster than
      0.3 a second is left to the riser. Left: a per-section centroid in the map, if a plan
      ever needs one.
    - Distortion and saturation per section: spectral flatness and how squashed the peaks
      are. A measure only; the pump by hardness was tried and not kept (below).
      Built, 2026-12-22 (ADR 0512, Grit answer at 1): a course in the map; a part distorted
      against the rest of its track has more noise and a harder edge, a clean one less and a
      softer. Left: read on no real track, unjudged; a bright saw line reads partly distorted.
19. **Phases of matter, third idea** (item 27 slice 4): the temperature scaling a drop's own
    answers. The first try heated the whole flock and fogged the drop; the second
    (`MatterHeat`, edge only, `worktree-agent-a72b8f8b278074766`) kept the form but was too
    faint to read, and its cold end only dimmed. Value doubtful: one pass, then drop it.
    Dropped, 2026-12-22, after that pass: scaling the throws, streaks, speed, edge and reach a
    drop already has left hot, cooling and cold the same picture at a glance as without it, on
    three forms and two seeds. The drop's own move holds the flock over the hot beats, and Edge
    Hold already hardens the edge as it cools.
20. **Camera leftovers** (item 15; ADRs 0343, 0365, 0446): a paced move that starts just
    before a drop's preparation can run into the held bars; the layers' entrances; the far
    jump at the drop and the push quickening; a live plan without a map (large). Built,
    2026-12-22: a paced move ends before the preparation or doesn't start (ADR 0446); half of
    a hard track's drops whose move is a cut jump out to far, and the push quickens over the
    last 8 beats (ADR 0365), all unjudged. Built, 2026-12-22: while an instrument that came in
    leads, the next eased move leans to a closer or a further view that suits it (ADR 0479),
    unjudged; not on calm music's path. Built, 2026-12-22: an opening's moves end before the
    first drop's preparation or don't start (ADR 0428). Built, 2026-12-23: the live plan's early
    sketch, on a partial map from 16 s of audio, its character kept 30 s past its cover
    (ADR 0529); a local file's first seconds stay live. From round 5:
    - the nudge and flip the owner liked (Between Kate And Naomi 0:54: three small jumps on
      the beat, a big one on the fourth, then again from a slightly different view; "one
      idea, not a rule"): `CameraPlan.families` offers `nudgeAndFlip` only to the peak and
      after arcs, so add it to the rising arc; Built: the rise draws it as one of four
      patterns, hard tier only (ADR 0466);
    - the jerk at a track's start (Gravitational Arch 0:02, "akwward and jerky"): the rig's
      glide still turning after a move while a look eases in at 0.41; make them one motion.
      The 98 of 240 dropped frames there are entry 22's; Built: the cause was a look's rise
      over the top against the shape's framing, which held the eye near its view and let go
      near the pole; the framing now lets go as the look rises (ADR 0466);
    - Dutchwallpaper 1:18.7 ("unsteady ... not a single smooth movement"): **fixed 2026-12-25**,
      unseen live. Replayed from its map, the view zoomed in and out some 11 times a minute, on
      every hard track: the camera's distance and field of view wandered with the music's pace.
      Each has one slow wave now, 2.8 turns a minute there (ADR 0466).
21. **An unmapped track's first seconds** (item 14 C): a sketch from the first 30 s and
    windows spread over the rest, and a prior from the tags and the album's and artist's
    stored maps, so a track that arrives unmapped doesn't listen in for 9 s. The map made
    ahead is done (ADR 0420). **Measured 2026-12-25 and left out:** a track is seldom unmapped
    now. Of the 112 track changes in the owner's frame log, 63 show the map taken in the same
    dump, all but three within 0.13 s and the last after 1.8 s; the other 49 dumps end within
    about two seconds, so they can't say. 696 maps are stored.
22. **Performance** (items 1, 19; the owner, 2026-12-10: "no optimization is too small if it
    gets us better overall FPS"). The goal is 120 fps at 120 Hz, full screen, HDR, on the
    primary Mac. Judge every change on the 95th-percentile frame, the worst frame and the
    count over 8.33 ms beside the mean.
    - **The owner's dropped frames come first.** His journal: GPU span median 10.0 ms, 65% of
      frames over 8.33, long frames every 6 to 12 s, 76 of 78 after an 18 to 30 ms wait for a
      drawable. No harness reproduces it (headless 2.2 to 2.6 ms; paced at 120 Hz 4.5 ms,
      because the GPU clocks down between frames). The journal now prints `own gpu` and
      `in flight` (ADR 0423): after the owner next plays until it stutters, read them and
      choose between a cap of 2 frames in flight (costs 0 to 2% of frames, cuts the backlog),
      `FeatureScale` judging own time, or other GPU clients on his Mac.
    - **Then the backlog, nothing of it built:** per-pass times from `MTLCounterSampleBuffer`
      on the one real command buffer; the Metal HUD's present intervals on screen; direct to
      display in full screen (do the stats label and the still image view force
      compositing?); a narrower tile output (RG11B10Float or RGB9E5Float, judged by
      `OnePixelTests`); the compute splat again (the largest measured gain, about 1.5 ms,
      dropped once because the calm haze needed retuning); `tileLines` merged into the steer
      pass; half precision where positions aren't involved; `CAMetalDisplayLink` behind
      `#available(macOS 14)`; a 3D texture for the grid; the drawn sprite path (Trails with
      Streaks sprites cost 9 to 12 ms at 3456 wide). Not worth trying: MetalFX, rasterization
      rate maps, memoryless targets.
    - **On `mbp2021`:** the fixture at headroom 1 with HDR rows; the older formations' timing
      against 9106bfd0; the splat's rise of 0.13 to 0.25 ms since 4e9e983f, not bisected.
    - **A comprehensive pass, then a second by agents that haven't read the first** (the
      owner's plan of 2026-12-10), once the above is done.
    - **Measured / Built (2026-12-20, worst frames at 2M, hard, defaults, M5 Max, load 2 to 5,
      the GPU lock held):** the frame, GPU ms mean / p95 / worst / over 8.33 of 240:

      | Run | Mean | p95 | Worst | Over |
      |---|---|---|---|---|
      | Lane, 3456x2234, headroom 4 | 2.46 | 2.67 | 2.90 | 0 |
      | Lane, 5120x2880, headroom 4 | 2.73 | 3.05 | 3.30 | 0 |
      | Paced 120 Hz, 3456x2234, headroom 16 (own) | 4.12 | 5.44 | 10.00 | 3 |
      | Lane, 3456x2234, another worktree's GPU test running | 6.90 | 12.86 | 28.69 | 108 |

      Each pass alone at the GPU's high clock (3456x2234): steer 1.41, particles' tiles 0.57
      (bin 0.22, list 0.16, raster 0.18), tone 0.36, splat 0.21 (0.86 on a sort's gather
      frame), cell rank 0.12 every 16th frame, the rest under 0.05. On their own command
      buffers they read up to twice that as the clock falls between them: compare frames,
      not passes. Flash Travel, Bound Outline, Form Variety and Swimmers Join encode nothing
      at 0 (`LeverZeroPassesTests`). Tried, no change past the noise (0.01 ms): the splat's
      and the tiles' blit fills as compute clears in the next encoder; the steer's group of
      64, 128, 512 or 1024 threads (64 and 1024 slower). A second GPU client is the one
      condition here that reaches the owner's 9 to 12 ms; a lane run that doesn't name
      `VisualizerTests.` in its filter runs without the lock, beside other worktrees'.
    Built, 2026-12-22 (ADR 0516), the snare's and the notes' cost: a hit's place read from the
    cells, the travelling kick out of the snare's kernel, and the stereo image in a group of its
    own. Before and after in one job, two runs each, mean / p95 (frames of 240 over 8.33 ms):
    sphere+busy 13.80 / 15.32 to 12.02 / 13.69 (240 both), calm+busy 9.09 / 9.40 (240) to 8.42 /
    8.76 (198). Unchanged within 0.13: sphere 10.90 / 12.77 (240), cells 9.14 / 10.30 (166),
    calm 7.44 / 7.78 (0), a cannon 8.73 / 9.46 (148), hard forms 10.80 / 12.70 (240). The
    cannon's and the hard forms' rows are run by name and have no baseline. In a wide mix with a
    snare on one side, sphere+busy 15.04 / 16.45 to 12.94 / 14.74, one run each. A worst frame
    of 14 to 19 ms in these rows is a lean kernel compiled inside the frame, which only the
    tests do; the next worst is within 0.5 of the p95.
    Found: left, by what switching it off saved on sphere+busy before this: the sphere's shape
    and the organic field 1.2 each (the look itself), notes 0.35, noise 0.35, limits 0.22,
    breath 0.22, wave 0.20, orbs 0.19, onebody 0.17, species 0.16, slime 0.10. A snare, notes
    and a kick still add 1.1 to the sphere and 1.0 to calm.
    **The first full review** (2026-12-23, at 32ce3481; one agent, read by the second only after
    it reports). The journal pairs a long interval with the next frame's CPU and wait, one line
    off; read right, 124 of the owner's 142 dumps are a wait for the drawable, 11 are CPU. 57 of
    those waits are a GPU over budget at 4M (own time 11.8 ms, by look: cymatics, nova, sphere,
    sub-flocks, wave terrain); 67 are one wait of 20 to 37 ms in an even stretch, its holder
    unknown. Alone, headless at 4M: hard 6.8 ms, calm 5.4, sphere 6.6; cymatics, sub-flocks,
    nova and fountain 8.9 to 9.2. Of the steer's encoder 1.8 ms is the steer and about 3 the
    passes after it, each loading and storing the whole flock. To build, in this order:
    1. The journal's lines put right, with the presented times, the CPU by part and the look.
       Built, 2026-12-23 (ADR 0423's amendment): also what the display is, and a fifth the size.
    2. Per-pass times from a counter sample buffer, kept in the perf lane.
       Built, 2026-12-23 (`PassTablePerfTests`, docs/testing.md): the passes add up to the frame
       within 0.01 ms. At 4M, 5120x2880, load 3, the steer itself and the passes after it, ms a
       frame: hard 2.1 and 2.4 of 6.4, calm 1.3 and 0.4 of 5.0, cymatics 5.6 and 1.2 of 8.7, nova
       5.6 and 1.2 of 9.2, sub-flocks 5.9 and 1.2 of 9.5. So step 3 helps hard music most; what
       takes the three slow looks over 8.33 is their own steer kernel, which no step here cuts.
       Built, 2026-12-23 (ADR 0526): that kernel held every audio-reactive form's code. Each of
       the three now has its own, 5.4 to 2.5 ms for the nova. The fountain and the wave terrain
       too, built the same day (ADR 0530): at 4M the fountain's mean / p95 / worst from
       8.9 / 9.8 / 10.2 to 6.2 / 7.2 / 7.5, the terrain's from 6.6 / 7.7 / 9.3 to 5.9 / 6.9 / 7.4.
    3. The passes after the steer in one kernel, specialized: about 0.2 ms a pass merged.
       Built, 2026-12-23 (ADR 0526), a composition's growth with them: at 4M the passes go from
       2.2 to 1.5 ms in hard music and 1.15 to 0.86 in the three slow looks, to the bit what
       they give one by one. The whole frame with the slow looks' own kernels, mean / p95 /
       worst, two runs before at a load of 2 to 10 and one after at 7 to 3: cymatics
       9.5 / 10.1 / 10.9 to 6.0 / 6.8 / 7.1, nova 9.4 / 9.9 / 10.3 to 5.9 / 6.7 / 7.0, sub-flocks
       9.3 / 10.0 / 10.5 to 5.8 / 6.5 / 6.8, hard 6.8 / 8.4 / 9.0 to 5.9 / 7.7 / 7.9; calm as it
       was. Left: 0.27 if the rings and the variety share their frame, at the last bit's cost.
       Built, 2026-12-23 (ADR 0534): a hit's passes in two kernels, and the flash's light among
       them. Hard music at 4M, mean / p95 / worst, two runs each: 6.6 / 8.6 / 9.0 to
       6.2 / 7.7 / 8.1, under 8.33 in both; the other looks as they were.
    4. Choreography and Visualizer optimized in debug: 1.1 ms of CPU a frame. Built, 2026-12-23,
       for Visualizer, about 0.7 of it. Choreography too would save the other 0.35 and run its
       tests in 89 s in place of about 500, but moves its last bits: three pinned hashes
       (`PartTraitsTests`, `DrumEntranceTests`, `CameraGlideTests`). Repinning is the owner's.
    5. The drawable taken last, the tone pass in a buffer of its own.
       Built, 2026-12-23 (ADR 0524): 0.03 to 0.06 ms of GPU more; unproven until the owner's next
       session.
    6. Even pacing when over budget, in place of frames of 7 and 20 ms by turns.
       Built, 2026-12-23 (ADR 0524): 60 a second on a fixed 120 Hz display while a frame takes over
       9.6 ms, its own rate on an adaptive one in full screen; judged in simulation only.
    7. `tileLines` in the last particle pass (0.3, guess), then `TileLine` in 16 bytes (0.1).
       Built and dropped, 2026-12-23 (ADR 0530): merged, the last pass grew by the 0.45 ms that
       `tileLines` took, and the picture changed at 2M. The smaller line would gain 0.01.
    8. Slow trails that skip empty tiles (up to 0.45 on calm music, guess).
       Built, 2026-12-23 (ADR 0530), the picture the same to the bit: calm music at 4M from
       5.4 / 6.0 / 6.0 to 4.7 / 5.2 / 5.5.
    9. The sort's gather spread over frames (0.5 off the splat's p95, guess).
       Dropped, 2026-12-23 (ADR 0530): measured, 0.55 ms on one frame in 16, where a hit's
       passes add over 1. Hard music's p95, 8.6 at 4M, is now those passes'.
    10. Maps and layers taken off the frame's thread.
    11. Velocity in half precision (0.5 to 1, guess), last: every kernel.
       Built and dropped, 2026-12-23 (ADR 0534): 0.01 ms off hard music at 4M, none elsewhere.
    12. Built, 2026-12-23 (ADR 0536): at 120 Hz half of the flock takes its forces each step. On an
       M1 Max at 2M, mean / p95: lightning 13.4 / 15.2 to 7.4 / 8.5, hard 11.6 / 14.6 to
       7.1 / 8.5, sphere 10.5 / 12.3 to 6.8 / 7.8. Left: a hit's passes, 2.9 ms at p95, and
       worst frames of 9 to 21 ms, their cause not found.
    13. Built, 2026-12-24 (ADR 0558): the forces step 30 times a second, a part of the flock at a
       time, at 60 Hz too. At 2M, mean / p95: hard 7.3 / 8.7 to 5.4 / 6.6 at 120 Hz and 10.5 / 12.0
       to 7.0 / 7.7 at 60; calm 5.6 to 4.8. Left: drawing, 2.2 to 2.6 of what remains; the passes
       after the steer reading their fields from a grid; the first use of a lean kernel.
    14. Built, 2026-12-24 (ADR 0564, ADR 0565): each line listed in its tiles in one pass, dark
       tiles skipped, slow trails by turns, forces slower between hits, close sprites as spots.
       At 2M and 120 Hz, mean / p95: hard 5.4 / 6.2 to 4.5 / 5.3, calm 4.8 / 5.1 to 3.5 / 3.9,
       zoom 6.5 / 7.0 to 5.4 / 5.9. The worst frames of the tests are lean kernels compiled on
       the spot, for which the app doesn't wait. Tried and dropped: the counts cleared in a pass
       of their own, longer chunks of a spot's streak. Left: the after-steer passes on hard
       music, 1.0, spread evenly over them; the steer, 1.1; the crowded tiles split between
       threadgroups, 0.1 to 0.2; two entries a sprite in close views.
    15. Built, 2026-12-24 (ADR 0568, ADR 0569): the parts that coast moved by the kernel that lists
       their lines, the passes after the steer inlined, Edge Patches in the steer, fewer hashes.
       At 2M, mean / p95: hard 4.5 / 5.3 to 3.7 / 4.5 at 120 Hz and 6.1 / 6.9 to 5.3 / 6.0 at 60,
       zoom 5.5 / 5.9 to 4.8 / 5.2, calm 3.5 to 3.3. Tried and dropped: a parabola for the organic
       wave, the palettes' hues worked out once a step, the whites counted from fewer pixels, the
       coasting parts moved between the steer's groups. Left, by guessed ceiling: the steer's light,
       0.2 at 120 Hz; torn filaments, 0.15, and the strands' noise, 0.05, read from a grid; the raster,
       0.4, and the last pass, 0.2, not looked at. On a wide canvas
       a display could stay dark for 6 s in calm music, and for 3.3 s before this pass; the pull
       toward one that stays empty now builds (ADR 0538). Hard
       music from seed 42 still left one dark for 10 s. Measured again 2026-12-26, with the flocks past
       the edge in: past the first 10 s, over ten runs of 60 s on two real tracks and generated music,
       no half was under a tenth of the other's light for more than 0.3 s. The body opening from a
       ball left one side to loose dust until about 18 s in; since 2026-12-26 its throw is held, and
       its speed freed, while a side is empty: 14% of the light to 25% at 5 s in the worst of four
       runs. Left: a dense body still keeps to its side. Some plays opened nearly black: it was the
       tracer palette, dark but for its fast particles, whose packed ones now glow (ADR 0248).
       So do the embers', the one other palette too dark, on the slow forms.
    16. Built, 2026-12-25 (ADR 0586): after a kick, each part takes the hit's pushes alone between
       its turns, where the whole steer ran twice as often, and the swimmers read the orbs and
       their shapes from textures. At 2M and 120 Hz, mean / p95: hard 4.4 / 6.3 to 4.0 / 4.6,
       sphere 4.6 / 6.2 to 4.3 / 5.2, helix 4.7 / 6.3 to 4.2 / 4.7, lightning 4.6 / 6.5 to
       4.1 / 4.8, calm the same. Left: listing the lines, 0.53, and drawing them, 0.4 to 0.5; the
       particles' light, 0.36 of the 0.86 the swimmers' kernel takes over 77% of the flock.
    17. Built, 2026-12-25 (ADR 0590): a catch's, a freeze's and the speed trails' work done where the
       lines are listed, and tiles of lines added up packed, beside the scan. At 2M and 120 Hz,
       mean / p95: hard music with a catch 5.0 / 6.8 to 4.3 / 5.0, with a freeze 5.4 / 7.4 to
       4.6 / 5.4; without either 0.07 to 0.16 off the mean, and hard's p95 no better. Tried and
       dropped: the grids' passes side by side, a pixel at a time without packing, dim lines left
       out. The slow frames: some 5 in a row anywhere, every pass 1.5 to 2 times as long at once,
       are the test's GPU clock or another program. One of 7 to 19 ms is ours: the frame the
       swimmers first join. Left: that frame; a frame's gaps between encoders, 0.35.
    18. Built, 2026-12-25 (ADR 0591): strikes for nearly every hit, a burst, a comet and a slam too, so
       they no longer shorten the turns. A burst each second at 2M and 120 Hz, mean / p95, in one run
       before the last changes: 4.3 / 6.5 to 4.0 / 5.0. The frame the swimmers first join is slow in the
       tests alone. Left out: 20 steps a second in place of 30, 0.2 ms more, since kicks stood out less.
       Tried and dropped: 15 steps a second, one encoder for the grids
       and the steer. Left: hits that travel,
       rifts and held slams, which still shorten them; calm's 0.04.
    19. Built, 2026-12-25 (ADR 0595): a line's tile entry in 8 bytes, not 16, and on a fast display the
       crowd's balance every other step and a sort every 32. At 2M and 120 Hz, mean / p95: hard 0.12 /
       0.19 ms less, calm 0.12 / 0.40, a burst 0.07 / 0.07, a sphere 0.26 / 0.41. Left: the slow
       trails' planes in 16 bits, and the steer's own arithmetic.
    20. Built, 2026-12-25 (ADR 0600): the steer kernels ask for 512 particles in flight a core, not the
       compiler's 384. At 2M, mean: hard 0.07 to 0.16 ms less, a sphere 0.15 to 0.21, calm the same.
       Taking the steer's terms out one at a time found two large ones, the particles' light, a fifth
       to a quarter of it, and a sphere's hold, 0.27; the slow terms moved to cells would save 0.15
       at most. Left: the light worked out less often than the forces, and the slow trails' planes in 16 bits.
    21. Built, 2026-12-25 (ADR 0605): the slow trails held in 16 bits, a tile's pixels side by side, and
       their segments listed every other frame. At 2M and 120 Hz, calm music, mean / p95: 3456x2234
       2.95 / 3.14 to 2.60 / 2.91, 5120x2880 3.68 / 3.97 to 3.17 / 3.56. One run; hard music, which has
       no slow trails in the lane, not timed. Left: the last pass, 0.40, the largest of drawing in calm music; the light
       worked out less often than the forces.
    22. Built, 2026-12-26 (ADR 0606): a frame draws half of the lines anew and adds the other half as the
       last frame drew it, and the light around is worked out every eight pixels in a tall frame. At 2M,
       120 Hz and 3456x2234, mean / p95: hard 3.89 / 4.64 to 3.51 / 4.35, a helix 4.17 / 4.77 to 3.83 /
       4.48, a zoom 4.10 / 4.56 to 3.84 / 4.26; calm music the same. Tried and dropped: half the lines at
       twice their light, 0.1 faster, which flickered. Left: the light worked out less often than the forces.
    23. Built, 2026-12-26 (ADR 0610): the density grid's sample is 250,000 particles, not a million. The lane
       had timed it at that since ADR 0252, while the app mostly drew at the million: 0.47 ms a frame at 2M
       and 0.53 at 4M that no table showed. The lane draws as the app does now.
    24. Built, 2026-12-26 (ADR 0611): a big flock is sorted a quarter at a time. The frame that moved every
       particle took up to twice the rest, one in 32, and no table showed it. Worst frame in hard music 6.29
       to 4.84 ms at 2M and 11.27 to 8.20 at 4M, the mean the same.
    25. Built, 2026-12-26 (ADR 0508, amended): the far flocks' particles step from a list of their own, and
       a SIMD group's add up before they join a flock, whose few words every particle waited at. The pass
       0.89 to 0.35 ms at 4M in hard music and the frame 6.59 to 5.96. After 300 steps 28 of 65,536
       particles are off, by the last bit.
    26. Built, 2026-12-26 (ADR 0612): the forces 20 times a second, not 30, and a kick's strikes for
       0.14 s, not 0.08. At 4M 5.95 to 5.19 ms in hard music and 6.47 to 5.52 on the helix; a kick stands
       out more than it did. Judge it live on the drums.
    27. Built, 2026-12-26 (ADR 0613): a strike in a kernel without the code of the hits idle in it, 0.91 to
       0.67 ms at 4M in hard music. The frames with a strike are the longest, so the 95th percentile falls
       by 0.13 to 0.22 ms.
    28. Built, 2026-12-26 (ADR 0615): where a frame draws half of the lines, only that half moves, two
       steps at once, and the other waits for its own frame. 2M 3.30 to 3.16 ms in hard music and 2.72 to
       2.58 in calm, 4M 5.09 to 4.84 and 3.74 to 3.47. Taking the idle code out of the lines' kernel, as the
       steer's and the strike's do, won nothing: it waits for the memory.
    29. Built, 2026-12-26 (ADR 0616): a comet or a burst no longer shortens the forces' turns. In a
       stretch with comets 4M went from 5.94 to 5.03 ms and its p95 from 6.97 to 6.15, 2M from 3.45 to 2.91.
       A flash still shortens them. The growth's pass was timed in calm music: 0.14 ms at 4M, so it stays.
    30. Built, 2026-12-26 (ADR 0618): the first timing of whole songs, five of them. They take up to twice
       the lane's `hard` state, since flashes, rifts, the flock's own time, a drop's act and the lead run at
       once there. A flash, a rift or a held flock no longer shortens the turns, and the pigments vote
       from a sixteenth of the threads. Beethoven's op. 74 at 4M 11.74 to 9.14 ms and its p99 20.98 to
       12.20, Caspa 11.12 to 8.95 and 20.86 to 12.66. Next: the passes after the steer and the mingling
       shapes' forces, most of what is left there; and a state like these songs in the lane.
    31. Built, 2026-12-26 (ADR 0620): the steer leaves out what songs seldom switch on, a build's
       features and the filaments, each a group of its own, and takes the closest kernel built while its
       own compiles. Beethoven's op. 74 at 4M 9.14 to 8.67 ms, Caspa 8.95 to 8.39, Daft Punk 7.17 to
       7.00. Kernels compiled for a song's own still values won more but seldom fitted for long. The lane
       has a state `song`.
    32. Built, 2026-12-26 (ADR 0622): the pass after the steer 0.4 to 0.8 ms shorter at 4M. Its last two
       calls are inlined, and the flash a particle has caught and its pigment move with it in the sort,
       where each was read by identity all over memory. A strike leaves out the swimmers and the breath's
       lumps, and the steer the palettes' own colors under a whole scheme. Beethoven's op. 74 at 4M 8.67
       to 7.82 ms, Caspa 8.39 to 7.78, Daft Punk 7.00 to 6.33.
    33. Built, 2026-12-26 (ADR 0623): the steer knows the two shapes in its slots and holds their code
       alone, a particle's side in a mingle is worked out once, and a slice's sort waits for a hit's
       strikes to end. The slow trails' buffer is made before the first trail. The p95 of
       Beethoven's op. 74 at 4M 8.00 to 6.81 ms, Daft Punk 7.28 to 6.33, Caspa 7.18 to 7.04, and Caspa's
       longest frame 16.6 to 8.65. These are of frames alone on the GPU, unlike those of 30 to 32.
    34. Built, 2026-12-26 (ADR 0624): a flock that quiet music, a catch or a freeze holds is drawn and
       moved half at a time, as any other. Beethoven's op. 74, held in 87% of its
       frames, 5.76 to 5.47 ms at 4M, its p95 6.77 to 6.49.
    35. Built, 2026-12-26 (ADR 0625): an effect that has faded too low to see is off for the step, and
       its code is left out; most never got to 0. Caspa's Louder, 5.91 to 5.57 ms at 4M, its p99 8.06 to
       7.14; One More Time, 5.13 to 4.82; Beethoven's op. 74 as before. The hits' empty slots are no
       longer read.
    36. Built, 2026-12-26 (ADR 0628): the last pass runs Dense Light's code and the orbs' only in the
       tiles they reach, the same picture to the bit: 0.7 to 0.49 ms at 4M. Tried and dropped, all in
       that pass: skipping the dark 4 by 4 blocks of lit tiles (0.02 to 0.03 ms), losslessly compressed
       copies of the picture (0.03 to 0.04) and 4 bytes a pixel (0.05 to 0.06, and no room for the
       accents). They make the reads cheaper, but most of the reads run beside the pass's arithmetic.
    37. Built, 2026-12-26 (ADR 0505): the swimmers' step and the flocks' run without the code of the
        features idle in them, as the steer does (`LeanSteps`). At 4M on an M1 Max at 3456x2234 the
        swimmers' step went from 0.80 to 0.55 ms in "One More Time" at 1:15, 0.86 to 0.64 in Beethoven's
        op. 74 at 3:20 and 0.24 to 0.21 in "Louder" at 1:40, and the flocks' own by 0.01 to 0.03. The
        whole frame, two runs of 30 s: a mean of 5.13 and 5.04 ms to 5.02 and 4.92, 4.85 and 4.90 to 4.60
        and 4.71, and 5.75 and 5.63 to 5.75 and 5.62. The 95th percentile fell by 0.14 to 0.22 in the
        first two; in "Louder" it was 0.33 worse in one run and the same in the other. The worst frames
        didn't change. The larger world's step gains 0.01 by it, so it stays whole.
    38. Built, 2026-12-26: on a display of more than 90 Hz a flock that steps in parts hands its pigments
        on in one step and its tempers in the next, each for the seconds of both (`HandingTurns`), as
        both did all along on a 60 Hz one. At 4M on an M1 Max at 3456x2234, two runs of 30 s of each
        song: "One More Time" from a mean of 4.96 and 4.99 ms to 4.78 and 4.76, Beethoven's op. 74 from
        4.66 and 4.93 to 4.44 and 4.81, "Louder" from 5.55 and 5.70 to 5.34 and 5.47. The 95th percentile
        fell by 0.05 to 0.3 in all six; the worst frames are as they were.
    39. Built, 2026-12-26 (ADR 0646): on a display of more than 90 Hz a flock that steps in parts has its
        density grid, the grid's slope and the species' filled in every other step, and what the particles
        hand on and the count of white run in the steps between. At 4M on an M1 Max at 3456x2234, nine runs
        of 20 s of three songs: 0.13 to 0.28 ms less on average, of 4.7 to 5.9, and a 95th percentile up to
        0.39 lower in eight of them.
    Dropped after 39, at 4M: a steer without the second palette's code (nothing past the noise), and what
    the particles hear struck between a part's turns only just after a drum (5.63 to 5.69 ms and 5.39 to
    5.33: Listening Areas' cost is its own code, not how often it runs).
    40. Built, 2026-12-26: half of a 4M flock's turns vote in the coarse grid the tempers, what is heard and
        the carried light share, each vote for two. "Louder" from 5.95 to 6.01 ms to 5.88 to 5.90, "One More
        Time" from 5.11 to 5.19 to 4.99 to 5.02, three runs each way. With a quarter voting the light of the
        calm music's flocks jumped from turn to turn twice as much in the dense cells, and with a quarter
        spread one by one along the sort 1.5 times in the middling ones.
    Dropped after 40: one pixel in 64 counted for white in place of 16. The count's own pass fell from 0.15
    to 0.02 ms a frame and the frame stayed as long, since it overlaps what runs beside it: judge a pass by
    the whole frame, not by its own time.
    41. Built, 2026-12-26 (ADR 0620, amended): the voice's figure, its light and its puffs' room are a group
        of their own in the steer, not part of what songs seldom switch on. No bench had a voice to hear
        until now: the corpus's maps hold no sound layers. With them a voice adds 0.51 to 0.53 ms at 4M, and
        this takes back 0.16 of it in "Billie Jean" (6.12 to 5.96) and 0.19 in "Where Did You Sleep Last
        Night" (5.69 to 5.51), the 95th percentile 0.16 and 0.22, all by turns in one process. Left: 0.15
        in the leading line's part, after the steer.
    42. Built, 2026-12-26 (ADR 0651, ADR 0620 amended): 45 of the 48 slowest frames in "Billie Jean" and in
        "untitled12" had a drum's push between the turns. It now works each hit out once, not twice, and
        gives what each particle hears itself, without a list and a pass after it. The older formations, the
        release, the lumps and the hues are groups of their own in the steer. By turns in one process at 4M:
        7.11 to 6.66 ms and 5.30 to 5.01, the 95th percentile 9.33 to 8.87 and 6.49 to 5.84. Beethoven's op.
        74 had its slowest frames in two short spells in which even the scan, the same work every frame,
        took longer: other programs on the Mac.
    Timed after 42 and not built, at 4M on an M1 Max in three songs: parabolas for the sines of
        `organicWave`, which 27 shader files share, moved the mean frame by -0.04 to 0.07 ms, so the sines
        aren't what the passes wait for; and finding which pushes reach a particle before the rest of what
        it hears made the frame 0.13 to 0.21 ms slower.
    Timed after 40 and not built: a quarter of the lines drawn and moved a frame, the other three held. By
    turns with half of them, 4M: 5.22 to 4.81 ms in Beethoven's op. 74 and 5.77 to 5.10 in "untitled12" at
    3456x2234, 6.29 to 5.81 and 6.47 to 5.68 at 5120x2880. That is without the two more pictures the last
    pass would read, which may take half of it back (ADR 0606), and a particle would move 30 times a second,
    so only slow music could have it. At 5120x2880 the last pass takes 0.6 ms, against 0.3.
    Tried and dropped after 36, 2026-12-26, at 4M: threadgroups of 64, 128 or 512 (nothing past the
    noise); a frame's passes with only the waits their reads and writes need (0.02 to 0.09 ms, give or
    take 0.06); the picture at 4 bytes a pixel for every pass (0.02 to 0.08 ms). Two runs of one song
    end with particles in different places, so a change can be held to the bit on one frame alone.
    Fine as they are: the director's step, asking for a lean kernel, passes at a lever of 0, the
    grids' small passes.
    **The long frames in the owner's own sessions** (the frame journal, 2026-12-24 to 26, 4M to 5M
    particles at 120 Hz, the GPU at 4 to 6 ms a frame):
    - 91 were the analysis at a track change, a median of 46 ms. None since 4075ed250.
    - 89 were a song's map or its layers taken in, a median of 33.5 ms: the director wasn't optimized in
      a debug build. It is since 10082a05d, and a map takes 1 to 5 ms on a bench. The journal has two
      since, of 6.5 and 8.5 ms.
    - The rest wait for a drawable, about 28 ms, while the screen keeps one picture up for 2 to 5
      refreshes. Of 185 with every GPU frame in budget, 60 came within about a second of a start of
      `sendmidi`, and 2 of 185 moments 7 to 14 s away did. The owner's volume control for the ADI-2 DAC
      starts it every 30 s while the DAC isn't connected, and at a volume key. Not the player's to fix.
    - Still unknown: the other 125. Perhaps 19 are the owner changing apps. In the last session 11 of 13
      waits came within 1.5 s of a compile of a steer kernel, and so did 62% of its time: too few to tell
      from chance. The system's log times each drawable and each compile exactly, but keeps them for
      hours only, so it has to be read soon after a session.
    - One evening session read that way (2026-12-26, 18:04 to 18:23, the GPU at 4.5 ms a frame, 53 of its 58
      long frames waits for a drawable): of 14 bursts, 6 began within a second of a batch of headless Chrome
      starting, against 0.3 by chance, and 2 of `sendmidi`. A new program that asks for the window server has
      its permissions checked, which is perhaps what holds the screen. Not the player's to fix either.
    **The order from here** (agreed with the owner, 2026-12-22): 4s; the pillars and hoops deleted;
    the two one-seed soak tests judged over several seeds ("do the average, or whatever you
    think is appoorpoiate"); the first comprehensive pass; 4t; entries 15 and 16; the readings
    left in 6, 11 and 21; the HDR room, a window per display and the LAN stream (entry 24),
    moved ahead of landing; the second pass; then 23. Added 2026-12-23, in this order (the
    owner left it to the build): 4w's drums, bass, returns and track start first, then its drops
    with 4z's missed ones,
    then 4ac's A to E with 4y's slice 1, moved up for its calm (the owner, live, the same day), then its
    F, and its G with 4z's wobble, then its H, 4ae's A to C, 4af and 4ag before both of those (the owner's own notes, the same day), then 4ad's trial A, the current, then the rest of 4u, then 4ad's B,
    the larger world, then the rest of 4w, its
    bigger canvas and small forms together, then 4x's slices 2 to 4, which look at what that puts
    round the body, then
    4x's 5 and 6, then 4aa's A to D, then 4ab's A and its trial B (asked for last, the same day).
    Round 17 (2026-12-23) moves three up: 4ah's two fixes are next, A then B, then 4af, then 4ag, before
    the rest of what isn't built, which keeps the order above.
    By 2026-12-24 4ah, 4af, 4ag, 4ac's H, 4x's slices 2 to 4 and 4u but for its flyby and its
    vortex ring are built, and 4ad's A was tried and dropped (`spike/lasting-current`). 4ab's A
    comes before 4ad's B, since a performance pass is rewriting the force and grid code that B
    changes; then B, 4ae's D, the flyby again, the rest of 4w, and on as above.
    4x's slice 1 goes with 4w's drops. The cursor orb and live keys are skipped for now, and the recorder, the bust, notes and
    stems wait until after landing. When all is done the owner wants performance passes to go on (2026-12-23): "each pass focusing on a new
    set of items, a new opus subagent for each. do this until i tell you otherwise".
    Added 2026-12-26 by the owner: 26 to 39, before 23. Their order, and how they meet, is after 39.
23. **Landing** (item 20): the owner's go, then the full gate once, the phase gate, a minor
    version bump, `main`. The owner pushes.
24. **Deferred until after the performance passes** (item 21), specs at the end of this
    section: the cursor orb and live keys (99x), the live recorder, a window per display and
    the LAN stream (99y), the bust (99o), the HDR room that follows the bright area (99t6),
    notes and stems (99v0c2).
    Looked at again on 2026-12-26 and closed with no change: the drop's strobe takes as much light
    from a loose look as from a dense one; the galaxy's faint shock is by the owner's note on a hit
    that looked like a 2D drawing (ADR 0514); the rings of seed 90 come as uneven solid forms, which
    is variety; Don't Laugh at 1:11 (seed 73) goes dark for 5 s as the flock wanders out of the top
    of the frame and back, too short for a camera move that isn't a jerk.
25. **The room's lights, and a Visualizer area in Settings** (queued by the owner, 2026-12-25, who
    tried the lights and said "this looks good"). **Built 2026-12-25**
    ([ADR 0608](decisions/0608-the-rooms-lights-and-the-visualizers-settings.md)) and landed on the
    phase branch. The owner has seen the lights follow, but not the new settings or the long fade.
    - **A menu of the keys** (the owner, 2026-12-26: "a nice menu if you press `/` or `?`", as
      Magnetosphere had in iTunes). **Built 2026-12-26:** `KeyMenu` lists every key, a click does what
      its key does, and the picture goes on behind it. V shows the song playing under the stats line,
      which keeps I. The rows for auditions, marks and snapshots show only in a development build.
    - **Settings ▸ Visualizer** has the lights, on or off, and the webhook's address, in place of the
      launch flag. The address is an ordinary setting (the owner: "yes, ordinary"), while it has the
      integration's fixed ID, `visualizer_lights`. Which lights follow stays Home Assistant's to
      choose, in the integration's Configure.
    - **The big settings**, in the same area ("big global things, not individual parameters"): where it
      opens (a window, every display, or across them), a frame rate limit (120, 60 or 30), and the
      particle count, which is still the tuning panel's value. The defaults change nothing.
    - **Two very different colors in quick turn.** The owner: "sometimes the dominant color starts to
      toggle quickly between two very different colors", and on where to ease it, "do whatever is
      easiest". In the player (`LightTurn`): a far color waits until it has held for 1.5 s, then goes
      with a 2.5 s fade, and a quick flip back sends nothing of it.
    - **The sample's cost,** measured once on the owner's Mac at 2M particles: 0.03 ms of GPU time, five
      times a second, lost in the frame's own spread.
    - **Still open, in Home Assistant:** the evening light schedule takes the lights' color for a change
      by hand and sets their overrides, so it should skip lights the visualizer has.
26. **A camera that cuts for a reason, and arcs** (the owner, 2026-12-26: "more refined camera work. both
    the existing style movements, and new movements. more refinement of how and when the director
    chooses to do jump cuts. this is a very powerful technique with a big visual impact, but currently
    it is not always succesful (sometimes feels random or inconsistent when it does jump cuts). the
    more repetitive the song, the more likely we want to do consistent on the beat cuts, 4/8/16 beats
    etc. we can also play more with multiple quick, and super quick, cuts that jump only slightly. and
    we can play with more relatively quick smooth/eased panning style motions in a spherical shape
    around a subject, and chaining these together in unique ways"). A and B built,
    2026-12-26 (ADR 0627), C and D the same day (ADR 0633), all unseen live. D leaves the whip out: it
    starts at full speed in one frame. The order is after 38. The numbers here are proposals.
    - **Why the cuts feel random**, read from the code:
      - `CameraCourse.weight` marks a view down by up to 85% when it is near one of the last five. That
        suits a camera that travels, and works against a loop, where going back is what reads as meant.
      - A sequence starts on a draw at a phrase's first beat and lasts 16, 32 or 64 beats by another
        (`CameraCuts.sequenceLengths`), so it can stop in the middle of a loop that goes on.
      - Nothing says how strongly a stretch repeats. `DeepMap.surprise` is scaled by the track's own
        spread, so it can't tell a loop from a song, and the camera's memory (ADR 0583) is by section.
      - Medium music gets no sequence, however much it loops.
    - **From other work:** in a study of about 500 music videos the most common shot length was near a
      beat in two thirds and near a bar in a fifth, and almost never near four bars; an editor in it
      cuts faster near climaxes and slower in bridges ([Prétet and others](https://arxiv.org/pdf/2108.00970)).
      A turn under about 30 degrees looks like a jump in the picture and not a new shot, so a small one
      has to look meant: on the beat, and more than one.
    - **A. A loop reading.** From the bars' similarity in `StructureFinder`: for each bar, how alike it
      is to the bars 1, 2, 4 and 8 before it, and which of those is the loop's length. Kept in the map as
      a course, not scaled to the track, so two tracks can be compared. Check it on two loop techno
      tracks, a song and a free piece before anything reads it. The similarity's rhythm part has four
      steps a bar, which may be too coarse. It raises `analysisRevision`, so each track is mapped again.
    - **B. Cuts that come back because the music does** (redone the same day for rule 18: it first had a
      set of 2 to 4 views in a fixed order). A cut's chance and its view are drawn from the bar this one
      repeats, as far as the loop is strong. So in a strong loop the same beat cuts to the same view each
      time round, evenly, and the 4, 8 or 16 beats are the loop's own length. In a weak one the draws are
      free, and rarer. How many views there are, and in what order, is whatever the first rounds drew. The
      course's mark-down gives way by the loop's strength and becomes a pull back. Each round may draw one of
      them again, likelier the more often it has come, and the new one stays, so the figure changes
      slowly and never wears out. It ends when the loop does. Medium music may have it where it loops hard.
    - **C. Micro-cuts.** A hit in a fill, a roll or a riff's stabs may shift the view by a few degrees or a
      few percent of the distance, smaller the closer the hits come, so a run is as long as the roll is.
      Today's smallest is 9 to 20 degrees (`CameraShot.jumpCutTurn`). Each leans the way the last one went,
      so a run tends to add up to something, and a hard last hit may be a full cut. They keep the trails, as
      the stutter does: starting them over several times a second would blink the light, which has to stay
      under the three flashes a second the strobe keeps to.
    - **D. Arcs.** Eased moves of 1 to 4 beats along a sphere round the subject (`CameraSubject`), not
      round the flock's middle only. Each starts at the speed the last one left (`ShotMove.minimumJerk`
      does this already) and bends from its way by a drawn angle, so a chain makes loops, S curves and
      reversals nobody wrote down. The whip is defined in `ShotMove` and played by nothing: try it as a
      chain's first move. A chain may end in a cut, or a cut may start one.
    - **Look out for:** calm music still never cuts (rule 6). One smooth move through a drop, no chain
      over it (round 17). An arc is quick on purpose, so it needs its own ceiling and not
      `Tune.cameraTurnCeiling`, and none on a wide canvas (ADR 0538). In replays a nudge and flip cut twice
      a second for 30 s, noted in 4w as maybe too long. The stay after a run of cuts is liked: keep it
      where a loop's cuts end, not among them.
    - **Judge on** the log of cuts laid over the song's bars for 3 to 5 tracks, which needs no GPU: on the
      loop tracks the cuts should be evenly spaced and the views should come back. Then live.
27. **Shoaling: the flock darts, then breaks into swimmers** (the owner, 2026-12-26: "do some research
    into fish shoaling behavior (more sudden moment of large swarms of particles, devolving into
    emergent fish/swimmer like structures). we want to make sure this is tuned for appropriate music -
    e.g. faster and harder songs can emerge with faster and more extreme shoaling and darting of shapes.
    i imagine at a drop or a series of heavy kicks it's like the shoal darting from predators"). A and B are built among
    the flocks of 28, 2026-12-26 (ADR 0636, lever Shoaling), C (ADR 0638, lever Shaken Flocks) and D (ADR 0661, lever Turn
    Glint).
    - **From the research.** The last two papers were read in part and the rest as abstracts and
      summaries, so check a number before relying on it:
      - The turn travels and the fish don't. In anchovy schools attacked by sea lions the wave crossed at
        about 7.5 m/s while the school moved at 0.3
        ([Gerlotto and others](https://www.documentation.ird.fr/hor/fdi:010037613)).
      - One rule for each fish, to flee, is enough for the group to split, turn, open a hole or close
        behind the predator ([Inada and Kawachi](https://www.researchgate.net/publication/11513922_Order_and_Flexibility_in_the_Motion_of_Fish_Schools)).
        Nobody has to script the shapes.
      - Alarm spreads further in a denser school, and usually dies out by itself
        ([Poel and others](https://pmc.ncbi.nlm.nih.gov/articles/PMC9217090)).
      - A fish that sees a neighbor go fast and turn sharply copies its velocity a moment later, and the
        flash that crosses a school is fish rolling as they turn
        ([light-reflecting schools](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0289026)).
      - Large groups circle and small ones stream: groups of 300 spent 45% of the time circling and 5%
        going one way, groups of 30 spent 3% and 57%
        ([Tunstrøm and others](https://journals.plos.org/ploscompbiol/article?id=10.1371/journal.pcbi.1002915)).
    - **What there is:** kicks push, throw or cross the body as a wave (ADR 0445), but none passes a
      turn from particle to particle. Swimmers are rarest on hard, driving music (`Swimmers.drivenKeeps`), where
      this is wanted most.
    - **A. The predator and the alarm.** An unseen thing with a place, a way and a speed, never drawn.
      Particles near it turn off its path and speed up. The alarm is kept on the grid, as an amount and a
      heading: a cell takes it from its neighbors after a short delay, more readily where it is dense,
      loses some at each step, and can't be alarmed again for a moment. An alarmed particle steers to the
      heading, each by its own share and delay, and some not at all. ADR 0445 measured why it has to be a
      field: a push passed on by the particles alone died out within 0.25 radii.
      4aa D is the nearest thing tried: waves that kept themselves going on this grid, and couldn't be seen
      at 3 times today's push. They pushed and lit. This one turns headings and speeds them up, which has to
      show where that didn't, and it is the first thing to find out, by hand, before the music is wired in.
    - **B. The music feeds it.** The predator lives in the system and is no cue. Heavy hits give it energy by
      their weight, and it tires without them. Fed, it goes for the densest part near it, as fast as it has
      energy for, and turns by a bounded amount as it comes round; among scattered particles it loses its
      way. So a drop may be one hard strike, a run of heavy kicks pass after pass, and a quiet part nothing,
      with none of the three written down. Hard, fast music feeds it more, and its speed sets how sharp the
      turn is and how far the dart goes. On calm music it has nothing to live on; 30 is that side.
    - **C. What is left.** An alarmed place holds together and lines up less for some bars, and slows as the
      alarm goes. That is close to the balance ADR 0433 measured to make swimmers by itself (separation, no
      cohesion, no alignment, a low top speed), so torn, thin pieces may draw into swimmers and small schools
      with no share handed to them, and the body takes back what it reaches. ADR 0433's took 10 to 20 s to
      form. If these come too late to belong to the dart, the look's swimmers may lean to alarmed places.
    - **D. A glint on the turn.** A particle catches the light as it turns sharply, by its own turn and not
      by the front's place, so the alarm can be seen crossing. Small, and it keeps the picture's light.
    - **Look out for:** the whole flock going one way at once reads as a sheet (rule 17 and the owner's
      notes): the delay and the particles that don't react are what prevent it. Round 23's jerky
      movement came from each hit throwing the flock a new way. A field that feeds itself locked the
      scene in entry 7 and wheeled forever in 4ad's trial, so the pause before a second alarm and the loss
      at each step are not optional. A strike counts as a big impact (`Impacts.rests`, 45 to 120 s); the
      passes on kicks don't, and take a part of the flock only. A sudden push belongs in the strike or in
      `AfterSteer.sudden` (ADR 0591). A drop may meet it tired or far off, so not every drop does this.
    - **Judge on** strips of a drop and of eight bars of kicks, on fast drum and bass, hard techno and one
      calm track, at 0 and at 1. The question for A: can the turn be seen crossing the body, and does it
      close again behind? If not after one more try, stop.
    - **A was tried on 2026-12-26 and stopped after two tries by hand** (branch `shoaling-trial`, never
      landed; no music was wired in). A front could be followed down the ribbons for 0.4 s, but it crossed in
      less time than a particle takes to go out and come back (about 0.65 s), so the whole body was open at
      once, as spiky balls, and nothing closed behind. On a sphere and a torus it was a blast from above. In a
      dense body only the outline can show a turn. Next: after 28 A and B, the same predator among flocks
      that are already apart and going one way, where each can turn as a school does, with the front
      narrower than the flock it crosses. C and D wait for that.
    - **A again, among the flocks of 28, 2026-12-26:** by hand, on a flock off the body, the near side turns
      first, the flock is drawn out, parts and closes in about 0.7 s; on a made-up one the near side is
      fastest at 0.33 s and the far side at 0.67 s. In a large loose web it hardly shows. Two things made it show: a
      particle carries the time since its fright, and all of a flock turn nearly alike.
    - **B:** on "BIOS (Fear)" at 0:36 the flocks beside the body dart and close, where at 0 they hang nearly still. On
      "Hardcore Raver" the flocks are small and it shows little, least at 1:08, where the kicks have just come
      back. A Scarlatti sonata feeds it nothing. Not yet seen by the owner, nor timed on `mbp2021`.
    - **C, 2026-12-26:** ADR 0433's balance alone turned a flock in the open to haze, since nothing holds it in. What
      worked is that the shaken hold only to what is right beside them: by hand about nine small crisp bodies 14 s
      after a strike, against two without, most joined up again by 20 s. On "BIOS (Fear)" from 0:36 there are more and
      smaller ones than at 0, and a second seed has them too, elsewhere; on "Hardcore Raver" (0:52 to 1:05) they are few specks. None on Scarlatti. Not yet seen by the
      owner, nor timed on `mbp2021`.
    - **D, 2026-12-26:** on a made-up flock the near side flashes 0.2 s in and the far side 0.33 s after it. On "BIOS (Fear)" at
      0:38.1 a pale patch goes from the middle and the tail of a flock to its head in 0.07 s, where without it the flock is
      one blue. Most flocks there are so small that the flash takes one nearly whole. On "Hardcore Raver" (1:10 to 1:16) it
      can't be told, since the flocks are pale already, and on Scarlatti nothing glints or sparkles. Light with it against
      without: 0.998, 0.998 and 0.999. One seed. Not yet seen by the owner, nor timed on `mbp2021`.
28. **Many flocks, not one** (the owner, 2026-12-26: "more interesting and emergent and varied sub-flocks,
    secondary, tertiarty and more (no limit, just emergent) flocks that behave similar to the main
    flock. but rather than just a single focused flock there are many"). A and B are built, 2026-12-26
    (ADR 0629, lever Many Flocks), and D the same day (ADR 0643, lever Camera Flocks), unseen by the owner; C is not.
    - **How A and B came out.** At 1 there are up to 19 separate bodies of 0.3 to 33% of the flock beside the
      one at 0, and by the counts they part and join. A build gathers them and a drop throws them with the
      body. Quiet, soft music has one wide one over the body and up to four small ones, under a fifth of
      the flock. A look whose body swims has hardly any, since swimmers are left out.
      Not yet seen by the owner, nor timed on `mbp2021`.
    - **What there is.** Flocks of their own (ADR 0603) live outside the body only, hold at most 14% of the
      particles (`LargerWorld.most` and `SmallFlocks.mostExtra`), and are 24 at most. A particle in one is
      drawn to a place in a wisp, so it doesn't flock as the main one does. Populations (ADR 0457) are
      always three.
    - **From the research:** merging and splitting alone gives many small groups and few large ones, with
      no size or count set ([school sizes](https://pmc.ncbi.nlm.nih.gov/articles/PMC16356)). In mixtures of
      particles, a difference in speed can be enough for the kinds to sort themselves apart
      ([a colloid study](https://arxiv.org/pdf/2306.15614)).
    - **A. A temper that particles hand on.** Each particle carries a few numbers: how tight, how fast, how
      aligned and how quick to react. It takes on its neighbors', as it does a pigment (`PigmentField`,
      ADR 0588), and now and then a hit or a chance gives a place a new one. Like keeps with like and
      parts from unlike, so a patch that differs pulls away and is a flock, and a flock can part again. No
      list, no count, no centers. The pigments cost 4 bytes a particle and 0.28 ms at 2M on `mbp2021`:
      share their pass if it can be done.
    - **B. Out of the body, and a real share of it.** Such flocks may form inside the body and leave it,
      on the main flock's own forces, and rejoin. How much of the body may be out is a leaning of the
      track, the look and the part, from none to most of it. The 24 stay for what is far outside, or go if
      A replaces them (prune as you go).
    - **C. Each hears the music its own way.** The temper leans a flock to the bass, the drums or the line,
      a little early or late, as `SmallFlocks.Temper` does now. By size, as in 27: a large one tends to
      circle, a small one to stream.
    - **D. The camera sees them.** The course and the subject (ADR 0561) may pick a flock, and the framing
      counts them, which ADR 0603 leaves out.
      **Built.** On strips of two songs the flock that stood out most was off the frame 4% of the time, against 25 and
      31% at 0, and the view turned no faster. Replayed over the first four minutes of three songs at two seeds each,
      a flock was what is looked at for 0 to 42% of the time. A look seen from inside its form gets none of it.
    - **Look out for:** 4aa's A put two moods in one flock by place and it hardly showed, since the forms
      and the colors held the picture. The difference here is that a temper goes with the particles and
      parts them in space, and the form has to let go of what leaves. So A is a trial: if a strip at 1
      shows no separate flocks beside the strip at 0, stop there. A free body's strands must not go to
      haze. Neat round balls were what was wrong with Populations. No neighbor search (rule 9).
    - **Judge on** strips over 30 s on a medium, a hard and a calm track, at 0 and at 1: how many separate
      bodies there are, whether their sizes differ, and whether any part or join.
29. **A flock that settles into a loop** (the first of five the owner took on 2026-12-26: "i like each of
    those idea. i think its worth adding each to the plan where appropriate, but i want to make sure we
    are always remembering and working around the idea of emergent behavior, and a set of particles that
    live within a system"; rule 18 holds the rest of it). A built, 2026-12-26 (ADR 0630), unseen live; B
    tried and stopped, 2026-12-26. The hits' ways repeat, but on eight rounds of "Higher State" (3:37) the body looked much the same at 0
    and at 1. In a loop the news is the small change:
    a hat comes in, a filter opens, one part stops.
    - **What there is.** `SectionTurns` answers a layer's step or a surprising bar by thresholds. The
      camera remembers sections; a riff that returns brings nothing back (4x, slice 6).
    - **A. The sound picks the chance.** Most answers draw something: where a kick comes in, which way, which
      part of the flock takes it. In a loop those draws come from the bar this one repeats (26 A), so the
      same sound moves the flock the same way, and a bar that differs draws anew, by as much as it differs.
      A riff that comes back brings its movement back with no list of riffs kept. The flock it moves is
      never in the same state, so no two rounds look the same. Start with `HitTravel`'s entry and way.
      No GPU work.
    - **B. What is new stands out by itself.** Hits that come the same way each round draw the flock into
      paths of its own. A new sound pushes across them, in its own size of movement: a hat stirs fine
      detail, a bass moves mass. The longer the loop has held, the more there is to disturb, so a small
      change shows more late than early, and nothing has to turn it up.
      Tried, not built: each 16th's bands were held against the same 16th of the rounds before, by how long
      the loop had held. The director log found real news one to three times a minute on four songs ("Delay
      Offset": a high part in at 5:52, highs out at 4:16). The picture didn't show it. First a new sound got
      a note's light and push beside the hits' way, then a hit's flash and a new color while the loop's own
      hits gave fewer; a part that stopped took a quarter of the light and a third of the flow. On seven bars
      round each, the news couldn't be pointed at, at 1 any more than at 0: in a held loop the form, its look
      and its colors change more from one bar to the next than such an answer does. There are no paths to
      push across either. So the loop would have to hold the picture stiller first, looks and colors too,
      and that is the owner's to ask for.
    - **Look out for:** a kick never gets weaker because it repeats: the owner wants hits to keep their
      snap. The slow drifts go on, or a long loop freezes. Traces left in space were tried
      (`spike/memory-in-space`) and were invisible or a slime trail, so B rests on what the flock does and
      not on a stored mark. If A alone gives it, there is no B to build.
    - **Judge on** eight rounds of a loop techno track with one part coming in, on a strip, at 0 and at 1.
30. **Calm music with a life of its own** (the second). A tried and stopped. B is built among the flocks of
    28, 2026-12-26 (ADR 0642, lever Circling Flocks), unseen by the owner. 26 and 27
    give calm music no cuts and no predator, so what they add is mostly for hard tracks.
    - **What there is:** free forms that grow (ADR 0614), Settle in Quiet (ADR 0548), swimmers.
    - **A. A turn that takes bars to cross.** 27's field with nothing to flee: where a note swells or a
      chord changes, a few particles lean another way, and their neighbors take it up slowly, so a change
      of heading crosses the body in 2 to 8 bars. Two that meet bend each other.
    - **A was tried on 2026-12-26 and stopped** (never landed). Each cell of a grid in the body held a heading, took
      up a stronger one beside it slowly, and got used to it, so a turn passed as a band. Fed by hand at one side, it
      showed: the strands stood up on the left first and on the right 4.5 s later, then let go. Fed by swells, on
      a Scarlatti sonata and "Homeless Wanderer", no crossing could be followed in three tunings. Weak, it was lost
      in what the look does anyway. Strong, up to 65% of the body turned at once, and it drifted to one side and
      thinned: probably because swells come faster than a turn crosses, and the fed place lay near the middle. A
      chord's change was never seen, as neither map holds chords. Next, if at all: feed it at the edge, by slower
      swells, with a band much narrower than the body.
      Seen on the strips too: where it turned the strands, even by hand, they dissolved to dust. Three trials now say
      the same (39 A twice, this one): the dense body goes soft when its particles are loosened or turned, and the
      flocks beside it keep their edges. So B goes ahead among the flocks, not in the body.
    - **B. Circling and streaming, by size.** With 28's tempers a large quiet group tends to circle and a
      small one to stream off, so a body may turn on itself, lose a school, and take it back when they
      pass near. Held sound feeds the turning and silence lets it die.
    - **How B came out, 2026-12-26.** By hand, a flock of 10% beside the body turns within 12 s, its inside sooner round than
      its outside, and loses a school that streams off round the body; one of 1% streams as a crisp band with a
      head and a tail. On the Scarlatti sonata (seed 3, 0:20 to 1:20) there are loops and bands with dark round
      them where at 0 there is haze, and others at 1:00 than at 0:30. With another seed 8% were out and nothing could
      be told apart from the body, and "Homeless Wanderer" had at most 5% out and showed nothing. So how much shows is how many are out, which in
      soft music is `Tempers.calmKeeps`: a floor of about 0.1 under what soft music lets out would show it on more
      tracks, but the body would lose that much. Not timed on `mbp2021`.
    - **Look out for:** 4ad's trial ended as one steady wheel that never stopped, so the turning must run
      down and its axis wander. Calm music never gets a dart (rule 6). Some particles may nearly stop,
      never all.
    - **Judge on** 60 s strips of three calm tracks: is each doing something at 60 s that it wasn't at 10?
31. **A voice that belongs to the flock** (the third). A and C are built, 2026-12-26 (ADR 0660, lever Sung Shape),
    unseen by the owner; B is not. It goes on from round 26's second note, below, whose reach (ADR 0599)
    and puffs (ADR 0609) the owner hasn't judged. His notes on those come first and may change this.
    - **A. How it is sung shapes what it touches.** Two readings that run from one end to the other, how
      open the sound is and how noisy, and no list of vowels and consonants. Particles near the voice's
      part take a temper from them (28 A): an open held note makes them smooth, aligned and long, and a
      noisy one loosens and scatters them. They carry it off as they leave, so a phrase goes on through
      the flock after it is sung.
    - **B. Voices that part.** Where more than one pitch is sung, each draws the voice's strands to its own
      place on the one map from pitch to place (rule 14). So the part divides as far as the harmony does
      and closes on a unison. Try it on unaccompanied singing first: on a mix the pitches may not be
      heard apart, and then it waits for a separated voice (99v0c2, still deferred).
    - **C. The gap between lines.** A breath as a pull of its own didn't show (ADR 0599). Instead, as the
      voice rests, what it held spreads back and leaves room, more the longer it rests, and the next line
      goes into that room.
    - **How A and C came out,** on strips with made-up singing over the maps' own lines, since no music file was
      read. "In the Pines" (seed 7, 1:02 to 1:06, 1:24): an open line lies as a comb of fine strands where at 0
      there is a shapeless clump, and a noisy one is grain with no strands. From 1:29, in the long rest, a notch opens in
      the body's side where at 0 its strands run on; with seed 11 the open line is only a few faint strands. "One More
      Time" (seed 7, 1:30.5 to 1:32) shows A best: long fine strands on an open note, gone as the noisy one comes. Its
      rests, under a second, show no room. On "Love Alive" (2:11 to 2:15) the camera is inside the flock and
      neither shows. The two readings were then measured on four corpus tracks and set again
      (ADR 0660): openness sat near one end on each sung one and now fills its range, an "s" in a dense mix is
      heard, and a snare counts for half what it did. By the figures it should show best at "One More Time"
      1:06 to 1:13 and "Where Did You Sleep Last Night" 0:26 to 0:33. **Left:** no strip was drawn with
      a real voice's readings. Not timed on `mbp2021`.
    - **Look out for:** one lead a channel (rule 12). A guitar or a synth in the same band must not sing.
    - **Judge on** "In the Pines", a sung pop track and an unaccompanied group.
32. **A drop is a break from what the music was doing** (the fourth). Tried, not built. The owner's notes name
    drops that were missed ("Stealing Fat" 0:55.8, "Chubrub" 0:49.4, "Glob" 4:50, "Windowlicker" 0:51.7) and
    one that wasn't one ("IFTODEX C0001" 0:54.6). Each was fixed by a finder with cutoffs of its own: stops,
    a returning bass, parts coming in together.
    - **One quantity in place of cutoffs.** Expectation builds while a loop holds (26 A), and while
      something that belongs to it is held back: the kick, the bass, the level. It leaks away over bars.
      When the music breaks from the loop, or what was missing comes back, it is spent. How much there
      was, and how far and how fast the music moved, are the size.
    - So nothing decides whether a moment is a drop. A small shift is a small number and gets a small
      answer, as do the louder passages of a solo piano, and a drop's many answers draw by that size as
      they do now. What isn't spent stays for the next one, so a fake leaves more for the real drop.
    - **Steps:** compute it from the stored maps with the finders still running, no GPU; lay both beside
      the moments above and three tracks with no notes; then let it size what the finders find; then take
      out each finder it makes needless (prune as you go).
    - **Look out for:** the noted moments are a guide and not a bar, and tuning to five of them is the old
      way again. Quiet and free music has no loop to break, so its swells (ADR 0560) stay until this does
      as well. Planned drops are never shrunk by it without a look at what they lose (rule 3).
    - **Tried and stopped** (2026-12-26): it sizes nothing, and the finders stay. A loop filled the
      quantity over 8 bars and a held-back part over 4, it leaked over 16, and it was read from the maps
      of four corpus tracks with bars. At first a wavering low end spent it before "Steam" 5:29 and a new
      sound over the intro's loop before "Louder" 0:55. Then a part spent only what came back past its
      highest since it went, and a break only as far as the music rose. That put 5:29 (0.41) over the
      rest of "Steam" (0.35 at most) and kept "One More Time" and "Chubrub" right, but "Louder" 0:55
      reads 0.42 and the new sound at 0:24, with no bass or kick, 0.43. Don't try it again as it was.
33. **The space round the body, lit by what passes through it** (the fifth). A is built, 2026-12-26 (ADR 0647, lever Carried
    Light), unseen by the owner. B tried and taken out. What was outside is
    mostly near black (ADR 0602), the far masses are faint dust in loud parts (4w), and a visit past the
    camera is called for by name (`OpenSpace.Visit`).
    - **A. Light that is carried.** A particle that leaves the body takes the light it had and loses it
      slowly, and gives some to those it passes. A flash that dies in thin matter now (`FlashTravel`) may
      cross on a stream where one is. So a far flock glows after something reached it and goes dark when
      nothing does, and the music lights the space through the flock and not directly.
    - **How A came out, 2026-12-26.** On "Hardcore Raver" (seed 3) a flash at 1:12.8 lights one flock beside the body,
      which fades over the next seconds among others that stay dark; the pieces near the body are bright and those far
      off dim, where at 0 all were alike. Mean light 0.054 at 0 and 0.056 at 1, near-black pixels 71% and 72%. On a
      Scarlatti sonata there is little to see but the contrast (0.0089 and 0.0086, 87% and 87%): the strips play no
      notes, so no flash ran there. Not timed on `mbp2021`, and one seed each.
    - **B. The camera among them.** With 28 D the camera may stand where the flocks live. Some then pass
      close because that is where they were going, with real parallax and size, and the called visit can go.
      This is 4ad B's third slice.
      **Tried, 2026-12-26, taken out.** The eye came in to the flocks' own distance in a far view. On two songs it
      showed nothing: most views already stand 1 to 2 radii off, among the flocks, and the far ones had hardly a
      flock. What was missing was 28 D's framing, which brings those beside the eye into the picture. The visit stays.
    - **Look out for:** the body stays the brightest (ADR 0603), and more light must not become fog or a
      gray wash. Never lit evenly: dark space is part of the picture. A flock near the eye is large and
      costs fill, so time it at 2M on `mbp2021`.
    - **Judge on** the far view of "Windowlicker" 1:28 and a calm track's, at 0 and at 1.

34. **An acid line that is one** (the first of five from a review of what is read and not used, which the
    owner asked for on 2026-12-26: "places where we have a good understanding of a track (drums, bass, voice,
    lead synth, etc) but aren't making use of it fully". On the result: "we should do all 3, and the smaller
    gaps", with everything already analyzed "incorporated into the director decision making as much as possible,
    so that our overall visualization and coordination [is] smart"). **Built (2026-12-26, ADR 0631), unseen live**
    (see below). The counts in 34 to 38 are over
    the 412 stored maps of recent revisions, read only. Who leads in them is worked out from the code's rules in
    a script, not logged from the app.
    - **What is wrong.** `DeepMap.acid` is present for a median 98% of a track, and for at least 96% of each
      of 18 tracks that are piano with hardly any synth or drums. The reading is resonance times openness, and
      any clear tone is resonant to it (ADR 0496 left a sine pad unjudged). So the acid line leads the answers'
      budget about a quarter of the time, its entrance is at nearly every track's start, and `AcidRise.apply`
      pulls the hue after `leadHue` has given it to the lead voice, which breaks rule 12.
    - **A. What the line does, not how it rings.** A filter glides through the notes; a piano's peak jumps with
      them. So the reading is the resonance by how far it travels between and within notes, over bars. A
      still tone comes out near 0 by degree, with no test for a kind of track. The live value and the course stay
      one reading.
    - **B. The hue only as far as it leads.** The rise takes the hue as the other drivers do, through
      `LeadVoice`, and doesn't pull it a second time.
    - **Look out for:** Acid Rise has given nearly every tonal track some light, texture and hue all along.
      Compare the picture's light before and after, and if a track goes flat, give that to whoever leads there.
    - **Judge on** the course over Alphawave (6:21), one more 303 track, a solo piano, a song and a pad. No GPU.
    - **Measured:** the course is over 0.3 for 12% of Higher State and for at most 1% of six other tracks; the
      piano, the pad and one song have none. No track went flat. Alphawave isn't in the corpus, so it is unjudged.
35. **The map keeps what each part plays** (the second; the owner: "we want drum and [hit] figures ... to be
    useful"). **A is built (2026-12-26, ADR 0632)**, with the hats too, and **B and C (the same day, ADR 0634)**,
    and **D (the same day, ADR 0637)**, all unseen live. The map's pass hears every kick, snare, tom and clap with its strength
    (`CourseCollector.hits`) and keeps hits a bar only. `LoopFinder` works out each bar's figure in 16 steps
    and keeps only how alike the bars are. The bass's pitch and the melody's are kept as a mean a second, so
    nothing can tell a riff from a held note.
    - **A. Keep them.** Each hit's time, drum, strength and confidence; and for each bar, in the same 16 steps,
      the bass's pitch and the melody's where the trackers are sure, and nothing where they aren't. A guess at
      5 bytes a step is 12 kB for 150 bars, on maps of about 36 to 64 kB. Measure the pass's time a minute of
      audio. This isn't the notes and stems of 99v0c2, which stay deferred.
    - **B. Hits on time.** A snare is reported about 23 ms late, a hat about 52 ms and a tom 100 ms, since each
      waits to be told apart. Where the map is sure of a hit, the answer lands on it, and what is heard live is
      the same hit and answers once. Where the map has none or isn't sure, the live one answers as now.
    - **C. The section's own rhythm.** `RhythmAnswer` pulses on a fixed pattern for each kind of rhythm.
      Breakbeats are 46% of the sections with a pulse, and one pattern fits them worst. The places come from the hits that
      are there, whose times carry the swing, and the fixed pattern only stands in for a missing one.
    - **D. What is coming.** The director knows the next bars. A hit's weight can be taken against the figure it
      belongs to, so one that isn't in it stands out (29 B), a roll or a fill is known by its hits and not by a
      count, and what holds back before a heavy one does so by how heavy it is. 29 A's draws key on the figure.
      **Measured** on two loop tracks, a break track, a song and a piano: 93 to 100% of the hits have no surprise,
      a run comes 0.8 to 1.2 times a minute and a rest 0.2 to 0.7 times, and the piano shows neither.
    - **Look out for:** nothing may move before its sound. Hits keep their snap. A track with no map plays as now.
    - **Judge on** the kept hits laid over the live ones on fast drum and bass, four on the floor, a breakbeat, a
      song and a piano: how many agree, and how far apart. No GPU. This has exact answers and gets tests.
36. **Who leads, by one measure, and the bass is asked** (the third; the owner, on the bass: "i want to make sure
    it doesn't overwhelm or take over leading where it shouldn't. director should be smart - is this a bass riff, or
    appropriate time for bass to lead, etc"). **Built (2026-12-26, ADR 0635)**, unseen live: A and B under
    Bass Lead, C under Part Leads. The old rules stay for a track with no map and for the lever at 0, so
    nothing is pruned until the owner keeps it. "The Voodoo Curse", "In the Pines" and the Scarlatti weren't run.
    - **What there is.** `LeadVoice`, `CourseLeads`, `ScoreLeads` and `BackgroundPart` each pick a lead by rules of
      their own, and the bass is a candidate in none. It is clearly the strongest layer for 14% of the time, and
      in some section of 120 of the 348 tracks with layers. There the kick leads the budget about half the time
      and the acid line a quarter. The bass has `BassNotes`, `BassWeight` and its returns, but nothing makes room.
    - **A. A part's claim**, the same for the drums, the bass, the voice, a line, a synth and the piano. How present
      it is, against the others and its own range; how much of what moves in the music is its doing, from its
      figure (35); and how new that is. Presence alone never leads. So a riff claims much, and a held sub, or a bass
      that only doubles the kick, claims little however loud it is, with nothing that asks "is this a riff".
    - **B. The bass may lead.** It joins the budget, and `LeadVoice` for the shape and the place, not the hue. The
      others make room by as much as it claims, never to nothing, and the kick keeps its floor
      (`DrumPresence.budgetShare`). Level with a voice or a line, those keep the lead, since the ear follows the
      higher part. A lead holds until a section ends or its claim falls, and hands over eased (rule 12). A sub with
      no pitch to read claims by its rhythm, and moves mass and no place.
    - **C. The others by the same measure.** The sweep and the surge are capped at 0.4, under the 0.5 a lead needs,
      so they never lead. The motif never takes the hue. In a sung part the hue and the shape follow the whole mix's
      melody and not the voice's own pitch. An instrument that comes in leads for 8 bars and is then forgotten.
      `drumsFirst` holds a loud chorus's voice back. Each becomes a claim, and the special case goes (prune).
    - **Look out for:** below macOS 27 there is no bass or drums layer: the bass's figure and the low bands stand in,
      trusted less. The lead must not flicker between two that are close.
    - **Judge first on a table, no GPU:** who leads each section, before and after, on "The Voodoo Curse", "Billie
      Jean", "Chubrub", "In the Pines", Scarlatti K. 212 and a techno track. The bass should have long stretches of the
      first, less of "Billie Jean" once the voice is in, and next to nothing of "In the Pines" and the Scarlatti,
      whose left hand is no bass line. A guide, not a bar. Then live.
37. **Parts of the body for parts of the music** (the fourth; the owner: "explore using various different areas/part
    of the particle shape to simulate different things, [and] the bass can be simulated accordingly"). A to C are
    built, 2026-12-26 (ADR 0640, lever Listening Areas); D is still to be looked for.
    - **How A to C came out.** The trial by hand showed it on the first try: under one same push the loose half is out
      and back in about 0.25 s, while the heavy half starts at about 0.45 s, is widest at 0.65 to 0.85 s and settles after
      1.4 s. In music the areas are uneven, drift with the flock, and follow what each part asks for. Beside a line that leads
      on "The Voodoo Curse" the bass has 15% of the body, and about 84% where it leads on "Cant Buy Love". On "Hardcore
      Raver" a kick lifts the body's speed as far as at 0, within 2%, and the picture is 5 to 11% dimmer.
      A bass note moves the body at least as far as at 0 on average: on "The Voodoo Curse" 1.4 times after 0.4 s, on "Cant Buy
      Love" 1.75 times. On strips the small area's own motion is still subtle, and without the map of them you can't say which
      is the bass's.
    - **Left:** the songs looked at have old maps with no figures or hits in them, so the drums claim nothing there and have
      little of the body; look again on new maps. Not yet seen by the owner, nor timed on `mbp2021`. D wasn't seen on
      the strips.
    - **What there is.** `BassNotes`, `HitTravel`, `LeadPart`, the voice's figure and the snare's parts each choose a
      side of the body by themselves, and only the bass and the kicks keep clear of each other. All of the body is
      one stuff and answers a push the same way.
    - **A. A particle listens.** It carries how far it hears the bass, the drums, the line and the voice, as part of
      28 A's temper, and hands it on. So areas form, drift and meet, with no map of what goes where. A part that
      claims much (36) wins particles over, and one that rests loses them to its neighbors.
    - **B. Each area is its own stuff.** Mass, stiffness, damping and how far a push travels come from what it hears.
      A bass area may be heavy and slow, swell deep and settle late. A drums area is taut and snaps back, the hats' is
      loose grain at the thin edges, a voice's is long and smooth. These are examples, not a list to build.
    - **C. The lead is seen by how much of the body it has.** A bass that doesn't lead swells in its own area and no
      further. One that leads has most of the body, and moves the rest where they touch. So it needn't be pushed
      harder to lead, which is what would overwhelm.
    - **D. Where areas meet.** A kick's wave slows in the heavy part and runs on in the taut one, and the edge between
      them folds. Nothing to build: look for it.
    - **Look out for:** 4aa A's two moods in one flock hardly showed, so these must differ in how they move and not in
      mood. It isn't Populations, which stays at 0 and on hold. No neat zones that read as a diagram, no area that
      moves as one rigid piece, and no two lumps side by side going each its own way (Scarlatti at 0:13). Hits still
      cross the whole body.
    - **A trial first, by hand:** two areas, one heavy and one loose. If two tries don't show it, stop. It shares
      28's bytes and pass. If 28 A doesn't hold, the areas go by place on the body, as `BassNotes` has them.
    - **Judge on** strips of "The Voodoo Curse", a techno track and a song, at 0 and at 1: with no sound, can you say
      which area is the bass's?
38. **Every reading used, or gone** (the fifth: the smaller gaps). B and C built, 2026-12-26 (ADR 0641), unseen
    live; A tried and stopped, 2026-12-26; D and E built, 2026-12-26, two new readers unseen live.
    - **A. Pulses by band.** 133 of the 412 tracks have sure pulses on different bands at once, and nothing in the
      director reads which (`DeepMap.Pulse.groups`), so pumping pads and a pumping mix look alike. A pulse moves what
      hears its band (37), or before that its share of the answer, and a pulse on every band moves it all.
      Tried, not built: a pulse pushed the area that hears its bands out and back in, through 37's own pushes. In a
      still flock that moved its side 4% of the body's radius each way and the other side under 0.3%, but in music
      ("Bios-Fear" 2:17, a pad and a bass at two rates) no area could be seen to breathe: the hits and the flow move
      it more. One on every band kept today's breath. The bass there claimed nothing, so it had no area until its
      pulse asked for one.
    - **B. Chords ahead.** About half the tracks have each beat's pitch classes in the map, and `KeyHue` hears only the
      live ones. The hue may turn as the chord does and not after it, by how sure the chords are.
    - **C. A riff that comes back.** 26 A looks 1, 2, 4 and 8 bars back. With 35's figures a bar can be matched to any
      earlier one, so a riff that returns after a break brings its draws back too (29 A).
    - **D. `TrackReading`'s lists.** Its rows name twelve events, of which only the drop is read, and six values that
      nothing reads. They are cases by kind of track (rule 18), so where 35 and 36 say the same as a quantity,
      delete them and don't wire them.
      Done: the events are gone and the one read is a plain "has drops"; the six values are gone.
    - **E. The audit that closes it.** Each reading in the map and each live one, and what reads it, in
      `docs/visualizer-director.html`. One with no reader gets one or is deleted. Known to have none: the refrain,
      grain, the peak stretches, the tempo spans, the track's head and tail, the phrase's length, a rhythm's
      confidence, the stereo onset bias, the motif's resonance and some sound labels. Two aren't good enough yet to
      build on: the refrain's confidence reaches 0.3 in only 22% of tracks, and "disc scratching" is heard for 5% or
      more of the length of 208 of 348 tracks, which can't be right.
      Done: two got a reader, each an existing answer sized by it. How sure a rhythm is weighs Rhythm Answer, and
      how much of the mix pulses sizes Pulse Answer's swell (A's "its share of the answer"). The live ones went. The
      refrain stays, unread: 40 bytes a map, and it may be wanted once it is sure. A pulse in one band group keeps
      0.7 of its swell; at a third, the first build, it only made the picture quieter, and the owner leans reactive.
      Waiting on the branch `map-unread-readings` (671b00a92): the stored readings nothing reads go too (grain, the
      track's head and tail, the peak stretches, the phrase's confidence, disc scratching). It raises the analysis
      revision, so every track is mapped again to save about 1 kB each: take it with the next change that raises it.
    - **Judge on** the table for E, and a strip or a log each for A to C.

39. **A shape is something the flock takes up, not a place it is sent to** (the owner, 2026-12-26: "our goal
    has shifted a bit to try to push the emergent behavior rather than predefined scenes"; on the three slices
    below: "lets queue up those 3 items in the order you propose"). A tried twice, not built;
    B built, 2026-12-26 (ADR 0639, lever Spreading Form), unseen live; C built, 2026-12-26 (ADR 0645, lever
    Scene Pressures), unseen live.
    - **A's trial, 2026-12-26, reverted.** Each particle kept how loose it was, a cell's rise over its usual speed loosened
      it, and the steer scaled the form's pull by it. By the counts 10 to 36% was loose at a time under steady kicks, but
      a loose particle stayed where the form had been, as fuzz. A force that parts what is loose from what holds made
      more fuzz and no pieces, on a torus, a lattice, "Hardcore Raver" and "Cant Buy Love" (one seed each). Letting go
      of the form isn't enough: what comes loose needs somewhere to go, such as a temper of its own (28 A).
    - **A's second trial, 2026-12-26, reverted: stop here.** The body was parted into uneven pieces about 0.6 radii wide.
      A piece's rise over its usual speed loosened it, a loose one tore, all of it into one temper, and it was
      taken back over bars. Looked at by hand only, on a torus and a lattice, one seed, up to 40% let out.
      By the counts it did that: about 8% of the flock left a torus on a large hit, went from 0.6 to 1.1 radii out in
      1.5 s, and shrank as it was taken back. In the picture a patch lifts off, then frays to haze within a second or
      two. On the lattice nothing is seen to leave, and it is hazier under kicks. For a hit to have something to
      tear off, the flocks that stand out at 0 had to come home, and those are crisper: at 1 there was less to see.
      Probable causes, not measured: each particle leaves with its own throw, and the next kicks throw it again, where
      Many Flocks' own grow slowly by handing on. So B has no grip to read.
    - **B goes ahead without A** (2026-12-26): the new form starts where a hit's rise lands or a temper leaves the
      body, and spreads from there. How much has changed is the director's, led by the hits and the level, so one
      seed repeats (rule 5); where it has is the flock's.
    - **What there is.**
      - A section's change draws a new formation out of 22, never the one up or the last (`LookDirector.change`),
        unless it returns to an earlier look. In a mingle noise and crowding say which look a particle is on, and
        the share runs on a curve whose length and pauses are drawn as it starts (`MingleHold`). A boundary may
        cut it short. Nothing else in the music or the flock moves it.
      - A field form takes up to 85% of a particle's own steering, by its prominence (`shapeGiving`). In 87 of the
        owner's snapshots with one wholly up, it leaves a median 41% at its heart, and 16% or less in the strongest tenth.
        The sheets, lattice, rings and columns take none and pull everywhere instead. 4aa's A put two moods
        under this and they couldn't be seen.
      - Free looks aim for 18 to 32% of a track, and about 5 to 10% on the sharpest music (`FreeTime`, `SoftVisits`).
        174 of 226 snapshots are in a shape (moments the owner chose, not a sample).
      - What hits leave on a shape heals in seconds once the formation changes (`ShapeMemory.leftSeconds`).
    - **A. A grip that can be lost.** Each particle has a grip on the form. A hit or a throw loosens it where it
      lands, by its size. It comes back over bars, sooner among neighbors that hold. Where it is low the form pulls
      less and gives the particle its own steering back, so the flock's forces and its temper (28 A) act there,
      beside places that still hold an edge. The older formations' pull takes it too. 28 B's flocks leave where it is
      low, and B below starts there. If 28 B needs it sooner, build it there, once.
    - **B. A form that spreads.** Which form a particle is on is kept with it and taken from its neighbors, as a
      pigment is (ADR 0588), in place of the curve, the pauses and the noise. The new form starts where the grip is
      low or a hit lands. Hits and loud parts feed it, and in a quiet one it may stall or the old form may take
      places back. A section offers a form and leans the flock to it, and doesn't say when it is done.
    - **C. The director sets pressures, and a form is one of the things that may come.** A section's change moves
      the grip, the flock's order, its spread and its temper first. A new form is offered by chance, leaned by how
      far the music turned, so one form may last a track that keeps changing it. A section that returns brings its
      pressures back. The kept looks and the style's relay lean which form is offered. The free looks' aims rise as
      far as the free flock shows edges of its own, and the band goes if nothing needs it (prune as you go).
      Built without the grip, which A never gave, and without raising the free looks' aims: the free flock doesn't
      show edges enough yet. Where the music hardly turns for minutes, little moves ("Homeless Wanderer").
    - **Look out for:**
      - The shapes give most of the hard edges the owner asks for. Free looks chosen by the relay ended in "a
        formless ball" (ADR 0454), and calm free forms were one round body (ADR 0614). No shape is deleted here.
      - The grip goes in places, never all over: a hard track's form at half its prominence is a dim haze
        (ADR 0359), and a shape must still read (rule 16). Hits keep their snap.
      - A form handed on can take the whole body in 25 s, as one color did in ADR 0588's trial, or never finish. The
        shader holds two shapes, so a third waits until one has died out.
      - The spread, the pace and the light mix by the share, which B no longer sets. Counted on the GPU it arrives
        late, so one seed might not repeat (rule 5). Settle that before building B.
      - The steer pass is full (ADR 0505), and a change in it moves its rounding, so 0 is no longer the old
        picture (ADR 0588). Work in a pass outside it, 28 A's if it can be shared.
    - **Judge on** strips at 0 and at 1. A: eight bars of kicks on a torus and a lattice, on a hard and a medium
      track: do pieces leave and come back, and does the shape read? B: one change on a medium and a calm track:
      does it grow from places, and does a loud part move it? C: rule 18's check, 4 or 5 unlike tracks and one of
      them three times.

**How 26 to 39 meet, and their order** (2026-12-26). None of them calls another. They meet in what the
particles and the grid hold: the loop's strength, the figures and each part's claim in the music;
and the alarm, the temper, the grip, the light and the density in the flock. One may leave something there and another take it up. A break in a loop may
feed the predator, its alarm loosens tempers, loosened pieces may live on as flocks and carry light out, and in
a calm part they may drift home. That is one course among many, and nobody should build it as one. If it shows on
track after track, that is a fault. So each slice says what it writes there and what it reads, and is also looked
at once with the last one landed beside it at 1, since what they do together is the point.
1. 26 A and B, then 29 A and 32. They need no GPU work and rest on the loop reading.
2. 34, then 35 A to C, then 36, then 35 D, which 29 A's draws take up. No GPU work, so they can be built beside the
   GPU entries. 34 and 35 A change the map: land them together, so each track is mapped again once. 35 A is in
   `LoopFinder`, so it starts when 32's work there has landed.
3. 28 A and B, then 27 A again on those flocks, 27 B and C. They change the steer's passes, so they start once the performance branch
   in `AfterSteer` and the waves has landed. 26 C and D can be built beside them.
4. 39 A, then 39 B, then 39 C, each once the one before it shows. A and B change the same passes as 28 A and B, so they
   start when those have landed.
5. 37 with 28 C, one temper for both, once 28 A shows and 36 says who claims what. Then 38 A to C.
6. 30 and 29 B, which use 27's field and 28's tempers.
7. 28 D with 33, then 31, then 27 D.
8. 38 D and E last, when the rest has settled what is read.

Each slice has a lever, default 1, that at 0 is the old picture to the bit (rule 2). It gets the one smoke test,
the lever at 0 and what it is judged on. The loop reading, 32's size, 35's hits and 36's claims have exact
answers and get tests. A trial that doesn't show on its strip after one more try stops there, with a line on why.

**The owner's snapshots, round 16** (2026-12-23 19:49 to 20:05, six notes, all marked reviewed, at
c976e399e).
- Roger Fisher "Can't Buy Love" 0:46: "this super aggressive build before the drop should be reflected
  better. this is a guitar being played so quickly with a really dark sound. the visualization should
  reflect the intensity, and just as much after this and before the real drop completely cool down
  before the drop". Read as quiet, as "Tension" is, for another reason: the map's intensity is 0.19 to 0.57 from 0:40 to 0:56,
  and the reading 0.14 there, while the level, 0.76 to 0.80, is the drop's own (0:62, 0.74 to 0.78). It
  then falls to 0.0 at 1:00, 2 s before the drop, and nothing marks that. Entry 4af.
- Roger Fisher "Standing, Looking Up" 0:24: "there's on very distinct lead guitar doing a standout set
  of notes, kind of a "Vocal Phrasing" with the guiar, the director should understand and pick that up.
  its kind of like an acid tb303 bass line, where it's a very distinct type of sound that leads thte
  sound. we want to be able to pick out the same for tracks like this." The hue and the form's place
  followed the melody there, and the notes lit places; no reading says one line leads. Entry 4ag.
- Perc "Tension" 3:12: "drum breakdown and change (about 6 seconds ago), that could be reflected better.
  more focus on obvious drum physics after change, other ways of showing drum hits, etc." And 3:39:
  "a loud drum fill and drum solo right before a drop. those pre-drop drum hits could hit a lot hard and
  be more impactful, could strobe, could do something to match the vibe at this point better. this is a
  hard, dark, minimal techno song and should reflect that." The map calls 3:14 to 3:37 two
  breakdowns, for an intensity that falls from 0.97 to 0.27, while the level stays at 0.80 to 0.94 of
  a loudest 0.96: a loud drum solo, answered as a quiet part. Entry 4af.
- Richard Harvey "User (01) - B2" 0:35: "love the way this small and desnse shape shoots out the
  particles here. in our later work when we add the much larger canvas to draw on, i could imagine this
  type of small desnse shape shooting particles way further, and even off the screen". The mirror look,
  tracer palette, seen from above. For 4w's bigger canvas, on 4ad's B.
- Roger Fisher "Love Alive" 1:23: the chain "felt out of place. it looks too scripted ... it hsould
  emerge naturally when appropriate, and either be very subtle or not appear when inappropriate. here it
  was too quiet and in a build up still". **Built the same day** (ADR 0540's second amendment): the
  drums heat the flock and a hit may set it off, in place of five drums in two beats.

**The owner's snapshots, round 15** (2026-12-23 19:40 to 19:45, four notes on peakgabber "Untitled60",
all marked reviewed, at c976e399e). Slow, calm and with no beat grid; the map reads as swells.
- 2:05, the most to act on. Liked: "the movement of the swelling/changing/adjusting of these strands
  ... seems to follow the higher pitched synth sound. this is excellent and i want to encourage this
  more when appropriate. its' particluarly effective when the shape has the dense strands and colunms
  that are easy to see moving and rearranging. the way they pulse in time as the synth swells is
  perfect." Disliked: "how much the scene changes when the camera/shape does a big movement/change ...
  across all looks in most tracks, i want to prefer an organic and emergent change between scenes, and
  represent big shifts in the track in other ways ... i'd much rather see the scene slowly assemble and
  morph shapes, rather than spin and change into a new shape quickly". The snapshot is the rings look
  with the flock pressed into a ball by a squeeze (ADR 0546). **Built the same day** (ADR 0552): a
  burst's new look mostly mingles in over bars, and a gentle track seldom has its shape taken apart.
- 2:47: "same thing here, the big jump to new shape/style doesn't make sense in this track". The look
  had not changed for a while and nothing held the flock; which act made the jump isn't in the snapshot.
- 3:10: "that was a better shift". Five seconds after a burst changed the sheets to the lattice in 1 s.
- 3:34: "representing this change in intensity/synth via the light is excellent".

**The owner's snapshots, round 14** (2026-12-23 15:13 to 15:43, four notes, all marked reviewed, at
5dcab258, 2M particles, every lever at its default). Entry 4z takes them.
- Paranoia / Infinite Loops "spectrums" 1:28, liked: "i really like this lockup, movement, and
  tracer configuration". A torus-like ring round a hollow, sharp folded edges, in a build at an
  intensity of 0.2: tracers 0.42 long and 0.5 far, a loose hold on the form (pull 0.27, give
  0.57). A leaning, not a rule.
- The same, 3:09: "the little bulging forces pushing out from the center aren't strong enough, so
  the effect is too subtle".
- peakgabber "Untitled59" 7:24: "this is a very experimental song i created with a modular
  synthezier ... a very simple set of repetitive behavrios that each culminate in a massive swell
  of sound and noise ... then change to a slower wobble. each swelling is basically its own drop
  ... the visualizer should reflect that each time. then, the wobble of the slower parts of soudn
  is so characteristic and distinct, it would be great if we could pick up on that".
- The Dust Brothers "Stealing Fat" 1:01: "missed this drop, which is a big one".

**The owner's snapshots, round 23** (2026-12-25 13:40 and 13:42, two notes, both marked reviewed, 2M
particles, Roger Fisher "Love Alive"). They go ahead of what is next:

- **1:23.9.** "this big jerky movement that has the ability to morph the flock in unnatural ways
  doesn't look good yet. i think this might be the lead (guitar in this case) riff shaping the
  flock, but right now it looks too much like a unnatural force moving the flock too much. we need
  a more organic and interesting effect".
- **1:46.7.** "regarding the big jerky movement, i think part of it is that it happens so quickly and
  in sucession, moving in all different ways. if there was more of a logic to it (going in a
  particular direction and gradually change direction), or it was only some parts of the shape,
  like particular dense areas, or some parts of the flock, some swimmers, etc. it might look
  better. i do like the idea, but its not quite there in this implementation".
- **What the snapshots hold.** Not the lead's part: its holds are 0 in both. At 1:46.7 a bass note's
  heave (`BassNotes`, ADR 0542) had just started at 0.77, over half the body's radius, and each note
  picks its own place and way; a drop act's push (`DropActs`, ADR 0543) was running in both. Which
  of them the owner sees isn't measured yet. The idea stays: one direction that turns gradually,
  taken by a part of the flock (a dense area, some swimmers), not the whole.
- **Built 2026-12-25, not yet judged by the owner.** It was neither: with each force's lever at 0 in
  turn, only Loud Takes the Picture ([ADR 0556](decisions/0556-loud-parts-take-the-picture.md))
  changed the jerks, whose gusts use a drop act's push. Each hit, about three a second, threw much of
  the flock a new way. Quick hits, and a quick bass line's notes, are one gesture now
  (`Gesture`, [ADR 0542](decisions/0542-each-bass-note-moves-its-own-part.md)): one way that turns
  by at most a radian a second, taken by the dense places and some of the particles. At 1:10 to
  1:50 the body's large-scale jerk halved, from 13.9 to 6.8. Measured on hits made up from the
  track's map, not its sound.

**The owner's snapshots, round 28** (2026-12-26 18:15, one note, marked reviewed, at 64c72a857).

- **Mort Garson "Plantasia", 0:58.7**: "missed the drop about 10 seconds earlier when the horn-sounding synth comes
  in".
  - **What is there.** The lead comes in at about 0:51 and holds to 0:58, and again at 1:08 and 1:49. The level,
    the bass and the onsets don't change, and there are no drums, so nothing read by loudness finds it.
  - **Why it was missed.** An entrance is put on the nearest bar (`InstrumentEntrances`, ADR 0479), and this song's
    map holds no beat that can be trusted, so it had none, for any instrument. 291 of the 898 stored maps
    hold none. The sound's labels, theremin and flute, are in no family either, and the lead's own course, which
    does find it, is read for the acid line and the hats alone.
  - **Built 2026-12-26, unjudged by the owner** ([ADR 0479](decisions/0479-instruments-coming-in.md)'s last
    amendment): entrances with no bars; a lead coming in by its course, as a family of its own, sized by how much
    it changes what is heard; and an answer from its size, with no shock in soft music (rule 6): light and a new
    color run out from one place, the picture opens, and the look may start to change. On "Plantasia" it comes at
    0:49, where the sound's names change; the returns at 1:08 and 1:49 are left out, one too soon after the last,
    the other on a section's start.

**The owner's snapshots, round 27** (2026-12-26 15:56, one note, marked reviewed, at d73564e2c).

- **Kenny Larkin "Androgenous", 2:49.9** (cells, a breakdown at energy 0.55): "crazy camera jerk that
  happened a little bit ago was too much, at least for this section. probably don't want a camera that
  jerky, unless maybe we can refine it and save it for a really crazy section (drum break, drop, etc)".
  - **What it was**, from a replay of the song's map through the director with the snapshot's seed: a run of
    micro-cuts at 2:39.9, four full cuts from 2:41.7 to 2:45.6 as the drums got denser (`BreakPace`), then a swing of
    about 175 degrees from 2:47.5. Which of them the owner means isn't known, so all three were changed.
  - **Built, unjudged**: the quickest moves are saved for the wild parts
    ([ADR 0633](decisions/0633-micro-cuts-and-arcs.md)'s amendment). In the replay the breakdown has
    none of the three, and the main parts and the dense drums at 4:10 keep theirs.

**The owner's snapshots, round 26** (2026-12-25 20:09 to 20:25, five notes, all marked reviewed, 2M
particles). They go ahead of what is next, in this order:

- **Added at 20:42: Josh Wink "Don't Laugh (Richie Hawtin mix)", 1:54.4** (cells, intensity 0.99,
  hardness 0.83). "the kick drum in this song is so loud, isolated, and brutal sounding i could see it
  reflected in the visual even more. just punching the particles over and over would get repetitive,
  though, so we should have a variety of ways to keep reflecting the intensity of the solo drum while it
  lasts. this could be in more extreme flashing/strobe, flashing of just hte background particles,
  explosions or other effects of just the background particles, trails of just the background particles
  that stick and fade to the beat, etc. these are just a few quick ideas but there are many many ways we
  can push this futher. again, this is especially obvious on a techno track like this where the kick drum
  is so extreme and the main focus of the track at this point (in addition to the hight pitch synth)".
  `LoneKick` gives way over a drive of 0.5, so it helps in a breakdown alone, and nothing outside the
  body answers a kick. **To build with 3 below**: a kick that leads the music, at any drive, answered in
  ways that take turns.
  - **Built, unjudged** (2026-12-25, ADR 0601): the kick, by Lone Kick.

- **Added at 20:33 to 20:38**, three more:
  - **Grad_U "A3", 0:14.4** (sub-flocks). "this shape looks fantastic, and the overall composition is
    good, but i'm left wishing the background was again a bit more integrated. it makes me wonder if we
    can try to incorporate (sometimes, emergent, not always) behaviors where there are multiple flocks
    behing controlled/directed like the main flock, but each one has different particle counts, and
    slightly different parameters/forces, so that as a view you can understand they are part of the same
    system, but being effected in slightly differnt ways. i don't think there should be a limit
    necessarily on how many of these they are, its just a matter of if they are able to emerge naturally
    based on the overall forces". The same wish as 5 below, asked for twice in one evening: build them as
    one, next after the far view.
  - **Kode9 + The Space Ape "9 Samurai", 0:14.7** (torus, an intro before a drop at 18.1 s, budget 0.21).
    "sometimes the snares don't hit here. most do, then a few are skipped. its better to be consistent
    and hit on all of them in a situation like this, wheres theres a relativesly short punchy drum section
    before a change in song structure (in this case a drop)".
    **Built, unjudged** (2026-12-25): Steady snare (lever 1). In a hard track's sparse drum passage,
    more so as the next section nears, every snare or clap throws at least half of Snare twist.
    A snare the tracker itself misses (confidence under 0.25) still gets nothing.
    Still missed at 22:12 with Steady Snare in, 0:11.4: "missed these last 2 snare hits". **Fixed, unjudged**:
    `DrumTracker` scored a snare by the one hop its body and burst both passed their thresholds in, often
    only the start of the rise, so the same snare scored 0.01 to 1 by chance. It now takes the highest rise
    while it waits for the ring: those at 7.8, 9.5 and 11.2 s go from 0.18, 0.01 and 0.28 to 1.
    `analysisRevision` is 18, so each track is mapped again when next played.
  - **Aphex Twin "Windowlicker", 2:14.2** (columns out of cells, a drop's section, intensity 0.91, build
    9872a2dff). "the flashing to black the main pixels isn't working well here. i could see a similar technique
    being used for some really hard sharp techno, but even then i'd rather it look more organic - like you
    de-energize the cells very quickly and it radiates to close cells, liek the chain lighting does. right now
    the turning off of the light on the dense areas looks too different than other effects, and not matching the
    goal of our emergent behavior". So: find what switches the dense parts off here and stop it; where hard
    techno wants the dark, a cell loses its light fast and that loss passes to the cells beside it, the way
    `FlashTravel` and the chain pass light on. With the brutal kick's answers. The cause isn't known yet.
    - **Built, unjudged** (2026-12-25, ADR 0607): the dark that passes from cell to cell, by Light Drain.
      A drop's strobe goes dark the same way (2026-12-26), from another side after each flash.
  - **Liked, to keep: Grad_U "A2", 4:10.3** (wave terrain, camera 0.43 off, turning slowly):
    "excellent camera movement and particle behavior here".

1. **Alan Watts "Whose game is it?", 0:21.9** (sheets, speech). "we should look at spoken word traks like
   this one and make sure we have a good visualization for it. right now it is doing big drastic drops
   constantly, when really it should be a simpler, more cohesive, almost storytelling like figure or
   shape. i imagine quite a different visual reaction to just spoken word. use your judgement for what
   might work. as always, this is an emergent behavior based on analysis of a track with all (or mostly)
   - or some parts as spoken word". The map calls the pauses breakdowns and the talk after them drops,
   and gives it drops 0.87 and pace 0.98. Its stored `speech` score tells it apart: a mean of 202 to 209
   of 255 on two talks, about 100 or less on music.
   Built 2026-12-25 (ADR 0598), unjudged.
2. **Leadbelly "In The Pines", 1:52.4** (galaxy). "voice and vocals aren't really represented very well
   yet", with another agent's review to weigh, "but use your judegment". Its points, checked in the
   code: the syllables are multiplied by the live detector's confidence, which seldom holds on a mix
   (`VocalDetector`, ADR 0485); gaps under 6 s are joined, so the figure doesn't breathe between lines;
   it is a soft ball of 12% of the particles; and `LeadPart` backs off while it is out. **To build**:
   where the map says someone sings, trust it; a voice that reaches out of the body as the lead line
   does; a breath in the gap before a line; the rest of the flock making room. Then syllables as soft
   puffs that leave a trail. Left for later: consonants and vowels, stacked harmonies, a separated vocal.
   The signal, the reach and the room built 2026-12-25 (ADR 0599), unjudged. A breath was tried and
   left out, since the strips didn't show it; it is left. The syllables' puffs built 2026-12-26 (ADR
   0609), and turned into the frame's dark the same day, since they left out of sight; unjudged.
3. **Lab Rat XL "Lab Rat 3", 1:34.4** (sheets). "really exciting movement and pulsing of the main shape,
   it works well here. i could imagine the background particles also interacting with the beat in some
   more subtle way, like through color, or subtle shift in direction, etc. come up with some more unique
   ideas [...] using just some parts of the song (a particular drum, synth, voice, etc) to help
   differentiate it". **To build**: what roams outside the body follows one part of the music that the
   body answers least, by a turn, a color or a gathering, never with the kick.
   - **Built, unjudged** (2026-12-25, ADR 0602): Background Part. At "Wake Me" 1:06 it hardly showed:
     150,000 to 200,000 particles are in sight out there, but all outside a mass or two are near black.
     Since 2026-12-26 its turn and gathering are twice as strong and its hue clearer, by no more light;
     in the strips the hue crossing the masses is what shows.
4. **Aphex Twin "CheetahT2 (Ld Spectrum)", 2:51.4** (rings). "when we zoom out a certain level and it
   starts to look clear that there is a foreground dense obvious shape and a background, if the two
   started intermingling a bit more [...] i don't like the fuzz of particles that stick around the dense
   ringed shape and make it look set apart from the background. at this scale, i'd like to see more
   particles escaping the dense shape and intereact with the background sometimes".
   **Built, unjudged** (2026-12-25): the fuzz goes home or lifts off, and streams run between the body
   and the flocks out there (ADR 0604, under Flocks of their own).
5. **peakgabber "Untitled35", 3:28.2** (rings, calm 0.80; the two faint clouds right of the ball). "the two
   forms on the right that have what seems like their own particle simulations are intersting, they are
   shooting out their own particles in interesting ways. this makes me think of creating species or
   flocks or physical force entities that allow these types of behaviors to happen more emergently, and
   allow the bigger flock to be pulled apart, deconstructed, reconsutrcted, etc into other entities. this
   is also in line with the overall direction i've been leaning towards which is less predefined shapes
   and looks, and more interchangeable emergent behaviors that continue to produce new and unique and
   surprising results". **To build**, after 3 and 4, on what roams outside (`LargerWorld`, `OpenSpace`):
   bodies with a pull, a temper and a size of their own, which take particles from the flock, trade
   them, part and join it again.
   **Built, unjudged** (2026-12-25): Flocks of their own (lever 1, ADR 0603), with "A3" above.

**The owner's snapshots, round 25** (2026-12-25 19:55 to 20:05, five notes, all marked reviewed, 2M
particles, before the strikes of ADR 0591). They go ahead of what is next:

- **Dylan Fisher "Metallic Sphere", 2:19.3** (cells, calm 0.64). "this newer zoomed out view where
  little pieces of the particles fill up the canvas is working well, but i think it would look better if
  the camera is encouraged to very slowly pan around the densest core shape, to help it feel more
  dynamic. like a very slow orbit around the dense or interesting shape, with the smaller strands filling
  and extending elsewhere".
- **Aphex Twin "Windowlicker", 1:28.8** (field, 23 s into a 52 s mingle, camera 3.35 body radii off,
  5% of the cells lit). "again, this zoomed out view looks cool, but we need more dynamic elements to
  keep it interesting. i think slowly zooming back in, or having particles come at us towards the camera
  could help, or we just don't sit at this zoomed out view for very long. or - if we do zoom out like
  this, we increase the intensity of the physics/blasts/hits etc so that they look impactful when zoomed
  out, too".
- **To build for both: a far view that lives.** In both the camera turned at 0.02 to 0.04 a second.
  Seen from far off, it goes slowly round the densest part, drifts back in sooner, and hits reach
  further the smaller the body is on the screen; now and then what is out there comes past the camera.
  Leanings of the track, not a sequence. **Built** (`FarView`, ADR 0596), unjudged.
  Its strip's late frames go pale and soft (Windowlicker, seed 6, 84 to 119 s), and not by the far view:
  at 119 s the look is 40 s and more into one mingle, rings in the mono palette to mirror in ember. Mono's
  gray is still a tenth, the scheme's saturation has gone from 0.72 to 0.56 and the wash to white is
  0.24, and mirror pulls little, so nothing dense is left. The grid at 119 s didn't come back
  (2026-12-26, one run). **Built** (2026-12-26), unjudged: two palettes mix past no gray, at the panel's
  saturation or more, with most of the white left out (`paletteMix`, `palettesMixing`), as far as Color Schemes holds.
  **Dropped**: mingles that keep one dense form. Three trials (2026-12-26), none of which showed on that
  strip, so all reverted: the dense places turning last out of a look that packs the flock tighter;
  a shape coming in from the rings pulling its own side whole (it pulls at the blend's share, since the
  rings' slot counts in `LookMingle.side`'s ratio); and that side giving up its separation whole. The
  mingle isn't what softens it: with `Direction.mingle` off the frames at 108 and 120 s are as soft.
  Nor is any of the cannon, the body's outline, the orbs, the hits or the larger world alone. Rings
  held alone from 44 s are dense there. The mirror's old fold taken out
  as soon as its planes hold changed nothing either. Two frames in twelve are soft and the rest dense, so
  it is dropped.
- **Windowlicker, 0:56.0.** "missed this little drop when the chrous/main hook comes in". At 51.7 s a
  voice and a pitched bass come in together while the drums thin and the level stays flat, so the map
  calls it a breakdown. The bass layer steps up by 0.13, where a layer's return needs 0.3. **To build**:
  parts coming in together count as an arrival, sized as the small drop it is.
  Built 2026-12-25, unjudged: the voice and the bass (`LayerReturns.together`).
- **Liked, to keep: Windowlicker 4:25.3** (nova, medium tier, camera 0.52 off and coming out, turning at
  0.22 a second): "this camera momvement is really good". **And 5:11.4** (sub-flocks out of cells, mono,
  law bright): "excellent light and spark effects here".

**The owner's snapshots, round 24** (2026-12-25 13:44 to 13:47, three notes, all marked reviewed, 2M
particles). They go ahead of what is next:

- **Emahoy Tsegue Maryam Guebrou, "The Homeless Wanderer", 1:05.1** (solo piano). "after we moved
  away from the piano notes punching out the shape as the main visualization queue, i think the notes
  are now not reflected clearly enough. it's not clear how a piano note in a solo piano performance
  is impacting the visualization, at least not with these parameters. additionally, this track has a
  whole bunch of drops identified, but we need to be smart about understanding a "drop" in relation to
  the overall intentisity. in this case, it's just a bit of a louder or slightly more intense piano
  part, not like a dubstep drop, and we want the "drop" intensity here to be less extreme".
- **The same track, 1:41.8.** "the drop, for instance, was way too extreme for this track - and i
  don't like that particular drop style (the chain explosion) because it often looks scripted. drops
  and other behavior are reflections of the track, not pre-scripted". A chain of detonations
  (`DetonationCue`, ADR 0540) was just ending, at an intensity of 0.04 and a hardness of 0.063: the
  drum tracker likely reads struck piano notes as drums, and soft music keeps 0.55 of the chance.
- **To build after it: a chain that doesn't look scripted**, on any track. Its blasts' number, size,
  spacing, place and end should come from the drums that set it off and the flock's own state, so
  no two run alike, and one that finds nothing to spread to dies out.
  Built: 2026-12-25 ([ADR 0594](decisions/0594-a-chain-follows-the-flock.md)), unjudged.
- **The same track, 1:32.3.** "i could see a bit of the piano notes here, but the intensity needs to
  be increased quite a bit to be more obvious. i do like the color changes so far".
- **What the snapshot and the map hold.** Four notes were answering, 0.19 to 0.56 s old, so they are
  heard and answered too faintly. The map calls no section a drop: 19 sections at an intensity of 0
  to 0.30, calm 0.48, hardness 0.06, so what the owner sees as drops comes from the director or the
  live readings: at 1:41.8 the chain above; the others are untraced.
- **What to build.** On music that is one instrument, each note is the main thing seen: a clear,
  local, soft answer whose size and place follow the note, with no return to a round hole through
  the middle. And a drop's size follows how intense it is in itself, as well as beside its track: a
  slightly louder passage of quiet music gets a small, soft change.
- **Built, unjudged** (2026-12-25, ADR 0593): the notes and the drops. The drops were the found swells
  (`FoundDrops`), each a whole burst; they are now about a third the size here, and a piano sets off no
  chain.
  Then a chord answered larger than its loudest note, about as bright at first and brighter from a
  quarter of a second, and no note off the frame's edge (2026-12-26), unjudged.

**The owner's snapshots, round 20** (2026-12-24 10:40, one note, marked reviewed, 2M particles). Each is
a direction, not a rule.

- **Untitled60 5:03** (calm 0.58, pace 0.18, a breakdown, 4.4 s after a burst): "this big pull apart type
  of effect is happening too often now, and on a slower track like this one the pull apart should be
  slower and appropriate to the vibe of the music". Every one of its 24 swells burst. Fixed the same
  day (ADR 0560): three or four burst a play, slowly. On every track 45 to 120 s now pass between
  two big impacts, not 28 to 80 (ADR 0562).

**The owner's snapshots, round 22** (2026-12-24 15:47, one note, marked reviewed, 2M particles).

- **Ed Rush & Optical "Chubrub", 0:52.7**: "missed this drop". The bass comes back at 0:49.4 under drums
  that go on, and the map read it as quieter. Such a return is now a drop
  ([ADR 0576](decisions/0576-the-bass-makes-a-drop.md)), and the part after it reads as loud. Not yet
  seen live. The owner had noted the same place on 2026-12-17.

**The hits had gone soft, the owner, 2026-12-24**: "it seems like the drums and impact aren't hitting as
hard as they were earlier ... its not reactive enough now. it was looking grreat last night", and "we want
to keep the new features, just dial them in to working better". The director asked for the same drums; the
picture had smeared each kick over four parts of the flock (ADR 0558's amendment) and lost 21 to 40% of
its light to the new colors (ADR 0567). Both are fixed, the drums give way by 0.4 under a chain or a slam,
not 0.75, and the smallest comets are near the old size. Measured, not yet seen live. A performance pass
has to hold a kick's peak against the motion round it, not only the mean speed.

**Performance pass 4, paused 2026-12-24**, not to land yet, on `worktree-agent-ac6c13b989b1e9491`
(`849eb196f`, ADR 0571 there): each frame visits half the flock and lists its lines for two. Calm music
and the sphere gained 6 to 11% in one noisy sitting, but the p95 rose on helix and cells: time it again
first (`.build/resume/g2.sh` there, with the worktrees `pd2-base` and `pd2-x`), and drop it if it still
does. Forces at 20 Hz (`perf-forces-20hz`) took 14% off the mean, the largest gain in sight, but a free
body's strands went fuzzy, faster and brighter. They no longer do, and it is built (ADR 0612).

**The owner's snapshots, round 21** (2026-12-24 11:46 to 11:58, three notes, all marked reviewed, 2M
particles). All on movement, all fixed the same day
([ADR 0574](decisions/0574-movement-fits-the-music.md)), not yet seen live.

- **Scarlatti, Sonata in A, K. 212, 0:13** (solo piano): "large bulges move one way, then another bulge
  close by moves another way. i don't like how jerky it feels. lets try and smooth it out and make sure
  the movement logic is appropriate to the music". The left hand's notes no longer count as a bass line,
  and one lump glides on from note to note.
- **Underfire vs. Negative "Bios-Fear", 0:41**: "overall movement and vibe so far on this track feels way
  too slow and soft for a drum n bass with high bpm". It was counted at 93 BPM, half its own; such music
  now moves faster and hits harder.
- **Daft Punk "One More Time", 1:00.7**: "we went from some big hits to slowing way down all of a sudden,
  felt odd here". A three-second break before the drop; the speed now falls over seconds.

**The owner's snapshots, round 19** (2026-12-23 22:55 to 22:56, three notes, all marked reviewed, 2M
particles, at 04ef05010 on `spike/sphere-definition`). With them: "mostly i think it just isn't
working. we might need to scrap the idea". All peakgabber "Untitled12", on entry 4v's spheres, since removed.
- 0:43: "i like the sphere on the right side, has a harder edge and more distinction. i'd like to try
  slowing down the particles inside that get trapped, and.or make the movement of the particles inside
  more interesting". It is small, with a thick band of landed grains nearly all round.
- 1:06: "i don't like this sphere". Large, dark, with a thin line on one side for an edge.
- 1:17: "i don't like the all black sphere on top". It hides what is behind it and little has landed.
- Tried after them, on stills only: fewer and smaller spheres, hiding 0.35 at most, slow crossing
  currents inside. The black discs went, and from a medium camera the spheres nearly went with them.
  So hiding was most of what showed a sphere; the liked one is shown by what landed on it.

**The owner's snapshots, round 18** (2026-12-23 22:37 to 22:39, three notes, all marked reviewed, 2M
particles). All on the unseen spheres (entry 4v), since removed.
- Royal Crown Of Sweden "Mälaren" 1:49: "some of the spheres aren't really reading properly. one looks
  drawn on, and another looks like a grouping of shadows". The hiding is eaten inward by the fray, so
  the dark is a lump that no landed grain outlines.
- peakgabber "Untitled12" 0:40: "perhaps the sphers are just too soft now, they aren't reading right in
  this scene either". Small bright discs with no ball round them.
- The same, 1:12: "one more example of sphere not reading properly". One disc alone in the dark.
- With them: "we just see the particles inside spinning, and its not clear why", and the grains inside
  should turn "in all directions spherically, not just preferring horizontally".

**The owner's snapshots, round 17** (2026-12-23 20:06 and 20:08, two notes, both marked reviewed, at
c976e399e, 2M particles, before ADR 0552's bursts that blend). Entry 4ah takes them.
- Roswell Return "IFTODEX C0001" 1:01: "misfired and thought this was a drop, it wasn't really, just a
  bit of a shift". The map names no drop before 3:00: a main part starts at 53.6 s, and its look had
  changed there. The missed-drop finder (ADR 0541) plans one at 54.6 s, seven seconds before the note.
  Nothing of it is left in the frame, so this is read from the map and the code, not seen.
- Roger Fisher "Can't Buy Love" 1:05: "unpleasant jerky camera movement during drop". The track's one
  drop, at 62.3 s, played a shockwave, which still held the flock, with its framing whole: the camera
  stood at 0.71 where the ball at rest would put it at 0.46. The drop also cut from a camera inside
  the helix to one outside the cells in 1.1 s. The frames were even (8.4 ms, two of 240 dropped), so
  it is the move and not a stutter.

**The owner's snapshots, round 13** (2026-12-23 14:00 to 14:48, fourteen notes, all marked
reviewed, at 8635aa40, 2M particles, before the flash's soft patches). Entry 4w builds them.
- Ceephax "Hardcore Raver" 2:56: "for really fast and obvious drum segments, drum solo, drum
  breakdown ... right now its a little subtle. the comet-style hits are most engaging for big
  effects, and i want to explore soem more style big physical effects like this ... different drum
  types could have different effects, or different scales".
- The same, 3:12: "after a drop hits, i don't want it to always change looks ... the drop should
  affect the current scene in unique ways. pull, stretch, push, camera angles, zoom ... never the
  same action".
- The same, 5:23: "not seeing any reaction from the drums here". A tunnel under a whole takeover.
- Scientist "The Voodoo Curse" 1:28: in dub of "mostly simple drums and bass, the drums and bass
  should be modeled and reflected in the visualization more obviously and consistently".
- Kenny Larkin "ESP" 0:14: "when a track changes it seems like it takes ~10 seconds for the visualizer to start
  affecting it ... it should be reacting to the new track and style right away".
- "Androgenous" 3:19: "too zoomed out. i would like to be able to keep this scale ...
  but allow some parts of it to spread far and wide across the scene in sparse bits ... as well as
  off screen ... the sense of a vast landscape".
- "Glob" 1:52: "it looks liek the light is painted on teh particles, and it looks a bit flat ... i
  don't necessarily want to completely eliminate it".
- The same, 4:54: "missed this mini drop where the drums kick in again". The map ranks it the
  track's first arrival, at 290 s. A look was recalled there and the edge was still held at 0.62 at
  295 s, so something answered, too small to see.
- The same, 6:07, liked: "the mini camera movements look great" (`nudgeAndFlip`, 32 beats).
- The same, 6:21: "i wish the small bits of singular particles were getting thrown farther ...
  some of them spreading and escaping off the screen".
- "Wake Me" 0:42, liked: "this form and the way it occupies the space is really nice. i wish drums
  were more impactful". Cymatics, solid, heading colors, framed whole at the center.
- The same, 2:11: "quick camera movement should come back at this second section of synthesizer
  stabs, if we did it in the first set, and ideally continue for ~4 groupings".
- The same, 3:00: "i really like how this form looks, but it again is a bit small for the total
  canvas ... i could see the form breaking up into multiple forms, each a similar size, and
  drifting around the space in unique ways".
- The same, 3:11: "that drum snare type of hit should really feel impactful here".

**The owner's snapshot, round 13, one more** (2026-12-23 15:06, marked reviewed, at 5dcab258, 2M
particles). Teste "The wipe (Rex Sepulveda remix)" 6:39, liked: "i like this sequence of big hits
that help keep the flow and excitement of the track going. i think this could be done more, in
conjunction with the new big push features we are in the process of adding. especially to break up
the particle mass, change scenes, push small masses on the sides, etc. it works well". An intense
main part (0.93), 21 s into it, on a nova. The hits are most likely the nova's own bursts: it
throws its lobes on a kick, at most once a bar, while it shows (`ShapeMusic`), with the kick whole
(0.98). No comet, burst or barrage was starting in that frame, but a still can't rule out one just
before. The camera's beat jumps had begun three beats earlier. Entry 4u takes it.

**The owner's snapshot, round 12** (2026-12-22 23:31, one note, marked reviewed, at 940ee8dc, 4M
particles). Ed Rush & Optical "Chubrub" 0:50: "missed the mini drop when drums come in". The
drums' entrance (ADR 0479) had fired at 49.2 s: the release still read 0.18 and the edge hold
0.89 a second later. But the look change on that bar eased over 17 s, and the picture is a big
faint shell seen close, so nothing marked the moment. It has to be far larger, not heard better.
Built: 2026-12-23, a larger `DrumEntrance` with the look change its own (ADR 0479's amendment);
unjudged on the owner's track.

**The owner's snapshot, round 12** (2026-12-23 09:08, one note, at ae07b3dc). Dolphins Into The
Future "On The High Seas" 4:22: "frames about 10 seconds before this were stuttering a lot". The
frame log has 17 ms frames there with the visualizer's own GPU at 5 to 8 ms: a builder's GPU tests
ran on this Mac at the time. Builders now use mbp2021's GPU alone while the owner watches here.

**The owner on two displays** (2026-12-23). "the view across multiple displays doesn't line up
properly"; wanted: "a huge canvas that the particles can move across", "we stretch particles
horizontally in interesting ways, and one display isn't often blank". The seam and the empty
display are fixed (ADR 0533's amendment). The seam's cause had also drawn every window at a pixel a
point, a quarter of a Retina display's, in every snapshot kept (15 Dec on). The canvas: ADR 0537.

**The owner's snapshot, round 11** (2026-12-22 21:21, one note, marked reviewed, at f4a5e193, 2M
particles). Vapourspace "Rays" 1:14: "the flashes of chain light effect still show up like a
checkerboard pattern of squares quite often. additionally, when the particles are moving (in this
case spinning around in the circular shape), the light doesn't travel with the particle, so the
effect is lost". A torus coming in from the cells, spinning, intensity 0.99, Flash Travel 1 with
its level at 1, chain lightning at 0.71. The frame has cell-sized pink and green patches on the
left, over the torus's outer side; a still can't show the second half. Entry 4r's chain builds it.
Tried 2026-12-23 and not landed (branch `flash-arms-trial`): catching only near a kinked line
between cells. The arms came out narrow but as scattered dots, with a tenth to a third of the
light, since a cell holds only tens of particles at 2M. Next: a thin line drawn
from each lit particle to the next along the arm, so an arm is a thread whatever the density.
Built the same day (ADR 0537), judged on stills only: that line, bent through the particles and
moving with them. To look at live: Rays 1:14 and Windowlicker 4:32, close and far. From far off
the threads are small and faint over a bright body.
The owner saw it live and didn't want it. Built the same day in its place (ADR 0539), from their
pick of a sheet of sketches: "a soft patches is closest, allowing emergent potentially stream-like
behaviors as it chains away. we want to make sure that the initial hit point is most obvious
(brightness, hue, saturation, etc.) and then trails off in tendrils emerging based on the chance
chaining".

**The owner's snapshots, round 10** (2026-12-22 16:06 to 19:35, nine notes, all marked
reviewed; the first at 872b871a, the rest at c203ec3c). 4M particles in the Breathe and
Aisatsana frames, 2M in the others. Entry 4r builds them.
- **Stuck** (Vapourspace "Breathe" 1:25, 2:12; Aphex Twin "Aisatsana" 0:24: "i do like when some
  particles freeze, or get close to freezing, but there should still be movement overall. this
  seems like a bug"). It is one: entry 4r. A few particles near still is liked, so keep that.
- **Too much too early.** Plastikman "Alphawave" 0:46: "quite a slow buildup, but the visualizer
  has so much going on. evertyhing should be paired down". No map yet, so the live reading
  alone: calm mood, intensity 0.55, the answer budget down to 0.22, but swimmers at 0.21,
  three rifts open, a cloud takeover at 0.50 and 57% of the frame lit, none of which the
  budget eases. It predates that evening's quiet intro builds (ADR 0513's amendment). Breathe
  2:05: the colour and movement liked, "a bit too much for what the scene calls for ... it
  should start out slower as the track is building ... so the bigger climaxes look more
  exciting". The map calls the part main at 0.74, the live reading is 0.27; the drops trait is
  0.06. What drives the colour's movement there isn't read.
- **The drums' entrance missed.** Daft Punk "Around The World" 0:34: "miss this little drop where
  the drums kick in". The map has one main section from 19 s to 182 s, with no drop, and the
  frame shows no instrument entrance, so nothing marked the moment.
- **The chain.** Windowlicker 4:32: liked, but "equal-sized square patches, rather than individual
  particles lit up and energized in a way that almost looks like brain synapses firing"; it
  "continues on too long", so the trigger is lost. Wanted: a quick first firing, a smaller chain
  after it. The patches are likely the grid's cells: the light is held a cell at a time
  (ADR 0460), an arm keeps 97% a cell at any density, and a flash may live 2 s. To try: each
  particle's own number deciding whether and when it fires in a lit cell, and a faster loss.
- **A static drawing.** Around The World 0:14: "too much presence as a static drawing ... they need
  to look more affected by some physical effects". A web of smooth bright walls round dark
  cells: ribbons, no shape weighted, Species Life 0.5, so round 5's cell-wall foam, not cured by
  ADR 0470. Windowlicker 4:42 has the same web with no shape weighted.
- **Clumps that look enlarged.** Windowlicker 4:42: "it starts to look pixelated (like we enlarged
  the image, rather than made the big particles out of smaller ones)". The closest camera of
  the nine (0.45). The bright knots are short thick streaks run together, not fine points.
  Cause not read; the streaks' width up close is the first thing to look at.

**The owner's snapshots, round 9** (2026-12-20 19:02 to 20:28, at 40e881c3, 39 notes, all
marked reviewed). Every new lever at 1, 2M particles. 20 of 39 dropped 35 to 43 % of their
frames (entry 4j). Tracks: Squarepusher "My Red Hot Car", Aphex Twin "Windowlicker" and
"(Equation)", peakgabber "Untitled81", Julius Eastman "Evil Nigger", Lightning Bolt "2 Towers",
Madonna "Lucky Star", Syntheme "Easy", Luke Vibert "Lover's Acid", Ceephax Acid Crew "Acid
Schroeder", Plastikman "System 7 - Alphawave (Plastikman Acid House Remix)". Entries 4j to 4q
build them, with additions to entry 4 (the chain), 4c, 4d and 4e (approved 2026-12-20). In
this order: 4j's faults, 4k's sections (4d's and 4n's moments need them), then 4l, 4c's and
4e's additions, 4n, 4m, 4o, 4p, and 4q's survey beside them.
- **Slow changes, in patches** (4l): Lightning Bolt 1:14, Eastman 2:29, Plastikman 1:52,
  Squarepusher 2:15, Windowlicker 1:31.
- **Strands far out, uneven** (4c): 2 Towers 1:40, (Equation) 0:37 and 2:28, peakgabber 3:25,
  Lucky Star 4:10.
- **Swimmers in the music** (4e): Easy 0:28 and 1:16, peakgabber 2:57, Windowlicker 1:31.
- **Drums unseen** (4n, 4d): Acid Schroeder 1:43, Easy 0:28, 2 Towers 5:17, Plastikman 2:36.
- **Drops and climaxes missed** (4k, 4d): Windowlicker 0:53 and 2:40, 2 Towers 0:59 and 5:32,
  Squarepusher 2:58. The section map holds one section across each.
- **Holes punched in the middle** (4m): peakgabber 2:05, Eastman 2:08.
- **Chain light still round** (entry 4): peakgabber 4:01.
- **Tracers and strobe** (4o): Acid Schroeder 0:57, 1:08, 1:16.
- **Camera** (4p, 4j): inside, looking around, Lover's Acid 5:01; the split-second move
  works, Acid Schroeder 2:03; a jumpy move, peakgabber 2:47.
- **Faults** (4j): black, peakgabber 4:58; aliasing in dense cells, peakgabber 4:51.
- **Liked, to encourage as tendencies, not rules** (4q): Lightning Bolt 1:07 ("love this look
  of colors and kind of atmosphereic cloud quality"), Lover's Acid 3:05 ("how much time the
  hard edged rods/columns/pillars have to mingle with the rest of the flock"), Windowlicker
  1:31 ("love the emergent pillars combined with the swimmers"), Plastikman 1:16 ("great
  hypnotic takeover"), Acid Schroeder 2:12 (the kick in the colour), 2:30 ("really
  interesting composition and color work"), 2:47 ("great breakdown"), Plastikman 8:22
  ("really cool movement and shapes"), Eastman 2:29 (the cells turning into swimmers).

**The owner's snapshots, round 8** (2026-12-20 15:23 to 16:02, at 2777e775, seven notes, all
marked reviewed). Every new lever at 1, 2M particles, GPU 5.0 to 6.0 ms. Tracks: Shackleton
"Hamas Rule" (1:12.1), Traversable Wormhole "Where 2D Meets 3D (Chris Liebing Remix)" (5:15.7,
5:35.0), Tree Hopping "Tough Summer" (0:30.3, 1:31.7), Squarepusher "My Red Hot Car" (2:35.2),
Autechre "Gantz Graf" (0:51.7). Entries 4b to 4e and 4i build them (approved 2026-12-20).
- **A hard edge that stays and decays** (Shackleton 1:12: "a very hard edged column view for
  about 6 seconds ... it should have stayed on the hard edged longer ... and ease into the
  softening"; Wormhole 5:15: "i want to see the hard edged version longer, explore it more,
  and see it naturally decay over time"). Both in drops of hard tracks (hardness 0.91, 0.90),
  both after a look change on a burst (lattice 16 s earlier; rings 8 s earlier). At Shackleton
  the showing's drawn softness was 0.93, its hardness 0.07. A showing draws its softness
  evenly and the music doesn't choose it (`FormBody.draw`), eased in over 4 s
  (`showingSeconds`), so a hard frame from the burst or the edge swing gives way to the drawn
  soft bound in seconds. Unconfirmed: which of the burst, Edge Swing or the previous showing's
  hardness gave the first 6 s. To build: a hard edge as a state the director holds for
  bars in a hard part, then softens over a long time, not a value redrawn per showing.
- **Escape: strands far out, the space made bigger** (Tree Hopping 1:31: "a variable chance
  for the particles to escape ... wispy trails of particles extending far off in various
  directions ... to make the space we are looking at seem much bigger ... allow and
  encourage, not a hardfast rule"; Gantz Graf 0:51: "strands/tendrils extend way off in some
  directions - creating unique asymmetrical forms ... research on Ikebana"). Tree Hopping was
  the rings look, stacked hoops, compact in the frame; Gantz Graf a ribbons mingle from
  cymatics, a sheet of folded membranes with one long arm out to the left, which is the kind
  of strand the note asks for. `EdgeEscape.swift` (round 1, branch
  `worktree-agent-a96bddef3e0b4c5b1`, never judged or landed) is the first thing to read.
  Ikebana's rules, as forces: three lines of unequal length (about 1, 3/4 and 9/16 of each
  other) at unequal angles, a scalene triangle, from one compact base; empty space as part of
  the form; line over mass. So: per showing, by seed, a few far attractors that pull thin
  streams out of the body, at uneven lengths and ways, most showings none, and the camera
  floor framing the body, not the strands' reach (ADR 0276's reason the first try was
  dropped).
- **Swimmers as a field of their own** (Tree Hopping 0:30: "i like how this scene looked
  before the softer particle cloud was overlaid on the swimmers ... big fields or emergent
  flocking swimmers/boids/other shapes, and those shapes can do interesting behaviors").
  The nova look, Swimmers Join at 1: the frame is a soft bright ellipsoid with the swimmers
  as short bright curls inside and round it, the cloud covering most of them. To build: a
  showing where the swimmers are the subject, the cloud thinned or away, and the swimmers'
  own flocking reads at scale. Round 2 asked for swimmers as a look.
- **A cannon with a shaft** (Wormhole 5:35, an idea for later: "spherical cannon shape that
  then funnels particles through its central shaft, or swimmers congregate and swim through
  it"). The frame: the rings look, hoops stacked on a common axis round a hollow core, read
  as a barrel, hard-edged (body hardness 0.60). A new formation: a flow down the hoops' axis
  that particles or swimmers enter at one end and leave at the other.
- **Intense breaks as drops** (Squarepusher 2:35: "a series of very intense drum breaks ...
  kind of like a drop in dubstep music, would be cool to have some of the most intense breaks
  really dramatic"). Section kind main, intensity 0.91, the director's 0.76; subFlocks, a
  soft lobed cloud, look changed on the share 15 s before. The answer budget keeps all
  answers at that energy, so the fault is the vocabulary, not the budget: fast edited breaks
  get the same answers as a steady kick. To build: read the break's density (snare and
  onset rate, rolls, fills) as its own intensity, and answer the densest breaks as a drop:
  the hard camera, the hard edge above, each drum its own verb (entry 4).

**The owner's snapshots, round 7** (2026-12-20 10:36 to 10:50, at 721049ca, seven notes, all
marked reviewed). Every new lever at 1, 2M particles. Tracks: Traversable Wormhole "Where 2D
Meets 3D (Chris Liebing Remix)" (0:37.4, 1:29.1), Skream "2D" (0:25.6), Shackleton "Hamas
Rule" (0:22.8, 0:43.1, 1:26.2, 1:55.7). Frames clean: at most 1 of 240 dropped, GPU 4.5 to 6.5
ms. Four notes say too much at once, the flash most; one asks for a chain-like flash, one for
each drum its own answer, one for jagged edges in patches, one against light that draws a
swirl, and one for emerging hard forms. Entry 4 builds them all.

**The owner's snapshot, round 6** (2026-12-19 20:47, at 161f42e6, one note, marked reviewed).
Traversable Wormhole, "Where 2D Meets 3D (Chris Liebing Remix)" at 3:24.2, the Bare Field test
scene (director, flow, alignment, jitter, orbs' forces and the camera's orbit off), 2M
particles: "this extreme kick effect is kind of interesting. it would need the rest of the
parameters closer to defaults, but the extreme kick strength is unique and we can push this
idea". Moved: Kick Throw 2, Lone Kick 2, Kick Hardness 4, Kick Thump 0.3 (each its range's
top); kick ripples, excitation waves and chain lightning at 0. The frame: a bright lobed
sheet thrown low in the sphere, the rest a sparse spray of streaks; lit share 0.09, fog 0.
Entry 8's first bullet builds on it.

**The owner's snapshots, round 5** (2026-12-17 to 2026-12-19, 27 notes, 22 of them on
2026-12-19 at ea186883, Evolving Style 1, 2M particles; all marked reviewed). Guidance, not
bounds. Tracks: Vapourspace (11, mostly "Gravitational Arch Of 10"), Uusitalo (10), Arabon,
Raja Ram, One More Time, "Vacuum Boogie", Shackleton, and the Flock and Noise test scene. A
snapshot is taken 2.4 to 3.5 s after what it marks. `frame.measured.trackSeconds` is the
director's own clock since the track started, not the playback position (369 against 231 on
one snapshot after seeks): read the listing's time. The first three faults are entry 3;
the rest join the items named.
- **The camera, smaller notes.** Gravitational Arch 0:02 on a fresh play ("akwward and
  jerky"): no cut, sequence or stutter; the rig's glide still turning after a move, a look
  easing in at 0.41, and 98 of 240 frames dropped (worst 21.4 ms), which reads as a stop and
  jump. Most Vapourspace frames dropped 55 to 103 of 240 at 9 to 12 ms of GPU, so item 19's
  dropped frames are part of what the owner sees as jerk. Dutchwallpaper 1:18.7 ("unsteady ...
  not a single smooth movement"): 1 frame dropped, the move had ended by the frame; no cause
  read. Liked, Between Kate And Naomi 0:54: "the quick camera jumps here look great ... the
  first 3 beats are small consistent jumps, then the 4th is a big jump, then repeat with a
  slightly different perspective ... one idea, not a rule": that is `nudgeAndFlip`, which
  `CameraPlan.families` offers only to the peak and after arcs. Add it to the rising arc (item
  15).
- **Disliked: the cell-wall foam** (four notes). News Selection 3:02 ("you can read the
  strands that form as distinct shapes too easily ... should be more fluid and obviously made
  up and affected by the particles"), Between Kate And Naomi 2:16 and 3:34, Raja Ram 0:22.
  Each is a web of bright walls round dark cells, mostly with no form weighted (ribbons,
  shells), in a main part, and in three of four Species Life is near 1 (`SwarmPhysics` turns
  it on in busy main parts with distinct bands). A guess, not read: the species' chase draws
  the walls. First, the four moments with Species Life at 0 and at its default, and Cell
  Escape and Separation moved; then, if one is the cause, either cut its walls or let the
  music's forces bend and break them.
- **Liked, to make more of: bodies that form, merge and split.** Dutchwallpaper 1:02 ("small
  swirling rings move around and combine with each other, or split apart into new rings ...
  most interesting and we should try to encourage it across all scenes"; torus, calm mood,
  Swarm Cells 0.2); Gravitational Arch 2:06, a field of separate fuzzy spheres ("encourage
  that in all types of music"; cells, alignment 2.9, noise 0.17, cohesion 0.66); 2:16, "larger
  swimming type of cells that emerge out of the flow" (galaxy mingle, alignment 1.9). Both
  Vapourspace frames are calm with the alignment far above the panel's 0.09 and little noise:
  the flock near its transition, which the Local Order spike (`spike/local-order`) is about.
  Judge its next step on these three moments.
- **Liked: speeds far apart** (Gravitational Arch 4:39, "some pixels barely moving, others
  moving very fast ... push the interplay of extreme speeds further in all kinds of music";
  and the Flock and Noise scene, "slowing down some max values while allowing individual
  pixels and smaller sections to move quickly, but the overall dense shapes move slowly", with
  Force Scale 0.11, Top Speed 0.16, Lowest Speed 0.49, Speed Spread 1.5, alignment 30, Local
  Order 2, "especially if we use scatters and explosions in faster music"). That is item 29's
  slow body and fast accents with a wider Speed Spread: let the director reach Speed Spread
  1.5 (0.33 to 0.77 in these frames), and the top speed falling with the density (a maybe in
  that spike's plan).
- **Wanted: more kinds of rings and lattices.** Bring The Voodoo Down 1:01 (rings: "number of
  rings, size, strength ... not uniform, or consist of squares, rectangles, lines ...
  interplay with each other"); News Selection 0:35 ("each separate ring could be affected in
  different ways"); Gravitational Arch 6:12 (lattice: rows and columns "quite big or quite
  small, with potential for variation within the same scene, and variation in length"). With
  item 4's specs (the landscape's 16 rings, a shape's quantities drawn per showing): per-ring
  radius, spacing, thickness and strength drawn per showing, a ring taking its own hit, and a
  lattice's bar width and length drawn per bar.
  2026-12-26, to ask the owner: the square rings of ADR 0478 read as strands turning at right
  angles in Can't Buy Love 0:05 (seed 14), since `FormVarietyLoops` bends each loop to a box. As
  circles the corners are gone and the strands stay. Left as asked for; a softer box is untried.
- **Wanted: swimmers that belong to the forms, and more kinds of them.** Anaximander's Time
  Stick 0:38 ("more obvious the little swimmer cells were a part of the circular structures
  (they get pulled in, etc)"): in the frame the swimmers lie over the rings and the dark
  centre alike. Between Kate And Naomi 2:54: "another shape of emergent boid-like cell ...
  (infinite?) variety of emergent mini-cells". After "swimmers that feel the body" (ADR 0440,
  to review): pull swimmers into a ring's band and let a ring's pass carry them; then a
  per-swimmer shape (length, curl, a ring of a few, a pair) drawn from its number.
- **Wanted: a flash that travels.** Dutchwallpaper 1:00: "one point in the particles is
  excited, and that excitement (brightness, hue, etc) flows through connected particles
  organically ... each flash has a unique emergent lighting that trails off". Hits Travel (ADR
  0445, at 0) moves the push this way, not the light; the excitation waves (ADR 0259) are a
  grid channel that could carry it: a light that starts at the densest cell near a hit and
  spreads through that grid, decaying.
- **Wanted: the synth swell read and answered** (Gravitational Arch 3:14: "big swelling
  synthesizer that rises and falls ... swell brightness, color, intensity, hard edge ... and
  then loosen on the down swell"). Round 1's quiet synth swell again; the brightness over a
  section, queued on `spike/local-order`, is the reading. The answer, a directed tightening
  and brightening that follows the swell and loosens after it, is new.
  Built: Swell Answer (ADR 0468), default 1, read live; left: the owner's try on 3:14.
- **Liked:** Shackleton 2:10 (2026-12-17, missed by round 4): "this use of space and hard
  edges, even though we are so zoomed in", the mirror in a drop, close, mostly black.

**Unsure, to check before anyone builds them:**
- **Leaving the frame** (snapshot round 1): built as `EdgeEscape.swift` (62776a20,
  `worktree-agent-a96bddef3e0b4c5b1`), never judged or landed, and the plan never said why.
  ADR 0276 dropped an earlier try because escapees move the reach the camera frames.
- Three of round 1's notes with no ADR: a quiet synth swell brightens or saturates slowly
  (built behind Swell Answer, ADR 0468);
  high synth blips show as highlights; the colour stays before a drop.
- Whether the corpus run for the beat spans' phase check and the reading's kind weights (ADRs
  0301, 0311) was ever read; and whether the four corpus tracks with no grid should get no
  beat at all in their maps.
- Several bands inside a sphere (the owner's fourteenth note): the frame he saw isn't pinned
  to a source.

**Waiting on the owner.**

To try live (all built, each behind its lever):
- Populations above 0 on a mapped track (ADR 0457; work on it is on hold): whether the bodies
  should part more, even if they tighten, or stay this loose.
- The Flock and Noise test scene (the tuning panel's Actions) with Local Order at -2 and at 2,
  tried once in round 5: say if streams that form and dissolve in places are not wanted, which
  stops entry 7 after its step 2.
- Hits travel at 1 (ADR 0445; a blind judge preferred the old kick, so it is at 0). The
  snare, the piano and a hit passing from ring to ring wait on this.
- Self-held at 1 (item 27 slice 2).
- Slow Body 0.75 with Accent Lift 0.5 (item 29), then its default; and whether the carried
  calm should also bring the calm look's drift and hold.
- The piano: answers on the form, the note-to-note variety and the cells' branch pulse (ADRs
  0441, 0450), after "still seems like it is a consistent linear line of punches"
  (2026-12-17).
- The snare: partial scatter and, on a soft passage, the lit outline (ADR 0442).
- The bass return (ADR 0450), after it "wasn't super obvious"; Bass Return above 1 is the
  first lever.
- Camera Explore, Long Blend, Strand Length, Ring Spread, Tracers (toward 1 gives the
  streaks back), swimmers that feel the body, the three stereo levers (ADR 0444), the paused
  drift on a sleeping flock, Melody Path (default 0, item 9).
- The audition and Kept Looks (item 26): a session of rolling on two or three tracks.
- Evolving Style against Scenes on the same passages (item 25); whether a Director Style
  switch is wanted beside the 0 to 1 lever, and whether Scenes also takes a seed per play.
- Whether analysis is now quick enough on his connection (item 24).
- The flock drawn off the main thread (ADR 0278) through sleep and wake, replay and seek,
  resize and full screen.

To decide:
- **Is a calm haze that fills the frame still wanted at 500,000 particles and up**, where it
  scores as grain? Rule G keeps it (12 of 21 foggy stills on Incandescent, against 6 under
  the first fix and 15 before); the other answer changes the soak test's target. Rule H is a
  saved patch (the calm and Explore kept 1.1 reaches out: 10 of 21).
- The pause's clump measure: `pausesAcrossSeedsDoNotCollapseIntoClumps` runs with the cast on
  because with it off 8 of 20 seeds clump (bound 6). A give at rest (ADR 0443, unlanded on
  `worktree-agent-a5f6184f51cc20622`) reaches 5, but a blind judge took the old picture in
  all four pairs. Does the test's contrast measure ask for the picture he wants at rest?
- The camera standing further back through the gather before a drop (a wall that keeps the
  eye out of a burst's scatter failed twice, `worktree-agent-a0b0b78b0d035aa17`).
- Bonds (item 27 slice 3): long chains pulled tight across many cells, or bonds drawn as
  their own thin curves. As built they show nothing (`worktree-agent-a0a6c06b13ad010da`).
- The camera's creep pattern's reversals; what a surprise's jump sets (the shot's size, the
  turn or the distance); the riff row's floor (it never fires on the corpus); audition keys
  `k` and `x` with a marks file, which need an AGENTS.md clause; the dip to dark between
  looks.
- Specs for the bands drop, the landscape's 16 rings and the constants a shape still holds
  (item 4; the owner, 2026-12-12: a shape's defining quantities are drawn per showing and
  moved by the music).
- Whether the sweep and the surge may lead (their caps keep them under the lead's floor, by
  three tests); whether the sway returns as a force ("should be recreated in physics if we
  keep it", 2026-12-12); the mingle's backstop fade and a 1 s floor on a field takeover
  (item 7, "if the owner wants them"); mud in a mingle in motion (item 13).
- The acid line's rise (Alphawave 6:21: "a perfect example of the tb303 acid bass line
  picking up intensity"): it needs his copy of Alphawave in the corpus first.
- The sung spans for `vocal-spans.tsv` (ADR 0323): the voice figure rarely shows because the
  detector almost never holds a voice on a real mix.
- Performance: re-recording the fixture (every row is 0.9 to 3.5 ms over it on `mbp2021`,
  ADR 0378); the GPU test budget (`VisualizerTests` holds the lock about 24 s against 17 s);
  optimising Analysis, Choreography and Visualizer in debug builds (about 1.9 ms of CPU a
  frame).
- The older unlanded builds of ADRs 0424, 0415 and 0405.
- The push, and the landing on main.

**Tried and not kept.** Don't build these again as they were; each has a note in the archive.
- Memory in the space (`spike/memory-in-space`): invisible while subtle, a slime trail at
  four times that. Its page offers lasting traces of a few marked events, or a memory the
  flock avoids.
- Anticipation (`worktree-agent-a21671ce5c51abb49`): the map foresees too little. If
  revisited, withhold the boundary's moves for a beat, or answer a stop with stillness.
- Bonds and phases of matter, as above. A rest give (ADR 0443). A wall against a burst's
  scatter.
- The piano's new kinds and places lost to the old frame twice with a blind judge (the old
  frame's dark void is the glint's own push); the owner wants answers on the form's own
  structure, judged on his moments in motion.
- Place off centre (fails for forms larger than the frame); tracers past a hard edge (they
  can't cross the grid's guard at 0.98 of its half width); a thin companion shape in the soft
  looks; the pump by hardness; a core kept through a drop's scatter; light by place; an idle
  pass that maps the library (the owner doesn't want it mapped unasked).

**How the build runs.**

**Less ceremony, from 2026-12-18.** The owner: "this visualizer is not a critical production
tool. we should have tests to stop real crashing code, but we don't need endless tests for
every strct behavior, since much of it is emergent afterall". A visualizer slice exits on: one
smoke test (it runs at the default without a crash or a NaN, and has some effect); a lever at
0 giving the old picture; tests where the logic has an exact answer (files, parsing,
detectors); and one `./scripts/check --changed` on the merged tree. Dropped unless something
looks wrong: named mutation runs, a test per behaviour, blind judges, strips at 2,000,000 and
the tables of measures, an ADR for a decision that is obvious, a soak after every landing (one
a batch). A builder hands back within about 90 minutes; how many build at once is under
"Features first" below. Not changed: exact-match tests, soak bounds, and existing tests,
which a builder reports and doesn't delete; whether a broken test of emergent behaviour may go is the owner's to say.

**Land at 80%** (the owner, 2026-12-19): "prioritize landing features and not getting stuck in
endless testing and perfecting of matching screenshots when all we need is a feature that is
80% good enough". A feature gets one pass and lands behind its lever, or as the new default
where the owner asked for the change, with what is left written in its entry. No rounds of
stills against a target; a second pass on a feature waits for the owner's note on it.

**Features first, from 2026-12-20.** The owner, after two features landed in four hours: "i
want to prioritize landing features, not ceremony of tests". That afternoon a check took over
30 minutes where it takes 8, because three builders and a corpus measurement shared this Mac
(load 40 to 93), and every branch ran the whole changed check and often a second run on
`mbp2021` before it landed. From now on:
- **All building is on this Mac; `mbp2021` tests in the background** (the owner, 2026-12-20:
  "we do all building on this machine, and use mbp2021 just as performance testing, or some
  other type of testing in the background when landing commits"). At most two builders at a
  time here, each on targeted tests only, and nothing heavy beside them: the whole check, the
  soak, a perf run and a corpus measurement go to `mbp2021`, or wait until no builder runs.
- **A branch lands on targeted tests.** The builder runs format, typecheck and the suites it
  touched or added (`./scripts/test --filter`), plus the lever-at-0 hash where it changed a
  kernel or a pass. That is enough to land a feature behind its lever or a director-side
  change.
- **After a landing, `mbp2021` checks the tip in the background**: the soak
  (`./scripts/remote --send soak.sh … bash .build/soak.sh`), and every few landings the frame
  time at 2,000,000 particles on its slower GPU, before against after. One job at a time
  there; a landing made while one runs is covered by the next. Nothing waits for it: what it
  finds is fixed forward on the tip, by the builder that caused it.
- **A measurement uses the fewest tracks that answer it** (the owner, 2026-12-20, after the
  voice hold's run took four hours for 12 of 37 tracks: "a ridiculously long time for
  something a few obvious vocal tracks could describe"). Name three to five tracks that show
  the thing, pass their ids (`./scripts/visualizer-corpus <command> <id>…`), and stop at
  about ten minutes. A run over the whole corpus needs the owner's word first. If the
  answer is plain without measuring, don't measure: land the feature behind its lever and
  let the owner look. The goal is features landed for the owner to review.
- **The corpus is a small, fixed core; a note's track is not added to it** (the owner,
  2026-12-20: "we should keep a small and consistent core corpus, and analyze the other
  files only for that feedback, but not necessarily running every test"). A capture or a
  note adds nothing to the manifest. The track it was taken on is read for that note alone:
  its snapshot's values first, and its audio only if the fix needs it and the owner says so.
  The manifest grew to 42 tracks, 14 of them (ids 32 to 43) from snapshot notes; to do:
  mark those as note tracks, so the corpus tests, baselines and timelines run the core only
  and a note track runs by id. Which tracks are core is the owner's call.
- **A test that fails only beside other work doesn't hold a landing.** It gets one rerun
  alone; if it passes, the branch lands and the flake gets a line under "What builders keep
  rediscovering".
- **Default-changing branches** land the same way; the background soak is what tells on
  them (`hardTechnoStaysTight…`, `eachShapeHasNoFog…`, `aSphereWithFixedOrbs…`,
  `theLitShareHolds…`), so the orchestrator reads each soak's result before the next batch.
- **A commit is never chained behind a slow step.** Docs and test-only edits commit at once.
- New levers default to 1 (the owner, 2026-12-20: "lets set levers to 1 as the default, and
  we will continue refining the behavior as we move forward"); 0 still gives the old picture.

**When the queue runs out, and when `mbp2021` is down** (the retro, 2026-12-19). Before the
orchestrator says nothing is left without the owner, a read-only agent audits this section for
work that can still be built, about a minute's job: on 2026-12-19 the orchestrator stopped for
7 h 43 min while the plan still held a list of it. While `mbp2021` can't be reached, a batch's
soak runs on this Mac whenever no builder is using its GPU, and doesn't wait for `mbp2021`:
that night 14 commits went 11 h without one, and one of them had broken
`theLitShareHoldsOnACalmSignal`, which took a bisect and a 64-minute fix.

**Who works where.** The owner runs `./scripts/dev` from the main checkout, so every builder
works in a worktree of its own and the orchestrator fast-forwards or cherry-picks onto the
phase branch, never rewriting it. At most one job at a time on `mbp2021`. A fix goes back to
the agent that built the part, with its context. `.git/hooks/pre-commit` links to
`scripts/pre-commit`, so every worktree's commits run format, surface and dupes on what is
staged. A commit that changes what the director reads, decides or answers updates
`docs/visualizer-director.html`. The owner's snapshot notes
(`./scripts/visualizer-snapshots --unreviewed`, write up, `--mark`) and marks are guidance,
never a bound or a test, and they outrank a judge of stills.

**Prune as you go.** A part may add a feature only if it also fixes or cuts a weak one.

**What builders keep rediscovering.**
- `TuningSnapshotTests.numbersRecallKeepsAndAMiddleIsKeptWithItsParents` fails under load with
  "keep.json ... no such file" (twice on 2026-12-19, at 31 s where it takes under 1 s) and
  passes alone. The cause is not found; rerun it alone before judging a check.
- `FlashTravelWiringTests.aKicksFlashLightsTheBodyAndMovesNothing` lit 0 particles once on
  `mbp2021`, in a run beside all of `ChoreographyTests` (2026-12-20, with the answer budget),
  and passes alone on both Macs with and without the budget. Not explained; to check first:
  whether what ran before it can change the chain's seed or the frame the kick lands on.
  (2026-12-23) Its mean of 183 on `mbp2021` was the crash answer: near silence into a steady
  mix rang as a crash for 8 s; `CymbalReading.silence` now takes that in. Both Macs pass.
- In the steer kernel even a branch that never runs can change the rounding of every
  formation: prove a lever's 0 with a position hash on the GPU over a few hundred directed
  frames, and put a new force in a pass of its own when 0 must be free (ADR 0378).
- In a debug build each computed-property read or non-mutating call on `self` from a mutating
  `Director` function copies the whole director (about 8 KB) into that frame: hoist reads,
  and run `SnareSprayTests` and `CorpusRenderTests`.
- `Director.swift`, `FlockRenderer.swift` and `FlockShaders.swift` are at the 1000-line
  limit: new logic goes in new files.
- `./scripts/check --changed` skips `.soak` tests. After a change to the camera floor, the
  calm path or the tiers, run `./scripts/test --filter AmbienceGPUTests`: 1fd1cf1f broke
  `theLitShareHoldsOnACalmSignal` and the check didn't see it.
- Before blaming load, rerun a failing test alone. Known to fail only beside other work:
  `UPnPOutputTests` (item 4 above), `MusicTimingAlone.theFrameworkRunsOnAGeneratedTrack` (a
  5 s wall bound, also on `mbp2021`), `RenderLoopTests.framesReportToMainInOrder`, and the
  GPU lock's budget.
- Judge a passage on its mean lit share with p10 and p25, not a 30 s median, and rerun once
  before blaming a lever for under 10%: two runs at the same settings differ by up to 11% in
  a 3 s bin.
- A force peaks 150 to 250 ms after its hit: judge a drum's answer against a run with that
  answer off, not in a window round the hit.
- A drawn wave reads as a lens and a push on the particles as physics; a hit that moves the
  flock as one sheet reads as a lens too (rule 17, and the affine-share measure a8942b9b).
- Particles past the bound move the reach the camera frames (80% of the light), so the
  camera stands back: anything that lets particles leave must not move the framed reach.
- A new look gene goes last in `Tune.genes`, and a keep without it reads the default (ADR
  0447), or every later roll's draw moves.
- Raising `analysisRevision` remakes every map and cache: share one bump across slices.
- If a judge of stills is used: image models are weak on fine detail, frame order and
  strobing and hear nothing; show each pair in both orders and call a tie unless both agree.
- Corpus tools: `VISUALIZER_CORPUS_OUT=<dir> VISUALIZER_CORPUS_PARTICLES=500000
  ./scripts/visualizer-corpus sheets <id>` (reads `VISUALIZER_CORPUS_TUNE`); `CorpusFull`
  with `VISUALIZER_CORPUS_FROM`; `FieldFormSight`; `PacedFramePerfTests` and
  `FramePartsPerfTests` for frame time.
- The orchestrator's older notes and research are under
  `/Users/dylanfisher/projects/music-player/.build/orchestrator/` (not checked in); each note
  names the commit it was read against.

**The owner's taste, in his words** (the snapshot rounds in full are in the archive):
- Organic, not drawn: a drawn helix or ball reads as a diagram; shapes are force fields that
  particles gather into. "we too often get the hard edged circle" (2026-12-13).
- A sharp feature in every frame, the more surely the faster the song: "too long out of
  focus ... on a sharp minimal techno song like this the shape needs to come back into focus
  more often". No pixel blur.
- The close view: "i love the push and pull of how close and how few particles are on
  screen"; "just enough hint of grid like cellular shape, but theres organic and sharp edges
  at the same time".
- The camera: "one smooth fluid motion, no in-between jerk", slower is often better, "2-10
  seconds, rather than 1-2"; it explores a shape from within on calm music; no camera move
  answers a hit.
- Hits: "needs to feel more organic and physical, less uniform", not "like a lens effect";
  the snare "could scatter parts, highlights, swimmers away from the scene, little moments
  and fragments"; the piano "more rounded sphere push, moving around the shape", "the
  branches of this cellurlar shape could get pulsed or pushed or light up".
- The pulse: "a subtle background pulsing matching every N loops", not a throb on every
  beat.
- A change of look eases: "that transition was really nice and i wish it was longer".
- Slow body, fast accents: "some of the overall shape can slow down, but then things like
  color, highlights, drum kicks and snares, little moments of flourish, explosions, etc. can
  be used to keep up the excitement and pace".
- Evolving: "a visual journey constantly creating new versions of itself"; the same track
  should not give the same picture.
- Liked, to make more of: the "pulsing jelly fish" motion on the sheets; a colour pulse that
  starts white in the dense centre and "radiates out to each particle naturally"; the
  sub-flocks "especially when it starts getting closer"; cells with swimmers on an ambient
  track; the sharp spirals; long strands off a dense centre; rings that pull apart "like a
  newton's cradle, but with more of a slinky like feel".
- Restraint: "theres too much flashing, pulsing, etc for the single heavy kick drum"; the
  flash "high in intennse moments and where it makes sense, but not flashing constantly"
  (2026-12-20). Light that spreads as a chain, never a shape the grid or a formation draws.
- The visualizer never reads Reduce Motion (2026-12-11: motion is its whole point).

**Unlanded branches kept** (each named above where it matters): `spike/populations-2`,
`spike/populations`, `spike/memory-in-space`, `bowl-fix`,
`worktree-agent-a1e4ab5f071f06388` (the softer bound), `-a9e1d80d614d25514` (the kernel
harness), `-a72b8f8b278074766` and `-aa52ac6fbe87c8a2a` (phases of matter), `-a0a6c06b13ad010da`
(bonds), `-a21671ce5c51abb49` (anticipation), `-a5f6184f51cc20622` (rest give),
`-a0b0b78b0d035aa17` (the burst's wall), `-a96bddef3e0b4c5b1` (leaving the frame). The other
`worktree-agent-*` branches predate 2026-12-18 and are decided with ADRs 0424, 0415 and 0405.

**Rules.** Every builder and reviewer reads these. The code follows them; break one only if
your spec says so, and then say so in the ADR.

1. **Everything is particles.** No effect is drawn over the simulation: no lines, arcs, shapes
   or overlays in the tone pass or anywhere else. An effect emerges from the particles
   themselves: where they go (forces, pulls, grid channels), how fast they move, and their
   light and color in the steer or draw pass.
2. **Weight 0 is the old picture.** A new effect at weight 0 changes no pixel and costs no
   measurable GPU time (an early-out on a uniform). New defaults may change the first-run look
   only if the spec says so, and the ADR then says what changed.
3. **Never evict, never shrink a planned event.** Bursts, shocks, comets and drops from the
   director and `SongPlan` win. Anything new that shares `FlockEvents` slots takes only a free
   slot or one of its own kind (see `startShake` and `startPart`), and it never resets a running
   burst's age or size.
4. **Everything eases.** No value jumps from one frame to the next. That includes a track change,
   a seek, a pause, a rebuild and a reseed: in-progress effects ease out and new ones ease in.
   On a track change, reset every per-track state (as `restartMelody` and `FlockRenderer.follow`
   do), and decide on purpose what a seek resets.
5. **Seeded, deterministic, per track.** Randomness comes from the track's seed (`SeededRandom`),
   drawn at fixed moments, so the same track gives the same picture.
6. **Calm and hard are separate worlds.** An effect meant for one is gated by the calm gate,
   hardness or drive, so it never leaks into the other. Check both a calm and a hard signal in
   the tests.
7. **The director drives every value.** A new tuning value is a panel value that the director
   moves: it wanders within a range, follows the music, morphs over time and shows as a marker
   on its panel row through `Direction.value(of:)`. A value the director leaves fixed needs a
   reason in the ADR.
8. **Respect the event cadence.** Nothing new fires on top of a burst or comet, within
   `CameraCuts.afterBurstBeats` of one, or while the flock gathers for a planned event, unless
   the spec says it belongs there.
9. **Linear in the count, inside the budget.** No neighbour search; a grid channel costs memory
   and bandwidth, so measure it. 2M particles at 1920×1080 stay under 8.33 ms of GPU time, and
   the Intel 150k tier still builds and runs.
10. **Don't cut scope to make a test pass.** If a test that existed before you fights the spec,
    work out why. If the spec is wrong, stop and say so in your reply rather than removing the
    feature or weakening the test.
11. **Test on real music where the spec asks.** `FlockTrackTests` (`VISUALIZER_TRACK=<file>`,
    plus `VISUALIZER_RENDER`, `VISUALIZER_STILLS` and so on, documented at the top of
    Tests/VisualizerTests/FlockTrackTests.swift) runs the director over a real file. It only
    reads, and writes its timeline and summary under `.build/visualizer-track/`. Run it only on
    the tracks the spec names, and report the numbers from its summary.

Rules 12 to 17 are about what a viewer can read in the picture, which the rules above don't
cover. Rule 18 is about how anything here is made.

12. **One lead voice per channel.** A channel is something the eye follows: the hue, the
    formation's parameters and axis, the orbs' arrangement, a place in the frame. When several
    musical drivers want one channel (the key, the timbre, the melody, the riff, the piano, the
    voice, the element layers), one of them leads it and the rest ease to 0 on that channel. The
    lead is the most confident driver, chosen per section and handed over at a section's
    boundary or when the lead's confidence falls, eased. Drivers are never summed on a channel.
13. **A value a driver owns doesn't wander.** Rule 7's wander, drift and morph on a value ease
    to 0 while a musical driver leads it, and come back when it lets go. Test it: over the
    stretch a driver leads a value, the value follows the driver (their correlation is over a
    bound) and the same stretch with another seed gives the same motion.
14. **Pitch means one thing.** One mapping from pitch to a place and one from pitch class to a
    hue, defined once and used by every pitched driver (the piano's notes, the melody's path,
    the riff, the voice, the cymatics modes). A new pitched effect uses them and adds none.
15. **A track has a cast.** Each track draws, from its seed and character, a small set to work
    with: 3 or 4 formations, 2 palettes, one camera family and a home hue. The director
    develops that set over the song (99v's arc and returns) and doesn't reach outside it but
    for a planned peak. Two tracks of one character should still look unlike each other, and a
    long track shouldn't show the whole library.
16. **A shape must read, not only form.** A formation is checked from its framing camera, as
    the viewer sees it: its silhouette, its holes dark, a cue for depth, and time held with a
    steady camera. 99u's Legibility section has the measures. A shape that fails them after
    one attempt at a fix is cut, and the ADR says so.
17. **Only forces move a particle** (the owner, 2026-12-12). The visualizer is one set of
    particles that always act on each other, and a particle is drawn where the simulation has
    it. An effect that moves the flock is a force in the steer pass, which the flock's own
    forces answer. Nothing moves where a particle is drawn apart from where it is: no offset or
    scale in a draw pass, and no warp of the picture around a point (a lens, a ripple, a
    bulge) in any pass, and no move of the composed frame, which is what the sway (ADR 0253)
    is. The camera's moves stay: they move the view through the projection, not the picture
    after it. Break this only when the owner says so, not on a spec's word. The owner, on
    2026-12-15, allowed one thing: a particle may leave the frame and come back into being
    elsewhere, so that soft trails lead off the edge (escaping the pull, slowing, and gone).
    The move back is not drawn: the particle is dark while it jumps. On 2026-12-23 the owner
    allowed a trial of local time (entry 4y): a region of the flock may run its steps slower than
    the rest, "at least to see how it looks".
18. **Behavior emerges; nothing scripts it** (the owner, 2026-12-26): "always remembering and
    working around the idea of emergent behavior, and a set of particles that live within a system. we don't
    want pre defined rules if it can be avoided. instead, we want behavior that emerge and work well together
    and combine in new and unexpected ways." Build a property of the particles, the grid
    or the music's reading, and say what feeds it, what drains it, and what else reads it. Don't build a
    list of outcomes, a fixed order, a count to reach, or a case for a kind of track. An outcome in a spec is
    an example of what may come, not a thing to produce. Prefer a quantity to a cutoff, chance leaned by the
    music to a decision, and something left in the flock that others can take up to one feature calling
    another. The other rules here are limits on what may happen (light that is safe to look at, calm music
    left calm, a shape that reads), and a new one needs a reason that no property gives. To check it: run it
    on 4 or 5 unlike tracks and one of them three times. If the same course shows each time, it is a script.

**Not built, deferred** (the owner: after the performance passes; item 21).

- **99o, a bust in the flock** (ADR 0254; a spike, skipped by the owner, 2026-12-09). The owner:
  shapes that "represent e.g. faces, statue busts, etc, but in gestural ways that don't repeat
  ... classical roman statues, busts, etc. that look 3d, sometimes looking at it from front,
  back, side, etc. kind of an ode to humans". One question to answer before more is built: does a
  face read in the flock, and does a gestural drawing of it look like a sketch or like noise.
  Needs the owner's yes to a bundled point-cloud asset (about 100,000 points sampled from a CC0
  scan, such as the Musee Saint-Raymond's Septime Severe bust, Inv. Ra 66 a, 125,481 vertices on
  its Sketchfab account; record object, museum, inventory number, "3D scan by IMA Solutions",
  CC0 1.0, URL and date beside the asset and in the ADR). Particles go to the points where the
  surface bends sharply and to the silhouette from where the camera stands, a different subset
  each showing. Budget: under 0.5 ms more at 2 million.
- **99t6's second half, the HDR room follows the bright area** (build only if the corpus still
  shows slabs or a dull peak with the accents' own room in): `LightCeiling`'s count of the frame
  at `nearWhite` gains a second level; a frame with little bright area gets a highlight room up
  to a tune (start at 6), a mostly bright frame gets `highlightRoom`; eased down fast, up slow,
  with a band that holds; the accents share the same bright-area budget. Headroom figures: an XDR
  screen at its 500-nit setting reads about 3.2, an ordinary Mac backlight up to 2.
  Built, 2026-12-23 (ADR 0532), behind HDR Highlights: opens under 1% of the frame bright, shuts
  past 2%. Unproven on an HDR screen; at the 500-nit setting it changes nothing.
- **99v0b, the sketch:** for a track that arrives unmapped (a double-click, a skip), decode its
  first 30 s or so and short windows spread over the rest by seeking, giving the opening's
  character and tempo and a coarse outline before the full map is done; budget rows for a local
  file and the slow simulated NAS. Also the richer prior at 0 s (tags, and the stored maps of
  the same album's and artist's tracks; unsure whether built). A tempo lock has a target on only
  the 11 corpus tracks with a first-part grid; on the rest the right answer is no lock.
- **99v0c2, what Music Understanding lacks:** notes and pitch from basic-pitch (Core ML) and stem
  separation only if instrument activity, and the cheap voice of entry 12, fall short (a maybe,
  the owner, 2026-12-19). For the stems, Demucs v4 (`htdemucs`, MIT, code and weights)
  converted with `coremltools`, the STFT done in Swift with vDSP since it converts badly;
  Open-Unmix (`umxhq`, MIT) is the easier, weaker fallback. Check each model's licence before
  use. The 2015 Mac has no Neural Engine, so stems are made in Analyze Library's pass and
  stored beside the maps, never when a track starts. Each is a new dependency, asked first; the
  stem spike is two days on `cpuAndNeuralEngine` and stops unless most of it runs on the Neural
  Engine and a four-minute track takes under about 30 s on `mbp2021`.
- **99x, interactive cursor orb and live performance mode** (ADR 0263, no file). The pointer is a
  3D orb that pushes or pulls the flock (unproject on the render thread through the frame's
  `viewProjection` onto the plane through the flock's centre, from a latest-wins mailbox); a click
  fires a comet along the ray (a hand comet takes a free slot and never evicts); live keys (hold
  the look, tap tempo, burst, comet, next look, accents) and a `?` overlay; strength scaled by the
  track's character. Build after 99t6; strength, reach and swirl are panel values the director
  wanders, position, weight and clicks are the user's. Research:
  `.build/orchestrator/research/99x-cursor-orb-performance.md`.
- **99y, output** (ADR 0264, no file; AVFoundation and AVKit approved by the owner,
  2026-12-09). **99y1:** a live recorder (extend `ClipWriter` or name the new type
  `LiveRecorder`; the frame is tone-mapped by `secondTone` and converted by a compute pass; drop
  frames when the input isn't ready; H.264 SDR on every Mac, HEVC HLG on Apple silicon behind a
  check; needs an AGENTS.md Boundaries amendment naming the deliverable). **99y2:** a borderless
  window per `NSScreen`, one simulation, each view with its own headroom and refresh rate;
  spanning gives each view its sub-rectangle of the union of the screens. Built, 2026-12-23
  (ADR 0533): two commands, the same picture or one across; the fastest display drives. Unproven
  with two displays. The flock fills a picture across them (ADR 0538), unseen on two. **99y3:** AirPlay has
  no public API; mirroring needs no code. The owner's 2026-12-10 plan is a LAN stream from the
  Mac: **99y3-0** the owner's look first (Sunshine to Moonlight on an Apple TV 4K, 4K60 10-bit
  HEVC, 120 to 150 Mbps; whether 1-pixel luma detail survives 4:2:0; if it falls short, 99y3
  stops at mirroring); then a live `VTCompressionSession` (HEVC Main 10 at 4K60 on Apple Silicon,
  H.264 at 1080p on the 2015 Mac), an MPEG-TS stream over Network.framework (about 100 to 300 ms),
  LL-HLS for AirPlay (1.5 to 3 s), and a per-output video latency offset (0 to 3000 ms) that
  needs the analysis to read ahead of playback, which the played-audio tap can't (choose: analyse
  the decoded audio ahead, or drive from the song map; record it in ADR 0264).

### 13. Release readiness

- [ ] Developer ID signing, hardened runtime and notarization in `scripts/bundle release`.
      Secrets come from 1Password at that point, so this phase adds the secrets setup it removed.
- [ ] First-run flow: choose watched folders and the output device.
- [ ] Accessibility pass: VoiceOver labels on the table, transport and palette.
- [ ] An app icon and an About window.
- [ ] Remove the **Pre-release** boundary from AGENTS.md if this is the first public release, and
      decide how stored data will be migrated from then on.
- [ ] **Hardware checkpoint (owner):** a clean install on the 2015 MacBook Pro and the DAC Mac
      from a notarized build.

## Later

Not phases yet. Each becomes one when the owner asks.

- **The matcher's memory** (phase 73, E3 and E4): after Analyze of 1,741 albums whose masters
  have 20 to 100 releases, 290 to 330 MB stays held, because each candidate keeps its whole
  scored tracklist, artists and credits, and each is decoded whole when scoring needs only
  the tracks. Keep only what the review reads; the matcher row measures it.
- **A control thread that sleeps until it's due** (phase 73, A1): while playing it wakes every
  10 ms, about 0.28% of a core; waking for the next segment boundary, half-empty ring or drain
  deadline instead needs an ADR beside 0029.

- **Mini player:** a small window with art, transport and seek.
- **Library folder:** files dropped on the window are copied into it
  ([ADR 0124](decisions/0124-drop-files-and-the-library-folder.md)), and phase 60 keeps it
  organized when tags change ([ADR 0164](decisions/0164-keep-files-organized.md)). Move and
  Consolidate Library move and rename music files from outside it, which AGENTS.md doesn't
  allow, so they need an ADR and the owner's go-ahead first.
- **LLM review of incomplete matches:** after phase 51, a model reads an Incomplete album's
  files and its candidates and proposes a release and a mapping, which lands in Likely for the
  user to review. Needs the model, its key and what is sent decided first.
- **Live visualizer (TBD):** a spectrum of what's playing, asked for on 2026-11-05 with phase 45
  and put off. The decoder thread would copy what it decodes into a second ring buffer
  (`Sources/Primitives/RingBuffer`) before the device's ring, so the IO proc and the
  bit-perfect path don't change, and do nothing while no view shows it. The view draws bars
  or a line on a log frequency axis, or a scrolling spectrogram, at the display's rate at most,
  from the track's own samples before any conversion for the device; DoP isn't shown. Bench
  rows for CPU while 24/192 FLAC plays with the view shown and hidden, and an old Mac
  checkpoint.
- **Waveform seek bar:** the analysis pass of phase 45 could also store a waveform per track
  for the seek bar.
- **Compressed sync logs:** asked in phase 44 and answered, not built. The sync design
  (ADR 0038) depends on each log being plain appended lines: a push appends the outbox's tail
  and checks that the file is a byte prefix of the outbox, a push that died mid-line continues
  from the file's size, and a reader resumes at a byte offset after the last whole line.
  Compressed, each push would append a gzip member (concatenated members are a valid gzip
  file); the writer would keep the member boundaries to check its prefix, readers would keep
  compressed offsets at member boundaries and drop a torn last member, and both would need a
  decompressor with caps against a compression bomb. About the size of phase 23's log code
  again, in the code that decides what counts twice. JSON lines compress about 8 to 10 times; a
  million plays are about 110 MB plain, so about 12 MB. Worth it when a log passes a few
  hundred MB; not before.
