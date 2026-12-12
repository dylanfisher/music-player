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

### Phase 99 (the visualizer), open as of 2026-12-10

- **Screen recording for the tests** (optional). `WindowGlassTests.theGlassHeadersAreFrosted`
  captures its own window, and since macOS 26.7.3 a capture is blank unless the app running the
  tests has Screen & System Audio Recording (System Settings, Privacy & Security). Until it is
  granted the test records a known issue for its pixel checks and passes.
- **The round-0 clips** in
  `~/Library/Application Support/MusicPlayerDev/visualizer-clips/round-0/` are marked by the
  critics in the owner's place (the owner, on 2026-12-10); the owner may still mark any.
- **The Beethoven marks** (optional) are on the quartet's third movement, `2-07 … III.
  Presto`, and the corpus has the first, `2-05`. Say whether to add the Presto to the corpus,
  or mark the first movement.
- **`mbp2026` to macOS 27** (optional). 99v0c2 runs Music Understanding, which needs macOS 27.
  Until the owner updates `mbp2026` (26.7.3 on 2026-12-11), its runs go to `mbp2021` (27.2).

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
and no full gate, and its ADRs (0243, 0244) are renumbered if main takes those numbers first.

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

**Progress (2026-12-12).** The branch tip is d9d3a770.

- **Landed:** the organic field forms (ADR 0276), the cells look (ADRs 0275, 0277), the trackers
  (99v-b; only the melody is wired, ADR 0261), the deep map (99v0c, ADR 0274), the director on
  the deep map (99v-a slices 1 to 3, ADR 0249), the form as a body's first slice, the downbeat
  from where the bar's content turns (9 of 30 tracks pass the director's gate), and the lane's
  rounds 6 and 8 to 15 (ADR 0251). Since the last update:
  - **The flock drawn off the main thread** (ADR 0278): typing in search or the command palette
    no longer stutters it. The owner confirmed typing and both displays. Sleep and wake, replay
    and seek, resize and full screen are not yet observed in a real run.
  - **The drop moves** (99v-a slice 4, ADR 0249): compress follows its gather on every frame,
    framed from just outside at 1.15 of the frame's height and off centre, and bursts on
    release; zoom is picked half as often and lands on a dense look; cut no longer goes to the
    sphere. Weak still: an even disc on beats 1 and 2, the cells look dim in the hold, the
    zoom's first beat, and the light ceiling dipping after release.
  - **`SoundAnalysis` measured** (99v0c3's first step): `./scripts/visualizer-corpus
    understanding`. It reads no voice on the eight instrumental tracks and finds about a
    quarter of the voice under dense rock; it names acoustic instruments and applause, and
    reads electronic tracks as "synthesizer" with false scratching.
  - The feature cache keeps each source hash's entries apart; the prevalence tool counts round
    hard balls beside hard balls; `scripts/check` has `--start` and `--wait` for a caller cut
    off at 3 minutes, formats in a named `format` step, and prints each step's seconds.
  - **The calm lit share** (30f094f7): the ambience thins the body's aim on a calm frame, and
    `theLitShareHoldsOnACalmSignal` passes again, unchanged: 2.7% of samples under, from 20.3%.
  - **Music Understanding measured** (99v0c2; `.build/visualizer-corpus/understanding.md`). It
    costs about 1.5 s a minute of audio. It gives a grid on 13 tracks the deep map has none
    for; its boundaries land on the deep map's about 2.7 times as often as chance. Against the
    audio, the deep map's beats are the better on tracks 01, 08 and 17, so the deep map keeps
    the beats wherever both have a grid; the downbeats are undecided on 01, 10, 23 and 26, and
    the deep map's on 17 is probably wrong.
  - **The form as a body's third slice** (ADR 0276): hard edges framed nearer on music that
    isn't calm, and the flock splitting into two or three parts. Ball time 34.6% to 30.6%, hard
    balls 18.3% to 9.2%, round hard balls 10.8% to 3.5%. The escaping tracers were dropped.
  - **The lane's round 16** (ADR 0251): a takeover's sprites drawn by the tile path. The zoom
    on `mbp2021` at 3456 wide went from 16.5 ms mean, 17.8 worst, to 9.2 and 10.0: still over
    the budget. The ratchet has `zoom` and `compress` rows.
  - **The drop moves' second slice** (ADR 0249): shatter and bands beside zoom, compress and
    cut, a snap for the spring, and a zoom that holds a dense sphere two beats before its
    takeover. Over the corpus's 24 drops: none 7, cut 5, compress 4, shatter 4, bands 2, zoom 2.
- **Dropped:** the stretched, lumpy bound (the form as a body's second slice). It cut the
  bound's volume to 5 to 12% and made crisper balls: ball time 35.1% to 41.2%.
- **Landed since:** the sound layers in the song map and `LayerEvents` (the adopt step's first
  slice, ADR 0279, 1707b31a to 67af1ceb: voice, drums and bass from Music Understanding on
  macOS 27, the voice from `SoundAnalysis` below it); builds, stops and fake drops (99v-a slice
  5, d2356178 to eb2b04f4).
- **Landed after that** (to 10930f80): the song strip, the analyzers' lanes, and the beat-source
  and analysis lines in the tuning panel (99v0c4, ADR 0280; no stage seconds, and the lanes'
  hookup through the view has no test of its own); the lane's round 17 (ADR 0251: the sprite
  raster steps rows without a branch; the zoom at 3456 wide 9.2 ms mean, 10.1 worst, to 7.7 and
  8.6, 10 of 960 frames over; at 5120 wide every frame is still over); the director's answers
  to the layers (ADR 0279). Of those answers only the voice reads, as a compact lump. A sweep
  of the levers found that only the spread, the orb pull and the noise change the picture: the
  pulse, kick and shocks, alignment, form hold, edge hardness, streaks and saturation show
  nothing on a still. So the drums and bass answers and the build's lever are weak, and making
  the pulse read is a renderer question, not a director one.
- **Changed on the way:** the GPU lock's budget for `VisualizerTests` went from 8 s to 12 s on
  the main Mac, with 16 s for `mbp2021`, as the suite grew from 182 tests to 253. The song map
  cache's cap is 200 MB (the owner agreed).
- **Landed on 2026-12-12** (to 26e6ca68): the look line in the panel (99v0c4, ADR 0280); the
  look mingle's first two slices (99u3, ADR 0281: the mingle, then the director setting its
  length, side change, loosening and switch time from the music); chorus recall (99v-a slice
  6, ADR 0249: 9 recalls on 7 of the 30 corpus tracks).
  - The mingle runs in twin steer kernels behind a `steerMingle` function constant. On
    `mbp2021` any live mingle branch in a kernel moved the plain kernels' arithmetic
    (`theKernelSwitchIsInvisibleInAFade` failed at 1e-5) and cost 0.2 to 0.4 ms with no mingle
    running; compiled out, the ratchet rows are at their recorded values. It adds 7 pipelines,
    about 1.4 s uncached.
  - A mingle costs 0.6 ms between two shapes and 0.27 ms from a shape to a free flock on
    `mbp2021` at 3456 wide. Between a torus knot and a sphere 82 to 88 of 960 frames are over
    8.33 ms, most of it the sphere's own steer (3.37 ms against 1.8 for a knot).
  - A mingle barely shows on a still: its frames sit close to the plain change's. It is judged
    in motion, by the owner, in the app.
- **Landed after that** (to 4c2f41df): the fast morph and the shockwave among the drop moves
  (ADR 0249; both under budget on `mbp2021`; the shockwave's front does not read on stills, it
  is a snap to a ball and a ringing star by beat 4); the lane's mingle round (ADR 0281: a
  shape to shape mingle 8.3 to 8.07 ms mean at 3456 wide, 58 of 960 frames over). The soak
  suites are green on `mbp2021` at 4c2f41df.
- **HDR accents (99t6): wanted, being landed.** On 2026-12-12 the owner asked for the per-pixel
  version on displays that support HDR, the frame time to be won back elsewhere. A builder is
  bringing it onto the tip, free on SDR displays and macOS 12. What follows is its history.
- **Shelved before that: HDR accents (99t6).** Three versions were built on branch
  `worktree-agent-a9508b7d112af427f` and none landed. The plan's design gave the room to the
  tone pass's orbs, which are a diagnostic and off by default; the accents the owner sees are
  the particles' own light. Carried per pixel in the scene's alpha, it reads well (a drop
  burst's shard cores reach 7.9 at headroom 8, 1.6% of the frame) and costs 0.6 to 1.3 ms a
  frame on `mbp2021` at 3456 wide whatever the frame holds, the zoom going over budget.
  Carried per tile it costs about 0.2 ms there and shows nothing: the tile's mean dilutes a
  hit and the bright-area hold catches every tile. Below a headroom of about 3.1 there is no
  room to give in any version. The owner decides whether a costlier version is wanted.
- **Landed after that** (to 810a6148): Music Understanding's grid, measured only and not stored
  (its beats sit half a beat off on tracks 17, 01 and 26, and the gate passes 5 of the 13
  gridless tracks; storing it waits for an onset phase check, ADR 0279); `scripts/check` no
  longer passes the full gate's flag to a nested run with arguments; the lane's round 18, which
  splits a long sprite's tile entry into 8-step chunks and puts zoom and form take under budget
  at both sizes with the same picture (ADR 0251).
- **The full gate has not passed end to end.** Its one run, at d54ee8ca, failed `check-test`
  (fixed) and `UPnPOutputTests` ("Address already in use"; 68 of 68 pass alone). Rerun it on a
  quiet Mac with the owner's app closed.
- **99u2, done, landed to e47557ec** (ADR 0271): `PitchMap`; `LeadVoice`, its line in the panel; the
  hue through the lead (`HueLead`, Lead voice strength, default 1); the focus figure, measured
  only; `TrackCast` and the home hue, its line in the panel; the lead on the shape, the orbs
  and the place (`LeadChannels`). Found on the way: the layers have no hue, so they lead the
  orbs only; the base hue colours the picture only through palettes that read it, so a cast's
  home palette is one that does and its contrast may be any; a drop's move draws its dense
  forms whatever the cast; the place's lead moves a form about 0.2 of the frame's width over
  the register played lately, behind a 2 s glide, so stills two seconds apart barely show it.
- **Landed after that:** the focus hold (to 78f5b9c0), its live figure read from the drawn
  light at +0.02 to +0.05 ms in the tone pass after the lane spread its counters; a splat rise
  of 0.13 to 0.25 ms on hard, burst and macro since 4e9e983f is not bisected and waits for the
  performance pass. 99u2's last slice (to e47557ec): the renderer's hue swing acts by the hue's
  free share, and ADR 0271 closes with reports on three tracks. Both checks passed every test
  and failed only the GPU lock's time (16 to 18 s against 12 s) on a loaded Mac.
- **Landed after that** (to d9d3a770): one director test as a share test over many seeds
  (9eb86590; two more stay seed-pinned, too slow per seed); the lane's round 19: the sphere's own
  steer kernel, sphere rows, the macro row re-recorded upward, the ratchet's tolerance at 0.2 ms.
  Neither was checked again at the tip after the cherry-pick.
- **Red soak test:** `hardTechnoStaysTightWithoutCollapsing(.rings)` reads 0.3028 against a
  bound of 0.3 on `mbp2021` and on this Mac, the same every run. Green at 810a6148, red by
  be8df5bc, so a 99u2 landing moved it. The lane bisects; the bound does not change without the
  owner.
- **Owner's notes of 2026-12-12** (word for word in
  `/Users/dylanfisher/projects/music-player/.build/orchestrator/specs/organic-shapes-spec.md`):
  the helix and the shells still read as figures drawn over a separate field; the fountain is too
  abrupt and should be a galactic jet. Both go to the front of the queue.
- **Running:** form and field as one body (helix and shells first, one lever, one round of
  stills). The HDR accents (branch `worktree-agent-a13d44064bfcecbad`, tip e96fed51): the accent
  library compiles only when a frame first has room; in review, and in soak on `mbp2021`. The
  lane: that soak, then the rings bisect, then round 20. `mbp2021` reports an M1 Max.
- **Next:** the fountain as a jet; the same one-body work for lattice, sheets, rings and columns;
  the owner looks at the running app; the full gate, then a fresh orchestrator session; 99v-c;
  the mingle's third slice only if the owner sees mud in motion; making the pulse and the build
  read. The Soft speed limits help text says off looks faster and it is on that does: fix the
  string in the next choreography slice (the owner tried the toggle on, then chose not to change
  the default yet).
- **Research notes for the items ahead** (2026-12-11, in
  `/Users/dylanfisher/projects/music-player/.build/orchestrator/research/`, not checked in). The
  folder is in the main checkout only, never in a worktree, so every link to it in this plan is a
  full path and works from any worktree. A copy is kept outside the repo, where a `swift package
  clean` can't remove it: after writing there, run `rsync -a
  /Users/dylanfisher/projects/music-player/.build/orchestrator/
  ~/projects/music-player-orchestrator-backup/`. A read-only researcher wrote one note per item and
  the orchestrator reviewed them at ba57b327. Each item below links its note in a "Research" bullet
  with the findings that change the item. `README.md` there is the index and says what to trust.
  `questions.md` holds 95 owner questions, grouped by item, none answered yet. Each note names the
  commit it was read against: check `git log <commit>..HEAD` on its files before trusting a line
  number. Across the notes: the corpus has 30 tracks (ids 01 to 28, 30 and 31), and the corpus
  figures come from all 30 cached maps (hash `8c7dee079aa021c9`);
  `/Users/dylanfisher/projects/music-player/.build/orchestrator/research/corpus-facts.md` has them
  per track, made by `python3 -I
  /Users/dylanfisher/projects/music-player/.build/orchestrator/tools/corpus-facts.py` (`--hash` pins
  one set of maps). ADR 0279 is the sound layers; 0263, 0264, 0268 and 0271 stay reserved for 99x,
  99y, 99v2 and 99u2 and have no file; 99v0b amends 0274. Read `ls docs/decisions | tail -3` in main
  and in every worktree before taking a number. Visualizer keys taken: `i t p . d s b c n m u`;
  asked for: `k` and `x` (99v2c), `h`, `a`, `?`, return and escape (99x), `r` (99y).
- **The performance lane's notes**
  (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/perf-lane.md`, at
  df859bf6, not reviewed; read after `perf-lane/backlog.md`). `zoom` is the one state over budget.
  The next kernel work is the sprite raster, then the gather on a sort's step, then the rank frame.
  The harness should record the host's state in each table and time passes over the same 240 frames
  as the frame. The notes also lay groundwork for D6 (on screen) and D7 (the CPU path).
  `specs/lane-brief.md` is phase 73's brief, not this lane's: rename or delete it. Its 4 owner
  questions are in the note, not in `questions.md`.
- **The feature cache**
  (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/feature-cache-per-source.md`)
  is done (2345c2b9). Its note asks whether eviction should spare other worktrees' recent entries;
  four sets of 30 take about 2.4 GB.
- **Order, from the research** (decided 2026-12-11 under the standing rule to decide and record
  rather than wait; the owner may overrule any line):
  - Builds, stops and fake drops (99v-a slice 5) landed on the branch (d2356178 to eb2b04f4).
  - Chorus recall (slice 6) is built as its note's first two slices only: roots from the deep
    map, then the recall, on a floor of its own counted on the corpus, with no arc. 99v0e later
    takes it over as the score's return rule, so it isn't polished in between.
  - 99t6 lands before 99x: 99x reads the orb loop 99t6 reorders and adds a uniform after it.
  - 99u2 before 99v-c: the drivers are rows in `LeadVoice`'s one table.
  - 99v0d's deep-map source comes after 99v0c3's labels are in the map: only the labels tell the
    rock songs (11, 12, 20, 21) from the ambient tracks, which read alike from the deep map.
  - 99v2a starts once no worktree in flight touches the camera floor, `FormBody` or the
    uniforms (`git worktree list`); otherwise slice 1 lands first and that work rebases. 99v2c
    and 99v2d follow 99v2a–b; 99v2e follows 99v0e.
  - An item gets its research note before its builder starts. The four items that had none got one
    on 2026-12-11, read at 333b0cd1 or 19f02386 and not yet reviewed; 99v0c4's is under its item.
  - **Research, the director reading the layers**
    (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/director-reads-the-layers.md`;
    6 owner questions). The layers have landed but nothing reads them: `SongFollower.layered` has no
    listener, and when the layered map comes after the deep one only `layered` fires, not `mapped`,
    so `FlockFrames.follow` must post it or a first play never gets layers. The primary Mac (macOS
    26) gets the voice only, from `SoundAnalysis`; drums and bass exist on macOS 27 alone, so their
    stills are made on `mbp2021` and the live `ElementLayers` and return burst stay the fallback.
    Music Understanding's drums read Göttsching's sequencer as drums and gabber as none, and its
    bass misses synth bass. Design: `SongPlan.layerEvents` and `Step.layers` fired through
    `reached`, so a seek or a re-lay fires nothing already passed; a `drumsBack` or `bassBack`
    becomes the return burst on macOS 27; the voice feeds 99u2's lead and 99w's gate. Five slices,
    the first changing no look. The cached corpus maps predate the layers: rerun them before reading
    layer figures off them.
  - **Research, Music Understanding's grid as a candidate**
    (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/mu-grid-candidate.md`; 5
    owner questions). It gives beat times, not a grid: on the 13 tracks no single line fits more
    than 31% of them, so the candidate is a list of steady spans (a new `BeatSpans`), not a
    `BeatGrid` in `SongMap.beats`; 04's 53.6 BPM is outside `BeatGrid`'s range anyway. It arrives
    last, with the layers, so the beat clock's eased handover (99v0b) comes first or with it;
    `SongPlan.init(following:)` copies a stale `beatOffset`; bump `analysisRevision`. The only
    confidences the stored map allows are steadiness and tempo agreement with `deep.tempoSpans`: it
    agrees on 11, 12, 15, 21 and 31 and fails on 02, 16 and 19. Keep the calm tracks (03, 04, 05,
    07) without a grid. Builds on the uncommitted director-and-layers worktree. A cheaper gain
    first: the six tracks with deep bars but no `SongMap.beats` (06, 13, 14, 18, 22, 30) could take
    `bars.grid` as their felt grid.
  - **Research, the fast morph and the shockwave**
    (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/drop-moves-morph-shockwave.md`;
    5 owner questions). Neither is built, and the shockwave has no spec anywhere. The old morph read
    near black because `organicFreeLight` (0.08) lights the flock a field form doesn't hold; either
    the look's shapes give way while it lands or a uniform lifts that light at a drop. A new move is
    code, not a row: a `DropMove` case and its switches, and for a held shape a `MacroEvents.Kind`,
    so every seed's pick reshuffles and the survey's five seeds are found again, as 691685c4 did.
    The drop's burst is already a spherical shock shell, which reads as drawn: the shockwave is a
    front that rolls through the flock, or a torn shell, or fronts on beats 1, 2 and 4, and may
    replace the burst. If it widens the flock it enters the sprite raster's cost, as the zoom does.
    Slices: design, the morph on stills of 06 and 17, the light uniform only if still dark, the
    shockwave, a re-survey of the 24 drops.
    Implementation plan:
    - The shockwave's design in ADR 0249: a front through a held ball that rings behind it,
      replacing the drop's burst; the morph to the cut's dense forms; no light uniform.
    - `DropMove.morph`: `changeLook` over a beat among `DropMoves.dense`, its form framed on
      the measured reach as the compression's mass, its burst's scatter withheld; weighs as the
      cut.
    - `DropMove.shockwave` and `MacroEvents.Kind.shockwave`: its timing in `stepDropShape`, a
      `kind == 6u` branch in `macroTarget`, the burst's shock withheld on its drop.
    - Seeds re-found, the weights and wiring tests, stills of 06 and 17, the corpus re-survey.
- **Known at the tip:**
  - The full gate has not run this session. The soak tests have not run since the five
    landings above; round 17 runs them first.
  - Of the balls on screen, the share that sit centred rose from 6.0% to 10.5% with the split
    flock. The owner accepted it (2026-12-11): a small side effect is noted once, not tuned.
  - Accepted weak stills among the drop moves: track 06's zoom at 3:12 is a centred white
    ball, its cut at 0:55 is grain on beats 1 and 2, and the last still is dim on two of track
    17's drops.
  - The zoom still runs over 8.33 ms a frame on `mbp2021` (9.2 ms mean at 3456 by 2234, 11.1 at
    5120 by 2880); the compress is under it, 6.0 and 6.6 ms, at the lane's last ratchet. The ratchet's
    `landscape 3456x2234` row is too tight and fails about one quiet run in three. Round 17 has
    both.
  - `VisualizerTests` held the GPU lock 11 to 15 s against its 8 s budget in three runs on a
    loaded Mac after round 16, and 8 s at a lower load. Round 17 times it on a quiet Mac.
  - A riff that turns on beat 3 reads sure and wrong, slow tracks with open hats double
    wrongly, 6/8 reads as four, and the meter's confidence is not calibrated (ADR 0274); a drop
    the plan fired while the player was idle counts as fired, and a deep map arriving between
    a letter change and its section's start leaves that section's look unchanged.
- **How slices are tested** (the owner, 2026-12-11). A slice about how the picture looks exits
  on before and after stills at moments its brief names beforehand (track, time, what should
  be visible), passed by the orchestrator or a reviewer and not by its builder, with one test
  that the feature reaches the renderer through every stage that can override it; it gets no
  numeric test of its look. Corpus numbers stay as measurements: one pass a slice, where the
  decision is made. A slice of logic keeps a test per behaviour, and mutation checks are for
  those. A slice that changes a shader or a steer kernel lands only after the soak tests of the
  suites it touches pass on `mbp2021` (`./scripts/remote --start mbp2021 ./scripts/test --filter
  '^VisualizerTests\.<Suite>'`), started when its review starts so neither waits on the other:
  on 2026-12-12 the mingle's first commit landed with a soak test it broke, found after landing
  and bisected there for 35 minutes. Every other slice's soak runs on `mbp2021` after it lands,
  blocking nothing, and a red one is decided at once. One slice per builder; review rounds per slice are counted.
  On 2026-12-12 the owner approved two loosenings. A director test that pinned one seed to
  assert what the director picks becomes a share test: the claim holds on a stated share of
  many seeds, so a change in picks does not break it. Performance no longer holds a feature
  slice: the lane measures it, the ratchet's tolerance widens to 0.2 ms, and the savings are
  collected in the performance passes. Exact-match requirements stay. The orchestrator also
  gives a visual slice one round of stills (an effect that does not read lands at its default
  or is dropped), has reviews fix only crashes, bad state and wrong results, and asks the owner
  to look at the running app at each part's end.
- **Reduce Motion:** the visualizer does not read it and will not (the owner, on 2026-12-11:
  motion is the whole point of the visualizer). It is not a gap to close.
- **The owner's fourteenth note** (from testing the build; word for word in
  `specs/organic-shapes-spec.md`) adds a slice after the framing fix, **the form as a body**, in
  this order:
  1. Find where hard-edged spheres come from, measure how often one is on screen over the
     corpus, and bound it; they are wanted sometimes, not often.
  2. Edge hardness as a range drawn per showing, soft to hard.
  3. Place: a defined shape is not always dead centre, and stays mostly in frame.
  4. One motion: a form and the field around it never move as two layers. The older formations
     (lattice, sheets, rings, columns) get their organic treatment here, the centred lattice
     emblem first.
  5. To explore, each judged on stills and a clip before it is kept: a form that drifts, bounces
     and squashes like a soft body; several bands inside a sphere; tracers that escape a hard
     boundary.
  The coil family follows it.
- **The owner's fifteenth note:** at a big drop the picture often zooms in until it is an even
  field of particles, which has no impact. A drop must land dense and aggressive: the zoom is
  brief and returns, the flock compresses with it, or the drop cuts to a dense, hard look. This
  is part of 99v-a's drop treatment (`specs/99v-A-spec.md`), measured on the corpus's drops first.
- **Order changed:** 99v-a (the director on bars, phrases, builds and drops) starts as soon as the
  deep map lands and the half-tempo bars on tracks 27 and 28 are fixed. It is director work and
  runs beside the organic slices, which wait on the GPU.

**Older progress.** The three blocks from 2026-12-10 ("Where the run stands", "Progress since that
paragraph" and "Progress since that list") moved to
[plan-archive.md](plan-archive.md#99-a-particle-visualizer-finished-parts) on 2026-12-11, word for
word. What still holds from them:

- The orchestrator's notes, the owner's words and the reviews are under
  `/Users/dylanfisher/projects/music-player/.build/orchestrator/` (`specs/`, `round1/`, `refs/`,
  `research/`), and a new session starts from this section and that folder.
- **Organic, not drawn** (the owner, on 2026-12-10, in eleven notes kept word for word in
  `specs/organic-shapes-spec.md`): a drawn helix or ball reads as a diagram. Shapes are force
  fields that particles gather into, gestural and emergent, with crisp full-field takeovers and
  inside views, and no pixel blur.
- **The owner's marks are ideas, never a bar or a test** (the owner's words); the notes on them
  are `round1/reading-*-marks.md`.
- **Depth before breadth:** every later part builds on 99u's legibility and 99u2. 99x and the
  rest of 99y stay deferred until after the performance passes, because they don't improve the
  picture.

**How the rest is run** (the owner, on 2026-12-10). At most three builders at once on the primary
Mac, one of them using the GPU; soak and performance runs go to `mbp2021`. `mbp2021` is never idle:
a standing performance lane runs there round after round, and its backlog and figures are in
`/Users/dylanfisher/projects/music-player/.build/orchestrator/perf-lane/`, so a new lane agent can
take over from them. A lane round gets its own independent review only when it changes state that
lasts across frames, adds a fallback path, or changes the ratchet's fixture, tolerance or keep rule.
A change that stays inside one frame, with the picture digest identical, the default tests passing
and the keep rule met, lands on the orchestrator's reading of the diff. A builder's slice that adds
work for every particle (a shader pass, a kernel term, a new buffer read) gets the lane's ratchet
rows on `mbp2021` while its review runs, not after: on 2026-12-12 the HDR accents' cost turned up
after review and sent 99t6 slice 1 back, which then ran 166 minutes. One review at the end of
each part covers the lane's commits that had none. A builder takes one slice the size of a commit,
with a test or stills as its exit, and it is reviewed before the next. A slice lands only on
`./scripts/check --changed` passing on a quiet Mac, and the full gate runs at the end of each part.
This section is brought up to date at the end of each part, and the orchestrator starts a new
session there. The owner runs `./scripts/dev` from the main checkout, so every builder and reviewer
works in a worktree of its own.

**Prune as you go.** A part may add a feature only if it also fixes or cuts a weak one. Each
spec names what it fixes or cuts, and the part's Result says what went.

**Performance, three ways** (the owner, on 2026-12-10: "no optimization is too small if it gets
us better overall FPS"). The goal is 120 fps at 120 Hz, full screen, HDR, on the primary Mac's
XDR display. Every experiment, pass and ratchet is judged on the slow frames as well as the
mean (the owner, on 2026-12-10): the 95th-percentile frame, the worst frame, and the count of
frames over 8.33 ms. A frame over budget is a dropped frame whatever the mean says, and a
change that lowers the mean and worsens the worst frame is not a gain.

- **A parallel lane on `mbp2021`**, running while the parts above are built, so it doesn't
  contend with the builders' tests and quality renders for the primary Mac's GPU. Its baseline
  is one fixed matrix of worst-case scenes at the display's native resolution, timed pass by
  pass (steer, draw, trails, tone, present, and the per-frame CPU path). Each experiment is
  measured alone against that baseline and kept only above a set gain. A ratchet test holds
  the frame time: a later change that gives time back fails it. The M1 Max is slower than the
  primary Mac, so a gain there is a gain here, and the budget is checked on the primary Mac
  before a change lands.
- **A comprehensive pass at the end**, in addition to the lane: several agents fan out to find
  where the time goes (steer, draw, trails and tone passes, the per-frame CPU path, memory
  bandwidth, presentation and frame pacing), the orchestrator writes the plan from what they
  find, and it is built, measured and reviewed like any other part.
- **A second comprehensive pass after the first**, a distinct step and a repeat of the whole
  process (identify, plan, review, build, measure) by agents in a fresh context that have not
  read the first pass's findings or plan, only the code and the numbers as they then stand, so
  that it finds what the first missed.

**Where to look first, and how to measure** (from research on 2026-12-10, read against
Apple's documentation and WWDC sessions; sources in ADR 0251's next amendment). The lane and
the passes start from this list, each still measured alone and kept only above the set gain.
Gains marked unknown are unknown.

- **Fix the baseline before any experiment.**
  - Per-pass times come from `MTLCounterSampleBuffer` timestamps on each pass of the one
    real command buffer. Today each pass is timed on a command buffer of its own, which
    removes the overlap: ADR 0251's pass columns sum to about 5.3 ms of a 6.87 ms frame.
    Apple Silicon samples at stage boundaries and the Intel GPUs between commands, so the
    timing has both branches.
  - `FlockPerfTests` is offscreen and sees no present, no compositor and no pacing. On
    screen, the Metal HUD's log (`MTL_HUD_ENABLED`, `MTL_HUD_LOG_ENABLED`) gives each
    frame's present interval and GPU time, and Instruments' Metal System Trace gives
    bandwidth, partial renders and compression warnings. "Present" is in the list of timed
    passes above and nothing measures it yet.
  - The matrix adds the scenes where the tile path is off (trails on, the lens on, the
    scene cap on, sprites, mid-takeover), which ADR 0251 measured at 14 to 22 ms at 2
    million and which are the real worst cases; the display's native size; full screen
    against a window; the stats label on and off; a release build for the CPU times.
  - Name the numbers: the target display's resolution and that it runs at 120 Hz (ADR 0251
    says 5120 by 2880, this plan says XDR), the ratchet's threshold and percentile, the
    set gain, and the run-to-run noise they are read against. Add a visualizer GPU row to
    Performance budgets. 8.33 ms is the GPU's budget only if the frame goes direct to the
    display.
  - "A gain there is a gain here" doesn't hold for bandwidth: ADR 0251's own finding was a
    buffer missing the M1 Max's cache. A gain on `mbp2021` is confirmed on the primary Mac
    before it is kept, as the lane already says for the budget.
- **Experiments, most promising first.**
  1. **Direct to display.** Full screen with an opaque layer and nothing over it skips the
     compositor's copy, which ADR 0251 blames for missed frames at 5K. The stats label and
     the still image view sit over the layer and its opacity is never set; whether they
     force compositing is to be read off the HUD. No risk; first.
  2. **Halve the tile output.** `tileRaster` writes every pixel of an rgba16Float texture
     (118 MB at 5K) that the tone pass reads back, and a texture a shader writes isn't
     compressed. Try RG11B10Float or RGB9E5Float. Risk: banding on faint single-pixel
     particles; `OnePixelTests` judges.
  3. **The compute splat again.** ADR 0251 measured 1.5 to 0.7 ms and about 1.5 ms off the
     frame, and dropped it because the calm haze needed retuning. It is the largest
     measured gain here; retune the haze under a quality round.
  4. **`tileLines` merged into the steer pass**, saving a dispatch over 2 million and a
     second read of 112 MB. Under about 0.5 ms, and it may go the other way; measure both.
  5. **Half precision** in the steer and tile kernels where positions aren't involved, and
     fewer threadgroup atomics in `addTileLines`.
  6. **A 32-bit drawable** (bgr10a2 with PQ). It may cost more than it saves.
  7. **Pacing.** `CAMetalDisplayLink` behind `#available(macOS 14)`, `MTKView` kept below;
     the animation stepped by the display's target time, not the callback's;
     `present(afterMinimumDuration:)`. Fewer missed frames, no GPU time.
  8. **A guard that keeps the tiles.** The scene cap turns the tile path off, so as a guard
     it likely makes the worst case worse. Shrink the drawable and let the display scale
     instead, for the worst scenes only, since it gives up the one crisp pixel.
  9. **A 3D texture for the grid**, halving the steer pass's samples. Medium risk.
- **Not worth trying:** MetalFX (spatial wants a clean, anti-aliased picture; temporal needs
  depth and motion vectors), rasterization rate maps (render passes only; the tile path is
  compute) and memoryless targets (every target is read later).
- **The 2015 Mac** always takes the drawn path, and macOS 12 has neither
  `CAMetalDisplayLink` nor MetalFX. Whether RGB9E5Float can be rendered to on its GPUs
  wasn't confirmed.

**Quality rounds** (the owner, on 2026-12-10, from a review of this plan). Builders pass
numeric tests, and most Results say "not known: how it looks". Nothing judges the picture, so
more parts don't make it better. Once 99t5 has built the renders, a round runs after every part,
and rounds repeat after the last part until the stop rule. A round:

1. Renders the corpus (99t5): for each track the timeline, the scorecard, the contact sheet and
   the motion strips, on the primary Mac under the GPU lock.
2. Critics, one agent per two or three tracks, look at the sheets and strips (the Read tool
   shows a PNG) against the rubric in ADR 0273: does each shape read, is there a focal point
   and some dark, can a change in the picture be tied to a change in the music, do two tracks
   look unlike each other, and plain defects (a white frame, a blob, a still model, banding, a
   jump). Each finding names the track, the time, the still and what is wrong. They read no
   code and no earlier round's findings.
3. A second agent tries to refute each finding from the same stills. Only confirmed ones go on.
4. The orchestrator picks the top three to five by how much of the corpus they touch, writes a
   spec for each, and builders fix them, as any part is built.
5. Re-renders the tracks the fixes touch. A judge sees each before and after pair in a random
   order, not told which is new, and says which is better and why.
6. A fix lands only if the judge prefers it and no scorecard figure leaves its band on any
   track. A fix that fails is reverted, not tuned in place, and the Result says so.

The round's Result lists the findings, what landed, what was reverted and the scorecard's
change. The stop rule: two rounds running whose top confirmed finding the orchestrator and the
judge both call minor.

**The owner's eye.** Agents left alone tune toward a generic picture. Each round also writes
about ten short clips (99t5's video) of its weakest and strongest moments into one folder with
an index. The owner marks each keep, kill or more of this, with a line of why where they want.
The marks are added to the rubric as text, and the kept stills become the critics' reference
of what good looks like. A round never waits for the marks: it takes whatever is there when
it starts, and the list of unmarked clips goes in Waiting on the owner.

**What the rounds can and can't see** (from research on 2026-12-10; sources in ADR 0273 and
under 99t5). The loop above measures less than it claims in three places, and each has a
numeric replacement, which 99t5 builds.

- **Critics judge stills, and only what a still shows.** Models that read images are weak on
  fine and overlapping detail, on counting, and on the order of frames in a strip, and a
  strip at 8 frames a second can't show a strobe at all. Critics are no longer asked about
  strobing or flicker, whether motion is smooth, whether a change follows the music (they
  hear nothing), counts, banding on a reduced sheet, or whether two tracks look alike: the
  scorecard answers those. They keep: does the shape read, the focal point and the dark, a
  white frame, a blob. They get the full stills at no more than about 1456 px on the long
  edge, not only the sheet, and score each point on a fixed scale with "cannot tell" allowed.
- **The judge votes in both orders.** One judge shown one pair in a random order is close to
  a biased coin when the two differ little, which a fix's before and after do. Each pair goes
  to fresh agents in both orders, three votes an order. The new one wins only with a
  majority in both orders; anything else is a tie, and a tie doesn't land. Every round also
  judges pairs that are the same picture twice and pairs with a planted defect, and reports
  how often the judge flips. The pair is the same seed and the same moments.
- **The noise floor first.** The same build rendered twice, and with two seeds, gives how
  far each scorecard figure and each verdict moves with nothing changed. Bands and wins are
  read against that.
- **The refuter shares the critic's blind spots.** It removes noise, not what neither can
  see. So the stop rule also needs every scorecard figure in its band and no flicker
  without a cause, not only two rounds of minor findings.
- **The owner's marks are pictures, and they are checked.** Kept and killed stills go to the
  critics as images, both kinds. Each round reports how often the judge agrees with the
  owner's marks on clips it wasn't shown. Until that passes a bar on 30 to 50 marks, a
  judge's win lands only with the scorecard also better. A round fails if the corpus's
  tracks grow more alike (the scorecard's least distance between two tracks falls).

**The build's own upkeep** (the owner, on 2026-12-10). Phase 99 has run about 30 parts with no
retrospective, and Results stopped giving costs around 99p.

- **A retrospective every three parts**, as the [Retrospective](#retrospective) section says
  for phases; in phase 99 a part or a quality round counts as one. Each has a budget to land
  its top one or two changes to a script, a brief or this plan before the next part starts.
- **Every Result gives its cost again**: each subagent's tokens, tool calls and wall time, and
  the wall time spent in tests and in renders, so the retrospective has figures.
- **A fix goes to the agent that built the part**, with its context, not to a new one
  (13 to 25 minutes a round in the 2026-11-08 retrospective). One review, then a check of the
  fixes; a second full review only where the first found something severe.
- **GPU work has two lanes and no more**: the primary Mac under the GPU lock, and `mbp2021`
  through 99t4's script. Director-side parts need neither once 99t4 has split the module.

The owner asked, on 2026-12-09, for each part to be built by a Sonnet subagent, and on
2026-12-10 changed that to Opus for building and reviewing (whatever the plan's step 2 says).
Each part is specified in writing by the orchestrator before it is built, in parts small enough
for one builder. Every builder and
reviewer reads these rules, which the code already follows but nowhere states:

These are rules the code already follows but doesn't state in one place. The reviews of 99r and
99s found a breach of one of them each time. Break one only if your spec says so, and then say
so in the ADR.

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

Rules 12 to 16 are new, from a review of this plan on 2026-12-10. The code doesn't follow them
yet: 99u2 builds what they need, and every part after it keeps them. They are about what a
viewer can read in the picture, which the rules above don't cover.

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

The finished parts (99a to 99n, 99p to 99t3 and 99z) and every Result paragraph up to 99r2
are in [plan-archive.md](plan-archive.md#99-a-particle-visualizer-finished-parts), unchanged. The
Opus reviews of 99q to 99t3 read them there. What follows is the open work.

- [ ] **99o. A bust in the flock, a spike** (ADR 0254). Skipped for now at the owner's word
      (2026-12-09), so no scan is fetched or bundled. The owner, on 2026-12-09: shapes
      that "represent e.g. faces, statue busts, etc, but in gestural ways that don't
      repeat ... classical roman statues, busts, etc. that look 3d, sometimes looking at it
      from front, back, side, etc. kind of an ode to humans". This phase answers one
      question before any more is built: does a face read in the flock at all, and does a
      gestural drawing of it look like a sketch or like noise? Kept or dropped by the
      owner's eye on stills and a recording; the ADR says which and why.
      - **One scan**: the Smithsonian's plaster bust of Rutherford B. Hayes by Olin Levi
        Warner, 1876 (National Portrait Gallery, NPG.76.27), CC0, 75k vertices. It's a
        19th-century portrait bust, not a Roman one; it stands in until the license of a
        Roman scan is settled. The Scan the World scans of Roman busts are CC BY-NC-SA 4.0
        where a license could be read (the Bust of Marius, Zenodo record 20227306): a point
        cloud made from one would be an adaptation under the same license, and that needs
        the owner's decision before it ships.
      - **The point cloud**: a tool samples the mesh once into about 100,000 points, each
        with its surface normal and how sharply the surface bends there, into a small file
        the app bundles. Not a dependency, but a new bundled asset: the owner agrees to it
        before it lands.
      - **A Bust formation**: a share of the particles, set by a parameter, each pulled to
        a point of the cloud, as the other formations pull to theirs; the rest flock on, so
        the bust emerges from the flock and leaves into it. The bust turns slowly and the
        camera sees it from the front, the side and the back in turn.
      - **Gestural**: the particles go only to the points where the surface bends sharply
        (the brow, the nose, the lips, the hair, the edge of the bust) and to the
        silhouette from where the camera stands, so it reads as strokes rather than a
        filled surface, and the drawing changes as the bust turns. A different subset of
        points each time it forms, so no two showings match.
      - **Not in this phase**: procedural heads, more scans, a morph between busts, the
        director bringing the bust in by the music, a bust tied to the voice. Each waits on
        the answer.
      - Checked at 1 and 2 million particles, in mono and in the hues, with and without
        trails: stills from the front, the side and the back, a recording, and the GPU's
        time against the field without the bust (budget: under 0.5 ms more at 2 million).
      - **From the research, 2026-12-10: a Roman scan under CC0 exists.** The Musée
        Saint-Raymond in Toulouse publishes its Roman busts on its own Sketchfab account as
        "CC0 Public Domain". First choice: the Buste de Septime Sévère, marble, 195-200, Inv.
        Ra 66 a, 125,481 vertices
        (sketchfab.com/3d-models/buste-de-septime-severe-b6509b567aad4e99b6c555ff7302a852),
        a full bust with shoulders and drapery. Alternates: the same museum's Marc Aurèle,
        Auguste and Trajan; the Rijksmuseum van Oudheden's "Julius Caesar?" and Germanicus;
        the Cleveland Museum of Art's Claudia Octavia (1925.943) and Vespasian (1929.998),
        all CC0 in Sketchfab's license field. Ruled out: the British Museum's (CC BY-NC-SA),
        Cleveland's older uploads (the field says CC BY), the Uffizi's (not downloadable),
        and re-uploads on Zenodo, whose labels contradict their descriptions. Not verified:
        the file format of the original upload (a download needs a free login), and SMK's
        Roman casts on MyMiniFactory. CC0 asks nothing, so the owner's license decision
        above falls away for these; the bundled asset still needs the owner's yes. Record
        beside the asset and in the ADR: the object, the museum, the inventory number, "3D
        scan by IMA Solutions", CC0 1.0, the URL and the date fetched. The Hayes bust is no
        longer needed.
      - **Which points, from the research** (line-drawing work: Ohtake et al. 2004, DeCarlo
        et al. 2003, Cole et al. 2008; named from memory by the researcher, to be read
        before building). Stored per point: the normal, the two principal curvatures and one
        principal direction, with the curvature smoothed over a few scales so the marble's
        scan noise doesn't read as speckle. Ridges and valleys from those give the brow, the
        nose, the lips and the hair from any side. At run time: the outline, where the
        normal is square to the view, and suggestive contours, where the curvature along the
        view crosses zero, which are what make a face read from the front, where the outline
        says little.
- [ ] **99t4. Faster loops: the director's own module, per-test timing, a second GPU lane**
      (ADR 0272). The owner, on 2026-12-10. No change to the picture. The test tooling already
      runs only affected targets, skips `.soak` in `--changed`, locks the GPU across worktrees
      and caches the pipelines; these are what it lacks.
      - **The director's own module.** Any change under `Sources/Features/Visualizer` reruns
        all of `VisualizerTests` (453 tests) behind the GPU lock. 15 of the feature's 83 files
        import Metal, MetalKit, AppKit or QuartzCore, and 17 of the 49 test files import Metal.
        The rest (the director, the song plan, the looks, the orchestrator, the colorist, the
        camera's plan, the events, the tuning registry and its values) move to a module of
        their own with no Metal and no AppKit, and their tests to a target of its own, which
        takes no GPU lock and runs beside other worktrees. `Visualizer` imports it. A move
        only: no behavior, no renames beyond what the split needs, `docs/map.md` and the
        architecture check updated. 99u2, 99v and 99v2 are nearly all director-side, so it
        comes before them. It waits until Wave 1 and the review fixes are committed.
        Measured, before and after: `./scripts/check --changed` wall time for a change to
        `Director.swift`, and for one to `FlockShaders.swift`.
      - **Per-test timing and a budget.** `.build/test-durations` holds a figure per target.
        `scripts/test` also records each test's time for the Metal targets, and prints the ten
        slowest. A GPU test that isn't `.soak` stays under 2 s on a quiet machine; a slower one
        is made smaller (fewer particles, fewer steps, one renderer shared by a serialized
        suite) or tagged `.soak` with the reason. The check fails when the GPU target's
        `--changed` time passes its recorded figure (36 s on 2026-12-09) by more than a
        quarter, measured holding the lock so contention doesn't count.
      - **A script for `mbp2021`.** `scripts/remote <host> <command…>` syncs the worktree to a
        folder of its own on the host (rsync, without `.build`), runs the command there under
        that host's GPU lock, and copies named outputs under `.build/` back. `mbp2021` has the
        Xcode in `.xcode-version` (27.2) and a checkout. The performance lane and a second
        render lane use it; no agent writes its own ssh and rsync lines. Reading music stays
        on the primary Mac: the host gets 99t5's cached features, never a music file.
      - Tested: the module's tests pass with no Metal linked; the timing file has a line per
        test; the budget fails on a planted slow test; `scripts/remote` on a stand-in host
        (`localhost`) syncs, runs and copies back.
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99t4-t5-status.md`,
        covering 99t4 and 99t5; 99t4's own: §1 under 99t4; shared: §2 to 9 and the review addendum):
        built in substance; the box waits on the orchestrator. The module is
        `Sources/Core/Choreography`, not in `Sources/Features`, and `VisualizerTests`' budget is 8 s
        since the move, not 36 s. Left: no budget covers `ChoreographyTests` (56 s, which sets a
        director change's 70 s), so add a CPU budget or split the three director tests over 15 s; no
        budget line for `mbp2021` or the 2015 Mac; nothing checks the 2 s rule for a GPU test.
        `mbp2021` is verified as macOS 27.2, Xcode 27.2, M1 Max.
- [ ] **99t5. The eyes: a corpus, cached features, sheets, strips, clips and a scorecard**
      (ADR 0273). The owner, on 2026-12-10. What the quality rounds read. It moves the offline
      half of 99y's clip recording here; the live recording stays in 99y.
      - **The corpus.** About 20 tracks: the eight named in this plan so far (the hard
        techno remix, "Breathe", the two ambient tracks, "C U Soon", Caspa's "Louder", the
        Op. 74 quartet, "... Und Mittelspiel") and a dozen more for what they leave out: rock,
        hip-hop, vocal pop, jazz, a live recording, an acid track, drum and bass, a mono or old
        recording, a track under two minutes, two tracks that run into each other. The
        orchestrator proposes the list with paths; the owner confirms it, and that
        confirmation is what allows the copy. Read-only copies go in one folder outside git,
        every watched folder and Caches (the folder of 99h2 was in Caches and is gone), named
        in ADR 0273. A manifest there lists each track, why it is in, and the windows worth
        drawing. A track that is missing fails the run; it is never skipped with a note.
      - **Cached features.** The live analysis of a track at the frame rate, and its song map,
        written once beside the corpus under the file's stamp. A run replays them into the
        director with no decoding. A change to the analysis code makes them stale, by a hash
        of its sources.
      - **Three depths of run**, one command each, results under `.build/visualizer-corpus/`:
        the timeline only (director, no GPU, the whole track, seconds a track); the sheets
        (GPU, only the manifest's windows and the moments the timeline flags: each look's
        start, each shape's showing, each burst, the quietest and loudest stretch, at a
        reduced count that keeps the composition); the full run (the track's whole length at
        2 million, for the scorecard's GPU figures and the clips).
      - **A contact sheet** per track: one still per flagged moment, labelled with the time,
        the look, the lead voices and the section, small enough to read in one image, with
        the full stills beside it. **Motion strips:** 8 consecutive frames an eighth of a
        second apart at each flagged moment, in a row, so a critic can see motion, a jump or
        a strobe from stills.
      - **Clips.** The harness writes a window of frames to a video file with the track's
        audio for that window (AVFoundation, which the owner agreed to for 99y), for the
        owner's marks. Tone-mapped to SDR, and HDR where the writer allows; the ADR says
        which.
      - **The scorecard.** One row per track, each figure with the band it should stay in:
        lit share, white share, the contrast and focus figures, time on shape and the share of
        showings that count, who led each channel and for how long, rule 13's correlation,
        look changes and the longest stretch without one, bursts and comets, the cast, and GPU
        ms mean and worst in the full run. A stored baseline per track; a run prints what
        moved and what left its band. Figures that 99u's Legibility and 99u2 add join it as
        they are built.
      - Tested on generated audio: the features replay to the same timeline as a decode; a
        changed analysis source makes them stale; a missing track fails; the sheet has a still
        for each flagged moment; a strip's frames are consecutive; the scorecard flags a
        planted figure outside its band. Measured: the time of each depth of run over the
        corpus, and the first round's baseline.
      - **Added from the research, 2026-12-10** (see "What the rounds can and can't see").
        - **A test for flicker nobody asked for.** The owner, on 2026-12-10: "i don't care
          about WCAG flash safety. some moments in hard techno might look good flashing.
          what i want to avoid is unintentional strobing and flickering. if a flash is
          intentional that is OK". So a flash is never a fault in itself. On a 64 by 36
          grid of relative luminance read back from every frame of the full run, a flash is
          a pair of opposing changes of 0.10 or more over a share of the cells (the
          measure is WCAG 2.3.1's, used only to find them). Each flash is matched to what
          the director meant at that frame: the strobe, a hit's light, a burst, a comet, a
          jump of the camera, a planned event, or a look that asks for flashing. A flash
          with a cause passes, at any rate. A flash with none is a finding, and a run of
          them (three or more in a second with no cause) fails the run, with the time and
          the cells. A calm track has no strobe and no hits to speak of, so there nearly
          any flash is a finding (rule 6). The director's log names each cause, so the
          match needs no guessing.
        - **A motion curve** m(t), the mean absolute change of luminance between consecutive
          frames on that grid, and from it: the share of the track the picture is stuck (m
          under a floor for more than a few seconds), jumps (m far over its median with no
          director event within 100 ms), and flicker (the share of the mean luminance's
          spectrum between 3 and 30 Hz).
        - **Picture follows music, as a number.** The peak of the cross-correlation of m(t)
          with the analysis's onset curve within ±250 ms and its lag, banded near 0 to 100 ms
          with the picture after the sound; the share of onsets with a motion peak within
          50 ms and the share of motion peaks with an onset; and the same against another
          track's onsets as a null, reporting the margin over it. No published measure of
          this is validated (the nearest, AV-Align, is called the weakest of its kind), so it
          is a band and an alarm, never a target: with the null it can't be won by making
          everything pulse.
        - **Descriptors, banded only against collapse:** colorfulness (Hasler and Süsstrunk;
          take the formula from the paper), luminance entropy, edge density, RMS contrast,
          dark share, left-right mirror correlation, and the offset of the center of light.
          The distance between two tracks' vectors of these, and the least such distance
          over the corpus, is the measure of "two tracks look unlike each other".
        - **Strips:** beside each 8-frame strip, 8 consecutive frames and a small chart of
          m(t) around the moment, so a jump shows.
        - **The noise floor and the judge's controls** are part of the first baseline.
        - **Clips, in two formats**, through `AVAssetWriter`'s pixel buffer pool and a
          `CVMetalTextureCache`, never `getBytes`: SDR as H.264 rendered at headroom 1, on
          every Mac; HDR as HEVC Main10, BT.2020, HLG, 10-bit 4:2:0, the conversion from
          linear light in a shader of our own. HLG is relative to the scene and needs no
          mastering metadata, which fits a picture with a relative headroom better than
          HDR10. The 2015 Mac has no hardware HEVC and encodes in software, slowly, which is
          acceptable offline. The profile's key is a VideoToolbox constant, so the HDR clip
          needs the owner's yes to importing VideoToolbox, or the ADR finds the key another
          way. ProRes 4444 XQ needs macOS 15 and isn't used. The adaptor is deprecated in
          macOS 27 and its replacement needs macOS 26; with a macOS 12 target it stays.
        - Sources: [VLMs are blind](https://arxiv.org/html/2407.06581v4), [Claude's vision
          limits](https://platform.claude.com/docs/en/build-with-claude/vision), [position bias in
          judges](https://arxiv.org/abs/2406.07791), [WCAG
          2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html),
          [AV-Align](https://arxiv.org/pdf/2309.16429), [aesthetic
          statistics](https://pmc.ncbi.nlm.nih.gov/articles/PMC4873502), [personal taste from few
          labels](https://arxiv.org/html/2407.07176v1), [tagging video
          color](https://developer.apple.com/documentation/avfoundation/tagging-media-with-video-color-information).
          Several were read as abstracts or snippets only; the ADR says which.
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99t4-t5-status.md`;
        99t5's own: §1 under 99t5; shared: §2 to 9 and the review addendum): built in substance. The
        manifest is in the repo (`Tests/VisualizerCorpusTests/Fixtures/corpus-manifest.json`) and
        lists 30 tracks, not about 20. Left: `scripts/visualizer-corpus` renders take no GPU lock,
        so they inflate other runs' budgets; the scorecard's seconds to form and its lead, shape and
        cast figures wait on 99u2. The note also audits the retrospective's proposals that weren't
        made.
- [ ] **99t6. HDR highlights: room for accents, a limit on bright area** (amends ADR 0257).
      The owner, on 2026-12-11: the picture uses HDR more cautiously than it did. Since
      32c53661 and b51fea2e, every pixel past the knee rolls off toward `highlightRoom`, 2
      units over the knee, whatever the screen's headroom. On an XDR screen at headroom 8 to 16
      the brightest pixel is therefore about 3 times SDR white. The cap prevents large areas of
      peak white, glare in a dark room, and the panel's own limiter dimming the whole frame.
      But it also holds orbs, hits and lightning to the same top as the dense flock, so they
      bunch up there and stop standing out. The cap is aimed at bright area, not bright pixels,
      so this part handles the two separately. It changes nothing on an SDR screen (headroom at
      or under `sdrHeadroomEnd`).
      - **Accents get their own room** (first). The tone pass adds `orbLight` to the flock's
        light before the roll-off, so both go through one curve. Instead, the flock's light
        rolls off at `highlightRoom` as now, and the orbs' light is added after it, on a curve
        of its own toward `accentRoom`: a new tune, a share of the headroom (start at 0.75),
        never under `highlightRoom`. An orb then reaches past the mass on a screen that has the
        room. Lightning and beat hits are drawn into the scene with the flock. The part finds
        where they get their light and either carries it to the tone pass in a channel of its
        own or leaves it with the mass, and the ADR says which and why.
      - **The room follows the bright area** (second, and only if the corpus still shows
        slabs or a dull peak after the first). `LightCeiling` already counts the share of the
        frame at `nearWhite` each frame and lowers exposure past White Ceiling. It also counts
        the share past a second level, `brightLevel` (start at the knee plus 1), and from it
        sets the frame's highlight room. A frame with little bright area gets up to
        `maxHighlightRoom` (a tune, start at 6); a frame mostly bright gets `highlightRoom`. The
        room is eased the way the ceiling is: down fast, up slow, with a band where it holds,
        so a steady picture never pumps. It reaches the tone pass as a uniform in place of the
        constant. The accents' room is limited by the same budget, so many orbs at once can't
        fill the frame with peak white.
      - Judged on 99t5's renders, before and after in both orders: HDR clips and stills at the
        corpus's flagged moments, the white share and the new bright share at 2 million on the
        scorecard, and offline stills at headroom 1, 2, 4 and 16. The lane times the tone pass
        (mean, p95, worst frame).
      - Tested: at headroom 16 an orb's peak passes the knee plus 2 and the flock's doesn't; at
        headroom 1 the scorecard's figures stay within their noise floor; a frame whose bright
        share is over its limit eases the room down to `highlightRoom`, and a single bright
        frame doesn't move it; the room never passes the headroom.
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99t6-hdr-highlights.md`,
        read at 3aa13895; 4 owner questions). The headroom figures above are off: an XDR screen at
        its 500-nit setting reads about 3.2 (WWDC21 10161), an ordinary Mac backlight up to 2, and
        16 is an iPad figure. So `0.75 * headroom` is under today's cap of 3 at ordinary brightness,
        and accents change only at reduced brightness: `accentRoom` may be better as the headroom
        less a margin. Say its unit: a total peak, capped at the headroom. On an SDR screen the
        orbs' light rolls off with the flock's, fading to the split across `sdrHeadroomEnd`. Count
        the bright share from an HDR render, and add a pixel-equality test at headroom 1. `raster.z`
        is free for an accent channel; the uniform size pin is moving in other worktrees, so add no
        `float4` or read the number at the time. 99x reads the orb loop this item reorders: land
        99t6 first.
- [ ] **99u. Expanded formation library** (ADR 0260).
      Add 14 formations in `FlockFormationShaders.swift` (zero-cost when weight = 0, each with
      shape-aware camera framing hints and GPU shape tests):
      - **Wave 1 (geometric and flowing)**: helix/braid (twist speed from tempo), torus knot
        `(p, q)` retying on phrases, spiral galaxy (arms tighten in builds), pulsing sphere
        (pumps with kick), torus/donut (spin from mids), Möbius strip (slow/calm tracks), and
        tunnel (fly-through speed from drive, paired with inside camera).
      - **Wave 2 (audio-reactive and dynamical)**: cymatics (Chladni nodal lines from melody
        pitch), wave terrain (low-band ripples), spectrum landscape (height from live FFT
        bands), strange attractors (Lorenz, Aizawa, Thomas drifting with intensity), nova
        (burst outward and fall back), rain/fountain (gravity streams, density from onset
        rate), and sub-flocks (3 to 6 chasing/merging swarms, count from arrangement busyness).
      Implementation plan (the orchestrator's spec, 2026-12-09):

      The orchestrator wrote this spec. The plan text is in docs/plan.md ("99u."). It is built in two
      waves, one builder each: wave 1 builds the machinery and the 7 geometric shapes, and wave 2 the
      7 audio-reactive ones on wave 1's machinery.

      **The machinery (wave 1)**

      Today the 4 spring formations are weights in `u.form` (sheets, lattice, rings, columns), and
      `Formation` cases map to them in `LookShape.of`. Adding 14 more weights to the uniform and the
      shader doesn't scale, so the new shapes go through one generic path.

      - **`Formation` gains the 14 cases.** Every existing switch over `Formation` handles them:
        `picks`, `framing`, `hard`, `LookShape.of`, `cameraFraming`, the panel's choice, TuneHelp, and
        `LookDirector`'s weights. The director picks a shape by the track's character, as the plan
        says for each: for example Möbius on slow and calm tracks, tunnel with drive, nova and
        fountain with onsets. Each shape is in the calm set, the hard set or both, on purpose.
      - **Two shape slots.** `LookShape` carries a `ShapeMix`: up to two (kind, variant, weight)
        entries. `mixed(with:_:)` crossfades them: the outgoing shape's weight falls as the incoming
        one rises, keeping the two strongest. The renderer passes them as one float4 of kinds and
        variants and one of weights, plus one float4 of shape parameters (phase, twist, pump, spin)
        that the director sets each frame. Wave 2 adds what it needs (see below).
      - **One shader function, `shapePull(p, id, u)`.** It early-outs when both weights are 0
        (invariant 2). Otherwise, for each slot, a `switch (kind)` gives the particle's target point
        or flow from its own number (a hash of its index, so each particle has a fixed place on the
        shape). It returns a spring toward that point, by the weight, and it works in the frame of
        the formations' axis `u.axis` and spacing, like `formationPull`. Shapes that are flows rather
        than places (attractors, rain) return an acceleration along the flow instead of a spring.
        Put it in a new `FlockFormationShaders.swift` source string, interpolated into `FlockShaders`
        as `SwarmShaders.source` is.
      - **The variant field lets a shape change form without a jump.** A torus knot's (p, q), the
        sphere's lobes and the attractor's type are each a variant. A change of variant on a phrase
        ("retying on phrases") is a crossfade from slot (kind, v1) to slot (kind, v2) over a beat or
        two, through the same two slots.
      - **Framing.** Each new case gets its `cameraFraming`, the rule being down the axis for things
        with a hole (torus, tunnel, rings of the galaxy) and side-on for sheets and terrains. The
        tunnel's look pairs it with the inside camera.
      - **The pull's strength.** The pull follows the Formation Pull panel value and 99r's ambient
        variety looseness, as the old four do, so calm haze loosens a shape the same way.

      **Wave 1 shapes: geometric and flowing**

      1. **Helix or braid:** 2 or 3 strands, the twist's speed from the tempo (one turn per phrase,
         say).
      2. **Torus knot (p, q):** retied on phrases, by the variant crossfade.
      3. **Spiral galaxy:** 2 to 4 arms, wound tighter as a build's intensity rises.
      4. **Pulsing sphere:** a shell whose radius pumps with the kick (the low band's pulse).
      5. **Torus:** spins about its axis at a rate from the mids.
      6. **Möbius strip:** slow, for calm tracks.
      7. **Tunnel:** rings along the axis that scroll toward the camera, fly-through speed from the
         drive, paired with the inside camera.

      **Wave 2: audio-reactive and dynamical**

      On wave 1's machinery, with no new mechanism unless the spec below says so.

      8. **Cymatics:** Chladni nodal lines on a plate square to the axis, `cos(nπx)cos(mπy) −
         cos(mπx)cos(nπy) = 0`. The particle is pulled down the gradient of f². n and m come from the
         melody's pitch class and octave (`Melody`), and a change of note crossfades the modes as a
         variant.
      9. **Wave terrain:** a height field over a plane, rippled by the low band.
      10. **Spectrum landscape:** a height field whose rows are the live bands. This needs the bands
          in the shader: add one small array of float4s (8 to 16 band levels, smoothed) to the
          uniforms or a buffer, filled from what `LiveAnalysis` already gives the director.
      11. **Strange attractors:** Lorenz, Aizawa and Thomas as variants. The particle follows the
          attractor's vector field, scaled into the bounding sphere, at a speed set by the intensity.
          It is a flow, not a spring.
      12. **Nova:** a shell that bursts outward and falls back, the radius driven by a CPU-side timer
          started on an onset or accent. It must respect invariant 3, so it is the shape's own
          motion and not a `FlockEvents` burst.
      13. **Rain or fountain:** streams under gravity along the axis, their density from the onset
          rate. A particle that leaves the bottom re-enters at the top (or the fountain's mouth). That
          is a respawn, which the draw path already skips as a jump.
      14. **Sub-flocks:** 3 to 6 centres that chase and merge. The CPU moves them; the uniform carries
          up to 6 centres (float4 each), and a particle belongs to one by its own number. How many
          there are comes from how busy the arrangement is (onset rate, active layers from 99s's
          `ElementLayers`).

      **Wave 2, amended 2026-12-10 (from a review of this plan)**

      - **Cymatics takes its note from a driver that holds up.** `Melody` held a drone's C on
        "Breathe" and its palette is off by default (99j), so a plate driven by it would sit on
        one mode. The mode follows the lead pitched voice (rule 12): the struck notes when the
        piano is confident, the `SynthMotifTracker`'s motif when it is, `Melody` last. With none
        confident the modes change on phrases, seeded.
      - **Nova must not look like a burst.** Say in the spec what the eye sees that a
        `FlockEvents` burst doesn't show (the fall back to the shell, a repeat on each accent),
        and compare stills of both. Cut it if they read the same.
      - **Sub-flocks must not look like Species Life** (99t). The same check: named centres that
        chase and merge against a matrix of species. Cut it, or fold it into the species, if
        they read the same.
      - **Spectrum landscape is the owner's call.** It is the one shape that is a plain spectrum
        display. Build it last, and show the owner a clip before the director may pick it.

      **Legibility (both waves, added 2026-12-10; wave 1's second review checks it)**

      The shape test below shows that particles arrive at a shape. These show that a viewer can
      read it (rule 16). Wave 1 is built and doesn't do these yet.

      - **A share holds the shape, the rest flock.** Every particle pinned to a thin surface
        stacks to white at 2 million, the light ceiling dims the frame, and the picture looks
        like a still model. A Shape Share value (the director moves it) sets how many particles
        take a place on the shape. The rest flock around and through it.
      - **A crossfade erodes and grows.** Two weighted springs put each particle at the mean of
        its two places, so the middle of a crossfade is a blob. Each particle switches from the
        outgoing slot to the incoming one at its own moment, by its own number, eased over a
        short time of its own, so one shape thins while the other fills in.
      - **A cue for depth.** A torus knot or a Möbius strip drawn as flat additive points reads
        as a tangle or a ring. Each shape gives its surface normal or tangent with its place.
        A particle on the shape is lit by how it faces the camera, brighter at the rim, and
        moves along the surface, so the twist and the crossings show. Light and motion of the
        particles only (rule 1).
      - **Tested as seen.** For each shape, from its framing camera: the lit pixels against the
        shape's own silhouette drawn from its formula (overlap over a bound), and the holes
        dark (the torus's centre, the tunnel's bore, between a knot's strands: their light
        under a share of the shape's). Mid-crossfade, the frame's lit cells match one shape or
        the other better than a blob at the centre. The white share with a shape at weight 1 at
        2 million stays under the ceiling without the exposure coming down.
      - **Time on shape.** `FlockTrackTests` reports, for each showing of a shape, the seconds
        it was formed (the shape test's distance under its bound) with a steady camera, before
        a burst, a takeover, a macro-event, a cut or a change of look broke it. A showing under
        about 8 beats doesn't count as shown. The director holds a shape long enough to count.
      - **Views that read.** Each shape lists a few views it reads from (elevation, side and
        distance), with `cameraFraming`'s as the first. 99v2's jumps pick among them.

      **Tests and measures (both waves)**

      - **A GPU shape test for each shape:** start from noise, step N frames at weight 1, and check
        that the mean distance to the shape falls below a bound.
      - **The audio drives are wired:** the helix's twist follows the tempo, the sphere pumps on a
        kick, the cymatics mode follows the note, the landscape follows the bands, and so on.
      - **The crossfade is smooth:** a change of variant or shape has no per-frame jump in the mean
        particle position past a bound.
      - **Zero cost when unused:** GPU ms with no shape is unchanged at 2M, measured.
      - **GPU ms at 1M and 2M** for each wave's heaviest shape.
      - **The director picks them:** over 200 seeds of calm and hard characters, each new shape is
        picked at least once in its intended world and never in the other.
      - `FlockTrackTests` on the hard track and "Breathe": which shapes the director chose and when.
      **Legibility, amended from the research (2026-12-10)**

      What is known of reading a shape from points with no occlusion: motion is the strongest
      cue (dots on a turning surface are told from noise in well under a second), fog and
      color by depth add little alone, and nothing published tests rim light under additive
      blending. Sources at the end. Changes to the section above:

      - **Even places.** `shapePull` places particles by independent hashes
        (`fract(number * k)`), which clump like noise, and by angle, not by area: the torus's
        inner side is about twice as dense as its outer, and the knot is even in its
        parameter, not along its length. Places come from a low-discrepancy sequence (R2) of
        the particle's index, mapped evenly by area or by arc length. Check first that the
        particle's number keeps its bits: if it is a raw index up to 2 million,
        `fract(number * 1091.3)` has none left in a 32-bit float.
      - **Light by density, with the share.** Each on-shape particle's light is divided by
        the share times the count over the shape's projected area, one uniform a shape, so 2
        million on a thin surface don't stack to white.
      - **The crossfade is a wipe, not a scatter.** Particles switching at random moments
        show two shapes at half density, one over the other. The moment each switches comes
        mostly from where it is (along the axis or the shape's own parameter) with a little
        of its own number, and each one's own switch is short against the whole fade.
      - **The depth cue changes: no brighter rim.** An evenly covered additive surface is
        already brightest at its rim, since the light in a pixel goes as 1 over how squarely
        the surface faces the eye, so a rim boost adds light where it whites out. Instead:
        flatten the rim (the light times a mix toward how squarely it faces), light from off
        the camera's axis so the near and far faces differ, and a mild dimming with
        distance, which also stops a turning see-through shape from flipping front to back.
        The normal is worked out in the steer pass and handed to the draw pass as one value.
        Motion along the surface stays, as the main cue.
      - **Views that turn.** Looking straight down the axis of a torus or a tunnel gives the
        best outline and no depth, since its spin is then in the plane of the screen. The
        views that read are 30° to 45° off the axis, or carry a slow orbit. "A steady camera"
        in Time on shape means no jump; a slow turn is allowed and wanted. A shape's spin of
        up to 1.3 rad/s at loud mids may be too fast to read: test it and cap it.
      - **Tested in depth too.** Overlap with the outline is flat: a ring passes as a torus.
        Add the frame's change under a small orbit, or the light of the near half against
        the far half. "Holes dark" is measured against the on-shape light only, since the
        free share flies through the hole. The tests are built first, as the harness the
        fixes are measured with.
      - **Time on shape, two figures.** A viewer knows a formed, turning shape in under a
        second; forming is what takes time. Report the seconds to form apart from the
        seconds formed. The 8 beats stand as the floor for a showing.
      - **Wave 2.** Attractors: the density goes as 1 over the speed, so slow parts go white
        and fast lobes thin; steer the velocity toward the flow (`a = k(s·f(p) − v)`), even
        the speed out partly, and keep the step small. Cymatics: particles stall at the
        plate's still points as well as on its lines, so add a jitter by the plate's motion
        there, as sand gets; `m == n` gives no figure; lines hold little, so it takes the
        lowest share. Terrains: random points side-on read as haze; snap one coordinate to
        rows so ridgelines show.
      - **Order:** the tests; even places, light by density and Shape Share; the wipe; the
        normal, the light and the views; time on shape and the director's hold.
      - Sources: [Hildreth et al. 1995](https://www.vis.caltech.edu/documents/9341/hildreth_95_v35_p117.pdf)
        (read in full), [3D scatterplots and depth cues](https://arxiv.org/abs/2406.06146),
        [attractors on the GPU](https://rreusser.github.io/notebooks/strange-attractors-in-webgpu),
        [Chladni figures](https://github.com/luciopaiva/chladni). The rim, the wipe and the
        terrain rows are the researcher's reasoning, not published results.
- [x] **99u2. A lead voice, one meaning for pitch, a cast for each track, a focal point**
      (ADR 0271). Result: done; one lead per channel, cast, focus hold, swing held under the
      lead; reports on three tracks; place glide, melody flicks and layer orbs remain weak. From a review of this plan on 2026-12-10, at the owner's word. It builds what
      rules 12 to 15 need, over the drivers that exist, before 99v and 99w add more.
      - **What is wrong today.** `Direction.baseHue` is the panel's hue plus a constant drift,
        a wander and the hue jumps, then pulled to the key's hue, then to the timbre's warmth
        (`Colorist.Frame.pulled`). The chord bends the palettes, the element layers recolour
        up to 12% of the particles, and the melody palette has a hue of its own. Each is
        diluted by the others, so none can be seen. 99v adds the riff's pitch class and 99w
        the voice. The orbs' arrangement and the formation's axis and twist are headed the
        same way.
      - **`LeadVoice`.** A value type in the director. Each driver reports a confidence (the
        key, the timbre, `Melody`, `PianoKeys`, `ElementLayers`, the `SynthMotifTracker`'s
        motif; later the riff and the voice). For each channel (hue, shape parameters and
        axis, orb arrangement, place in the frame) it names one lead and gives every driver a
        share, 1 for the lead and 0 for the rest, eased. It chooses at a section's start, and
        between sections only when the lead's confidence falls under a floor. With no driver
        confident the channel is the director's own, as now. The log says who leads what.
      - **The hue first.** The key gives the track's home hue (see the cast). The pulls of
        `Colorist` and the melody's hue go through the lead's share and are no longer applied
        one after another. The constant turn of `hueTurns` and the wander act only while no
        driver leads the hue.
      - **Owned values stop wandering** (rule 13): `ParameterOrchestrator` and the director's
        wanderers take a per-value hold, which `LeadVoice` sets for the values a lead drives.
      - **`PitchMap`** (rule 14): one definition of pitch to a place and pitch class to a hue.
        The piano's low-left to high-right and `Melody`'s order of fifths are what exists, so
        they are the mapping unless the owner picks another. `PianoKeys` and `Melody` read it.
        99v's `MelodyPath` and riff, 99w's voice and 99u's cymatics will.
      - **`TrackCast`** (rule 15): drawn at the track's start from its seed and character, or
        from the map when there is one: 3 or 4 formations (at least one field and one shape),
        2 palettes, one camera family, the home hue. `LookDirector` picks inside it. A planned
        peak may reach outside it once. The log names the cast. Look choices held in the panel
        still win.
      - **A focal point.** The calm target of 0.8 of the frame lit pushes toward an even
        field, which 99i3's stills showed. Beside the lit share and the contrast figure, a
        focus figure from the same 32 by 18 cells: the share of the frame's light in its
        brightest tenth of cells, and the share of cells that are dark. The director holds
        both inside a band by look: a calm field keeps some dark and one brighter region, and
        a shape is the brighter region. Charted in the timeline.
      - Tested: with two confident drivers, only the lead moves the hue, and the other's share
        is 0; a handover has no jump; an owned value follows its driver and not the seed; the
        piano and the melody give one place and one hue for one note; 200 seeds of one
        character give casts that differ, each with a field and a shape, and the looks picked
        over a 10-minute track stay inside the cast; the focus figure holds in its band on a
        calm and a hard signal. `FlockTrackTests` on "C U Soon", "Breathe" and the hard track:
        who led each channel and for how long, the cast, and the focus figure over the track.
      - **Amended from the research, 2026-12-10.** What studies of matching sound to sight
        support, and what they don't (sources at the end; most were read as abstracts):
        - **Pitch is height.** High pitch goes with high up, small and bright, automatically
          and without training; left to right is weaker and mostly a musician's. Today
          `PianoKeys.place` puts pitch across the frame and scatters the height by
          `sin(key * 2.399963)`, so a higher note can sit lower. `PitchMap`'s place rises
          with pitch, keeps low-left to high-right as its second axis (a rising diagonal),
          and the scatter becomes a small jitter or depth. `PitchMap` also gives a lightness
          and a size from the pitch's height: higher is lighter and smaller. Tested: the
          place's height, the lightness and the size are each monotone in the key.
        - **Pitch class to hue is a convention.** No mapping of key or note to color holds
          outside synesthetes, who disagree with each other. The order of fifths stays,
          because near keys get near hues, and it stops being a panel choice between two
          orders (rule 14). The ADR says it carries no meaning a viewer will read.
        - **The home hue comes from the mood, then the key.** What listeners agree on is by
          way of emotion: faster and major go with lighter, more saturated, yellower colors,
          slower and minor with darker and bluer, and louder, punchier music with more
          saturated and redder. So the mode and the tempo set the arc the home hue is in
          (warm or cool) and its lightness, the energy sets the saturation, and the key and
          the seed place the hue inside the arc so two tracks of one character differ. The
          two palettes are the home and a contrast for the peaks. `KeyHue.hue` gives a minor
          key its relative major's hue, which removes the mode: it keeps it. `Colorist`
          takes a bright, thin sound toward blue, and the evidence, which is thin, leans the
          other way (harsh and loud toward red and yellow): judge both by eye before
          keeping either. Tested: over 200 seeds a fast major character's home hues fall in
          the warm arc and a slow minor one's in the cool; saturation is monotone in energy.
        - **The focus figure is three numbers** from the 32 by 18 cells: the Gini index of
          the cells' light (the one measure of concentration that doesn't change with scale
          or with the number of cells; "the brightest tenth" was one point on its curve),
          the dark share as specified, and how compact the light is, the share within a
          fixed radius of the brightest cell after a 3 by 3 blur, since Gini doesn't know
          where the light is. Tested: an even field gives 0, one lit cell near 1, doubling
          the light changes nothing, and clumped and scattered cells with one histogram
          differ only in compactness. The calm target of 0.8 of the frame lit fights any
          focus band and comes down.
        - **Confidences are put on one scale.** The key's is a correlation and the melody's a
          ratio, so "the most confident" compares unlike numbers. Each driver's confidence is
          calibrated to one meaning, or the lead is chosen by a fixed order with a floor
          each; the ADR says which.
        - **One channel at a time follows the fast events.** The evidence for rule 12 is
          indirect: by synchrony, viewers bind about one thing at a time, more at slow
          rates. So of the four channels, only one at a time follows onsets; the others
          move slowly.
        - **In six steps:** `PitchMap` with the height; the focus figures, measured and
          charted only; `LeadVoice` on the hue with rule 13's holds; `TrackCast` and the
          home hue; the director holding the focus in its band; `LeadVoice` on the other
          three channels. The first two are independent and change no behavior.
        - Sources: [Evans and Treisman 2010](https://pmc.ncbi.nlm.nih.gov/articles/PMC2920420),
          [Spence 2011](https://www.doi.org/10.3758/S13414-010-0073-7), [Palmer et al.
          2013](https://pmc.ncbi.nlm.nih.gov/articles/PMC3670360), [Whiteford et al.
          2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC6240980) (read in full), [Hurley and
          Rickard on sparsity](https://ar5iv.arxiv.org/html/0811.4706) (read in full), [Van der Burg
          et al. 2013](https://pmc.ncbi.nlm.nih.gov/articles/PMC4476285).
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99u2-lead-voice.md`,
        read at a9598a51). `Melody.Order` and `Tune.melodyOrder` go, and `Melody.hue` and
        `KeyHue.hue` call `PitchMap`. The scatter becomes depth only, or a jitter under half a
        semitone's height, or the monotone test breaks. Pitch to height and to size are founded
        (Evans and Treisman 2010); pitch to lightness rests on Marks and Spence alone, so
        `PitchMap`'s lightness stays behind a tune at 0. The slow-rate clause of rule 12 is Wilbiks
        and Dyson 2016, not Van der Burg. One `FocusFigure`, from `OccupancyCount` live and
        `LightGrid` offline, replaces `LightGrid.focus`, and the corpus baseline is re-recorded. Add
        a slice 0, `LeadVoice` returning shares that nothing reads, so step 3 is reviewed as a
        refactor; `LeadVoice` on the hue then changes the default picture. `Driver` is one table
        that 99v-c and 99w add rows to. Rule 12's "most confident" or "a fixed order with a floor":
        the ADR picks one. A voice driver's floor assumes 12 to 15% false alarms (Lee, Choi and Nam
        2018).
- [ ] **99u3. Mingling two looks in one flock** (ADR 0281; the spec, with the owner's words,
      is `/Users/dylanfisher/projects/music-player/.build/orchestrator/specs/99u3-mingle-spec.md`).
      The owner, on 2026-12-11: "at least for neutral music and when it isn't a clear boundary
      from the director, can we stretch out transition longer and play with the emergent
      behavior that would happen mixing them"; "the key is they need to allow flocking
      together, so particles and swap between them"; it must never look like "one set of
      particles is a completely separate drawing". After trying a prototype: "i do think this
      is worthwhile to implement … the director should be able to control the length, side
      change, loosen, switch time etc and dynamically change these like the rest of the
      parameters to match the music and vibe." It builds after the director answers the sound
      layers, which is in the same director files, and beside no other steer-kernel slice.
      - **What a mingle is:** a change of look that marks no boundary gives each particle a
        side, the old look or the new, from its own phase on a triangle wave. The share on the
        new side follows the blend and every particle keeps crossing both ways. Only a
        particle's own forces follow its side (pace, orb spin and attraction, flow pull, the
        older formations' pulls, the shape's weight), as ratios to the blend, so the flock's
        mean is the blend. Alignment and cohesion read the one density grid: one flock.
      - **The prototype** is branch `proto/look-mingle` (commits 267128e3 and a4c8ef28 on
        5985e5ad), the starting point and not for landing as it is: it has no tests, its
        shader has never compiled in a test run, the N key always mingles, and its panel
        group sits first. The owner's values there: length 8 bars, side change 2 bars,
        loosening 0.4 at the middle, switch time 0.12.
      - **Slice 1, the mingle made real:** the prototype's pieces with tests, the shader
        compiled in the GPU tests, N back to its one-beat change unless the director would
        mingle, the panel group in its place. Section starts, drops, bursts, takeovers and
        hard-music cuts keep their quick changes; a mingle holds off other phrase changes.
      - **Slice 2, the director sets it from the music:** length, side change, loosening and
        switch time are rows in `ParameterOrchestrator.specs` (ADR 0267), the panel's value
        the centre. Starting ranges, judged on stills and not defended: calm 16 to 32 bars
        with a side change of 4 to 8 bars, taking over the drift's 30 s crossfade; neutral
        about the prototype's; hard 1 to 4 bars with sides changing on the beat or the bar,
        replacing some phrase cuts and adding none. The side change quickens through a build
        and the length stretches in a breakdown. Length is read once, when a mingle starts;
        the others move live.
      - **Slice 3, against mud in a long mingle,** each tried as an option and kept only if
        the stills earn it: sides that hold between downbeats and cross as a wave on a beat,
        bar or phrase; sides decided by place, a front that grows through the flock with
        crossing at the seam; shapes as ADR 0276's field forms while a mingle runs. If one
        works, the loosening goes.
      - **Fixes or cuts:** the wipe's drawn look on the changes that mingle, and on calm
        tracks the drift's plain crossfade.
      - **Exit:** logic tests that fail without the change (the ranges by character and
        section, which changes mingle on calm, neutral and hard tracks and with the panel at
        0, no phrase change during a mingle, the sides' forces averaging to the blend, length
        read once); one wiring test that a mingle and its live values reach `FlockUniforms`
        through `makeUniforms`; stills at 25, 50 and 75% of a mingle on a calm, a neutral and
        a hard corpus track, between a shape and a free flock and between two shapes, named
        in the brief and passed by a reviewer: one flock or a separate drawing, and is the
        middle mud. Worst frames and p95 on `mbp2021`, and the 2015 MacBook Pro's budget,
        since two shapes are up for up to 32 bars. A clip of each character's mingle for the
        owner.
- [ ] **99v0. Understanding a track: at once, then deeply, then as a score** (ADR 0274). The
      owner, on 2026-12-10: "a distinct step for focusing on refining director behavior:
      overall shape and song structure ahead of time, making sure we identify the first part
      of a song after changing tracks immediately to get useful visual cues, then understand
      the rest of the song once processed. i want to really be smart and push the idea of
      understanding a track. this could mean so many different things depending on intensity,
      genre, etc." It comes before 99v's part 2, which wires cues from the map this step
      makes. Parts a to c are in `Core/Analysis` with no GPU, so they build beside GPU parts.

      **What is known today, read from the code.** `SongMap` holds, at 10 frames a second,
      the intensity, level, low bands and onset rate; a beat grid; sections; peak stretches;
      and a `SongCharacter` of four numbers (calm, hardness, drops, pace). `SectionFinder`
      puts a boundary where the 16 bands and the onset density, averaged over 6 s on each
      side, differ most, and names a section intro, build, breakdown, drop, main or outro
      from its intensity. That is a dance track's vocabulary. The map holds no harmony, no
      bars or downbeats, no measure of what repeats beyond `returnOf`, no layers, no voice,
      no stereo. The key, the layers, the struck notes, the motif and the voice are heard
      live only, so the director learns of each a second or two after it starts. The map is
      made when its track starts playing (`SongSource.map` on the track's path): 1 to 8 s for
      ten minutes of FLAC, during which the director is live, its character from the tags
      and then the sound over 12 to 40 s, its tempo locking only once a kick enters.

      **From the research** (sources in ADR 0274). Structure analysis has three families:
      novelty (a checkerboard kernel along the diagonal of a self-similarity matrix),
      homogeneity (clustering frames into states) and repetition (stripes off the diagonal).
      Novelty from local features alone is noisy; the methods that hold up add repetition
      over the whole track, on beat- or bar-synchronous features. For dance music the cues
      that mark a transition are the energy's novelty, the count of drum onsets and the
      timbre, and a drop is told from a fake one by the energy after it against the build
      before it. All of it is spectra, matrices and clustering, which Accelerate does: no
      model, no new dependency. Amended 2026-12-11: Apple's Music Understanding framework
      now does much of this on macOS 27, and the owner chose to measure it next (99v0c2).

      - [ ] **99v0a. The reading sheet and the owner's marks.** Built first, so every later
            part can be judged. For each corpus track one image: its spectrogram over the
            whole length, and under it, on the same time axis, the map's intensity, beats
            and bars, sections with their labels, events, layers, and the director's plan
            (looks, lead voices, bursts, camera). A critic agent reads it as a picture: a
            boundary the spectrogram shows and the map lacks, a section named wrongly, a
            burst where nothing changes. And an M key in the visualizer window: the owner
            taps it while listening wherever they hear the music change, and the times go to
            a marks file beside the corpus, the track's ground truth. Reported per track: the
            share of marks with a boundary or event within a bar, and the boundaries and big
            gestures with no mark near.
      - [ ] **99v0b. Knowing a track before and as it starts.** Four sources, each replacing
            the last as it arrives, eased (rule 4), each with a confidence:
            - **The prior, at 0 s:** the tags (genre, styles, year, a tempo tag where the
              index holds one), and the stored maps of the same album's and artist's other
              tracks, whose character and tempo are the best guess for this one.
            - **The map made ahead:** the app maps the next track or two of the queue while
              the current one plays, at utility priority, and keeps them, so most changes of
              track have the whole map at their first frame. A track played before has its
              stored map, as now.
            - **The sketch, in a fraction of a second,** for a track that arrives unmapped
              (a double-click, a skip): decode its first 30 s or so and short windows spread
              over the rest of the file by seeking, which gives the opening's character and
              tempo, whether it starts cold or fades in, and a coarse outline of the whole
              (where it is loudest, where it thins, how it ends) before the full map is
              done. Measure it on a local file and on the slow simulated NAS, with a budget
              row for each.
            - **The opening read, live:** the first 2, 5 and 10 s as heard. The beat clock
              is seeded with the prior's or the sketch's tempo, so it locks within two beats
              of a kick and not after several bars. The opening look is drawn from the prior
              and commits as the evidence arrives, once and with hysteresis: it never flips
              back and forth in the first half minute.
            Measured on the corpus against the full map as the truth: seconds to the right
            character, seconds to a tempo lock, the reversals of look in the first 30 s, and
            how far the sketch's outline is from the map's. Tested on generated audio: each
            source's handover has no jump; a wrong prior is overruled within a bound; a
            sketch of a track with a quiet opening and a loud body says so.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v0b-knowing-a-track-as-it-starts.md`,
              read at a9598a51). Only the beat clock jumps when a map arrives (`BeatClock.follow`
              sets beats, phase and length at once); `Intensity` and the character already ease, so
              the eased handover is the clock's alone. The index holds genre, styles, year, `bpm`
              and `key`; only genre and styles reach the director. `mapFile` gives its first part
              only after the whole decode, so the sketch is the only early reading. The prefetch
              follows the player's order (repeat, shuffle), one track at a time, cancelled when the
              next track changes and never while the current map is being made, and on macOS 27 it
              budgets Music Understanding's 11 s per 10 minutes. The map store is keyed by path and
              shared by every worktree's dev build: bump `analysisRevision` with any analysis
              change. A tempo lock has a target on the 11 corpus tracks with a first-part grid; on
              the rest the right answer is no lock. Measure by handing the map over at a time other
              than frame 1 (`DirectorTimeline`). ADR: amends 0274.
      - [ ] **99v0c. The deep map.** `SongMap` grows, each item with a confidence, the
            director using only what is sure. The current map still arrives first, and
            the rest follows as it is computed, so nothing waits. A budget row for the whole.
            - **Bars and form in time:** the downbeat and the bar's length (3, 4, 6 beats),
              half and double time settled, the phrase's length found and not taken as 16
              beats, and a tempo curve for music that drifts or breathes.
            - **Harmony:** chroma by the beat; the key and where it changes; how often the
              chord changes.
            - **What repeats:** a self-similarity matrix of bar-synchronous chroma, timbre
              and rhythm; boundaries from novelty at two scales confirmed by repetition;
              sections clustered and lettered (A, B, A′, C) beside their kinds; the refrain
              (the cluster that returns most, at the highest intensity); a hierarchy of
              sections, phrases and bars.
            - **Layers over time:** `ElementLayers`, `AccentTracker`, `SynthMotifTracker`,
              `StruckNotes` and `VocalDetector` run over the whole file, giving for each
              bar which of kick, bass, hats, pad, lead, piano and voice are present, with
              each entrance and exit as an event on its beat, and the stereo width.
            - **Rhythm by section:** four on the floor, a breakbeat, half time, swing, no
              pulse; and for bass music the rate of the bass's wobble.
            - **Tension:** a riser (the centroid or a noise band climbing), a roll (the
              gaps between hits halving), a filter sweep (the low bands emptying), the
              rest before a drop, and a drop checked against what follows it, so a fake
              one is named a fake.
            - **Single moments:** a stop, a fill, the largest hit, the quietest point, a
              key change, a tempo change, the last chord, where a fade begins, applause.
            - **The shape of the whole:** its loudness range, and one of a few arcs (a
              ramp, an arch, terraces, a plateau, a drone, through-composed), with where
              the peak is.
            - **Surprise:** for each bar, how far it is from what the track has done so
              far, so the director keeps its largest gestures for what is new.
            Tested on generated audio with known bars, keys, forms, entrances, risers and a
            fake drop. Reported on the corpus through 99v0a's sheets and marks.
            - **Amended 2026-12-10, from the owner: the bass and named rhythms of breaks and
              bass music.** Each has a confidence, as the items above do, and 99v0d's breaks
              and bass reading uses them.
              - **Layers over time** also names the kind of bass: a Reese (detuned saws, read
                as the low band's level beating a few times a second, out of time with the
                beat), a wobble (the same beating locked to the tempo, whose rate the rhythm
                item gives), and an 808 (a pitched sub tail after each kick, sliding down).
              - **Rhythm by section** tells a breakbeat from programmed drums by its ghost
                notes, its snares off the backbeat and its hits on most 16ths, and names a few
                patterns by their onsets on the bar: dembow and tresillo (the bar split 3+3+2)
                and 2-step (a kick that skips beats 2 and 4, over swung hats).
              - **Left out: naming the break a track samples** (the Amen, Think, Apache).
                Producers chop, re-pitch and layer a break, so matching its hits is unreliable,
                and the director needs how the drums move, not where they came from.
              - **Tested** on generated audio: a detuned-saw bass, a tempo-locked wobble and a
                sliding 808 each named; each pattern found, with and without swing; and a
                chopped break whose kicks fall off the beat, to check how far `BeatGrid`'s
                confidence drops, since it fits the low onsets to one steady tempo.
            - **Amended 2026-12-10, from the owner: pulsing, joins, space, and tracks to
              test them on.**
              - **Corpus tracks for what the corpus lacks.** Of the 21 tracks only Caspa's
                "Louder" and Goldie's "Inner City Life" are breaks and bass music, so the
                items above, and these, would ship unmeasured on real music. The owner
                confirmed, `scripts/visualizer-corpus copy` copies them and the manifest says
                why each is in: Burial's "Archangel" (2-step, vinyl crackle, a large reverb),
                Ed Rush & Optical's "Mystery Machine" (a Reese bass), Daft Punk's "One More
                Time" (sidechain pumping), Kaito's "Release Your Body" (trance; its gated pad
                is unverified), Basic Channel's "Quadrant Dub I" (a long reverb tail),
                "Fabriclive 82" tracks 2 and 3 (a drum and bass mix cut into tracks, so a
                join between them), and Richie Hawtin's "DE9: Closer to the Edit" tracks 3 to
                6 (a techno mix cut into tracks: three joins in 4.6 minutes, one track of
                29 s). Left out: a DJ mix stored as one file. Excision's 92-minute
                "Shambhala 2009" would double a full timeline's wall time, which the longest
                track sets, and cutting it to its joins would make the copy write a new file
                where it only copies; the generated one-file mix with two tempos tests that
                case. The library has no reggaeton and almost no trap, so dembow and the 808
                are tested on generated audio only unless the owner adds a track.
              - **Volume pulsing in time with the beat**, one measure for a family: each
                band's level folded over the beat, giving the depth, the rate in beats and
                which bands duck. Sidechain pumping (the pads and bass ducking under each
                kick), a trance gate (a pad chopped on the 16ths), a tremolo (one band's
                steady wobble) and the wobble above are each a reading of it. 99w's voice
                detector reads it too, since a tremolo passes its cues.
              - **Joins and mixes.** Rule 4 resets every per-track state on a track change.
                Where the music runs on across the change (a segue, as Floyd's "The Happiest
                Days of Our Lives" runs into "Another Brick in the Wall, Part 2", or a
                gapless album), the director keeps the look, the flock and the beat clock and
                treats the join as a section boundary. A join is told from the last second
                of one track and the first of the next: no silence, the level and the bands
                close, the tempo the same. The map ahead (99v0b) can read it before the
                change. A DJ mix stored as one file is the opposite: many tempos and songs in
                one track, so the tempo curve marks each change and the sections follow it.
                99v0d gains a way of reading a mix.
              - **Texture and space.** Reverb, read as how slowly hits decay against the
                track's own dry hits, so a dry mix and a cavernous one differ in haze, spread
                and the camera's distance. Lo-fi grain, read as a steady noise floor with
                clicks between the notes (vinyl crackle, tape hiss). Dissonance, read as the
                roughness of close partials, a tension cue beside the riser and the roll.
              - **Tested** on generated audio: a pad ducked under a kick, a gated pad and a
                tremolo tone each named with their rate; two generated tracks that run into
                each other kept as one look, and the same pair with a gap reset; a one-file
                mix with two tempos marked at the change; a click ordered dry and through a
                long reverb told apart; crackle added under a clean track found; and a
                consonant and a dissonant chord ordered.
              - **Where the new tracks start, 2026-12-10.** `BeatGrid` reads both "Fabriclive
                82" tracks at 87.5 BPM, half their tempo. 175 is inside its 70 to 180 range,
                but it fits only the low onsets, and a drum and bass kick falls on 1 and the
                "and" of 2, so nothing on the low band says the beat is twice as fast; the
                snare on 2 and 4 is in the mids, which it doesn't read. "Archangel" gets no
                grid (2-step swing), and "One More Time" reads 122.9 BPM at a confidence of
                0.34. So bars and form need the snare's onsets beside the kick's to settle
                half and double time, and the map keeps both: the tempo, and a half-time
                feel against it, which 99v0d's breaks and bass reading uses. Each of these
                three is a corpus check for the items above.
      - [ ] **99v0c2. Apple's Music Understanding beside the deep map.** The owner, on
            2026-12-11: start here, before any trained model of our own. Music Understanding
            is a macOS 27 framework ([WWDC26 session 253](https://developer.apple.com/videos/play/wwdc2026/253/))
            that analyzes a whole file on the device, with no model for us to ship, and gives:
            - **Rhythm:** beat and bar times, and the tempo.
            - **Key:** the key over time, as ranges.
            - **Structure:** sections, segments and phrases, nested, with no names.
            - **Pace:** how fast the music feels, over time.
            - **Instrument activity:** for each instrument (drums, bass and vocals among
              them), where it plays and a 0 to 1 activity over time.
            - **Loudness:** integrated, momentary and short-term, in LUFS.
            It has no stems, no chords and no section names, and from live audio it gives
            loudness only, so it serves the map made ahead and never the live analysis.
            Apple publishes no accuracy figures. Read from the SDK before building: the
            lowest macOS, whether it needs Apple silicon, and which unit it runs on (if it is
            the GPU, the timing is measured while the visualizer draws).

            **Where it runs.** macOS 27 only: `mbp2021` (27.2) now, and `mbp2026` once the
            owner updates it (26.7.3 on 2026-12-11); never the 2015 MacBook Pro. Xcode 27.2,
            the pinned toolchain, already builds against its SDK.

            **An enhancement, never a requirement** (the owner, on 2026-12-11). The deep map
            stays whole on every macOS, from 12 up, and keeps being improved: it is what
            older systems get, less precise. On macOS 27 Music Understanding refines it,
            giving the director surer beats, bars, boundaries and layers to act on, and so
            finer control. Every use is behind `#available`. Nothing in the director needs
            it: each item it refines already has a deep map value, and the director reads
            the item, not where it came from. Both paths are tested: the director over a map
            with only the deep map's values, and over one with Music Understanding's too.

            **In three steps:**
            - **Measure.** `./scripts/visualizer-corpus understanding [id…]`, read-only,
              writing under `.build/visualizer-corpus/<id>/`: the framework's results as
              JSON (they are `Codable`), and the reading sheet with its beats, bars,
              sections, segments, phrases, key and instrument activity drawn under the deep
              map's. Reported per track: where its beats and bars agree with `BeatGrid` and
              the deep map's bars, and the tracks where it finds a grid and ours doesn't;
              its boundaries' hits within a bar beside the deep map's, against the marks
              read as ideas as in 99v0a; its vocals activity beside `VocalDetector` on the
              passages 99w2 marks; and seconds a track on `mbp2021`.
            - **Adopt where it reads better.** Each value it gives becomes a second source
              for that deep map item, with its own confidence, kept in the stored map under
              the analysis revision. Where the corpus shows it reads a kind of track better,
              the director takes its value on macOS 27; elsewhere the deep map's. Its
              instrument activity is the first per-bar layer of drums, bass and voice the
              map has from a model, and may be all the stem separation the director needs.
              Tests of the code that reads its results use recorded JSON; a test that calls
              the framework skips below macOS 27 and never reads a real library.
            - **Then what it lacks, each asked for first as a new dependency.** Notes and
              pitch from basic-pitch, which ships as Core ML; and stem separation only if
              instrument activity falls short. That starts as a two-day spike with a Core
              ML conversion someone else has made (HTDemucs or Mini-BS-RoFormer), on
              `cpuAndNeuralEngine` so it never takes the GPU the visualizer draws on, and
              stops unless most of it runs on the Neural Engine and a four-minute track
              takes under about 30 s on `mbp2021`. What is playing, by name, is 99v0c3.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v0c2-music-understanding.md`,
              read at a9598a51, with a probe run on `mbp2021`). macOS 27 runs on Apple silicon only,
              so Intel is moot. Weak linking needs no flags behind `#available` and `#if canImport`.
              Instrument activity is four, vocal, drum, bass and other, at 20 Hz; loudness adds the
              peak; pace is events a minute, not a 0 to 1 level; the key's tonic spells black keys
              two ways. It gives no confidence for key, structure, beats or instruments, so each
              confidence is derived (agreement with the deep map, activity level, a grid's fit). The
              note's addendum has the JSON shape for the `Codable` mirror types (`CMTime` as epoch,
              flags, timescale and value; ignore the private `structurePredictions`). A test skips
              below macOS 27 the repo's way: `#available` in the body or `.enabled(if:)`. Its
              accuracy on the corpus is in `.build/visualizer-corpus/understanding.md`.
      - [ ] **99v0c3. `SoundAnalysis`: what is playing, named.** The owner, on 2026-12-11,
            asked for it beside Music Understanding. Its built-in classifier
            (`SNClassifySoundRequest(classifierIdentifier: .version1)`) is on macOS 12, so
            unlike 99v0c2 it reaches every Mac the app runs on. It takes a window of 0.5 to
            15 s (3 s by default) and scores 303 labels at once; read from the framework on
            `mbp2026`, the ones music uses:
            - **Voice:** singing, choir_singing, rapping, humming, whistling, yodeling,
              speech.
            - **Instruments:** piano, electric_piano, synthesizer, hammond_organ, organ,
              electric_guitar, acoustic_guitar, bass_guitar, double_bass, drum_kit,
              bass_drum, snare_drum, hi_hat, cymbal, tabla, violin_fiddle, cello,
              orchestra, brass_instrument, saxophone, flute, harp, sitar, steelpan,
              vibraphone, marimba_xylophone, timpani, gong, theremin, among others.
            - **A room and a crowd:** applause, cheering, crowd, booing, laughter.
            - **Field sounds:** rain, thunder, sea_waves, wind, bird, fire_crackle.
            - **Others:** disc_scratching, silence.
            Music Understanding times things: its bars, sections and per-instrument
            activity curves. `SoundAnalysis` names things, a few seconds at a time. Together
            they give:
            - **The deep map's layers per bar with names:** a curve saying a layer enters
              on a downbeat, and a label saying it is a piano, a synthesizer or a guitar,
              for 99u2's `TrackCast` and `LeadVoice` and the colors each instrument takes.
            - **99v0d's reading by kind:** orchestra, strings and timpani point to the
              classical reading; saxophone, double bass and applause to the jazz and live
              one; a single piano to the solo-instrument one; synthesizer and drum kit to
              the dance ones. It sits beside the tags and the deep map as one more source
              with a confidence.
            - **The deep map's single moments:** applause, a crowd, a spoken interlude, a
              scratch, field sounds on an ambient track, each a moment the director can
              leave alone or answer.
            - **The voice:** below macOS 27 it gates the 99w3 detector over the file ahead,
              if 99w2's gate fails there; on macOS 27 it is a second opinion beside Music
              Understanding's vocals activity.
            Run over the file ahead, in the library pass and the map made ahead, at a 1 s
            hop, and stored compactly: a fixed list of about 40 of the labels above, each in
            8 bits a second. Its accuracy on full mixes isn't published, nor its cost, so it
            is first measured in the same corpus command as 99v0c2, with the labels drawn on
            the reading sheet: the labels against the tracks' known instruments, seconds a
            track on `mbp2026`, `mbp2021` and the 2015 MacBook Pro. If it is too slow there,
            the 2015 Mac goes without, an enhancement as 99v0c2 is: every item it adds
            already has a deep map value, and the director runs without it.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v0c3-soundanalysis.md`,
              read at a9598a51, with a probe run here and on the 2015 Mac). No `#available` at all;
              the labels are the same on macOS 12 (316 in the model, 13 hidden, no `male_singing`),
              and scores are independent per label. Defaults are 3 s and 0.5 overlap, read at run
              time. Feed it as a stream from `mapFile`'s mono, since the file analyzer hears channel
              0 only; callbacks are synchronous on the calling thread; the tail shorter than a
              window gets no result. Cost: 0.45 s for 4 minutes here and 3.1 s on the 2015 Mac, so
              that Mac doesn't go without. There are no genre labels: a kind is inferred from
              instruments. Store `music` and the note's longer instrument list; 40 bytes a second
              triples the stored map, so raise the cache with it. The note splits ownership with
              99v0c2.
      - [ ] **99v0c4. The song, as the director sees it, in the tuning panel.** The owner, on
            2026-12-11, relayed by another session: "a timeline in the visualizer tuner where
            the EQ and other timeline is, that gives a more zoomed out overview of the song
            architecture as the director sees it: upcoming drops, changes, etc."; "see which
            of the beat detections is going on, and if the Apple Neural Engine is being used";
            and "see the results of the Music Understanding and SoundAnalysis, in addition to
            the new strip." It follows the layers' events reaching the director, which it
            draws. Five slices:
            - **A song strip** under the panel's charts (`TuningCharts.swift` is the
              neighbour), the whole track from the director's `SongPlan`: sections by kind
              and intensity, the intensity curve, drops and arrivals with their rank, build
              and stop, a fake drop marked as one, phrase ticks where the deep map's bars are
              sure, the fade out, a playhead, and the lead window before the next event. It
              is drawn once a plan into a cached image, so a refresh moves only the playhead,
              and nothing runs while the panel is closed.
            - **Lanes under it** on the same time axis for the analyzers' results: voice,
              drums and bass with the reader each came from, and their events. A layer that
              is absent is drawn absent, never as zero. Whatever 99v0c2 and 99v0c3 add later
              (a second grid, bars, sections, named labels) gets a lane or a row of ticks.
            - **A beat-source line** in the readouts: what drives the count and the phrases
              (the live beat clock, locked or searching, with its tempo; the map's grid with
              its confidence; the deep map's bars), and both tempos where they disagree.
            - **Analyzer status:** which reader gave this track's layers, and whether the
              analysis is done or running, with its seconds. Apple gives no way to ask which
              compute unit a system framework used, so there is no live Neural Engine light:
              which unit Music Understanding and `SoundAnalysis` run on is measured once and
              recorded in an ADR.
            - **A look line** in the readouts. The owner, on 2026-12-11: "i also want to
              make the tuning panel always show the current look and when a new look
              transitions in, and the transition time while the look transition is in
              progress". The current look by name, when it arrived and what brought it; while
              a transition runs, the look leaving, the look arriving, the kind of transition
              and elapsed of total; a mark on the strip where the look arrived. A mingle
              (99u3) becomes one more kind.
            The strip's layout (time to x, markers, an absent layer) is a pure model with
            tests, with one wiring test; how it looks exits on stills of the panel.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v0c4-song-strip.md`,
              read at 333b0cd1; 5 owner questions). The strip (slice A) is built, uncommitted, in
              worktree `agent-a3b81c9d80bcc2f01` with ADR 0280: land it first. The lanes, the beat
              source and the status don't exist. "After the director reads the layers" is looser
              than it says: `LayerEvents` and `SongMap.layers` are in, but on this branch a freshly
              mapped track never delivers its layers to the render loop until the
              director-and-layers worktree lands, so read `SongFollower.map`, not `plan.map`. The
              panel's header is fixed outside the scroll view, and the strip and lanes add about 150
              pt, which leaves the scrolling sections no room at the 360 pt minimum. Status needs no
              new plumbing: it comes from the map's shape and stage times in `SongFollower`, with
              two `package` accessors; seconds can only be elapsed since the track was asked for. A
              lane tells absent, silent, pending and failed apart. No API names the compute unit, so
              the Neural Engine figure is the owner's measurement with Instruments. Costs nothing
              with the panel closed.
      - [ ] **99v0d. Reading by kind.** What there is to understand depends on the music, so
            a `TrackReading` picks one or a mix of a few ways to read a track, from its
            character and the deep map, with a confidence, and falls back to the general one:
            - **Four-on-the-floor dance:** the grid, phrases of 16 and 32 bars, layers
              entering and leaving, builds and drops.
            - **Breaks and bass (drum and bass, dubstep, trap):** half time against the
              tempo, the drop and its rest, the bass's wobble.
            - **Ambient and drone:** no grid. Texture and harmony drifting over minutes,
              swells, and rare events that each matter.
            - **Songs (rock, pop, hip-hop):** verse, refrain and bridge by repetition,
              where the voice is, a solo.
            - **Acoustic and classical:** dynamics from very quiet to very loud, phrases
              ended by breath or silence, a tempo that breathes, families of instruments
              entering.
            - **Jazz and live recordings:** who is soloing, swing, applause left alone.
            - **A solo instrument (the piano of "C U Soon"):** notes, register, phrases.
            Each names its own sections, what counts as an event and which values matter,
            in one table, so a new way of reading is a row. Tested: each corpus track gets
            the reading the manifest expects; a mixed track gets a mix; an unknown one the
            general reading.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v0d-reading-by-kind.md`,
              read at ba57b327). The reading comes from the tags, the character and the deep map,
              then 99v0c's layers and 99v0c3's labels as they land, each with a confidence; a row
              whose sources aren't built starts with what the deep map has. On the corpus, 13 of 30
              tracks have no bars and read `noPulse` throughout, every rock song (11, 12, 20, 21)
              and 02 among them, so "no bars and `noPulse`" can't mean ambient. `fourOnTheFloor`
              leads on two tracks only (24, and 06, which is dubstep), `drone` on none, and a wide
              loudness range doesn't mark classical. Write the tests after reading the note's
              per-track table; the manifest gains an `expectedReading` for each of the 30 tracks.
              Consider 99v0c3's labels before the deep-map source: only they tell 11 and 12 from 03
              and 04. No corpus track is in 6/8.
      - [ ] **99v0e. The score.** `SongPlan` becomes the whole song laid out before it
            plays, from the deep map and the reading:
            - a role for each section in the arc, and a look from the track's cast, a
              return bringing its look back changed a little;
            - the lead voice of each channel planned per section from the layers (rule
              12), so an entrance changes the picture on its own beat, not a second late;
            - the large gestures budgeted over the song: the few largest go to the moments
              ranked highest by rise and by surprise, and a fake drop gets none;
            - each build prepared from its tension cues, and the ending planned as the
              track ends (a fade, a last chord, a cold stop);
            - the live director reconciled with it: where what is heard disagrees with
              the map, the map's times are nudged or the plan is dropped, and the log says
              which.
            Tested on generated songs: a planned entrance changes the lead within a frame
            of its beat; the largest gesture lands on the highest-ranked moment; a fake
            drop fires nothing; the same seed gives the same score. `FlockTrackTests` over
            the corpus: the score beside the marks.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v0e-the-score.md`,
              read at ba57b327). Looks come from one shared random stream today, so a seek changes
              later looks: draw each section's look from its own stream (`seed ^ salt`, keyed by the
              section's root). Layers aren't in the deep map until the sound layers land: plan the
              lead from them where present, else from the section's reading. The ending uses
              `Moment.fadeStart` (12 tracks) and `lastChord` (none: a hand map only). Outcomes are
              `nudged`, `dropped` and `kept`, and a moment crossed while idle is `skipped`, which
              fixes the idle-fired drop. Key records by section start, not index: deep and plan
              sections differ on 16 of 30 tracks. Letters at `leastLetter` 0.5 mark a return on 3
              sections in the corpus, so take the root from `returnOf` where the letters are unsure,
              or give returns their own floor. Fold slice 6's recall in as the score's return rule.
              Tests add: a seek gives the same look as playing to it; a map arriving mid-song keeps
              every earlier look. The note lists the salts in use.
      - **Understanding rounds.** After 99v0e, and beside the quality rounds: critics read
        the sheets and the owner's marks, a second agent tries to refute each finding, the
        top few are fixed, and the sheets are drawn again. A fix lands only if the marks'
        hit rate rises on the tracks it touches and falls on none. Stop when two rounds
        running find nothing above minor.
- [ ] **99v. Deep song structure, musical cues and acid/synth/drop directing** (ADR 0261).
      - **Recognize repeats (A/B/A/C) and chorus recall**: expose `SongSection.returnOf` from
        `Analysis`, strengthen section-similarity matching for verse/chorus structure (like
        Coolio's "Gangsta's Paradise"), and recall earlier looks on returns with subtle
        progression.
      - **Song-wide arc, section behaviors and richer `prepare`**: hold back particle share,
        orb count, color range and formations early and open them toward `topSection`; give
        each section kind distinct behavior (intro seed/condense, build rising order/trails/
        excitement, pre-drop rest condensation/slowdown as on Caspa's "Louder" amen-break
        rests, drop snap/ripples/split, breakdown haze, outro wave fade); use `prepare` to
        blend order and next formation into the boundary.
      - **Pre-planned high-intensity showcase**: identify peak-intensity stretches in `SongMap`
        ahead of time and unlock rare high-energy sequences (beat-synced comet-explosion runs,
        chain lightning, nova bursts).
      - **Hi-hats and periodic accents**: detect high-frequency percussive hits and repeating
        4/8/16-beat accents in `LiveAnalyzer` / `BeatClock` for subtle-to-pronounced director
        reactions.
      - **Acid synth, 4/4 kick surge and recurring motifs**: track resonant filter sweeps (peak
        frequency, sharpness, modulation rate) for morphing acid basslines (Syntheme's "Easy")
        and surge movement/aggression when a 4/4 kick enters over an acid riff (Syntheme's
        "Blue"); track persistent repeating narrowband synth motifs (peakgabber's "Untitled12"
        ~4-beat change, Dream 2 Science's "Breathe Deep" lead synth) to drive an organic mass
        or orb following frequency and resonance.
      - **Melody as a spatial path**: map the active melody pitch to a 3D moving target chased
        by a subset of particles to trace a visible line through the flock.
      - **A riff that changes every few beats drives a few values all the time.** The owner,
        on 2026-12-09, of Manuel Göttsching's "... Und Mittelspiel"
        (`/Volumes/music/library/Manuel Göttsching/E2–E4/03 ... Und Mittelspiel.flac`): "a
        very repetitive synthesizer that changes every 4 beats ... the pitch of that high
        frequency synthesizer is the driving force and the most interesting element of the
        song". When the `SynthMotifTracker`'s motif is confident, the motif's pitch and its
        changes on its cycle (measured in beats from the beat clock) drive a small set of
        values continuously, eased to the beat. For example: the formation's twist or the
        axis's tilt follows the pitch, a step to a new note nudges the orbs' arrangement, and
        the hue moves with the pitch class. Listening for changes in pitch and tone, not only
        in loudness, is how this track's sections are told apart, so a change in the motif's
        register or timbre also counts as a cue for the director. Tested with `FlockTrackTests`
        on that track: report how often the motif is confident, its detected cycle in beats
        (expected 4), and the range those values move over; they should step at the riff's
        changes and not drift at random.
      - **Amended 2026-12-10 (rules 12 to 15).** The riff, the acid sweep and `MelodyPath` are
        drivers of 99u2's `LeadVoice`, not new sums: each reports a confidence, moves a channel
        only while it leads it, and the values it leads stop wandering. The riff's hue and
        `MelodyPath`'s target read `PitchMap`. The song's arc opens up inside the track's
        cast, and a return brings back a look from the cast. Add to the Göttsching test: while
        the motif leads, the values it drives follow it past rule 13's bound.
      - **Amended from the research, 2026-12-10: the trackers aren't what the bullets
        assume.** Read from the code, though ADR 0261 calls its Part 1 complete:
        - `Melody` is the strongest of 12 pitch classes folded from a 1024-point FFT, which
          must lead for 4 s. A drone wins exactly that, which is why it held one C through
          "Breathe". It has no pitch, no octave and no test that the tune moves.
        - `SynthMotifTracker`'s motif is the strongest held peak, and its confidence is how
          tonal the peak is. It finds no cycle and no pitch per step, which the riff needs.
          Its acid sweep is any prominent partial: a sine lead or a slide reads as a sweep.
        - `AccentTracker` finds no pattern of 4, 8 or 16 beats, and fires on snares, claps
          and sibilants.
        - `BeatClock` locks from low onsets only, so a riff with no kick (the Göttsching
          track) may never have beats to count its cycle in.

        **In three parts.**
        - [ ] **99v-a. Structure and the arc** (the first three bullets above). Needs 99v0c
              and 99v0e, and is built with 99v0e's score where they overlap.
              - **Research, slice 5: builds, stops and fake drops**
                (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v-a-slice5-builds-stops-fake-drops.md`,
                read at 3aa13895; design in `specs/99v-A-design.md`; 3 owner questions). The swirl
                is `orbSpin` and `flowStrength` or `Frame.circling`, not a `SwarmPhysics` drive. A
                build's length is in seconds or felt beats, bars only at a sure meter. A stop at
                confidence 0.5 and 0.5 s holds from the position, not a fired event, and must not
                double `DynamicContrast`'s shock. A fake drop demotes the planned drop and never
                adds an event. On the corpus: 18 builds on 13 tracks, 9.8 to 137 s, so the cap is
                needed; 5 to 7 risers inside one; 7 stops, one before a drop, none on a bar grid; no
                fake drop, so a hand map only. Scale the top speed alone: the renderer already
                clamps the lowest to it.
              - **Research, slice 6: chorus recall**
                (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v-a-slice6-chorus-recall.md`,
                read at 3aa13895; 4 owner questions). `returnOf` is already `package` and the
                letters exist; what is left is recalling a look on a returning section, not on a
                drop, where the previous letter differs. At `leastLetter` 0.5 that fires on 3
                sections in the corpus: give recall its own floor (0.2 to 0.3) or count letters and
                `returnOf` agreeing. The arc is only a cap on showpiece formations through
                `LookDirector`'s avoided list, with no orb or hue changes. 99v0e's note folds this
                slice into the score; if it is built first, keep it to two slices. ADR 0274 says the
                director reads `returnOf` today, which is wrong.
        - [ ] **99v-b. The trackers**, in `Core/Analysis`, with no GPU, each taking one
              hop's spectrum so 99v0c runs the same code over a whole file. In this order:
              - **A melody that follows the tune.** Salience by harmonic summation
                (Salamon and Gómez): from `StruckNotes`' 4096-point spectrum, the 30 or so
                strongest peaks, their frequencies corrected, summed with about 8 weighted
                harmonics into 10-cent bins from 55 Hz to 1.76 kHz, after an equal-loudness
                weighting, which is what keeps the bass out; peaks joined into contours. A
                slow mean of each bin's salience (10 to 30 s) is taken off, and a contour
                still for more than a few beats earns no more, so a drone loses. The
                confidence is the contour's salience over the frame's, times its motion,
                times its continuity. The best published systems get 65 to 75% right on
                mostly sung melodies and fewer on instruments, so it leads only when
                confident. `Melody` reads it. Tested: a drone and a quieter stepping
                sawtooth follow the sawtooth; the drone alone is near 0; a bass with a lead
                above it doesn't report the bass's harmonic.
              - **The riff's two numbers.** A ring of sixteenth-note steps of the melody's
                pitch and the chroma over 64 beats, autocorrelated at 1, 2, 3, 4, 6, 8 and
                16 beats (as REPET does). It reports the figure's length and how often the
                figure changes, apart: on the Göttsching track "every 4 beats" is likely
                the change, so the test's "expected 4" names which. Trusted only after three
                cycles. With no kick it counts in seconds and its onsets seed the clock.
              - **The acid sweep, from the bass.** No published tracker was found. The
                bass's pitch from the salience, the levels at its harmonics, and the
                resonance as the peak of that envelope: a resonance moves across the
                harmonics while the pitch holds, and a pitch moves them all by one ratio.
                Its rate is counted in beats. Tested: a sawtooth through a swept filter at
                one pitch is a sweep; a fixed filter with a gliding pitch isn't; a sine
                isn't.
              - **Drums and patterns.** The kick from low-band flux with the sustained bass
                masked out (a median over time), the hats as now, a snare or clap from a
                mid body with a 2 to 8 kHz burst together, at low confidence (the snare is
                the hard one). The accent pattern by folding the hits' strengths by beat
                modulo 4, 8 and 16, trusted after three cycles. The kick's entrance as four
                on the floor (6 of the last 8 beats) arriving while a riff or sweep leads.
                Accuracy on dance music isn't published, so measure it on the corpus.
        - [ ] **99v-c. The drivers**, into `LeadVoice`: the riff, `MelodyPath`, the sweep,
              the accents and the surge, as the bullets above say, each leading only after
              its warm-up. `ElementLayers`' synth layer, which fires on any held tone, reads
              the new confidences.
              - **Research, 2026-12-11**
                (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v-c-the-drivers.md`,
                read at a9598a51; `specs/99v-C-spec.md` is stale). Only the melody can lead today. A
                driver whose tracker caps its confidence under `TrackerRun.leading` (the sweep, the
                kick, the surge) is wired and tested on synthetic signals and stays off on real
                music; the riff reads a figure on under 1% of hops. `LiveFeatures.drums`,
                `RiffTracker`, `BeatTime` and `DrumPattern` become `package` and run live on the
                beat clock; `ElementLayers` reads `features.melody.confidence` and `Melody.standing`
                goes. The riff reads `RiffReading`, not `SynthMotifTracker.motifChanged`.
                `MelodyPath` is a moving attractor a few percent of the particles gather around, not
                a line. Most tracks that aren't dance music have no grid, so a riff counted in
                seconds is the common case. Build after 99u2.
        - Sources: [Salamon et al. 2014](https://www.ee.columbia.edu/~dpwe/pubs/SalGER14-melody.pdf),
          [Salamon and Gómez 2011](https://www.dafx.de/paper-archive/2011/Papers/14_e.pdf),
          [REPET](https://users.cs.northwestern.edu/~zra446/doc/Rafii-Pardo%20-%20REpeating%20Pattern%20Extraction%20Technique%20%28REPET%29%20A%20Simple%20Method%20for%20Music-Voice%20Separation%20-%20TALSP%202013.pdf),
          [FitzGerald 2010](https://www.audiolabs-erlangen.com/resources/aps-w23/papers/2010_FitzGerald_HarmonicPercussiveSep_DAFx.pdf),
          [Wu et al. 2018](https://musicinformatics.gatech.edu/wp-content_nondefault/uploads/2018/05/Wu-et-al.-2018-A-review-of-automatic-drum-transcription.pdf),
          all read in full. Costs are the researcher's estimates, to be measured.
- [ ] **99v2. Camera choreography across the song** (ADR 0268). The owner, on 2026-12-09: "the
      fast cutting camera in techno songs that hits every N beats is really cool ... there's so
      much that can be done with how camera cuts are sequenced and i want this to be a big
      factor in how the orchestrator works. big song-level orchestration of camera cutting has
      a big impact"; and of ambient music, a move "over about 1-2 seconds ... feels too abrupt.
      camera position should move over longer periods of time, like 5, 10, 30 second
      transition". And on 2026-12-10: "the camera choreography plays such a big role in the
      overall composition and look and feel. i really want to push this and make it engaging
      and interesting with the song as a whole". Expanded that day, after a review of the code
      and of outside work, from one part into five and a round of its own.

      **Where it stands.** The camera has no pose of its own. Its view is summed each frame in
      `FlockRenderer.uniforms` from five places: the orbit's angle and a fixed bob, the look's
      `above`, `inside` and `push` weights, `CameraFraming`'s bias, `CameraCuts`' offsets and
      the beat's punch on the field of view. So a jump can't land on a named view: it adds an
      offset to an orbit that keeps turning. The camera always looks at the center with a fixed
      up, from 0.7 to 1.3 of one distance: no roll, no looking at anything but the center, no
      passing through the flock, no move of the lens but the punch. `CameraCuts` draws one of
      two patterns and one of three lengths by chance at a phrase's downbeat, reacts to the
      beat it hears instead of the beat it expects, and after each sequence eases back to the
      same front view in 0.55 s. Nothing knows the song: the first chorus and the last get the
      same odds. A jump clears the trails, so a sequence that jumps every beat shows a picture
      without trails for its whole length; nobody has measured what that does to the light.

      **From the research** (sources in ADR 0268; the links are under this part).
      - **Keyframes, then poses, then curves.** The work on cameras for dance to music
        (DanceCamera3D, DanceCamAnimator) got steadier, more controllable cameras by splitting
        the job as animators do: when a keyframe falls, what the camera's pose is there, and
        which curve joins two keyframes. That is this part's split: the plan says when, a shot
        says where, a move says how.
      - **Pace follows pace, and a cut's size follows the change in the music.** audeosynth
        (SIGGRAPH 2015) cut to significant onsets, not to every beat, and matched the picture's
        speed and its rate of change to the music's pace and salience. Editors say the same: a
        cut on every beat tires fast; the strong cuts go to phrases, entrances and drops, and
        the beats between break the pattern up.
      - **Early is safe, late is seen.** Picture ahead of sound goes unnoticed up to roughly
        190 ms, picture behind sound only to roughly 75 ms, and less for drums than for
        speech. A jump must never land after its beat, and an eased move reads as on the beat
        when its arrival or its fastest point is on the beat, not its start.
      - **A cut must change enough to read as a cut.** Film's 30-degree rule: a cut that
        changes the angle by less than about 30° at the same shot size reads as a glitch. A
        run of small jumps is a style (the jump cut), to be chosen, not fallen into.
      - **Motion in layers.** Cinemachine and the demoscene build a camera as a pose, then a
        damped move toward it, then noise on its rotation for a hand-held feel, then impulses
        for single hits, each scaled apart.
      - **Comfort.** Full screen at a wide field of view, long fast turns and rolls give a
        sense of self-motion that some viewers find sickening. The papers found give no single
        limit in degrees per second, so the caps here are set by the owner's eye, as panel
        values.

      **What it fixes or cuts** (prune as you go): the five-way sum becomes one pose; the fixed
      `0.29 * sin` bob, the return to the front view after every sequence, and the look's
      separate `inside`, `push` and `above` camera weights go, each becoming a shot or a move;
      `nudgeAndFlip` and `everyFourBeats` become two rows of the pattern table.

      - [ ] **99v2a. One camera, one pose.** A `CameraRig` owns the whole pose: where the eye
            is, what it looks at, its roll and its field of view. Everything that moves the
            camera goes through it, in layers: the shot (a pose given relative to the
            formation's axis, so "side-on, a little above, close" means the same for every
            shape), the move toward or within the shot, then the small additive layers (the
            beat's punch, a hand-held noise on the rotation, an impulse on a hit). New in the
            pose, each at 0 by default: a point to look at other than the center, a roll, a
            position inside or through the flock with the near plane's bound kept, and a move
            of the lens with the distance so the subject holds its size while the depth
            changes. Poses blend as quaternions, so a pass over a pole doesn't flip. A refactor
            first: with the new values at 0 the picture is the old one (rule 2), tested frame
            against frame on the existing camera tests. No GPU work; it can build beside 99u2.
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v2a-b-camera-pose-shots.md`;
              99v2a's own: §5 and §9 under 99v2a; shared: §1 to 4, 6 to 8 and the review addendum;
              read at ba57b327, for 99v2a and 99v2b). About a dozen places write the pose, not five,
              and the note lists them; sway (a pixel-space draw effect) and `FormBody.aim` (a shift
              after projection) stay outside the rig. The rig also emits the depth-cue range and the
              eye's distance, and takes the drop compression's framing once the drop moves land. The
              look's `inside`, `push` and `above` weights go in 99v2b or 99v2d, not in the refactor
              slice. Start after the drop-moves and body-parts worktrees land, or land slice 1 first
              and have them rebase. ADR 0268 has no file yet. `specs/99v2-spec.md` is superseded for
              a and b; its `MoveKind` table is where 99v2b's starts.
      - [ ] **99v2b. Shots, moves and timing.**
            - **Shots.** A shot is a subject, a size and an angle. Sizes: far (the whole
              flock small in the dark), full, close, and inside. Subjects: the formation, and
              from 99u2 the focus figure and the lead orb, so the camera looks at what leads
              the place in the frame (rule 12). While a shape shows, angles come from that
              shape's views that read (rule 16). Two shots in a row differ by at least 30° or
              by a size, unless the pattern asks for a jump cut.
            - **Moves**, each a row with its curve, its length in beats or seconds and what it
              does to the trails: a jump; a whip (most of the turn in the first eighth of the
              move, then a settle); an arrival (eased so it lands on the beat); a rotation
              over N beats; a stutter zoom (2 to 4 steps on 8ths or 16ths) and its snap back;
              a push or pull; a roll; a pass through the flock; a hold (the camera stops; a
              stop is a move); a long drift.
            - **Timing.** Moves are scheduled on the beats the clock or the map expects, a
              frame early at worst and never late, and an eased move puts its arrival or its
              fastest point on the beat. Report the offset of each jump from its beat on the
              corpus.
            - **Motion.** Moves chain with their speed carried over (rule 4), on a damped
              spring or a minimum-jerk curve in place of the one smoothstep. Turn and roll
              speeds held over a bar have ceilings, as panel values.
            - **Trails.** A jump clears them, an ease doesn't, a stutter keeps them so the zoom
              smears. Measure the frame's light in the bar after a jump against the bar
              before; if a run of jumps dims the picture past a bound, the trails come back
              faster after a jump.
            - Tested: each move lands on its beat within a frame at 60 and 120 fps; no pair of
              shots breaks the 30° rule unasked; speeds stay under the ceilings; a chain of
              moves has no jump in speed; a calm signal gets no jump, whip or stutter (rule 6).
            - **Research, 2026-12-11**
              (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v2a-b-camera-pose-shots.md`;
              99v2b's own: §5 and §9 under 99v2b; shared: §1 to 4, 6 to 8 and the review addendum).
              "On the beat" is the frame that contains the beat's time, with the look-ahead
              `timeToBeat <= dt`. The synchrony window is 75 ms with the sound first to 188 ms with
              the picture first (Dixon and Spitz 1980, via Eg and Behne 2015), so a move a frame
              early is safe. Subjects from 99u2, the focus figure and the lead orb, wait on 99u2.
      - [ ] **99v2c. Patterns: the camera plays like a drum part.** A pattern is data: steps of
            move, length and size over a phrase, with a form over several bars (three bars the
            same and a fourth that answers; a call and a reply; a pattern that thins or
            thickens by a step each phrase). The table starts with:
            - the two that exist; jumps every 4 beats that rotations creep into until they
              replace them; jump, ease, jump, ease; a stutter and a snap back; a fill of 4 to
              8 jumps;
            - **the build:** a push that quickens with the riser while the gap between jumps
              halves with the roll (4 beats, 2, 1, a half), a hold on the rest, then the
              drop: one jump to a far shot with the punch. The drop's own sequence is the one
              exception to rule 8, as before;
            - **the backbeat:** moves on 2 and 4 while the kick keeps 1 and 3 for the flock;
            - **the riff:** a move each time the riff changes (99v's `RiffDriver`), so on the
              Göttsching track the camera turns with the 4-beat cycle.
            What the pattern locks to is a lead (rule 12): the kick, the backbeat, the riff or
            the phrase, the most confident one, and it isn't summed with another.
            **The owner auditions them.** A key in the visualizer window steps through the
            patterns on the playing track and another marks the one showing as kept or cut; the
            marks go to a file beside the corpus, and the table ships with what was kept.
            Tested: every pattern's steps land on the beat; a pattern's form repeats as
            written; the build's gaps halve; the same seed gives the same sequence.
      - [ ] **99v2d. Medium and calm.**
            - **Medium** music gets rotations and arrivals on the beat, jumps only at a
              section's start, and no stutter or fill.
            - **Calm** music never jumps. Its camera is one continuous path: arcs, rises, a
              push, a slow roll, and a look-at point that drifts so the shape crosses the
              frame, each leg 5 to 30 s or more, the length drawn from the track's character
              and moved by the director. The legs join without a stop. The 0.35 to 0.75 s
              tween is kept only for hard music.
            - **A change of view without a move**, to try and to keep only if the owner likes
              it: at a calm section's boundary the light dips to dark over a second or two,
              the camera changes shot in the dark, and the light comes back. Exposure only, so
              rule 1 holds.
            - Every rule of the cadence holds in all three: nothing on a burst, comet or
              planned event, and nothing within `afterBurstBeats` of one.
            - Tested: a calm track's legs are all over 5 s and its speed never reaches 0
              between them; a medium track has no jump outside a section's start.
      - [ ] **99v2e. The camera's score.** `CameraPlan` is laid out with 99v0e's score, before
            the song plays:
            - **A pattern for each section**, from its role in the arc, its kind, intensity,
              hardness and rhythm (a breakbeat and four on the floor get different
              patterns), and from the layers: the jumps start when the kick enters, the
              16ths when the hats do.
            - **Held back, then opened.** Early sections use few moves and the full and far
              sizes. Density and the close and inside sizes open toward the top section; a
              different family follows the peak. The track's cast (rule 15) names the camera
              family and 2 or 3 patterns, and the plan doesn't reach outside them but at the
              peak.
            - **A budget for the large moves.** The pass through the flock, the turn over the
              pole, the roll and the lens move are each spent once or twice a song, on the
              moments the score ranks highest. A fake drop gets none.
            - **A return brings its camera back.** A section that returns (`returnOf`, the
              deep map's letters) gets its first showing's pattern and opening shot, changed
              a little: a size closer, or the mirrored side.
            - **Contrast is planned.** A breakdown gets a hold or one long drift. The bar
              before a drop gets the build's hold. After a long stretch on one pattern, a
              fill marks the change. The size of a jump follows the deep map's surprise.
            - **The ending:** a fade gets a slow pull to far; a cold stop gets a hold.
            - **Without a map** it chooses live by the same rules from the section finder,
              and the plan is reconciled with what is heard as the score is. The ADR says
              how much is seeded and how much follows the music.
            Tested on generated songs: fills at the breakdowns; the budgeted moves land on the
            highest-ranked moments and nowhere else; a returning section's pattern matches its
            first showing's; the moves per bar rise from the first section to the top one; the
            same seed gives the same plan. `FlockTrackTests` on Caspa's "Louder" (path in ADR
            0255), "Breathe" and the Göttsching track: the count of each move per section, the
            lengths of the shots, the calm legs' lengths, and the share of a shape's showings
            whose every jump landed on a listed view, with no fill inside a showing's first
            8 beats.
      - **Research, 2026-12-11, for 99v2c to 99v2e**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99v2c-e-camera-patterns-calm-score.md`,
        read at ba57b327; 99v2c: §2.1 and §9 under 99v2c; 99v2d: §2.2 and §9 under 99v2d; 99v2e:
        §2.3 and §9 under 99v2e; shared: §1, 3 to 8 and the review addendum). There is no real bar
        phase to lock to: a pattern counts the clock's beats from the director's bar line, and only
        `backbeat` needs a sure downbeat (9 corpus tracks). Step counts fold by powers of two, so a
        doubled or halved clock doesn't double a pattern's speed. A `fill` moment shows once in the
        corpus, so the phrase's-last-bar fallback is the main path. Rhythm names won't carry the
        role-to-pattern table (`fourOnTheFloor` leads on two tracks): key it on the tier and the
        kick's confidence. Medium isn't a tier yet: `CameraTier` is one definition, from
        `LookDirector.calmLooks` and `hardCuts`, stored per section with hysteresis. Calm legs carry
        their velocity through waypoints. `CameraPlan` takes its large moves from 99v0e's
        `moment.cameraMove` slots, keys returns on the score's root, and reads `DeepMap.surprise`
        (made `package`). The riff row is never chosen until 99v-b's driver reports a confidence.
        The audition keys are `k` and `x`, with marks in a second append-only file beside
        `visualizer-marks.tsv`, which needs an AGENTS.md clause.
      - **Camera rounds.** After 99v2e, beside the quality rounds. The reading sheet (99v0a)
        gets a camera lane: each shot's bounds, its size, the moves, and the turn speed, over
        the spectrogram. A critic reads the lane and the renders (99t5) for a pattern run too
        long, a jump where nothing changes, a change in the music the camera ignores, a shot
        that hides its shape; a second agent tries to refute each finding; the top few are
        fixed. Reported per track: the share of the owner's marks with a camera event within
        a bar, the share of jumps on a phrase's or section's first beat, and the longest
        stretch on one unchanged pattern. For each corpus track the owner gets two renders of
        its top section, today's camera and the planned one, and says which is better; the
        part isn't done on a track where today's wins.
      - **Order.** 99v2a to 99v2d need only the beat clock, the section finder, 99u's views and
        99u2, so they can build before 99v0e and 99v's part 2. 99v2e needs both. One builder
        per part.
      - Sources: [DanceCamera3D](https://arxiv.org/abs/2403.13667),
        [DanceCamAnimator](https://arxiv.org/abs/2409.14925),
        [audeosynth](https://i.cs.hku.hk/%7Eyzyu/publication/audeosynth-sig2015.pdf),
        [on-beat and off-beat cuts](https://katalog.lib.cas.cz/KNAV/EdsRecord/edb,149872035)
        (abstract only read),
        [the synchrony window](https://pmc.ncbi.nlm.nih.gov/articles/PMC4451240),
        [the 30-degree rule](https://en.wikipedia.org/wiki/30-degree_rule),
        [Cinemachine's noise](https://docs.unity3d.com/Packages/com.unity.cinemachine@3.1/manual/CinemachineNoiseProfiles.html),
        [vection and sickness](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5381945/).
- [ ] **99w. Stereo audio tap, stereo visuals and live vocal modeling** (ADR 0262).
      - **Part 1 — Stereo live tap and analysis**: add an optional stereo path to `PlayedAudio`,
        `LiveTap` (control thread only; the C IO proc stays untouched), `LiveAnalysis` and
        `LiveAnalyzer` computing per-group pan, stereo width and L/R onset bias; add a live
        `VocalDetector` using 300 Hz–4 kHz center vs. side dominance, 5–7 Hz vibrato and
        4–8 Hz syllable modulation. Measure separation accuracy on generated vocal/instrument
        stand-ins before wiring visuals.
      - **Part 2 — Stereo and vocal visuals**: width sets flock spread, L/R onsets fire on
        their side and orbs follow pan; when voice confidence is high, gather a voice figure
        onto a dedicated orb (dispersing in gaps), map vocal pitch to height/spread, syllables
        to soft swells, vibrato to shimmer and steer melody color from the voice. (`SoundAnalysis`
        ahead-of-time classification is deferred unless live false positives prove too high and
        the owner approves adding the framework.)
      - **Amended 2026-12-10 (rules 12 to 14).** The voice and the stereo pan are drivers of
        99u2's `LeadVoice`. While the voice is confident it leads the hue and the place in the
        frame, and the melody, the piano and the key let go of them. Its pitch reads
        `PitchMap`, so "vocal pitch to height" becomes the one place a pitch has. Pan moves the
        orbs only while no pitched driver leads the place in the frame.
      - **Amended from the research, 2026-12-10: Part 1 is built and unproven.** ADR 0262
        records Part 1 as complete, and `Core/Analysis/VocalDetector.swift` exists, with
        four cues multiplied together. What the published record says of such a detector:
        - No detector without a trained model is reported above about 77% of frames right,
          and trained ones on hand-made features reach 82 to 88% with about a second of
          context. Their false alarms cluster on a saxophone, a lead guitar, a cello or a
          lead synth with vibrato of 5.5 to 8 Hz, which is the cue ours rewards.
        - The center holds the voice, the bass, the kick and the snare, so the center alone
          doesn't find a voice; early stereo often panned the lead hard, a doubled voice is
          wide, and on a mono track everything is center.
        - The syllable cue's 4 to 8 Hz is eighth notes at 120 to 240 BPM: a centered
          arpeggio or a gated synth passes. This is read from the code, not measured.
        - A 1024-point FFT has 43 Hz bins, so the harmonics of a voice under about 170 Hz
          aren't apart and a vibrato is a fraction of a bin: low voices likely lose their
          pitch. Sung pitch from a mix jumps octaves in the best systems.
        - The tests' stand-ins lack the cues by construction: no centered instrument with
          vibrato, no tremolo, no centered arpeggio.

        **In four steps**, in place of two parts:
        - **99w1, done:** the stereo tap and its features (Part 1).
        - **99w2, measure.** A tool only the owner runs, as the survey of ADR 0128 is run,
          over tracks the owner picks with the sung spans marked by hand, read only,
          reporting under `.build/` the frames right, the precision, the recall and the
          false alarms on passages with no voice, after a 0.8 s median. The gate: false
          alarms under 15% on those passages (the trained systems' figure). The tests gain
          generated stand-ins that should fail: a centered sawtooth with 6 Hz vibrato, a
          tremolo tone, a centered 8 Hz arpeggio, a hard-panned voice, a voice at 110 Hz.
        - **99w3, fix or gate.** A center mask per frequency bin (Avendano's panning index,
          one multiply a bin on the two FFTs already taken) before the band and harmonic
          cues; pitch from 99v-b's salience on the centered signal; a confidence that comes
          on slowly and holds through gaps. If 99w2's gate still fails, the owner is asked
          for `SoundAnalysis`: its built-in classifier is on macOS 12, has labels for
          singing, rapping, humming, speech and the instruments that fool us, runs live and
          over a file, and with a window of 0.5 to 3 s can say a voice is in the passage
          but can't time a syllable. It would gate our detector, which still gives the
          timing and the pitch, and it suits 99v0c's voice layer per bar first. Its
          accuracy on music and its cost on the 2015 Mac aren't published and would be
          measured. Amended 2026-12-11: on macOS 27, Music Understanding's vocals activity
          (99v0c2) gates the detector over the file ahead, measured against 99w2's passages;
          the 99w3 detector stays the voice on every older macOS, gated there by
          `SoundAnalysis`'s singing and rapping labels (99v0c3) if 99w2's gate fails.
        - **99w4, visuals.** The stereo visuals first, since they need no voice. The voice
          figure, and the voice leading the hue and the place, only after the gate.
        - Sources: [Lee, Choi and Nam 2018](https://ar5iv.labs.arxiv.org/html/1806.01180), [Lehner
          et al. 2013](https://archives.ismir.net/ismir2013/paper/000089.pdf), [Avendano
          2003](https://www.ee.columbia.edu/~dpwe/papers/Aven03-unmix.pdf),
          [ADRess](https://mural.maynoothuniversity.ie/id/eprint/9761/1/BL-Real-time-2003.pdf),
          [SNClassifySoundRequest](https://developer.apple.com/documentation/soundanalysis/snclassifysoundrequest).
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99w-stereo-and-vocals.md`,
        read at ba57b327). 99w1 is built and live (the tap runs while the visualizer is open), but
        the corpus's offline path is mono, so stereo features are zero in stills: 99w2 needs a
        stereo feed, which also gives the corpus pan, width and onset bias for 99w4. Avendano's
        index needs the channels' complex spectra, not only their powers. Published trained
        detectors reach about 15% false positives (Lee, Choi and Nam 2018), so expect 99w2 to miss
        the bar and the gate to be needed; the gate is `SoundAnalysis`, cheap on macOS 12, or Music
        Understanding's `vocal` on 27. The stereo visuals need no voice; pan moves the orbs until
        99u2 adds its guard. The voice figure is a force field with an organic edge. Pitch height is
        `PitchMap`'s. ADR 0262 gets an amendment that `SoundAnalysis` is approved.
- [ ] **99x. Interactive cursor orb and live performance mode** (ADR 0263).
      - **Pointer as interactive orb**: map cursor/trackpad position to a 3D orb that pushes or
        pulls the flock; clicking fires a comet along the cursor ray.
      - **Live performance keys and `?` overlay**: extend `VisualizerView` shortcuts with hold/
        freeze look, tap tempo, burst, comet, next look and accent triggers, plus `?` toggling
        a simple translucent key-reference overlay over the visualizer.
      - **Character-scaled interactions**: scale pointer force, click comets and key triggers
        to the current track's character and intensity (subtle on ambient, explosive on hard
        techno).
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99x-cursor-orb-performance.md`,
        read at ba57b327; the spec is stale in four places). Unproject the pointer on the render
        thread through the frame's `viewProjection`, onto the plane through the flock's center (the
        rig's target once 99v2a lands), from a latest-wins mailbox, not `FrameInput`. Strength,
        reach and swirl are panel values the director wanders; position, weight and clicks are the
        user's. Hand comets take a free slot and never evict (the C key's `startComet` evicts
        today). Hold is a flag `changeLook` reads, not `LookDirector.hold`. Tap tempo applies where
        no map grid follows the clock, else moves the grid's offset. Use `.mouseMoved` tracking
        areas as `TrackTableController` does, and set `.fullScreenPrimary`. The cursor needs a new
        `float4`; build after 99t6. ADR 0263 has no file yet.
- [ ] **99y. Output: clip recording, multi-display spanning and AirPlay** (ADR 0264). The owner
      agreed on 2026-12-09 to AVFoundation and AVKit, system frameworks, for these.
      - **Clip recording**: record the live visualizer to video (`AVFoundation` `AVAssetWriter`
        from Metal frames) with a menu/key toggle and bounded frame-time overhead. The offline
        harness's video files moved to 99t5 on 2026-12-10; the live recording reuses its writer.
      - **Second display and multi-display spanning**: send the visualizer full-screen to a
        selected external display while the library stays on the laptop, or span coherently
        across all connected displays using their screen layout.
      - **AirPlay output**: support routing/streaming the visualizer to AirPlay displays
        (record the macOS 12+ display-routing/AirPlay mechanism and trade-offs in ADR 0264).
      - **Amended from the research, 2026-12-10** (Apple's documentation and SDK headers;
        sources in ADR 0264). In three steps:
        - **99y1, the live recorder.** 99t5's writer with `expectsMediaDataInRealTime`: the
          tone-mapped frame at headroom 1, every second frame at 120 Hz, reduced, blitted
          into a buffer from the writer's pool, and frames dropped when the input isn't
          ready. SDR H.264, with the sound from the app's own played-audio tap. HDR live is
          Apple Silicon only, if at all: the 2015 Mac has no hardware HEVC. Apple documents
          nothing on recording a 120 Hz Metal view, so the frame-time bound is measured, on
          both Macs. ScreenCaptureKit was weighed and isn't used: a new framework, a Screen
          Recording prompt, and no sound before macOS 13.
        - **99y2, a display each, and spanning.** A borderless window per `NSScreen`, one
          simulation and renderer, one view a screen with that screen's own headroom and
          refresh rate, which both differ by display. Spanning gives each view its part of
          the union of the screens' frames as its camera's sub-rectangle, which works
          whatever "Displays have separate Spaces" is set to.
        - **99y3, AirPlay.** No public API starts AirPlay from an app. The user picks the
          receiver under Screen Mirroring and extends the desktop to it, after which it is
          expected to be an `NSScreen` like any other (not confirmed in the documentation),
          so 99y2 covers it. The step is a line of help and a check on a real receiver, a
          hardware checkpoint. `AVRoutePickerView` routes player items, not a Metal view, so
          AVKit isn't needed.
      - **Amended again from the owner's streaming discussion, 2026-12-10.** Mirroring stays
        the path that needs no code, but 99y3 becomes a stream. The Mac keeps rendering (one
        Metal codebase, the full particle count) and streams 4K60 video over the LAN by
        standard protocols. Nothing is ported to the receivers and there's no client app to
        maintain. Every receiver in view (Apple TV 4K, the Ugoos AM6B+ on CoreELEC, a Shield,
        smart TVs, other Macs) decodes 4K60 HEVC Main 10 in hardware. Only the Mac can simulate
        the flock. Still deferred until after the performance passes. In five steps:
        - **99y3-0, the owner's look first** (a hardware checkpoint, before any streaming
          code). Sunshine on the Mac to Moonlight on the Apple TV 4K over Ethernet, 4K60,
          10-bit HEVC, 120 to 150 Mbps. This is the best case for 4:2:0 HEVC on the flock:
          whether 1-pixel luma detail stays sharp and how far chroma bleeds over 2×2 pixels. If
          it falls short of the owner's bar, 99y3 stops at mirroring. Sunshine and Moonlight
          are the owner's own tools for this check, not dependencies.
        - **99y3-a, one live encoder.** `ClipWriter`'s zero-copy path (drawn texture, Metal
          texture cache over a pool buffer) feeding a real-time `VTCompressionSession`.
          HEVC Main 10 (10-bit 4:2:0) at 4K60 on Apple Silicon; H.264 at 1080p on the 2015
          Mac, which has no hardware HEVC. The bitrate changes without restarting the stream:
          80 to 120 Mbps on wired Gigabit, 30 to 50 Mbps on 5 or 6 GHz Wi-Fi, stepping down
          smoothly when the send queue backs up. The OS already prefers Ethernet when it's
          plugged in. VideoToolbox is already in use (`ClipWriter`), so this adds no dependency.
        - **99y3-b, the low-latency stream.** The same bitstream as MPEG-TS, over HTTP or UDP
          (or RTSP/SRT; choose one and record why in ADR 0264), served with Network.framework.
          It plays in Kodi on CoreELEC, and in VLC, mpv or Infuse on the Apple TV, Android TV
          and computers. The Mac can start it on the AM6B+ through Kodi's JSON-RPC API.
          Expect about 100 to 300 ms of latency, and a steady one.
        - **99y3-c, LL-HLS for AirPlay.** The same bitstream as fMP4 LL-HLS segments, served
          by the Mac, played by an `AVPlayer` and sent to an Apple TV 4K or AirPlay 2 TV with
          `AVRoutePickerView`. This brings AVKit back, since it now routes a player item. The
          TV needs no app. Expect 1.5 to 3 s of latency. Check on a real receiver that AirPlay
          hands the URL to the receiver, so the Mac doesn't decode its own stream.
        - **99y3-d, the analysis leads the picture.** A video latency offset for each output
          (0 to 3000 ms) makes the visualizer analyze that far ahead in the track while the
          DAC plays live with no delay. The starting values: HDMI 0 ms, Moonlight/RTP about
          25 ms, the Kodi stream about 200 ms, LL-HLS about 2000 ms. Open question: the
          analysis reads the played-audio tap now (`FlockAudio`, `LiveAnalysis`), which can't
          read ahead. A lead needs an analysis of the decoded audio ahead of playback, or one
          driven from the song map. Choose one and record it in ADR 0264.
      - **Research, 2026-12-11**
        (`/Users/dylanfisher/projects/music-player/.build/orchestrator/research/99y-output.md`, read
        at ba57b327). `ClipWriter` exists but blocks and takes audio whole, so a live mode (drop
        when busy, wall-clock times, streamed audio) changes it: extend it, or name the new type
        `LiveRecorder`, not a second `ClipRecorder` copy. The live frame is tone-mapped by
        `secondTone` and converted by a compute pass, not blitted. The 2015 Mac has hardware H.264
        and software-only HEVC (measured there): H.264 SDR on every Mac, HEVC HLG on Apple silicon
        behind a check. Recordings need an AGENTS.md Boundaries amendment, a named deliverable with
        the ADR. A display's headroom is re-read on `didChangeScreenParametersNotification`.
        ScreenCaptureKit is macOS 12.3, its audio 13. ADR 0264 has no file yet.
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
