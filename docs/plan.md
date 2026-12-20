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

**Progress (2026-12-15).** The branch tip is fa207697, 285 commits after the part boundary at
d5c4bc65 (2026-12-12). Everything landed up to d9d3a770 is in
[plan-archive.md](plan-archive.md#99-a-particle-visualizer-finished-parts), under the progress
blocks retired on 2026-12-12. Since the boundary the branch holds: dense light, the frames' stack,
the old fountain's deletion, the jet and the terrains as field forms with bends, pulls and a
body, the knot, the Möbius strip and the attractor as field forms, the kick as forces and the
snare as a throw, the build, the hat, the breath and the release, the score laid from the map
with its lead voices, the camera's rig, shots, tiers, patterns, push and plan, the stereo feed,
centre mask and voice figure, cymatics, the sub-flocks and the nova as forces, the mirror's
planes, the tunnel's walls, the columns' pillars and the rings' hoops as field forms, the
bound's band, the coil family, and snapshots from the tuning panel. Two levers landed at their
default 0 because a measure or a still failed them: Body Throw and Coil Family. Edge Swing
landed at 0, and is on at 1 since ADR 0374. Soft speed limits are on by default since
2026-12-15. The full gate passed end to end at 0e06f3ce on 2026-12-15 (all 54 test targets,
`.soak` tests included; the test step took 762 s), after ADR 0376 scheduled it two processes at
a time with the alone suites last (7577540b). One earlier run at that scheduling had a single
`UPnPOutputTests` timeout (`aLostRendererTheEngineFellBackFromGetsPlaybackBackAndPlaysWhenItAnswers`),
not reproduced at gate load and unexplained. The 2026-12-12 results below are still the record of
what each item's builders found.

**Build order.** The items below, in the order they were laid out; each line says where the
item stands at fa207697 (2026-12-15), and its own text, further down, is the detail and the
record. A line is deleted when its work lands; its history goes to the archive.

Status at fa207697 (2026-12-15), from `git log ca3a8aef..HEAD`, ADRs 0345 to 0381 and each
item's results:

1. **Performance lane, the frames' stack: partly landed.** The accent hold taken only where it
   can change a pixel (dd5eac8a); the frames drawn on a thread with an 8 MB stack (ADR 0288,
   8a1fd4ea); the test gate on the tests that draw to 16 at once (ADR 0341, 3ee77fe9), which
   ended the GPU out-of-memory storms on `mbp2021`. The landscape and the torus knot each have a
   steer kernel of their own (57f2e61f, 9ee43ba1), a rebuilt field form has one pinned to it
   (ADR 0363, d610c53e, f4d18bd5) and the orbs skip their hue loop for a palette of their own
   (028d3263). A baseline on `mbp2021` at 44a5207b had every row 0.9 to 3.5 ms over the
   checked-in fixture; at the tip, at 3456 wide, the mean is shape 9.83 ms, helix 10.25, sphere
   9.17, hard 9.34 and calm 8.00, against the fixture's 8.33. A bisect named the steer pass's
   rises (the coil family a02a5a0a, the soft speed limits, the camera's tiers d7878939 for the
   particles pass on the helix and the sphere) and found no exact cut (ADR 0378, 0e06f3ce). The
   fixture is not re-recorded; that is the owner's decision. Not verified: the fixture at
   headroom 1 with HDR rows (ADR 0251's text), the older formations' timing against 9106bfd0.
2. **The part boundary's results: landed.** The full gate ran at 8f66e6a9 with two failing
   tests; `DecodeCheckTests` is fixed (f93b9a48); the old fountain is deleted (572b11f3); dense
   light (ADR 0285, 2b2babbc and after); the jet and the terrains framed as field forms (ADR 0287,
   d6ddd9b0), the terrains' bend (ADR 0289, 6c8f20ee), the jet's body (ADR 0290, c8dffbb4), the
   terrains pulled by the song (ADR 0293, 9038382d), C1, the lattice's and columns' structure
   (ADR 0291, 143e7ce6 to 798032f2), C2, the columns as pillars (ADR 0353, 419d4e7a), and C3, the
   rings as hoops (ADR 0354, 39eff3f6, e47d8df9). The full gate passed end to end at 0e06f3ce
   (2026-12-15, ADR 0376).
3. **The hard look's light on the older formations: landed** (ADR 0298, 7b055337, 7faed691).
4. **The shapes after it: partly landed.** The jet (ADR 0283), the torus knot (ADR 0302), the
   attractor (ADR 0303) and the Möbius strip (ADR 0304) landed, with a fix round that frames the
   knot and the strip whole (362cd37e); cymatics (ADR 0332), the sub-flocks (ADR 0333) and the
   nova (ADR 0350) landed under items 11 and 12, and the mirror's planes (ADR 0351, 7237d2d0,
   5422734d). Left: the bands drop, the landscape's 16 rings and the survey's easy uniforms,
   each waiting for a spec (see item 4's detail). The attractor's stills barely changed.
5. **`SongStripViewTests` ordering failure: not reproduced.** The suite passed ten runs alone
   and two whole `VisualizerTests` runs (load 55 to 64 on 18 cores) (209dd668). The likeliest
   cause is `theLayersReachTheLanesAfterTheMap`'s two 0.5 s polling loops waiting on the
   follower's unstructured main-actor tasks, which a loaded Mac can overrun; it shares no static
   state.
6. **Soft speed limits: landed, on by default** (ADR 0294, 519edfb5 to 9962fb06, adb6a820), at
   Headroom 2 since 2026-12-15, the owner allowing the sphere kernel's rounding bound at 7e-6
   (5.79e-6 measured) (4f5b9463, 31d4253e), after the pace rounds (e602957c, f074b84f, 4569a109,
   9bb1fd13, 289e20fc). The soak on `mbp2021` was green at d21f0dc3; nothing is left.
7. **Nothing jumps in a frame: landed.** Parts 1 and 4 (02e4a921, b925eed5); rain's re-entry
   and the third shape's blend, and streams that stop dead (ADR 0306, d0c6805f to a6263058).
   Left only the "if the owner wants them" mingle and backstop cases.
8. **The part boundary (owner's look, full gate): landed** on 2026-12-12 at 8f66e6a9; its line is
   gone from the list, its results are item 2's. The next boundary is not scheduled.
9. **99v-c, the drivers: partly landed.** The synth layer reads the melody tracker (4b7b6768),
   the riff steps at its figure's changes (e2a7c983), the corpus run for the lead rows
   (df65c89e), and the melody's path (9a46a4fd, ADR 0271) with Melody Path at default 0 until its
   stills are judged (stills and sweep survey columns, 4d5068a5). Left: the owner's judgment of
   the Melody Path stills (sheets under `.build/item9/melody/` in the item's worktree). The sweep
   and the surge never lead, measured on 2026-12-14 and left as they are (05c79bcd): their
   trackers' caps, pinned by three tests, keep them under the floor, and where the sweep reads at
   its cap nothing sweeps (detail below). The sweep's extent is read from window medians
   (7247dfdf).
10. **The pulse, the drums and the build made to read: partly landed.** Measure (3a80c5a5), the
    kick as a wave and a thump (ADRs 0286 and 0292, af6d004a, 14716d71), the snare's twist and
    sweep (ADR 0296, 0ff17c15, 8ea50b66), the build's rise (ADR 0325, 8e5e2faa, 895b1f33), the
    hat's jolt (ADR 0326, 30bb1491), the breath (ADR 0327, 525b0181, 850336c7), the release
    (01682c1a) and a hit's own read (ADR 0328). The owner's read of the stills: the build
    passes, the release reads on one track of two, the breath does not read, the snare is hard to
    see. Round 3: the release holds the build's peak through a stop (ADR 0355, 199f7358),
    corpus renders keep the drums' hits of the frames they skip (7a905179), the breath is a swell
    of the whole flock (ADR 0357, 87550297), it gives way to a field form (4316a0ef) and a build
    shows under a field takeover (ADR 0358, e6bc0c3a). The snare's shear (ADR 0356, 88276fd0)
    was replaced by a throw of each particle (ADR 0370, 41af3e10) after the owner saw the shear
    as a lens effect; a measure of how rigidly an answer moves the flock (a8942b9b) backs it. The
    camera's punch on a kick is 0 by default (ADR 0373, efd7d13d). The breath is folded on
    a fast clock, one breath over 2 beats under 0.4 s, no deeper (ADR 0380). The release,
    measured as a whole-flock scale (affine share 0.88 at the drop on 06 and 18), throws each
    particle its own way and strength as the snare does (ADR 0387): 0.14 to 0.19 there, its
    size held. After a quality round read the drop as a zoom on about 10 of 30 tracks, the
    burst's shock throws each particle its own way (ADR 0391; affine at its peak 0.66 to 0.22
    on 11 at 98.0 s, 0.29 to 0.04 on 06, its move larger) and the build's gather draws each in
    toward a point of its own (ADR 0392; 0.81 to 0.57 on 06, 0.98 to 0.26 on 11, the gather
    held to a tenth smaller by its test).
11. **The rest of the form as a body: partly landed.** Edge Swing (ADR 0330, 5aabe735) landed
    at default 0 because it softened the edge on calm music enough to fail `CellsClumpTests`;
    scaled by how far the music isn't calm, it is on at 1 (ADR 0374, b59a973c). Body Throw (ADR
    0334, 1da21782) landed at default 0. The coil family (ADR 0335, a02a5a0a, 7472ff92) landed
    with its own Coil Family value (ca3a8aef) at default 0, because stills at 0.25, 0.5 and 1
    all lost the helix's strands; neither lever's code can be made free at 0 (ADR 0378). The
    nova landed as a thrown body (ADR 0350, dfb287b6, ad822251, 2f45eb13). The hard-edged ball
    (the owner, 2026-12-13: "we too often get the hard edged circle"): measured at about 10% of
    the time over 11 corpus tracks (ADR 0345, 91f764aa), and its picture found to be the flock
    piled on the grid's guard; the bound's band (ADR 0346, ea4b80a5, ea94c7b2) took the disc with
    a tenth of the flock at the guard from 2.3% to 1.0% of the time on eight tracks. Place off
    centre was measured and not built. Tracers past a hard edge were built and dropped
    (d21f0dc3). The mirror and the tunnel on hard music are framed from outside the form (ADR
    0382). The hoops' dimness on hard music at 30 s is measured: the figure magnified by the
    lens's wander and the push between cuts, waiting on a decision. Open: the flat, evenly lit body that is left on track 24 at 295 s (ADR 0346, not
    changed); several bands inside a sphere are not built.
12. **The rest of 99u: partly landed.** The figure in the frame (ADR 0331, 49fddd31), cymatics as a
    standing wave (ADR 0332, ffbfb03c), the sub-flocks as forces (ADR 0333, df64b789) and the nova
    as a thrown body (ADR 0350, dfb287b6) landed; the mirror, the tunnel, the columns and the
    rings are field forms (ADRs 0351 to 0354), and a hard track's quiet stretch holds a field form
    present (ADR 0359, eb25b25e). The legibility measures: every one rule 16 names existed (ADR
    0260, 0331) but a showing's figure in the frame, which `FlockTrackTests`' showings summary
    now gives as each value's median (ADR 0381, fa207697). The field forms' silhouette, holes
    and depth against their guides are measured (`FieldFormSight`, 2026-12-19): the mirror and
    the hoops read on calm music, depth reads for all four, and the rest is stated in item 12's
    result below. Open: the pillars (their guide's layout), the hoops' holes, the tunnel's
    length and every form on 06's quiet intro, none of it a local fix.
13. **99u3's third slice: not started**, by its own condition (only if the owner sees mud in a
    mingle in motion).
14. **The rest of 99v0: partly landed.** A, the beat clock's eased handover (ADR 0299, 25525bcc);
    B, the first look re-aimed by a map (ADR 0300, a70ba9c4, after a revert of 9d7efccf); D, the
    grid stored on the beat (ADR 0301, 12f25328); E, the labels in the map (ADR 0310, 869b3341);
    F, reading by kind (ADR 0311, 9291e0a6); G, the score (ADRs 0312 to 0314 and 0340,
    6c6769bf to 9cb25039, ecf3d941), with the lead voice per section (ADR 0347, 74a46b95) and
    the corpus sheet's score beside the marks (6b0fbff0). Not started: C, the map made ahead,
    the sketch and the richer prior.
15. **99v2, the camera: partly landed.** The rig (ADR 0315, de16fe06 to 80fd2035), shots and
    moves (186a9cd8, 9c32ec95), cuts on shots (ADR 0316, 6eb2cd8f), the tiers (ADR 0317,
    d7878939), the push across a build (ADR 0318, cca80ef4), patterns as data (ADR 0319,
    36976632), the creep, stutter and fill rows with tempo folding (ADR 0342, 9e5ba7bc), the
    camera's plan from the score (ADR 0343, eb2ca8ed), the push after the floor (ADR 0344,
    164b1720), the build, backbeat and riff rows (ADR 0365, ca785979), and a move as one turn
    (ADR 0446): the view glides after its parts (Camera Glide 0.3 s), so a framing's swing
    across its taper band and a move that starts as another ends turn the view once, and
    ordinary moves last at least Camera Pace (4 s, directed). After it (ADR 0446's "Done
    after"): the opening's moves draw from their own stream (78eaee7d), a comeback's change of
    look keeps Look Ease's floor at one pace, and the glide is off with the director off. Open:
    audition keys (`k`, `x` and a marks file, an AGENTS.md clause from the owner), the riff row
    on real music (it never fires on the corpus), the creep pattern's reversals (the owner's
    question, ADR 0446), and ADR 0343's waiting details: the large moves' budget (nothing plays
    them), a jump's size from the surprise (which size it sets is open), a paced move started
    just before a drop's preparation (ADR 0343's "Done after"), the layers' entrances, a live
    plan without a map.
16. **99w2 to 99w4, stereo and voice: landed, with a weak result.** The stereo feed
    (9895bfd5), the centre mask (ADR 0320, eae16cb0), stereo visuals (650108e6), the voice
    figure (ADR 0321, 1c57a966), the stereo sides as a force (ADR 0322, d499d038, left off by
    default by b01791bc), the `vocal` corpus mode (ADR 0323, 57fb339c) and the voice gate (ADR 0324,
    bbcc7fc0). The voice figure rarely shows: the detector almost never holds a voice on real
    mixes.
    **Open, asked for by the owner on 2026-12-17: more ways to show stereo.** The owner looked
    at the stills of 2026-12-13 (`.build/item16/`) and asked why on and off look alike. The
    analysis reads the image; nothing shows it. The orbs' lean and the spread (ADR 0320)
    can't be seen, and the sideways force (ADR 0322) is near nothing on a usual master, whose
    low and mid bands sit in the centre, and empties the frame on a wide one. A still is also
    a poor judge of a thing that moves from side to side. To look into, each as a prototype
    behind a lever and judged on a strip of frames or a recording, not one still:
    - **Light by side:** a panned hit lights or sparkles its side of the body (by a
      particle's place along the camera's right, weighted by its band's pan), no force.
    - **Colour by side:** the two sides take a small hue or warmth offset by the width, so a
      wide mix reads as two-toned and a mono one as it does now.
    - **Hits by side:** a hat's, a snare's or a note's answer starts from the side it is
      panned to (the snare's spray, ADR 0430, and the glints already take a place).
    - **Why a wide mix darkens the frame** under ADR 0322's force: the flock leaving the
      camera's framing, or the field's light per cell falling as it thins. Not read yet.
    - Which tracks to judge on: the corpus's widest and most panned passages, found from the
      cached stereo measure, with one near-mono track as the control.
    - **Built, 2026-12-17 (ADR 0444, to review).** The three prototypes, each a lever at
      default 1 (Stereo lights its side, Stereo tints the sides, Hits start on their side),
      pans under 0.15 read as centred; at 0 the picture is the old one to the bit (a probe
      digest). Blind pairs on the widest and most panned passages from `StereoSurvey`, with
      Caspa's Louder as the mono control: the light reads (lit edge 0.155 to 0.173 on Floyd at
      11 s, 0.148 to 0.191 and fog 0.19 to 0.14 on Kaikki Hyvin at 39 s); the tint reads on a
      two-hued palette (Breathe at 171 s) and not on a many-hued one (Otan Osaa at 20 s); the
      piano's answers move to the panned side (Emahoy at 269 s), the hat's and snare's lean is
      not seen in any strip, only in `StereoShowWiringTests` (open: kept at 1 since it costs
      nothing measured; a strip held on a panned snare would decide it); the control looks as
      it did. Why ADR 0322's force darkens: the flock leaves the camera's framing (2 to 6%
      of particles in frame against 11 to 60%, spread along the camera's right 1.2 to 1.5
      radii against 0.2), not the light per cell; recorded, not fixed.
17. **The analysis's known gaps: landed** (ADR 0295; 6/8 b1683c34, the meter's confidence
    fb24bce8, a riff on beat 3 c98cf57b; slow tracks doubled, ADR 0364, 4bfe4b82, ff301dfb), plus
    a snare struck alone no longer read as a kick (ADR 0296, 30d734aa).
18. **Quality round: started.** A critic's contact sheets of 12 corpus tracks at the tip's
    defaults (500,000 particles) found frames with no form: grain from edge to edge like TV
    static (10 of 12 tracks, mostly on `mono`, `shadows` or `complement` with `sheets`,
    `cells`, `helix` or `field`), and near-black star fields. The cause, read from the camera's
    distance against the flock's reach and the ambience's formation pull at each still: the
    camera inside a form that doesn't hold its particles. A calm haze's push or a field
    takeover gives the formation's pull away (to 0.26 on TMA-3's "Incandescent", calm 0.89),
    and the views that let the floor go (a field form's journey inside, the cells' half
    inside, the calm's near framing while the counted fog is low, the look round from inside)
    then put the eye in a cloud. Of the 46 stills with fog over 0.2, 39 had the camera nearer
    than where the reach fills the frame, and 22 of those a pull under 0.7; of 131 clean
    stills, 8 had such a pull. It is old: the three stills checked come with the day's new
    levers at 0 (Camera Explore wasn't in at any of them). **Fixed**: the floor keeps the
    camera out of a loose form (`CameraFloor.loose`, Inside Needs Form 1): by how far the pull
    is under 0.7, all the way under 0.35, times the look's share a shape, a formation or the
    cells hold, it takes back what the inside views, the calm and the look round from inside
    let go, and frames the reach at the whole ball's fill. A free look counts as held, so a
    shapeless calm haze is seen from inside as before; at 0 the floor is the old one to the
    bit. On "Incandescent" the sheets' fog went from 0.29 to 0.11 (stills over 0.2 from 15 to
    6 of 21), the lit share's mean from 0.126 to 0.146 and its p10 from 0.068 to 0.115; the
    star field at 16:43 is now a lit form on black, and Burial's "Archangel" at 2:29 a ball
    with black round it, still grain inside (a takeover's haze after a burst's scatter).
    Caspa's "Louder" and ATCQ's "Award Tour" are unchanged but for one still: Award Tour's
    torus at 1:07, under a loosened pull, is now whole with black round it, not close.
    At 2 million particles the old frames are as much grain: the count isn't the cause.
    **Left**: the 17 foggy stills with the pull held and the camera near (Beethoven's torus,
    Daft Punk's tunnel and mirror, Breathe's ribbons and torus); a free look's calm haze seen
    close, which the floor lets in while the counted fog is under 0.55 ("Incandescent" at
    13:31, shells easing to a helix: unchanged, as the owner once asked for the calm haze from
    inside); and a takeover's haze after a burst's scatter, as at Archangel's 2:29.
    **The fix broke** the soak test `theLitShareHoldsOnACalmSignal` (rings, orbit, a calm
    signal, 150,000 particles): its median lit share fell to 0.436 against 0.80 (100% of
    samples under the line) and its banks' contrast to 1.584 against an even haze's 1.582. The
    loose floor took the camera out to frame the whole ball while the look stood outside at
    the reach's edge, and in the test's looks round from inside. No count the director reads
    tells that calm haze from "Incandescent"'s grain: seen from the same place, about 1.1 to
    1.25 times the reach, both count lit 0.70 to 0.83, fog 0.35 to 0.55, contrast 0.85 to 1.1,
    and the sheets at 500,000 score the picture as fog. They differ only in the view: the
    test's camera is outside, or in Camera Explore, and "Incandescent"'s 16:43 is a field
    form's journey inside. **Second fix** (G): the loose floor takes back only what the
    look's own inside views (within, a takeover, a field form's journey) let go, at the whole
    ball's fill; the look round from inside stops where the reach takes the calm's near fill;
    a view from outside is left to the fog count, as before the first fix.

    | Rule | Test median lit | Under the line | Contrast, held / even | Foggy stills of 21 |
    |---|---|---|---|---|
    | Lever 0 | passes | passes | passes | 15 |
    | First fix (tip) | 0.436 | 100% | 1.584 / 1.582 | 6 |
    | G, landed | 0.790 | 1.7% | 0.930 / 0.879 | 12 |
    | H: the calm and Explore kept 1.1 reaches out | 0.780 | 1.7% | 0.940 / 0.891 | 10 |

    "Incandescent"'s sheets' fog is 0.289 at lever 0, 0.111 at the first fix, 0.212 under G
    and 0.188 under H. Under G the stills at 16:43 and Archangel's 2:29 stay as the first fix
    left them; the calm stills at 1:42, 2:04, 2:25, 8:05, 8:38 and 22:01 return to the haze
    filling the frame (2:25 is static from edge to edge). **Open, for the owner**: is a calm
    haze that fills the frame still wanted at 500,000 particles and up, where it scores as
    grain?
19. **Performance pass: first step landed** (item 1's lane: baseline and bisect above, ADR
    0378). A frame's parts at 2M, hard, 1728 x 1056, headroom 4, primary Mac, ms mean / p95 /
    worst, none over 8.33 (`FramePartsPerfTests`, `VISUALIZER_PERF_PARTS`; release is
    `swift test -c release -Xswiftc -enable-testing`):

    | Part | Debug | Release |
    |---|---|---|
    | Live analysis (`ANALYSIS_PERF`) | 1.28 / 1.75 / 2.02 | 0.05 / 0.07 / 0.10 |
    | `encodeFrame`, before 5344a0d4 | 1.44 / 1.54 / 2.92 | 0.15 / 0.17 / 0.29 |
    | `encodeFrame`, after | 0.81 / 0.93 / 2.27 | 0.15 / 0.18 / 0.30 |
    | `makeUniforms` | 0.53 / 0.63 / 2.20 | 0.08 / 0.08 / 0.14 |
    | `Director.step` | 0.29 / 0.39 / 1.94 | 0.04 / 0.04 / 0.10 |
    | Panel report | 0.01 / 0.01 / 0.10 | 0.01 / 0.01 / 0.06 |
    | Frame outside encode, panel open | 0.02 / 0.02 / 0.05 | 0.01 / 0.01 / 0.02 |

    The live focus figure was half the debug encode (5344a0d4, buffer loops, exact). The rest is
    spread over the trackers and the director; release CPU is 0.2 ms. GPU, release, headroom
    8.33, thinning 4: 2.0 to 2.9 ms mean at 1728 x 1056 and 2.2 to 2.9 at 3456 x 2234 (hard,
    calm, cells, shape, helix), worst 3.2, none over; steer 1.1 to 1.7, the particles' tiles
    0.5 to 0.7, tone 0.1 to 0.45, calm's slow trails 0.5 at 3456. The journal's `cpu` holds the
    drawable wait. Optimising Analysis, Choreography and Visualizer in a debug build would take
    about 1.9 ms off its CPU frame (the owner's decision).
    The app's `gpu` against the lane's (2026-12-19, `PacedFramePerfTests`,
    `VISUALIZER_PERF_PACED`): both are `gpuEndTime - gpuStartTime`, but the lane commits and
    waits, so the GPU never idles. The same frame paced as the app paces it takes about twice
    as long, because the GPU lowers its clock between frames; the span is the frame's own (no
    overlap). 2M, 1728 x 1056, headroom 16, thinning 4, ms mean / p95 / worst / over 8.33:

    | Frame | hard | cells | mirror |
    |---|---|---|---|
    | Lane: commit and wait | 2.37 / 2.79 / 3.08 / 0 | 2.01 / 2.29 / 2.94 / 0 | 2.40 / 2.86 / 3.11 / 0 |
    | Committed at 240 Hz | 2.43 / 2.82 / 4.56 / 0 | | |
    | Committed at 120 Hz | 4.51 / 5.27 / 10.21 / 1 | 4.49 / 5.48 / 10.87 / 1 | |
    | Committed at 60 Hz | 5.87 / 9.16 / 10.36 / 31 | | |
    | Window, drawable presented | 4.71 / 5.82 / 6.63 / 0 | 4.17 / 5.17 / 7.70 / 0 | 4.53 / 5.25 / 7.28 / 0 |
    | Window, ticked, 3 ms CPU | | | 4.47 / 6.00 / 7.13 / 0 |

    That explains the owner's steady 5.2 to 5.6 ms, not the stretches at 10 to 12 ms (65% of
    the journal's frames; the mirror snapshot's 11.5). Those hold 120 frames a second while each
    frame's span is past 8.33, so consecutive frames overlap on the GPU and the span counts
    the wait behind the frame before; the harness never reproduced it, with the snapshots'
    looks, a real EDR drawable, display-link ticks or the debug CPU. Left to try: other GPU
    clients on the owner's Mac (the full-screen compositor), and the directed values of a live
    track. Of the extract's 78 long frames, 76 are a wait of 18 to 30 ms for a drawable after
    a frame of about 5 ms own CPU, during stretches of 10 ms spans; 2 follow a screen change
    (about 100 ms with no tick); 2 had a look change within 0.5 s, none a thinning step. The
    journal now prints own cpu, the CPU less the drawable wait (ADR 0423).
    Overlap and the frames in flight (2026-12-19, 283b7406): the journal's line and a snapshot's
    `frame.conditions` now carry `own gpu`, the span less any part of it before the frame before had
    ended, and `in flight`, the frames on the GPU at the commit (ADR 0423). `FeatureScale` judges
    the span: an average over 7.5 ms for 0.5 s thins the field a step, under 5.0 ms for 3 s
    (doubling to 48 s when undone) thins it back. The extract's spans, mean 9.3, p50 10.2, p95 11.9,
    are 75% over 7.5 and 8% under 5.0, so it sat at thinning 4 for 96% of its frames. On the own
    time it wouldn't change that in steady overlap, where each frame starts before the one before
    ends and own is the time between ends, about 8.33; it would only in bursts, and thinning saves
    little in the harness (own 6.75 ms at thinning 1, 6.65 at 4, steady x3). Not changed.
    `PacedFramePerfTests`, ticked at 120 Hz, 3 ms CPU, 2M at 1728 x 1056, extra frames encoded into
    an offscreen target to load the GPU, a cap on the frames in flight by a semaphore (an
    experiment, not the app's path); ms mean / p95 / worst / over 8.33, fps from the mean interval,
    6 runs of 3 windows of 4 s:

    | Load, cap | Span | Own | Interval | Drawable wait | fps, long |
    |---|---|---|---|---|---|
    | none, 3 | 4.36 / 5.85 / 6.88 / 0 | 4.35 / 5.85 / 6.88 / 0 | 8.35 / 9.63 / 12.66 / 236 | 3.24 / 4.56 / 4.58 / 0 | 120, 0 |
    | none, 2 | 4.73 / 6.29 / 8.07 / 0 | 4.71 / 6.24 / 7.17 / 0 | 8.37 / 10.43 / 15.90 / 232 | 3.05 / 4.55 / 4.65 / 0 | 119, 0 |
    | none, 1 | 5.77 / 6.96 / 8.71 / 2 | 5.77 / 6.96 / 8.71 / 2 | 9.68 / 11.32 / 15.97 / 439 | 0.31 / 1.56 / 3.07 / 0 | 103, 0 |
    | steady x3, 3 | 6.86 / 7.75 / 10.07 / 7 | 6.75 / 7.30 / 7.94 / 0 | 8.34 / 10.04 / 10.89 / 250 | 2.13 / 3.04 / 4.54 / 0 | 120, 0 |
    | steady x3, 2 | 6.84 / 7.61 / 8.05 / 0 | 6.82 / 7.60 / 7.82 / 0 | 8.33 / 8.36 / 10.32 / 244 | 1.53 / 1.53 / 3.05 / 0 | 120, 0 |
    | steady x3, 1 | 7.28 / 7.97 / 8.26 / 0 | 7.28 / 7.97 / 8.26 / 0 | 10.60 / 11.64 / 12.95 / 479 | 0.01 / 0.01 / 0.02 / 0 | 94, 0 |
    | bursts x4, 3 | 18.90 / 55.56 / 67.19 / 270 | 5.96 / 9.51 / 15.57 / 239 | 8.34 / 9.49 / 12.42 / 286 | 3.27 / 4.56 / 6.05 / 0 | 120, 0 |
    | bursts x4, 2 | 7.28 / 14.50 / 21.70 / 218 | 5.64 / 9.23 / 18.21 / 164 | 8.54 / 9.81 / 16.52 / 304 | 2.48 / 4.57 / 6.06 / 0 | 117, 0 |
    | bursts x4, 1 | 6.04 / 9.23 / 22.78 / 225 | 6.04 / 9.23 / 22.78 / 225 | 10.63 / 13.75 / 28.66 / 397 | 1.11 / 4.56 / 6.07 / 0 | 94, 1 |

    The rows with no load are thinning 4; steady x3 is thinning 1 (two extra frames, every frame),
    bursts x4 thinning 4 (three extra, every other 60 frames). Bursts reproduce the journal's spans
    with the intervals held, the GPU up to 67 ms behind and 4 frames in flight, but not its 18 to 30
    ms drawable waits (6 ms at most) or its long frames. A cap of 2 cuts the backlog (span p95 55.6
    to 14.5) for 2% of the frames in bursts and nothing in steady load; a cap of 1 costs 14 to 22%
    of the frames everywhere, since the CPU and GPU frames then run in series.
20. **Landing: not started.** The branch is not on main. The full gate passed end to end at
    0e06f3ce (2026-12-15); the branch has commits since, so the gate runs once more just before
    it lands.
21. **Deferred: not started**, by design.
22. **Snapshots from the tuning panel: landed** (ADR 0377; 6005979d, the list f86af3ae). Take
    Snapshot (K) in the panel and K in the window; `./scripts/visualizer-snapshots` lists them.
    The PNG is the screen's frame toned again for SDR through the clips' second tone; the JSON's
    look, directed values, camera and reading are their types' fields read by reflection. No
    camera move is held as a kind, so the move is the tween, the stutter and the cuts' frame.
    The owner asked for it on 2026-12-15. A button in the tuning panel, with a key, in a
    development build only:
    - It pauses the song, and asks for a note in a box with Save and Cancel. Cancel saves
      nothing; both leave the song paused.
    - Save writes one folder per snapshot under `ListeningMarks.developmentFolder`, in
      `visualizer-snapshots/`, named by the time taken, never over an existing one. It holds
      a PNG of the frame as drawn when the button was pressed (taken before the box opens),
      and one JSON file: the note, the time, the track's path, artist and title, the seconds
      into it, the commit the build was made from, every tuning value with its default and
      which ones the owner moved, the look the director holds (formation, field form, the
      shapes and their blend, the palette, the directed values), the camera (shot, move,
      position, field of view, the row in force), and the music's reading at that frame
      (section, energy, calm, tempo, the lead voice).
    - `scripts/visualizer-snapshots` lists the snapshots newest first, with each one's note,
      track, time and paths, so that "review the latest snapshots" is one command and then a
      read of each PNG and JSON. `--since <date>` and a count bound the list.
    - Tests: the JSON's round trip, the folder's name never reused, Cancel writing nothing, and
      one wiring test that the button pauses and a Save leaves both files. The frame's capture
      is judged on one real snapshot. The folder joins AGENTS.md's Boundaries beside the
      marks, with an ADR.
23. **The owner's snapshots, round 1: started.** Its first fix, the flat bodies' light (ADR
    0396), landed: tone and depth, no sharp edge yet. The tracks are in the corpus (ids 32 to
    38, and 02 for "Breathe"), with their timelines and a moments file each at the snapshots'
    seconds.
    The sharpness figure (ADR 0400) and the flicker figures (ADR 0402) are in the scorecard;
    the highlights that flickered are spaced and softened (ADR 0403). A thin companion shape in
    the soft looks was reverted (ADR 0401), as were the pump by hardness and the bar accent's
    swell (the judge saw no difference) and a core kept through a drop's scatter (the judge
    preferred the old). `visualizer-corpus snapshot` renders a snapshot's moment at the app's
    count and size with its seed and look (ADR 0406), not yet its camera pose. The owner's
    soft frames come from three things: a look with no shape, four million particles merging
    into felt (Grain at High Counts, ADR 0407, in the panel at 0), and a camera inside a body
    that fills the frame.
    A spike at 4,000,000 tried three levers. The owner: "fine structure and focal shell look
    best. fine structure in all cases looks better, and focal shell looks good on
    `2026-12-15T20-12-28 (control, liked)`. fine structure looks better in the other examples
    when the form is more amorphous." On Studio 1's "Green": "too long out of focus. the shapes
    are intereseting, but on a sharp minimal techno song like this the shape needs to come back
    into focus more often". Light by place showed nothing and is dropped. Fine structure (ADR
    0416), on by default, thins the strands past 500,000 particles, bit for bit as before at or
    under it: the soft sheets 0.073 to 0.119, the torus 0.090 to 0.125, the vortex and a field
    still under 0.10. The focal shell (ADR 0417), directed, follows the body's depth and comes
    back into focus on a phrase, or on sharp music a bar; a small gain in the stills.
    Part 4, the camera's pace, is built (ADR 0428): from a mapped track's start to its first
    planned drop the camera cuts at a quarter of the rate, in the shortest sequences, and
    eases in moves of one or two bars in their place, the build before that drop easing too;
    after 10 cuts or more in 8 bars it stays 8 bars on a shape with a hard edge, changing to
    one on a bar's downbeat where the look has none. On the corpus's hard tracks with an
    early drop the opening's cuts fall from 27 to 32 a minute to 0 to 4.4.
    Part 2's period is built (ADR 0429): the background pulse (the breath, the grid's low pulse
    with no kick heard, the light pump on a heard kick) takes a period of 1 to 32 beats drawn
    with each look, a bar or longer on most, on the period's downbeat, the shallower the
    longer; Pulse Period scales it. The kick's wave and push stay on every kick.
    Part 5, trails on a few particles, is built (ADR 0434): every particle drew a streak over
    its motion, which on fast music made the flock felt. Now only the tracers, a share by each
    particle's own number (Tracers, 3% on slow music, under 1% on fast), draw it, three times
    longer and eight times as bright; the rest draw at most half a frame, and the slow trails
    take no larger a share. Lit edge p99 on the fast moments 0.080 to 0.126, 0.109 to 0.184,
    0.186 to 0.254 at 2,000,000; Tracers 1 draws the old frame bit for bit. The blind judge
    preferred the old frame in 6 of 8 pairs (the body without streaks reads as grain, the
    streaks as smooth fur). It landed against that verdict, the orchestrator's call: the fur
    is the blur the owner's note at Genos 2:56.8 names, and a still doesn't show streaks in
    motion. The owner judges it live; Tracers toward 1 gives the streaks back.
    Part 7, small swimmers, is built (ADR 0433). The blind judge preferred it in 5 of 7 pairs;
    it lost on track 05 at share 0.4 (speckle in the dark ground) and with the whole flock
    released on a driving track, which the director doesn't draw. A swimmers look scales the
    body's drum answers to 0.3 to 0.7 until the next change of look, a drop included.
    The piano's new kinds and places are not landed. Two rounds lost to the old frame, 8 of 8
    and 10 of 10 torus pairs: the old frame's sharp dark void is the glint's own push, held
    where the piano keeps returning, and no answer that moves to new places keeps it. The
    smaller slice landed (ADR 0432): the glints as they are, on through fast runs, at an even
    size; the blind judge preferred it in 3 of 3 pairs. The notes' line stays.
    Part 3's first five notes and the soft kick are answered (ADR 0438): no pulse once the
    beat stops and no drop on a crash already held; a breath of one beat now peaks a fifth of
    a beat after the kick, not on the offbeat; a heavy kick heard over little else sets a
    floor of 0.6 under the kick (Love Hurts 1:11, a wave of 0.03 to 0.48); a swimmers look
    drawn on a drop no longer cuts the drop's kick, held whole for 8 beats; and each kick's
    wave throws the particles each their own way and back, the kick's affine share 0.5 to 0.9
    down to 0.01 to 0.44, its move 0.2 to 0.6 of the snare's. Levers: Breath on the Beat, Lone
    Kick, Kick Throw.
    Seven more notes on 2026-12-16, at 1c63f0aa, queued in this order:
    - **The pulse's period** (part 2). "it most songs there is a consistent throbbing kind of
      look. in some scenes, this is great, but in otheres, it should slow down"; and after:
      "i want it to be slower, i mean just some division of the tempo, and in many cases
      slower, like a subtle background pulsing matching every N loops". A directed period
      from a beat up to 8 bars, never faster than a beat, chosen with the look.
    - **The snare's spray as directed values** (part 3). It "usually sprays to one side, then
      to the opposite", and should sometimes go "in increments going around 360 degrees, or
      in various different ways"; it is "a pretty extreme effect compared to others (kick
      drum is hardly noticeable)", so its size and spread vary too, "parameters that the
      director can manipulate". Built (ADR 0430): with each change of look the director draws
      a scheme (sides 0.3, steps of 45 to 137.5° 0.3, a drift 0.2, every way at once 0.2), a
      size of 0.4 to 1 of the old throw and a spread; no scheme raises the affine share. The
      kick still reads at a fifth or less of the snare, and Kick Wave Push did not move it:
      the owner's call on a kick that throws each particle its own way.
    - **The piano's answer** (part 3), on a Beethoven sonata: the splashes are inconsistent on
      a track that is all piano, they drew in a line where they "should move around the
      scene", and the keys should not always be splashes but "represented in a variety of
      ways in any given scene". That frame is also even grain with no edge, at intensity 0.06.
      Built (ADR 0432), the smaller slice only: the glints as they are, on through fast runs
      while one lead carries the track, at an even size, 0.7 to 1 by how hard each note was
      struck (cv 0.35–0.49 → 0.05–0.11). New kinds and places lost to the old frame twice, 8 of
      8 and 10 of 10 torus pairs: the glints' own push makes the void. The notes' line and the
      variety stay open.
    - **Small swimmers** (part 7), a clearer brief: "this kind of slow emergent behavior in
      some of the director variations", the drums "a bit more subtle, or could be reflected
      in the sperm creatures shooting off". Built (ADR 0433): the paused cells are the
      density's separation at a whole spread's strength against its low settling density,
      with no cohesion or alignment, under a top speed of 0.1; a look the director draws
      (likelier on calm, slow music) releases 0.1 to 0.4 of the flock, or all of it, to that
      balance, scales the body's drum answers down, and lets some kicks and snares shoot cells
      off along their own headings. Swimmers in the panel; for the owner to snapshot.
    - Two liked frames, for the judges: rings on Vladislav Delay's "Otan Osaa" at 2:59, and
      a lattice on Vapourspace's "Sweep" at 5:37, "just enough hint of grid like cellular
      shape, but theres organic and sharp edges at the same time".
    Also open from 2026-12-16:
    - **A drop's scatter held short of the eye** was built twice and not landed (kept in
      worktree `agent-a0b0b78b0d035aa17`, f2fd7901). A wall that keeps the eye outside
      squeezes the flock under its size at the burst (affine 0.68 to 0.88 on 34 at 137 s)
      and fails `hardTechnoStaysTightWithoutCollapsing`; a wall that cannot squeeze leaves
      the eye inside on 34 at 55 s. What is left is the camera standing further back through
      the gather before a drop, which waits on the owner.
    - **The owner's three reports:** the stutter on a brightness change (ADR 0422, landed,
      the owner's check next); frame drops of 2 to 3 s (the frame journal, ADR 0423, names
      the cause in `visualizer-frames.log` the next time one is seen); track analysis (item
      24).
    - **Show in Finder freezes the window while the share is not answering:** the main thread
      waits in `NSWorkspace.activateFileViewerSelecting` on a file under `/Volumes/music`
      (sampled 2026-12-16). Outside this phase; the fix is the check made off the main
      thread with a timeout.
    Ten more notes on 2026-12-17, at 202e53e9, on tracks not yet in the corpus (Vladislav
    Delay, Aleksi Perälä, Ed Rush & Optical's Chubrub, Traversable Wormhole). Not built:
    - **The piano's answer, again** (five of the ten). The even glints (ADR 0432) made it
      worse on soft music: "the intensity of the piano/synth style hits seems too much for
      how soft and washed out this part of the song is" (Kotilainen 1:34). The size follows
      the passage's level, not a floor of 0.7. And the kind: "this sharp punching tunnel sort
      of effect", "a series of punch outs drawn across a linear line" is what the owner tires
      of. Asked for: "more rounded sphere push, moving around the shape, punching in a 3
      dimensional sphere outward in different directions and angles"; "the branches of this
      cellurlar shape could get pulsed or pushed or light up"; "pushing and forcing in
      different directions" on "the sides of a shape" (liked at Perälä 1:28, where the
      particles are bunched and the hit is no plain punch-out). So the hollow the blind
      judge preferred on a torus is not what the owner wants everywhere: answers that work
      on the form's own structure (its branches, its sides, its surface), in three
      dimensions, varied by look, judged on these moments and in motion, not on one still.
    - **A change of look eases too fast:** "in the first few frames of change the scene looks
      drsastically different, rather than slowly easing between" (Kaikki Hyvin 3:21). Find
      which values step at a change of look and ease them. **Built, the owner's blind
      pairs next** ([ADR 0439](decisions/0439-a-change-of-look-comes-in-slowly.md)): a field
      form's light and near fade came in whole on its first frame, a change on hard music
      lasted a second, half of it gone in half a second, and a whole figure's framing and
      the flow's way flipped in a frame. Look Ease 1 floors a change at 3 s and 8 beats on a
      zero-slope curve and brings the rest in with weight; a drop's burst, its move and N
      stay quick.
    - **The kick is too soft** (Wormhole 0:38), the second such note; the owner's call on a
      kick that throws each particle its own way is given by it.
    - **The snare's scatter takes every particle:** it "could scatter parts, highlights,
      swimmers away from the scene, little moments and fragments" (Wormhole 1:24). A share
      and a place for the throw, directed, with the whole flock one option among them.
    - **A form shut in the sphere:** "mostly trapped inside hte sphere, like a fish bowl ...
      it would also be nice if this scene was in a more organic shape, not just the obvious
      sphere all the time. sometimes is ok" (Wormhole 4:17). The bound's shape as a directed
      value: elongated and irregular bounds beside the sphere.
    - **A drop not heard:** "didn't properly detect this first drop" (Chubrub 0:50).
      Read on 2026-12-17, no code changed: the map has the boundary, at 49.2 s, but classes
      the section main, so the director changed the look and fired no burst; the one drop it
      holds is at 71.3 s. The map was whole (132 s of 137), so it is not the partial map.
      What is heard at 49.4 s is the bass and then the beat coming back after 11 s thinned
      out: the low band steps up 0.23 of full scale in 0.1 s while the onsets fall, so the
      intensity mix `SectionFinder` tests (0.42 against 0.5, rise 0 against 0.4, jump 0
      against 0.2) reads flat. A rule on the low band's step alone also fires on Beethoven
      and Harry Hunt. Proposed, to design: a bass return as a moment of the deep map's own
      (a step in the low band and the level after 4 s or more of thinned low end), answered
      by a lighter move than a drop's burst, with the corpus's drops before and after.
      Built 2026-12-17 (ADR 0437, item 17's result).
    - **Swimmers:** liked as a background (Perälä 0:36). The owner asked whether they are a
      separate layer. They are the same particles in the same simulation and share the
      density grid with the body, so each pushes the other apart; but a released particle
      skips the formation, the orbs and the hits, which is why it reads as a layer. Letting
      the body's forces reach the swimmers weakly is the change. The owner, 2026-12-17:
      "yes, more interaction with swimmers".
    - **Swimmers feel the body: built, 2026-12-17 (to review).** The body's density pushed the
      swimmers out to a shell half again as far out as the body, four in five of those over
      it behind it at the owner's moment. Now, by Swimmers feel the body (0 to 1, default 1; 0
      is ADR 0433's to the bit), the swimmers are drawn in toward the body and feel the orbs
      and a share of the kick, the snare, a piano glint and a drop; on some looks the snare
      throws the swimmers alone, or both, out along their own ways and back (ADR 0440). At the
      owner's moment the shell comes in from 1.55 to 1.30 of the body's radius and the share
      behind falls from 0.79 to 0.68. Few pass into the body's dense core, and at share 0.15
      fewer cells: the owner's call.
    - **The snare's partial scatter: built, 2026-12-17 (to review).** With each look the
      director draws how much of the body the snare takes: the whole (0.4), one side (0.2), a
      few pieces (0.2) or a scattered share of its particles (0.2), a new place each snare, 0.15
      of the body on a soft passage to 0.5 on a loud one, with soft edges along the form; the
      rest of the body holds. Snare parts, 0 to 1, default 1; 0 is the old throw to the bit
      (ADR 0442). Blind pairs for the owner.
    - **The snare's highlights: built, 2026-12-19 (to review).** On a soft passage a look that
      would throw the whole body may light its edges instead: the particles of the body's outer
      shell that lie across the camera's line, its outline as seen, in uneven stretches new to
      each snare, lit at 2.5 times the throw's light and moved at 0.15 of its speed. Half the
      whole body's looks take it on the softest passage, none on a loud one, Snare Parts' share
      between; its share of the outline follows the level as a part's does (ADR 0442,
      amended). Snare Parts 0 gives the old picture to the bit. The brightest structure as
      such (the densest part) is still not read: the throw's function has no density.
    - The tracks are in the corpus, ids 39 to 43, and Chubrub's note is a window of id 27
      (ADR 0273, amended 2026-12-17), so each fix is rendered at these moments.
    - **Open after A cast for each track went off by default (2026-12-17):** a pause clumps
      more often. The clumps rest keeps the look, and without a cast the look can be the
      wave terrain, the vortex or the field, which clump at rest (8 of 20 seeds against the
      bound of 6; with the cast on, 5). `pausesAcrossSeedsDoNotCollapseIntoClumps` runs with
      the cast on until this is fixed, the one test that does. The fix is a choice: the
      rest swaps a loose look in, or those forms get a give at rest as the sphere has (ADR
      0435). Two seeds of the soft-visit share test still run past the cap (a soft opening
      held until the music is read, a cells look a bar late).
      **Built and not landed, 2026-12-17 (ADR 0443 on `worktree-agent-a5f6184f51cc20622`):**
      a give of the unclump's spread in the clumps rest (Rest give, 0 to 1) takes the count
      to 5 of 20 with the cast off. A blind judge took the old picture in all four pairs
      (wave terrain twice, the vortex, the field): the give leaves a round, foggier ball, the
      fish bowl the owner asked to see only sometimes, where the old rest keeps an irregular
      form. A swap of look reached 6 of 20 and was foggier still. The builder found that the
      look's own values don't cause the count (only spread moves it) and that every look but
      the helix, galaxy, sphere and torus goes over. So the open question is the owner's:
      whether the test's contrast measure asks for the picture he wants at rest, before
      more is built to meet it. The test keeps the cast on meanwhile.
    - **Landed and soaked on mbp2021, 2026-12-17:** ADR 0438 and the cast's default (tip
      2e25e764), then a change of look eased (ADR 0439, tip e8b5102d): the kernel switch five
      times, VisualizerTests and VisualizerCorpusTests passed with the five known issues.
      Swimmers feel the body (ADR 0440) and the bass return (ADR 0437, with no lead-in: it
      fogged Chubrub's strands before the return) landed after, at tip 23393d9d; their soak
      follows. A blind judge took the answered return in four of five frames at 300k
      particles; at 2M on Chubrub, size 0.39, it is barely seen, so Bass Return above 1 is
      the owner's first lever.
    - **Order, the run restarted 2026-12-17:** the piano's size by the passage's level and A
      cast for each track off by default (built, to review); the ring of 7's collapse (built,
      to review); item 23 part 3's leftovers with the kick thrown each particle its own way;
      a change of look eased; swimmers that feel the body; the snare's partial scatter; the
      bound's shape; the piano's answers on the form's structure; the drop not heard on
      Chubrub; more ways to show stereo (item 16).
    - **The piano's size by the passage's level: built, 2026-12-17 (to review).** A glint's
      light is scaled by the share of the full size the director's intensity gives, 0.35 where
      it is under 0.05 to 1 over 0.5, eased over 2 s, so "Kotilainen" at 1:34.5 glints at 0.35
      of its size and a held piano keeps its own (ADR 0432, amended). The owner's call: a soft
      real piano's glints shrink too only if the held piano's lift of the share comes out.
    - **The piano's answers on the form: built, 2026-12-17 (the owner's blind strips next).**
      A note acts on the form at its glint's place: a swell, a punch with a plume, a run along
      the helix's strands, or a press in from the key's side, each out and back and lit a
      little; each look draws two from its formation's kinds and its notes take them in turn
      (ADR 0441). Piano Answers 0 gives the glints as they were. The run, the swell and the
      punch lost lit edge on the field and the free looks, so those take the press and the
      glint. The branch pulse the owner asked for on Perälä's cells: built 2026-12-19, below.
    - **The piano's branch pulse on the cells: built, 2026-12-19 (to review).** On the cells a
      chord, a soft note and a loud note on its own pulse the form's branches: a ring runs out
      from the note's place over the near side at 0.7 u/s to 0.5, lighting the branches it
      passes and pushing them out along their normal and back (the second slope of a bump, so
      a branch swells as the ring passes and settles where it was); other notes keep the
      look's press and glint. One more kind, the pulse (ADR 0441 and 0450, amended); on every
      other formation nothing changes, and Piano Answers 0 gives the glints to the bit.
    - **A cast for each track off by default: built, 2026-12-17.** The panel's switch
      (`Tune.trackCast`, read by `Director.castInUse`) starts off, so the director picks from
      every formation, palette and camera move, and the key leads to its own hue; on gives the
      cast back (ADR 0271). The tests about the cast set it on (`TrackCastTests.casting`), the
      first-look picks of `SongPlanTests` are re-recorded, and a snapshot replays the value it
      was taken at where the default has changed since. Three behaviours held only with the cast
      and now hold with it off, each tested both ways (ADR 0426, amended): a soft visit that has
      held half its cap weighs every free look 0 in a pick, a visit over ends a running mingle
      and leaves the nine-beat hold, and a free look opens a track at a quarter weight while
      the character is unmeasured. Open, the owner's: the clumps' rest keeps the look, so off
      the cast four seeds' pauses on waveTerrain, the vortex and the field clump (8 of 20
      against a bound of 6); that soak test alone keeps the cast on.
    - **The owner's snapshots, round 4 (2026-12-17 evening, 15 notes, at tip 1b9efd35, all
      marked reviewed).** Guidance, not bounds. Tracks: Plastikman's remix of System 7's
      "Alphawave" (11 notes), "Spastik 2006", Pye Corner Audio's "Resist" and "Mainframe",
      Eddie Harris Trio's "Eddie Who?".
      - **To fix: the camera's two-step.** "Two quick movements instead of one fluid", twice
        (Alphawave 1:38 and 7:00): "one smooth fluid motion, no in-between jerk", and a
        slower move is often better, "2-10 seconds, rather than 1-2". Both frames are 0.86 s
        into a mingle of looks (to the lattice; the second with a change of brightness law
        only), so the first thing to read is whether a mingle's camera takes a second step
        when the look's own move joins it, and why a mingle runs under ADR 0439's floor.
        The second frame also dropped 58 of its last 240 frames (worst 21.6 ms), so a part
        of the jerk may be frame time and not the camera's path: read both. Done (ADR 0446):
        the mingles had ended 13 and 33 s before the frames, two beats long by a comeback's
        cap; on the corpus half of the view's two-steps came from the framing's swing across
        its taper band and a third from moves chained to a stop. The view now glides (79
        two-steps in 62 minutes of hard music to 17, none in the medium tier) and ordinary
        moves last at least 4 s, the director's. The frames were GPU-bound at 60 a second.
      - **To fix: the kick's wave reads as a lens.** Alphawave 3:13, lattice: "the big wave
        that radiates out from the center here every ~4 or so beats looks too consistent,
        and not like its affected by the particles in each part of the form. too much like a
        lens effect. needs to feel more organic and physical, less uniform". It is the note
        item 27's first slice answers (a hit that travels through the body's density); that
        slice is judged at this moment.
      - **Missed: a mini breakdown and drop** at Alphawave 9:12 (columns, intensity 0.17 at
        the frame). To read from the track's timeline: what the map and the live ear had
        there. Read (from the app's stored map; the track has no corpus copy): the drums and
        bass thin for 7 s from 9:03 and come back at 9:10.4, the map's intensity 0.87 to 0.29
        and back, all inside one main section, since a section is at least 8 s. The bass
        return missed it by its step: the low end rose 0.11 against a least 0.15. A smaller
        step, 0.1, is now a return when the map's intensity jumps with it as far as into a
        drop (0.2), and the director answers it as a bass return (revision 6). Over the
        corpus's stored maps: 10 returns before, 11 after, the new one Burial's at 3:10.6
        (low end and intensity dipping 5 s inside the drop, plausible); on Alphawave 0 to 3
        (7:47.9 at a planned arrival, 8:15.4 the same 4-bar dip a phrase earlier, 9:10.4).
      - **Wanted: the acid line's rise.** Alphawave 6:21: "a perfect example of the tb303
        acid bass line picking up intensity and it would be great if we had a reliable way
        of understanding that and reflecting it". The analysis has an acid sweep cue (a
        prominent partial's sweep); what it read here, and whether the filter's opening over
        bars can drive a directed value, is an analysis slice of its own.
        Read, not fixed: the snapshot's sweep confidence is 0 (the tracker heard no sweep
        there), the map has no riser in that drop (a riser climbs 0.2 bands a second over 4
        s; a filter opening over bars is far slower), and no reading follows a mid-band
        line's brightness over bars. With no corpus copy of the track there are no features
        to build or check such a reading on; adding Alphawave to the corpus (the owner's
        copy) comes first.
      - **Wanted: a look change that lasts longer.** "Spastik" 0:07 (the opening, to the
        vortex): "that transition was really nice and i wish it was longer transitioning and
        blending scenes". With ADR 0439's lever: a longer blend sometimes, the director's
        choice, most of all at an opening and in calm passages.
      - **Wanted: more reach in the strands.** Alphawave 2:09, lattice: "really exaggerate
        the length of the strands of particles in some instances, so that we get a more
        dense center, and then long dispersed strands going off the viewport".
      - **Wanted: rings that pull apart.** Alphawave 1:24, the rings: more empty space
        between rings sometimes, varied spacing, "a kind of like a newton's cradle, but with
        more of a slinky like feel". A spacing value for the ring family, directed, and a
        hit that passes from ring to ring (item 27's first slice again).
      - **Wanted: a camera that explores from inside.** Alphawave 7:24, the torus knot from
        within: "camera zooms into center of shape, then does a series of smooth rotations
        in various ways, as if exploring the shape from within" (item 15's camera work).
      - **Liked, to keep and make more of:** the close view with few particles and hard
        edges coming into frame (5:11, the tunnel's rim: "i love the push and pull of how
        close and how few particles are on screen"); the "pulsing jelly fish" motion (4:18,
        sheets); a colour pulse that starts in the dense centre, white, and "radiates out to
        each particle naturally" ("Resist" 1:32, field, ember); the sub-flocks' shape and
        sequence "especially when it starts getting closer" ("Resist" 7:10); the cells with
        swimmers in an ambient track, "some of this vibe could be used in other tracks, too"
        ("Mainframe" 2:43); the sharp spirals ("Eddie Who?" 3:16).
      - **Built, the owner to judge live: the camera explores from inside** (`CameraExplore`,
        Camera Explore 1). Now and then, outside hard music's runs of cuts, before no build
        and on a shape with views, the eye glides in over 7 s to 0.35 of its distance with the
        floor let go, turns about the center for 16 to 32 s at about 0.2 rad/s on one path
        whose axis wanders over about 17 s and whose speed swells and eases over 11 s, then
        turns back the shorter way and glides out over 7 s; 45 to 100 s between. No run of
        cuts starts while it lasts, and the glide (ADR 0446) carries it. At 0 the cuts and the
        rig are the old ones bit for bit.
      - **Built, the owner to judge live: a longer blend of looks sometimes** (`LookBlend`,
        Long Blend 0.5). A change the director makes on its own (a section's, a share's, a
        drift's; not a new track's first look, a burst, a cut, a mingle, the end of one, or N) eases over 4 to 8 bars,
        10 to 24 s, with a chance of the lever times 0.35 to 1 by the calm, doubled in a
        track's first 45 s, drawn from the beat count so the director's draws stay as they
        were. At 0 every change keeps its length.
      - **Built, the owner to judge live: longer strands** (`StrandLength`, Strand Length
        0.5). Under Form and Field a lattice's line or a column breaks where its element's
        waves along it turn, every few tenths of a radius (its pull swelling, thinning and
        letting go in gaps, its stream changing way), and where the fine stirring current
        carries its particles off it. The lever stretches those waves along the line up to
        four times, speeds the stream along it up to twice and adds a drag across it of up to
        4 a second by nearness, all forces. The director moves it in the parameter table:
        1.2 to 1.6 of the panel's on calm music, 0.3 to 0.7 on hard, less in a drop, more in a
        breakdown. On 26 with the lattice held the strands run further out from the middle
        and stay thin; at 0 the steer kernel steps bit for bit as before. Not a look gene.
      - **Built, the owner to judge live: rings that pull apart** (`RingSpread`, Ring Spread
        0.5). The rings' spacing widens up to 2.5 times, along the axis, so the stack opens
        from its middle like a spring, and out from it, so each plane keeps fewer rings with
        dark between; each ring sways off its widened place by a slow wave of its own, so the
        gaps differ and swing back. A force toward the new places, less the old, in a pass of
        its own after the steer: in the steer kernel even a branch that never ran moved its
        rounding of every formation. The director opens the rings in a build and closes them
        in a drop (the table's lifts, eased over seconds), and keeps them closed on calm music,
        whose lit share the ambience holds. At 0 the pass doesn't run. Left for
        later: a hit passing from ring to ring (item 27). Not a look gene.
    - **The owner's snapshots, round 5** (2026-12-17 to 2026-12-19, 27 notes, 22 of them on
      2026-12-19 at ea186883, Evolving Style 1, 2M particles; all marked reviewed). Guidance, not
      bounds. Tracks: Vapourspace (11, mostly "Gravitational Arch Of 10"), Uusitalo (10), Arabon,
      Raja Ram, One More Time, "Vacuum Boogie", Shackleton, and the Flock and Noise test scene. A
      snapshot is taken 2.4 to 3.5 s after what it marks. `frame.measured.trackSeconds` is the
      director's own clock since the track started, not the playback position (369 against 231 on
      one snapshot after seeks): read the listing's time. The first three are faults to fix next;
      the rest join the items named.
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
        only the song strip reads the strength. To build: a layer-return moment beside `BassReturns` (drums or
        bass up about 80 of 255 within 2 s after 6 s held low; a kick entry held 10 s), planned in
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
      - **Liked:** Shackleton 2:10 (2026-12-17, missed by round 4): "this use of space and hard
        edges, even though we are so zoomed in", the mirror in a drop, close, mostly black.
24. **Full-track analysis as fast as it can be: built, the owner's check next.** Each map is
    timed, in the log and in the tuning panel under the analysis line (ADR 0418). A file on a network volume is
    fetched once into a scratch copy, which the map and both layer readers read (ADR 0419).
    While the visualizer is open, the next two tracks in the queue are mapped once the one
    playing is (ADR 0420). Asks for one file wait for one map, and a skip past the fetch lets
    the map run on to its store, one at a time (ADR 0421). A file on a share is decoded as its
    copy is fetched, and partial maps of the audio so far reach the director, which plans from
    each to 10 s before its end and is live past it (ADR 0427). Playback reads that copy
    while it is fetched, so a track crosses the link once, and the fetch reads 1 MB at a time
    (ADR 0431). After a revision bump, a file's map of up to three revisions back that still
    decodes is handed to the director at once while the new one is made, which replaces it in
    the store and the plan; maps ahead still make the new one (ADR 0436). Dropped on
    2026-12-17: an idle pass over the library (the owner doesn't want the library mapped
    unasked), and mapping from playback's own decoded audio (ADR 0431 weighed it: such a map
    never gets ahead of the playhead, so it plans nothing not yet played; the one fetch that
    feeds both already removed the second read of the share).
25. **An evolving director style: slice 1 in part, the shape relay built.** Asked for by the
    owner on 2026-12-16; it comes after the items above and after item 26's first two
    slices, which give it its homes.
    Built (ADR 0452): Evolving Style, 0.5, lays a genome of the look's numbers over the
    panel's; on each phrase's downbeat it takes one of four one-gene mutations, the furthest
    from where it has lately been, never looser under a sharpness floor, and eases there over
    four bars. Seeded per play, carried across tracks. Homes and a returning section's pull
    (ADR 0453): the kept looks near the music pull it back once it strays from them all, and
    a returning section eases back to its genome. The shape relay (ADR 0454): Evolving
    Style's share of the director's own changes to a formed look are the style's, a formation
    with an edge near the one on screen or a home's, handed over by a mingle of 4 bars or
    more, with a near home's palette. The camera and the orbs (ADR 0456): at the same
    changes, where the director's pick moves the camera, the orb arrangement or the count,
    the style holds it or steps one neighbour. Not yet: the switch.
26. **Auditioning looks: all four slices built.** Asked for by the owner on
    2026-12-17; its first two slices are built before item 25 (the owner, 2026-12-17: "in the
    order you propose"), and, by the owner on 2026-12-17 ("sure, do that"), before item 27's slices 2
    to 4, so that the looks he likes in snapshots have a table to be kept in. Slice 1, roll
    and keep (ADR 0447): the genes on `Tune`, R, G, Left, Right, Y, X and L to leave, in a
    development build's window, the keeps in `visualizer-keeps/` beside the snapshots. Eleven
    liked snapshots from rounds 3 and 4 seeded keeps (`VisualizerKeeps`); those of rounds 1
    and 2 lack genes added since (Tracers, and in round 1 the fine structure, focal shell and
    filaments), so they seed none. Slice 2, two slots and the middle (ADR 0448): 1 to 9 recall
    the nine newest looks kept into A or B, scrolling eases the share between them, W makes
    the middle a blend or a mingle, and a keep of a middle records its parents. The owner's
    notes of 2026-12-18 (ADR 0449): the mode holds the director (no change of look, macro-event
    or field takeover of its own), G is the major roll and R the minor, a key's look lands over
    N's beat, A turns the mode on (holding what is on screen) and off in place of L, and each
    key shows a label at the top left for 3 s. Slice 3, breeding: H makes a child of A and B,
    and a scroll shows the middle's line, a dim `audition` mark showing while the mode is on.
    Slice 4, what reads the keeps (ADR 0451): `./scripts/visualizer-looks`, a table of
    promoted looks in `PromotedLooks.swift` seeded with the eleven kept looks, and Kept Looks,
    which weighs the director's picks by the table where the reading is near.
27. **The flock as a medium: slice 1 built for the kick, off by default, the owner to try it
    live.** Asked for by the owner on 2026-12-17 ("i like all 3 of these", "i also like phases
    of matter"): hits that travel through the body, a flock that holds itself together, bonds
    that form and break, and phases of matter. Slice 1's kick travels as a front on the grid,
    quicker through the dense parts, entering at the core or the edge (ADR 0445, meant to
    answer round 4's note that the kick's wave reads as a lens). The blind judge preferred the
    kick at once (the travelling kick read foggier and as a whole-body swell, never as a front
    crossing the body), so Hits travel is 0 until the owner tries it at 1 live; the snare and
    the piano wait on that. Slice 2, a flock that holds itself in place of the bounding
    sphere, is built behind Self-held (0 by default, for the owner to try live);
    slices 3 and 4 come after item 26's first two slices and item 29's first slice, and
    before item 25. Item 26's genes take each slice's levers as it lands.
28. **Spikes, maybe for later: all four done; none builds as it is.** The owner,
    2026-12-17: particles that belong to a part of the sound, asymmetric attraction between
    populations, memory in the space, and anticipation, each as a spike before anything is
    planned from it. Anticipation (2026-12-18): the map foresees little, drop as built. Memory
    in the space (2026-12-19, branch `spike/memory-in-space`, page
    `docs/visualizer-spike-memory.md` there): a slow memory the flock wears and follows can't
    be seen while it stays subtle, and at four times that it is a slow slime trail of the last
    minute or two; a different first three minutes changes minute four through the director,
    not the memory. Its page offers two other spikes: lasting traces of a few marked events a
    later matching section is pulled back onto, or a memory the flock avoids. Populations
    (spikes 1 and 2 as one, 2026-12-19, branch `spike/populations`, page
    `docs/visualizer-spike-populations.md` there): the director setting the species' chase
    matrix and light from the map's layers (bass, voice, drums) is cheap and steers cleanly,
    but on today's grid force the populations don't part: one cloud in three tints, the
    centres apart by 0.30 of their spread at most and mixed again within 3 s. Change, don't
    build as is: each population needs a place of its own, a target or bound per species that
    the matrix moves, before the matrix can show. Second step (2026-12-19, branch
    `spike/populations-2`, the same page): three centres the layers move, a soft pull to each
    in the populations' own kernel, lever 0 bit-exact. The populations part into two or three
    bodies while layers play, apart 1.0 to 2.4 (0.30 before), for as long as they play, and an
    entrance or exit changes who is where; bass and drums alone stay lobes (0.74 to 0.89).
    Gathered hard the bodies read as neat tinted balls, which is drawn, not organic; lit share
    falls 5 to 6% on two tracks. The owner chose to build it (2026-12-19): next, a pass that
    softens the bodies so they stop reading as balls, lets a silent population go faster and
    finds the lit share's fall; then it lands behind its lever at 0.

29. **A slow body under fast accents: slices 1 to 3 and Accent Lift built, Slow Body 0 and
    Accent Lift 0.5 by default, the owner to try Slow Body 0.75 live.** Asked for by the
    owner on 2026-12-17: the slow, emergent behaviour of ambient tracks used on medium and
    semi-fast ones too, with the pace kept by colour,
    highlights, kicks, snares, flourishes and bursts. What makes calm music's body slow, read in the
    director: the pace (`TrackCharacter.paceScale`, Calm Slows the Motion 0.6) multiplies the
    top speed and the force scale (ADR 0294), the lowest speed, the flow, the path, the orbs'
    spin, the camera's orbit and the drift; a calm look never changes within a section and
    drifts only after the ambient hold; its ease is two bars against one; its camera moves
    last Camera Pace's calm range (6 to 10 s) on one continuous path. Medium and semi-fast
    tracks got none of the pace (their calm, 0.01 to 0.24 on the corpus, is under the 0.45
    where it starts), changed look within a section after 30 to 75 s and moved the camera
    in 3.4 to 4.8 s. **Slow Body** (`BodyPace`, a director row, 0 the old picture bit for bit)
    gives such music a share of it, the lever times how far the music is from calm, half on
    hard music: the body's pace times 1 less Calm Slows the Motion times the share, and a
    change of look's length, the time a look holds within a section and Camera Pace times 1
    and the share. The drift, and with it the hue's turning, keeps its pace, and nothing an
    accent reads changes: the kick, its wave, the shocks, the snare, light, bursts, comets.
    On the corpus (`BodyPaceMeasure`, no GPU) at 1 on eight medium tracks of 110 to 130 BPM
    the flow, orbit and the pace's product run at 0.40 to 0.46 of 0, a change of look eases
    1.7 to 2 times as long, the camera's ordinary moves take a median 7.1 to 9.6 s against
    3.7 to 4.7, and the kick, the shocks and the light are those at 0; hard tracks take half.
    0.75, between, puts the body at 0.55 of its pace. It is 0 by default for now: at 0.75
    eight GPU wiring tests of other features, whose generated music isn't calm, fail on the
    slower body (FlockEventsTests' build rise and breath, PianoFormWiringTests' run and
    swell, SwimmersFeelTests' two, OrganicShapeTests' structure, FlockCameraTests' bound's
    band); they pass at 0. A 500k strip on two medium passages at 0.75 showed the change of
    look holding and easing longer; the particles' own rms speed moved little (Basic Channel
    0.51 to 0.47 radii a second, Daft Punk 0.72 to 0.73), so on shape looks the formation's
    own motion, not the pace, sets most of what moves. The
    camera's cuts a minute moved on two hard tracks (25: 8.6 to 9.6, 01: 13.6 to 16.1), from
    looks changing at other moments. Left: slice 2 (which ambient behaviours carry over:
    the swarm's calm physics, swimmers and cells, the slow drift) and slice 3 (when: per
    section, not every track); Accent Lift is not built, as the accents' size is unchanged.
    Slice 2 (built): the same share carries calm's behaviours, no second lever. The body
    behaves as music as calm as the music's own calm or Calm Slows the Motion's top (0.75)
    times the share, the higher (`BodyPace.calm`); at 0 that is the music's own, bit for bit.
    Read at it: the haze's forces, banks, reach, sparse light and slow trails (`Ambience`,
    `TrailGradation`), the camera's calm framing that reads the haze's gate, the speed's
    spread and the field's hold; a main part's swarm physics, mixed toward the calm mood's
    by the haze's gate (a build, a drop and a breakdown keep theirs); the swimmers' draw; and
    the organic forms' flow, travel and shedding and the form's body (`ShapeDrive`), whose
    spin also takes the body's pace (the phrase's phase keeps the tempo). The accents keep
    the music's own calm: the kick and the shocks, the shapes' pump, colour, the haze's white
    (calm's haze goes toward white), the light's calm lift and the drift. Swimmers soften the
    drums on their look; a look whose swimmers come only from the carried calm, which at the
    music's own odds would have none, leaves them whole, so at 0.75 on 40 s of generated
    medium music the kick, its wave and the shocks are those at 0, frame by frame.
    A 500k strip on the same two passages at 0.75: the particles' own rms speed fell, Daft
    Punk 0.73 to 0.41 radii a second, Basic Channel 0.51 to 0.37 (slice 1 alone: 0.73 and
    0.47); the body reads looser and wispier, drifts and reforms rather than turns, with the
    haze's slow trails across the field and small cells apart from it, and the colour and the
    hits' bright flares still land. GPU ms on a loaded Mac: mean 6.66 to 6.57 and 8.07 to
    7.74, p95 13.27 to 12.51 and 15.00 to 14.88. Left: slice 3 (when, by section), and
    whether the carried calm should also bring the calm look's drift and its hold.
    Accent Lift and slice 3 (built). **Accent Lift** (`AccentLift`, a director row, 0.5) lifts
    the accents while the body is slowed, by the lever times the body's share: each value the
    director already directs for an accent is multiplied by 1 and its gain times that lift.
    The kick (held to 1 or its own size), the kick's wave push, the shocks' kick and the
    snare's throw gain 0.8 at a lift of 1, as does colour on a hit (Heat to Color) and the
    layers' hue accents (held to a share of 1); the mid and high shocks, the comets' throw and
    head light, the hats' sparkle, the piano's glints and a burst's throw 0.6; a hit's glow
    and white only 0.3, so the pace reads as size and colour more than flashing. The beat's
    whole-picture pulse, the thump that swells the whole cloud and the camera's punch aren't
    lifted (rule 17 and the owner's rigid-motion and strobe notes); bursts come no more
    often. At Slow Body 0.75 on medium music the lift is about 0.37: the kick's answers about
    1.3 times, a hit's glow about 1.1. **When** (`BodyWhen`, slice 3): the share is
    multiplied by what the part of the track takes, eased: whole in a main part, an intro or
    an outro, 1.25 in a breakdown (the share at most 1), times 1 less the director's build
    as the flock gathers toward a drop (the map's preparation, or live a breakdown held on
    heavy music), and 0 from a drop's burst through `AfterDrop`'s 8-beat hold, back over the
    16 beats after; it falls over a quarter of a beat and rises over a bar. Without a map the
    cues' breakdown stands for the section's kind. Accent Lift reads the same share, so a
    drop hits as at Slow Body 0 a beat after its burst. Tests: Slow Body 0 is the identity
    whatever the part and Accent Lift, Accent Lift 0 whatever Slow Body; at 0.75 and 0.5 on
    40 s of generated medium music the kick averages over 1.1 times and the hit's glow more
    than at Accent Lift 0, the share holding 0.4 to 1, and on hard music with live drops it
    is under 0.05 a beat after each burst. A 500k strip on the same two passages, 0 against
    0.75 with Accent Lift 0.5 (in /private/tmp, not kept): the body moves slower (rms speed
    Daft Punk 0.73 to 0.43 radii a second, Basic Channel 0.35 to 0.29; Basic Channel's at 0
    is lower than slice 2's run, from landings since) and reforms rather than turns, while
    the hits read as fine throws and streaks off the body and, on Basic Channel, a scatter of
    sparks around it; the light holds steady frame to frame, no strobe, and the lit edge's
    p99 (0.32 to 0.35, 0.36 to 0.42) is about slice 2's, so the lift shows as size and
    colour, not light. GPU ms on a loaded Mac: mean 2.67 to 3.16 and 6.74 to 7.55, p95 7.29
    to 7.83 and 14.02 to 14.15. Strand Length and Ring Spread did not
    join the look genes: a keep or a seeded snapshot without a gene fails to read
    (`LookGenes.Missing`), so every keep and liked snapshot taken before them would stop
    reading. Left: whether the carried calm should bring the calm look's drift and its hold;
    the two genes once keeps can read a missing gene at its default: built 2026-12-18
    (2331c2a4, ADR 0447 amended): a keep, promoted look or seeded snapshot without a gene reads
    it at the panel's default, and Strand Length and Ring Spread are genes, last in
    `Tune.genes` so the seeded rolls before them keep their draws.
30. **The tuning panel, narrower and collapsible: built.** The owner, 2026-12-18: "right now
    its too clunky, the window is super wide, which blocks the screen on a laptop, and the
    panel should have a minimize function where it just collapses it to the window title bar
    area." It was wide because the readouts were one unwrapped label, whose longest line (90
    monospaced characters, about 525 pt) widened the window, which then kept that frame; the
    preset row (about 460 pt) and the 160 pt label column held it wide too. Now it opens 330
    pt wide, 290 at least: the readouts wrap, the presets and readouts are sections of the
    list, Copy and Paste Settings, Reset All Values, Collapse All and Expand All sit in an
    Actions pull-down, labels share a column of 40% of the row (160 pt at most) and cut in
    the middle, with the name and help as the tooltip and help behind an info button. The
    chevron in the title bar, a double click on the title bar or Command-M collapses it to
    the title bar, its title then saying how many values are changed, and opens it to its
    height again under the same top left, briefly animated unless Reduce Motion is on. A
    search filters the rows by name, identifier or section; Changed Only shows the changed
    rows; a double click on a label or the row's menu resets it; each section's title gives
    its count and how many are changed. Collapsed or not, the height to open to and the
    sections open go to the state file (`visualizer.tuningPanel`), the frame with the other
    windows'. The Director Log keeps its disclosure open by default, as its test asks.

31. **Read the part, not the track: not started.** The owner, 2026-12-19, after round 5's hard cuts
    in a quiet buildup: "we need to make sure most parameters (any relevant?) are chosen based on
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
32. **Read what the analysis already makes: not started.** The owner, 2026-12-19: "we need to make
    sure director is taking advantage of information available". An audit that day (at 4de28116) of
    every field of the map and the live features against what reads it outside `Analysis`; much is
    internal to `Analysis`, so the director can't reach it until it is `package`. Unread, most
    useful first:
    1. The layers' strength, a byte a second (`SoundLayers.Layer.strength`, internal): the director
       reads only whether a part is present (`LayerEvents`), and only the song strip reads the
       strength. With it the deep map's `surprise` (internal), how far each bar is from everything
       before it: the readiest signal for round 5's missed returns and mini drops inside a section.
    2. `DeepMap.pulses`: sidechain, gate, tremolo, wobble and a Reese bass's beating, each a stretch
       with its rate, period, depth and confidence. Nothing reads them: a flock that pumps with the
       sidechain or wobbles with the bass.
    3. The acid line, live: `SynthFeatures.acidFrequency` and `acidSweepVelocity` (only
       `acidResonance` is read), and the sweep's extent, cycle, prominence and bass pitch
       (`SweepReading`): round 4's TB-303 rise.
    4. Moments with no answer: the largest hit, the quietest point, a fill and a fake drop. A riser,
       roll or filter sweep only times a build's start, and a key or tempo change only weighs a
       section's event.
    5. Each section's rhythm (`SectionReading.rhythm`: four on the floor, half time, breakbeat,
       two-step, tresillo, straight, no pulse) and its swing (internal): the camera's pattern and
       the pulse's shape per part, with item 31.
    6. The track's arc (ramp, arch, terraces, plateau, drone), reverb, grain, loudness range,
       dissonance, chord changes a bar, the beats' chroma, the refrain and the peak's time, all
       internal: for the cast and the looks. Reverb, dissonance, chord changes and loudness range
       are also queued on `spike/local-order`'s plan.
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
    - Changes inside a section. A section is at least 8 s, and a breakdown needs the intensity
      under 0.15, so Gravitational Arch's 13 s without drums at full intensity (287 to 300 s) stays
      inside one main section. Rather than lower those bounds, a moment inside a section where the
      layers' strength or the bar's surprise (1 above) says the texture changed.
    - A boundary placed at the music's step, not at the end of its ramp (round 5's late drop on
      Alegria, `SectionFinder.boundaryFrames`).
    - A slow filter opening over bars. A riser must climb 0.2 bands a second over 4 s, so an acid
      line or a pad opening over 8 or 16 bars reads as nothing (round 4). With the brightness over
      a section queued on `spike/local-order`.
    - Arrivals: planned only for ranks 1 and 2, only on a track with no drop, and answered only
      with a swell (Score.swift:124, Director.swift:601). One after a breakdown, on any track, gets
      a real answer (round 5).
    - Maps with no beat grid. "Vacuum Boogie" has beat spans and no `beats`, so its bars, phrases
      and the snapping to them fall back. First count how many of the library's maps have no grid,
      and on what music.

**The order from here (2026-12-17, night, the owner's "continue the build"):**
1. The camera's two-step (round 4, said twice), read first and then fixed.
2. Item 27 slice 1, hits that travel, and item 16's more ways to show stereo: both in
   progress, resumed.
3. Item 26 slices 1 and 2, with the liked snapshots seeding the keeps.
4. Item 29 slice 1, a slow body under fast accents.
5. Round 4's analysis notes: the drop missed at Alphawave 9:12, the acid line's rise.
6. Round 4's look and camera notes: longer strands, rings that pull apart, a longer blend
   of looks sometimes, a camera that explores from inside (with item 15's leftovers).
7. Item 27 slices 2 to 4, then item 25, item 28's spikes (the owner, 2026-12-17, late:
   "do the spikes if you get to them"), item 12's legibility leftovers, then items 18, 19
   and 20.
8. Queued by the owner on 2026-12-19, after populations: `UPnPOutputTests`. Two pause and seek
   tests against the fake renderer hang until the 600 s kill when the test targets run side by
   side, and all 68 tests pass alone in 11 s. Find the cause and fix it; failing that, run the
   target alone in `scripts/test`. It isn't visualizer work, but it costs a rerun on most
   landings.

The owner on what landed that night (2026-12-17, late): the bass return "wasn't super
obvious", and the piano "still seems like it is a consistent linear line of punches". Both
go back in after item 26's slices: a bass return that reads at the default, and piano
answers that vary in kind, place and size from note to note, where ADR 0441's four kinds
still read as one row of punches. Piano built (ADR 0450): each note's place spread in two
dimensions by a seeded draw inside the box its diagonal place spans, its kind by its character (a chord
or a soft note swells, a loud lone note punches), its size 0.4 to 1.05 by its strength; for
the owner to judge live. Bass return built (ADR 0450): at Chubrub the look had just changed to
a field form, to which the kick's throw gave way whole; after a return the throw is lifted by
1 plus 5 times the return's share and crosses a field that much more, each particle its own
way. A modest change in the strips; the owner judges it live.
**The owner on the audition, 2026-12-18, after slices 1 and 2** (item 26): "the idea with the
audition is that in audition mode the director stops changing scenes and major parameters.
i want to be able to reroll major and minor paramaeters to quickly find combinations i
like. in audition mode, a label should appear for a short period of time on the top left of
the visualizer indicating the scene and overview of parameters (without being overly
descriptive listing every combination)". So: the mode holds the scene and every major value
the director would change on its own, not only the look's pick; G is the major roll and R
the minor; and each roll, step, recall or change of the middle shows a short label at the
top left for a few seconds, naming the scene and the look in a line or two.

The owner again, the same day: "rerolling in audion mode should use the fastest
ease/transition". A roll, a step and a recall change the picture by the fastest change of
look the director has, not over a bar.

And: "audition mode should have a way to enable/disable it (which goes back to normal
director mode, etc)". One key turns the mode on, holding what is on screen with no roll, and
off, back to the director.

**Less ceremony, from 2026-12-18.** The owner: "this visualizer is not a critical production
tool. we should have tests to stop real crashing code, but we don't need endless tests for
every strct behavior, since much of it is emergent afterall". A visualizer slice now exits
on: one smoke test (it runs at the default without a crash or a NaN, and has some effect); a
lever at 0 giving the old picture; tests where the logic has an exact answer (files, parsing,
detectors); and one `./scripts/check --changed` on the merged tree. Dropped unless something
looks wrong: named mutation runs, a test per behaviour, blind judges, strips at 2,000,000 and
the tables of measures, an ADR for a decision that is obvious, a soak after every landing (one
a batch). A builder hands back within about 90 minutes, and two build at once on the primary
Mac. Not changed: exact-match tests, soak bounds, and existing tests, which a builder reports
and doesn't delete; whether a broken test of emergent behaviour may go is the owner's to say.

**When the queue runs out, and when `mbp2021` is down** (the retro, 2026-12-19). Before the
orchestrator says nothing is left without the owner, a read-only agent audits this section for
work that can still be built, about a minute's job: on 2026-12-19 the orchestrator stopped for
7 h 43 min while the plan still held a list of it. While `mbp2021` can't be reached, a batch's
soak runs on this Mac whenever no builder is using its GPU, and doesn't wait for `mbp2021`:
that night 14 commits went 11 h without one, and one of them had broken
`theLitShareHoldsOnACalmSignal`, which took a bisect and a 64-minute fix.

**Item 27 slice 3, bonds that form and break: built, shows nothing, not landed** (2026-12-18;
branch `worktree-agent-a0a6c06b13ad010da`, commit cafdb4df, with a second attempt's code in
the scratchpad's `medium-3/attempt2.diff`). The bonds form and knit (about 198,000 links at
100,000 particles) and tear on hits, but no strand or membrane shows at 500,000: the flow
and the alignment already move neighbours together, and a chain of dots a few hundredths of
a radius apart isn't a line. Longer links, chains along the velocity with a bending pull,
and more light on knitted particles changed nothing; drawing each bond as its particle's
streak gave the felt the owner rejected. What might work is different in kind: long chains
pulled tight across many cells, or bonds drawn as their own thin curves, which is the
owner's to choose.

**Item 27 slice 4, phases of matter: built, fogs a drop, not landed** (2026-12-18; branch
`worktree-agent-aa52ac6fbe87c8a2a`, commit 5db7b784, director side only). One temperature
moves the mood's noise, alignment, cohesion, separation and top speed. The hot end shows
clearly, as a gas: at 0.5 as at 1 a drop's shaped body becomes a fog ball, which the owner
has rejected. The cold end's lattice drew a felt of hairs and was taken out; cold forces
alone read dimmer and stringier, not solid. Ideas for another try: a hot end that keeps the
form and loosens only its edge, a much narrower swing, or the temperature scaling the drop's
own answers. Frames in the scratchpad's `medium-4/`.

**Item 27 slice 4, phases of matter, second try: keeps the form, too faint to read, not
landed** (2026-12-19; branch `worktree-agent-a72b8f8b278074766`). The temperature works on the
body's edge only (`MatterHeat`, cells thinner than the flock settles at): hot, a surface band
churns on a fine flow while the strays beyond it are pulled in; cold, the edge is pulled up the
density's slope and the flock drawn toward its cells' mean velocity. Lever 0 is bit-exact (a
position hash over 300 directed frames matched). The drop keeps its shaped core with a bristly
fringe, no fog ball: on Caspa's drop (50 to 90 s, 500k) fog was 0.022 at 0 against 0.025 at 1,
and 0.024 against 0.024 on a rerun, with sharpness and lit share level. But the fringe is faint,
the form holds no differently in the figures, and at a stronger boil the fog rose (0.043). The
cold end barely shows:
One More Time's breakdown is unchanged in every figure, and Caspa's intro is dimmer (lit 0.088
against 0.073), not crisper. Left to try: the third idea, the temperature scaling the drop's own
answers. Frames in the scratchpad's `phases2/`.

**Spike 28.4, anticipation: done, the recommendation is to drop it as built** (2026-12-18;
branch `worktree-agent-a21671ce5c51abb49`, commit e1a50086, with its page
`docs/visualizer-spike-anticipation.md` on that branch). The map foresees too little: sure
phrase ends on few tracks, stops and fills almost never, nothing on calm music. A
force-only tightening over the last two beats changed the flock's spread by 1 to 4%, and
late, 130 to 250 ms after the downbeat, under the look jumps and camera moves a phrase
boundary already carries; watched alone nobody would see it. If revisited: lean by
withholding (hold back the director's own boundary moves and the kick's throw for the last
beat, then land them on the event), or answer a stop itself with stillness. The spike also
found that the four corpus tracks with no grid get no beat at all, their cached maps'
`beats` and `beatSpans` being nil; whether that is right is not checked.

**A sweep of 2026-12-18's new defaults over the corpus found no regression** (six tracks,
one 30 s passage each at 500k, every new lever at 0 against the defaults; the tool is
`CorpusFull` with `VISUALIZER_CORPUS_FROM` and `VISUALIZER_CORPUS_PARTICLES`). Fog,
contrast, framing and GPU time held. The one flag, Incandescent at 120 to 150 s with a
median lit share 30% lower, was the measure and not the picture: the passage has a dim
state and a bright one, each as bright in both runs, and the camera floor's pull-back
between them came 0.7 s later, which moved the median across the gap (mean lit -1%). The
evolving style moved no light gene there by more than a few percent, so no light floor was
built. Judge such passages on mean lit with p10 and p25, not a 30 s median, and rerun once
before blaming a lever for under 10%: two runs at the same settings differ by up to 11% in
a 3 s bin, the GPU's twice-a-second reach and fog count being skipped while the last is
still out (`CameraFloor.countSeconds`). Not covered: camera turning speed, a second
passage a track, and Harry Hunt's dip at 38 to 47 s, which follows Kept Looks' picks.

**The visualizer takes hold at once after a pause or on a mapped track** (2026-12-19). The
owner asked why it took seconds to come back. A pause now holds the intensity's measure from
just before the music fell, through 0.6 s of the rise after it, and the sleep wakes over
0.25 s, so a resumed song is at strength in about half a second instead of about nine. A
new mapped track starts its level and low bands from the map's where it starts, and takes
the map's onset rate once its first 2 s count between half and twice the onsets the map
gives, so it is at strength in about 2.4 s instead of about 9; an unmapped track still
listens in over about 9 s.

**The fish bowl: cause found, three tries at a fix not landed** (2026-12-19). On calm round looks
(nova, sphere) the bowl has two parts. The glass is the bound's spring: `boundBand` only softens
it for a flock faster than the spring can hold, so on calm music the free particles pile at the
sphere's wall. The ball inside is the form's own guide: a nova with no burst is a sphere of its
core's radius. Centering pull, cohesion and Shape Share change nothing. The director raising
Self-held on round looks (lever Own Outline, bit-exact at 0) showed no gain in stills: letting
go of 0.6 of the bound keeps the rim, and all of it trades the rim for a wider, dimmer halo
round the same ball. A turning, lobed resting core for the nova was built and never judged (no
held nova showing at the stills), and the same on the sphere's guide broke the lever-at-0 hash
every way tried. Kept unlanded on `bowl-fix` (a8be2a7a). Next, if taken up: judge the nova's
outline on a pinned nova, and soften the bound on calm music in `boundBand` itself.

Open from the night of 2026-12-17 to 18, none of it blocking:
- **The pinned and rebuilt kernels differ on loud frames.** `aPinnedKernelStepsLoudMusicAsTheRebuiltOne`
  reads frame 60 alone and holds 1 half-float unit there with the camera's glide pinned to 0
  (49826454). Over frames 61 to 99 the mirror and the tunnel spike for single frames, to 15
  units at glide 0 and 36 at the default. The term that compiles differently was not found.
  Finding it is a slice of its own; the test's bound stays.
- **Hits that travel** (ADR 0445): a blind judge preferred the old kick in three of four
  pairs, so it lands at 0 for the owner to try at 1 live. Snare and piano wait on that.
- **The lattice** costs 10 to 12 ms a frame on the GPU, the dropped frames in round 4's
  snapshots: perf work for `mbp2021`.
- **`mbp2021`** is behind Tailscale's SSH check since 8b12307f; nothing after eca01947 is
  soaked there.

Waiting on the owner: whether the pause's clump measure asks for the picture he wants (ADR
0443, built and not landed). The older unlanded builds (ADRs 0424, 0415, 0405) are decided
at item 18.

Detail, item by item (the numbers below are the build-order numbers):

Landed before the items, on 2026-12-12, to d5c4bc65. `./scripts/check --changed` over all of it passed at 9106bfd0
(soak tests excluded); the full gate has not run:

- **HDR accents** (99t6, 736de846): free at headroom 1. On `mbp2021` at headroom 4 they cost 0.3
  to 0.95 ms at 3456 wide and 0.4 to 1.6 ms at 5120 wide, where burst and zoom are over 8.33 ms in
  every frame. The 8-sample hold is 85% of the tone pass's rise; the fourth plane's atomics are
  0.3 to 0.7 ms of the raster's. Their look on a real HDR screen is not yet seen.
- **Form and field** (ADR 0282, 0d2ecf7c), and the **older formations** under the same lever
  (d5c4bc65): lattice, sheets, rings and columns with their measures drawn per showing. Soak on
  `mbp2021` green (308 tests; rings 0.284, lattice 0.259, sheets 0.242, columns 0.233 against
  0.3). On calm music the lattice's emblem is gone and the rings fray; the sheets barely change.
  Landscape and sphere rows recorded upward (69f676f9) by a headroom-1 delta on headroom-4 rows.
- **The window opens at once, in two compile stages** (ADR 0284): not measured on the 2015 Mac.
- **The orbs' lead gives way on hard music** (ADR 0271, 51e36daf).
- **99v-c:** the trackers, and riff, sweep, accents and surge as rows in `LeadVoice` (the sweep
  and the surge never reach the floor on real music; the corpus figure is not taken).
- **The fountain as a jet** (ADR 0283), on by default since b78e5d33 (the owner, 2026-12-12: "the
  whole point was avoiding the look of what lever 0 is"). The old fountain, the two soak tests
  pinned to it, and the Fountain Jet lever and its test are deleted (the owner, 2026-12-12: "go ahead and delete the old
  fountain"). Compiled in, the jet's code costs the landscape's steer 0.2 ms on `mbp2021`; not
  measured since the deletion.
- **Nothing jumps, parts 1 and 4** (02e4a921, b925eed5): a third shape fades before the new one
  rises, and a shape after a retie rises over a second.
- **The pre-commit hook** (daeb5e68): the owner links it with `./scripts/setup`.

1. **The lane on `mbp2021`:**
   - `8a131232` on `worktree-agent-ae93486441ffdfa0d`: the accent hold taken only where it can
     change a pixel. Digests exact on both Macs; −0.2 to −0.6 ms at headroom 4 from two clean
     runs. It landed as dd5eac8a.
   - The fixture at headroom 1 with HDR rows beside it (patch `r20-hdr-rows.patch` in the round 20
     lane folder): three record runs, ADR 0251's text, and an independent review.
   - The older formations' timing against 9106bfd0 (running at the boundary; tables under
     `.claude/worktrees/agent-acddbdca8ece7c2ad/.build/remote/mbp2021/visualizer-perf/`).
   - Dropped in round 20: `p20-spriteskip` (no saving), `p20-lazyfray` (digests differ).
   - Later: the fourth plane's atomics, the splat's two speeds, the splat rise since 4e9e983f,
     the lane director's determinism, rows that time a real mingle.
- **The frames' stack** (ADR 0288). Implementation plan:
  1. Measure the deepest director frame on `RenderLoop`'s own thread in a debug build, by
     painting the stack, against the thread's size; read the five largest frames from the
     debug and release objects.
  2. Run the frames on a thread of their own with an 8 MB stack in place of the dispatch
     queue's 512 KB, keeping the loop's order and close guarantees and its tests as they are.
  3. One test that the deepest path leaves half the frames' stack, and the ADR.

2. **The part boundary's results** (2026-12-12, at 8f66e6a9):
   - **The full gate** ran end to end on a quiet Mac for the first time. Every step passed but
     `test`, on two tests. `DecodeCheckTests.aFileThatStopsDecodingPartwayIsDamaged` fails alone
     too, since `mbp2026` went to macOS 27.2.1 that day: fixed in f93b9a48.
     `MusicReadingTests.theFrameworkRunsOnAGeneratedTrack` read 12.9 s against its 5 s bound in
     the gate and passes alone; it first ran on this Mac that day (Music Understanding needs
     macOS 27).
   - **`mbp2026` is on macOS 27** (the owner, 2026-12-12): Music Understanding runs may use
     either Mac.
   - **The owner's seventeenth note**, on the running app (word for word in
     `/Users/dylanfisher/projects/music-player/.build/orchestrator/specs/organic-shapes-spec.md`):
     helix, galaxy, sphere and rings are good, and the window opens at once. The jet is "too
     small, stuck in sphere" and needs "big and exciting emergent behavior, like the helix". The
     wave terrain "looks like a drawing on top of a field of static", too small, and should wrap,
     curve and fill the view. The lattice and the columns are washed out, too 2D and too alike,
     and want more structure on ambient music too. Dense areas clip to bright splotches on the
     XDR screen. Decided: the old fountain goes, and item 10 moves ahead of the shape work.
   The work from it, in order. Research:
   `/Users/dylanfisher/projects/music-player/.build/orchestrator/research/note17-shapes.md`,
   `note17-white-splotches.md` and `item10-pulse-drums-build.md` beside it.
   - **A0, the old fountain deleted**, with its two tests and the Fountain Jet lever (landed, 572b11f3).
   - **The white splotches:** stills at headroom 1, 3.2 and 8 say whether it is the accents or
     plain density at the flock's cap; then the bright-area ceiling (99t6's unbuilt slice 3) or
     a softer dense plateau.
     Implementation plan (the softer plateau, ADR 0285):
     - A Dense Light tune, 0 to 1, default 1, read through the director's values into a new
       `dense` uniform; at 0 the tone pass takes no taps and is today's to the bit.
     - In both tone passes, for a pixel over the knee, the mean brightest channel at eight points
       1.5% of the frame's height away (scene and tiles); where that mean passes the knee by more
       than the flock's room, the pixel's light over the knee is scaled by room over that excess
       (to the strength's power) before the roll-off, so a dense core's streaks land on the
       curve's slope, not its cap. Its least channel, the white, comes down more than its colour,
       so the core keeps its hue. Sparks and thin lines, with dark surroundings, are untouched.
     - A probe test of the tone (exact at 0, dense pixels lower and keeping their order at 1)
       and one wiring test that the tune reaches the tone pass from the panel.
     - Stills before and after at headroom 1, 3.2 and 8: the jet's calm and hard cores, a dense
       ribbon, the helix and the sphere; the share of pixels within 5% of the cap.
   - **Item 10, the pulse, the drums and the build**, ahead of the shapes below.
   - **S1, the jet and the terrains take the helix's frame:** the close camera, the size and
     place off centre, the coherent steering and the organic light that `ShapeKind.organicField`
     gives the helix. They may leave the frame, as the helix does.
     Implementation plan:
     - `ShapeKind.organicFramed` beside `organicField` (the field forms, the fountain and the
       terrains) and `ShapeMix.organicFramedWeight`; `ShapeOrganic.draw` and `advance` and
       `FlockOrganicMotion.share` read it, so the camera's radii and follow, the size, the
       stand and the coherent steering reach the jet and the terrains. `organicField` stays the
       shader's field path; no new kernel.
     - The fountain and the terrains get the `.object` character, with view odds of their
       own: the terrain never along its axis, the jet now and then end-on.
     - The stand (`organicF`) moves the terrains' places, their free flock's stream and the
       jet's core. `CameraFraming.jets` keeps its tilt and loses its pull-back.
     - The light's two traps: the terrains' held particles take the treatment's cover, and the
       jet's dark baseline rises to 1 as the treatment comes in, so `organicLight` alone dims
       the free flock.
     - `theFountainJetStaysInFrame` becomes the field forms' framing; one wiring test for the
       jet and the wave terrain; `Note17Stills` on corpus tracks; ADR 0287.
   - **B1, the terrain bends:** a continuous bend up to a nearly closed tube, a saddle or bowl
     term, a twist; the free flock follows the surface.
     Implementation plan:
     - `TerrainBend` in Choreography, a value type the organic treatment owns, drawn per
       terrain showing from a stream of its own: the bend 0 to 1.7π, its way across the plate
       (drifting), a saddle or bowl −1 to 1, a twist either hand to 0.8π, the waves' height
       (0.5 to 1.45 of today's) and wavelength (0.5 to 1.3 radii). Each eases; the bend
       wanders over 12 to 40 s, grows with the intensity and breathes with the bass.
       `ShapeOrganic.Frame` carries it as two vectors, the legacy frame the neutral values.
     - Two uniforms, `terrainBend` and `terrainWave`, with four panel levers (bend, saddle,
       twist, wave range, each 1 by default) that scale the showing's draw.
     - `FlockTerrainShaders`: the bend's map of a plate place and its normal, and its inverse
       for the free flock. Both terrains, which share the plate, bend their places;
       `oneBodyAround` gathers and streams the free flock about the bent sheet, round the tube
       as the bend closes. At bend 0 and twist 0 the old code runs untouched.
     - The Swift mirrors (`place`, `offTerrain`) take the bend; one wiring test; Note17Stills
       gains pinned-bend shots; ADR 0289.
   - **A1, the jet's body:** the whole flock entrained, girth and turbulence, kink and bend,
     billowing lobes.
     Implementation plan:
     - `FountainJets` draws a body per showing, its draws appended after the side's: the
       entrainment, the girth, the churn, the kink and its waves, the bend and its way, and
       the billow; each wanders over 12 to 40 s, and the bend's way turns slowly.
     - Four levers in the Look group, Jet Entrainment, Jet Girth, Jet Kink and Jet Billows, each
       0 to 1, at 0 S1's jet: they scale the drawn values into two new uniforms,
       `fountainBody` and `fountainBend`.
     - In `fountainFlow`: the entrainment widens the structure's reach and the free flock's
       rate, and adds a recirculating cell the size of the form on each side (in toward the
       base, up the column, out at the head, back down outside); the girth widens the channel,
       which swells along its length; the churn rolls the channel's edge into billows; the kink
       and bend move the axis (a corkscrew and a curve, the flow following the bent axis); the
       billow grows the lobes and spreads them. The drive and a kick move the entrainment and
       the girth. At the uniforms' zero the flow returns S1's.
     - ADR 0290; one wiring test; an exact-match test at the levers' zero; stills.
   - **B2, the terrain stops looking like a drawing:** the 12 rings' stiff places made a
     contour map wherever the sheet faced the camera. The owner: the pattern should be 3D and
     come from forces the music drives, not repeat cymatics.
     Implementation plan:
     - One cheap still each of two force fields on the sheet, beside a still of cymatics:
       standing waves a quarter of the spectrum each, particles gathering at their nodes; and
       wells a band each that draw particles in and raise or sink the sheet.
     - The chosen field takes a held particle's place off its ring to where it is on the
       sheet, moved by the field, with the sheet's own height and the bend; light from the
       field's slope.
     - `TerrainBend` draws the pulls per showing (0.6 to 1, last); a Terrain Pulls lever
       scales them into the spare `terrainWave.z`; at 0 the old picture bit for bit.
     - ADR 0293; one wiring test; a draw test; stills oblique and along on both tracks, the
       landscape and cymatics too.
     Result: the wells (ADR 0293). The standing waves were cymatics again, curved strokes.
     Stills in `.build/note17-b2/fix/`: no rings on calm or hard music, a lit body of folds
     and mounds and a lit relief surface. A first round mixed the ring place in by the
     pulls and left faint rings on hard music; the pulls now scale the wells instead.
   - **C1 to C3, the lattice and the columns:** a drawn structure that keeps its pull on calm
     music with cross-element damping; off-axis views, a depth cue and two scales; the columns
     as pillars, off the square grid, so the two stop looking alike.
     - C1 implementation plan:
       - One still first: the lattice and the columns on 02 with the calm give at 0, to see
         whether the give is what washes them out.
       - `FormationMeasures` draws a `structure` (0.6 to 1, even) and a drag (2 to 4 /s)
         per showing from a stream of the showing's own; the panel's formation has 0.
       - `Ambience.Frame` keeps the calm share of the formations' give apart, so the renderer
         takes it back by the structure for the lattice and the columns only.
       - For those two: their far-side loss eased by the structure and motion across a line or
         a column damped at the drag by it, in `oneBodyFormation`.
       - A Calm Structure lever (Tune, panel row, help, ADR 0267 row) scales the drawn
         structure; 0 leaves the picture as it was.
       - Tests: exact at the lever's 0; structure reaches the kernel past the director's calm
         give and tightens the lines. Stills before and after. ADR 0291.
       - Round 2 (ADR 0291): no calm gate, so 02 gets it too; hard music half of it; the
         flock's own density pull given up by the firmness, which had gathered firm lines into
         beads on 03; no eased unevenness.
3. **The hard look's light on the older formations:** on hard music all four are a blown-out blob
   at either lever setting.
   Implementation plan:
   - Stills first, of 61eb5606, with `Note17Stills`' new shots of the four on 06 at 12 and 30 s
     and on 25 at 40 s, and `stats.tsv` (fog, white, luma white, lit and washed-out shares, the
     ceiling's exposure). What they show: no white plateau left (dense light), but the masses
     lose their hue. On 06 at 12 s the layers' near-gray kick (`tint.w` 0.49) turns the dense,
     bright lower half pastel (washed-out 0.09 sheets, 0.08 rings, against the helix's 0.02);
     on 25 the complement palette's two opposite hues, a particle each, add up to gray on every
     dense line, and the hits' wash whitens what is left. Every particle of a formation is lit
     on an element, so the sum of mixed hues covers the frame; the field forms keep hue because
     `organicLight` tones each held particle warm or cool by its side to the light, dims it off
     a focus plane and caps a crowded stretch's light.
   - The fix, in the light: a Formation Light value (Look, 0 to 1), moved by the orchestrator
     (more on hard music, little on calm), into the spare `shapeLight.w`. By it the formations'
     particles are toned as the field forms' are, warm toward the light and cool away, by
     where they lie across the formation and the face of their element, so neighbours share a
     hue and a dense line keeps it; dimmed off a focus plane at the flock's center; and their
     light capped where they crowd past their settling density. At 0 the light is the old one
     to the bit.
   - One wiring test (the value reaches the kernel through the director and moves the lights,
     not the positions); stills after, same shots, before and after on one sheet. ADR 0298.
   Result: the Formation Light (ADR 0298), in a pass of its own after the steer, since in the
   steer kernel its code moved the sheets' light at 0. Fix round: the tone, the focus dimming
   and the crowd cap follow how far the color is being grayed (the layers' gray share doubled,
   the complement or triad palette, the hit's wash), and the tone holds each particle's
   brightest channel. Stills in `.build/item3/fix/` (`sheet.png`: before, round 1, fix): 06 at
   30 s keeps its hue and light (lit share within 6% of before, washed-out 0); 06 at 12 s and
   25 at 40 s keep the warm and cool gain (06 at 12 s washed-out 0.090 to 0.046 sheets, 0.083
   to 0.032 rings, 0.024 to 0.004 lattice); the rings' core on 25 is still pale (0.040 to
   0.055) and the lattice's on 25 a dim blue-gray.
4. **The shapes after it:**
   - **Force parameters, not presets** (the owner, 2026-12-12; the rule for every shape slice
     from here): a shape's defining quantities are continuous, drawn per showing from the seed
     and moved by the music, not constants or picks from a short list. The survey, most
     preset-like first (fountain, torus knot, attractor, Möbius, the bands drop, then landscape,
     cymatics, sub-flocks, mirror), is
     `/Users/dylanfisher/projects/music-player/.build/orchestrator/research/shape-presets-survey.md`.
     Each shape's slice takes its row; the torus knot, the attractor and the Möbius get a slice
     of their own.
   - Implementation plan (one slice and commit a shape, in the survey's order; the jet's is
     done):
     - **Shared:** `ShapeProportions`, a small value type the organic treatment owns as it owns
       `TerrainBend`, draws a showing's proportions from a stream of its own and eases them
       over 2.5 s; the music moves them within the showing. One `FlockUniforms` lane at the end,
       `shapeForm`, carries them as offsets from the old constants, so all 0 is the old shape
       exactly. A Shape Proportions lever (Look group, 0 to 1, default 1) scales the drawn
       offsets, with its Tune entry, panel row, help and ADR 0267 row. Stills shots added to
       `Note17Stills` for each shape on 02 and 06 at 12 and 30 s, the before taken at the base.
     - **Torus knot:** a field form (`organicField`, `organicFramed`, the `.object`
       character), as the helix, torus and sphere are: its guide is the knot's nearest point
       (a candidate per wind round the axis, refined by two Newton steps), so the flock is drawn
       in by its wells, carried along the knot, swirled round it and thrown out by a kick. Its
       core radius (0.8 to 1.2 of the old) and tube (0.7 to 1.5) are drawn per showing; the
       tube breathes with the bass and opens with the intensity on hard music, a looser hold.
       The winding numbers stay the variant: a knot's are whole. ADR 0302.
     - **Attractor:** the Lorenz flow's σ (8 to 14), ρ (24.5 to 40) and β (2 to 3.2) drawn
       per showing; ρ rises with the intensity (the wings open), σ with the build; the frame's
       scale and center follow ρ, so the figure stays in its radius. Framed as a field form
       (`organicFramed`) with the organic light, if its stills read. ADR 0303.
     - **Möbius:** a field form whose guide is the strip's nearest point (the center circle,
       across the strip clamped to its width); its ring (0.8 to 1.2) and width (0.7 to 1.8)
       drawn per showing, the width breathing with the bass. The half-twists stay one: a
       whole count, as the knot's. ADR 0304.
     - **Each slice's exit:** one stills round (`Note17Stills`, calm 02 and hard 06 at 12 and
       30 s, a before sheet) into `.build/item4/`, one wiring test with a named mutation, and
       `hardTechnoStaysTightWithoutCollapsing`'s figures for the shape. A framing-camera known
       issue goes only when its test passes without it.
     - **Left for later slices:** the bands drop, the landscape's 16 rings, cymatics' mode
       table, the sub-flocks' slots, the mirror's planes, and the easy uniforms of the survey.
       Cymatics, the sub-flocks and the mirror landed under items 11 and 12.
     - **Not built, waiting for a spec** (2026-12-15, read at 00cb8901): the plan names the
       other three and the survey gives only their constants, with no ranges and no music.
       - The bands drop: the counts 2, 3, 5, 8, one a beat (`MacroEvents.bandCounts`). The
         shader needs whole counts, as the knot's windings. Missing: what is drawn per drop
         (the first count, the growth, the beats a step), its ranges, a stream for it (the
         drop's one draw, `variant`, is the tilt's), and what the music moves.
         `DirectorDropTests.theBandsCountJumpsOnEachBeat` matches the four counts exactly,
         so the spec has to say what it checks instead.
       - The landscape's 16 rings: one ring a band of the analysis's 16 (`shapeBandRings`,
         `FlockUniforms.shapeBands`). The song's pulls (ADR 0293, 0.6 to 1 a showing at
         defaults) already take the particles part way off the rings toward even places.
         Missing: whether the rings stay at all, a count's range, and how 16 bands map onto
         another count.
       - The easy uniforms: some are done since the survey: the helix's coil (ADR 0335),
         the wave terrain's height and length (ADR 0289), the tunnel's radius as its walls
         (ADR 0352), the rings as hoops (ADR 0354, waiting), the shatter's clump count.
         Still constants: the galaxy's arms (`round(variant)` on the field path), scatter
         0.35 and thickness 0.08; the sphere's lobes, still ignored on the field path (the
         survey's gap); the torus's 0.55 and 0.2 on the places path; the lattice's thirds;
         the field, vortex and shells multipliers; the drop moves' 0.32 sphere, spring 14 and
         5.3, the shatter's and shockwave's timings and the 3 by 3 by 3 grid. Missing: which
         of these to draw, their ranges, what the music moves, and how many commits.
     - Result, torus knot (ADR 0302): a field form with its proportions drawn per showing.
       Stills in `.build/item4/knot/` (before in `.build/item4/before/`, `sheet.png` beside
       them). Before: a small clean tube in the middle on grain, on both tracks. After, on 02
       at 12 s: large warm and cool lobes swirling through the lower two thirds of the frame,
       the knot's loops readable as streams in depth; at 30 s one bright strand crossing the
       frame with diffuse lobes round it, the knot as a whole not read. On 06 at 12 s, close:
       a broad warm band across the frame, little of the knot; at 30 s a dim even fur with no
       structure, worse than before for reading a knot. The wiring test
       `aKnotsProportionsReachTheKernel` fails with the guide's core and tube read as the old
       constants (farthest apart 0.0 against 0.69). `hardTechnoStaysTightWithoutCollapsing` with the knot held:
       occupancy 0.170, order under the field form 0.84.
     - Result, attractor (ADR 0303): σ and ρ drawn per showing and moved by the intensity and
       the build. Stills in `.build/item4/attractor/`: before and after are nearly the same
       frames on both tracks, a small bright figure in the middle on grain (on 02 a disc of
       one wing at 12 s and the two wings as a V at 30 s; on 06 the same, coloured). The drawn
       flow does not read: the figure keeps its size by design, and what makes it a diagram
       is its framing and light, which this slice left (ADR 0303's alternatives). The wiring
       test `anAttractorsFlowReachesTheKernel` fails with the field reading the textbook flow
       (farthest apart 0.0 against 0.74). `hardTechnoStaysTightWithoutCollapsing` with the attractor held:
       occupancy 0.223, order 0.66.
     - Result, Möbius (ADR 0304): a field form whose guide is the strip's nearest point, its
       ring and width drawn per showing. Stills in `.build/item4/mobius/`. Before: a small
       flat cream band in the middle on grain. After, on 02 at 12 s, close: a broad lit
       surface that folds over itself round a dark gap, warm on its near side and cool
       beyond, the twist readable in depth, though bright and furry; at 30 s a thin bright
       vertical seam with a haze to its right, the strip not read. On 06 at 12 s a pale
       surface fills the frame, near white, with little structure; at 30 s a dim haze with
       one faint streak, worse than before for reading a strip. The wiring test
       `aShowingsProportionsReachTheKernel(.mobius)` fails with the guide's ring and width
       read as the old constants (farthest apart 0.0 against 0.20). The framing-camera known
       issue stays: `ShapeLegibilityTests` measures the strip untreated, by its places.
       `hardTechnoStaysTightWithoutCollapsing` with the strip held: occupancy 0.138, order
       under the field form 0.86.
     - Result, fix round for the knot and the strip (ADR 0302's fix round, 0304): both showings
       had drawn the inside view, the camera 0.86 to 1.3 radii from the figure's middle, and
       the cover (under 0.5 at 30 s) and thickness (0.79) let stretches of it go. Now figures
       read whole: outside at 1.9 radii on any music, no calm journey, near the center at
       size 1.5, tube and width within 0.85 of the radius, cover 0.92 to 1, thickness halved.
       Stills in `.build/item4/fix/` (`sheet.png`: before, round 1, fix). Every frame holds
       the whole figure (framed 1.00, camera 1.66 to 1.96 radii from it). The light on the
       figure, `inside`: knot 0.71, 0.38, 0.62, 0.63; strip 0.42, 0.33, 0.49, 0.70 (calm 12
       and 30 s, hard 12 and 30 s). Read: knot calm 30 s and hard 30 s show the loops as warm
       and cool tubes in depth; knot calm 12 s and hard 12 s show the loops small inside a
       fur ball; strip hard 12 s and 30 s show the strip and its twist; strip calm 12 s is a
       small fold in fur, and calm 30 s is still a seam and a haze. On hard music at 30 s the
       frame's lit share is about 40 to 50% of the 12 s frame (knot 0.100 against 0.257,
       strip 0.149 against 0.304), not a tenth.
5. **`SongStripViewTests.theLayersReachTheLanesAfterTheMap`** fails in a whole run and passes
   alone, at low load too: find the ordering it depends on.
6. **Soft speed limits, on by default** (the owner, 2026-12-12): particles get a wider range of
   speeds, and calm music still looks calm. Today the hard clamp (`FlockShaders.swift`, the end
   of the steer kernel) pins every speed between the lowest speed and the top speed. Turning soft
   limits on makes ambient music and fields too fast. The drag is `speedDrag × (speed − top)`, so
   a particle settles about push ÷ drag past the top in absolute units. The director lowers the
   top speed for calm music but leaves the forces as they are, so on calm music that overshoot is
   several times the top speed, up to the 4× guard. All of these are in the slice:
   - **A soft clip relative to the top speed** replaces the drag and the 4× guard. Speed passes
     unchanged up to a knee (about 0.7 × top), then bends smoothly toward a ceiling of headroom ×
     top. Headroom (about 1.5 to 2.5) replaces Speed limit drag, and the knee may be a second
     value. Both are director-driven panel values (rule 7) and go in ADR 0267's table. The clip
     is the same at any frame rate.
   - **A soft floor relative to the top speed:** particles ease down into the lowest speed
     instead of being lifted to it.
   - **Push split into turn and speed:** each force's part along the velocity changes speed and
     is scaled by the top speed. Its part across the velocity turns the particle at full
     strength, so forms and fields still bend paths on calm music without speeding it up.
   - **Calm comes from the forces, not the cap:** the director's calm and pace terms (calm
     slowing, build, swell, wind-down, the pace on `topSpeed` in `Director.swift`) move from
     cutting the top speed to weakening the pushes and pulls: flow strength and flow speed,
     separation, cohesion, alignment, centering and bounding pull, the form and field pulls, and
     the shape holds. Slow then comes from how the flock moves, and the top speed is only the
     ceiling. The top speed may still move with the music, but less. It is not the main way calm
     music slows down.
     Most of these forces the director already moves (ADR 0267): alignment, cohesion,
     separation, centering pull and formation pull through `ParameterOrchestrator`, each by the
     track's character and slow wander. Flow strength and flow speed are moved in `Director`.
     What's missing is the moment-to-moment calm: today `pace`, build, swell and wind-down reach
     only the top speed, the lowest speed and the flow speed. Add one director-driven force scale
     (a new `Direction` value with its own panel value and ADR 0267 row) that those terms drive
     instead, applied in the kernel to every steering force. The orchestrator's per-force
     factors stay as they are, so each force's share still varies by track. Bounding pull stays
     a fixed safety wall, outside the force scale.
   - **A few can still run** (the owner's aim): the ceiling stays high enough on calm music that
     a few particles a local push excites, such as a hit, a note, a squeeze in a crowd or a
     flow's convergence, move clearly faster than the slow bulk. The range of speeds across the
     flock is the point, not a cap on the mean.
   - **Events keep their lift:** Top speed when hit and Top speed in a scatter still raise `top`
     before the clip, so the ceiling follows them. Retune the two for the new ceiling.
   - **On by default:** Soft speed limits defaults to on, with its help text rewritten. The hard
     clamp stays as the off setting for comparison. This replaces the help text fix that item 9
     (99v-c) had.
   - **Retune what reads speed:** speed and ember palettes, tracer fire, White hot, streak
     length, Trails end at speed, and the base top speed (expect about 20 to 30% lower for the
     same feel).
   - **Tests:** `softLimitsChangeTheSpeedGradually` is rewritten for the clip. A new test checks
     that on calm music the flock's 95th-percentile speed stays within headroom × top, with the
     forces weakened, not with the top speed cut, and that a local push still carries a few
     particles past twice the median speed. One wiring test checks that headroom and the
     force scale reach the kernel through every stage that can override them. Seed-pinned share
     tests are re-recorded and the change is noted in the ADR. Stills, soft limits off against
     on, at moments the brief names beforehand: an ambient track, a field takeover, a dense
     groove and a hit-heavy track. Soak on `mbp2021` before landing, since this changes the
     steer kernel.
   - **A new ADR:** the clip, the floor, the turn/speed split, and calm coming from the forces
     through the force scale. Speed limit drag's row in ADR 0267 is replaced by Headroom's.

   Implementation plan (ADR 0294). Every slice changes only the soft path: with Soft Speed
   Limits off, the default until slice 5, the kernel, the director's top speed and every
   exact-match test are what they were, bit for bit (rule 2).
   1. **The clip and the floor.** In the steer kernel's soft path, past the knee (Speed Knee ×
      top) a drag whose rate grows to no end at the ceiling (Headroom × top) takes the excess
      speed, integrated exactly over the step with the rate at the step's start, so a steady
      push settles at the same speed at any frame rate and the curve bends smoothly to the
      ceiling. A particle already past the ceiling, after the top speed fell, eases down to it.
      Under the lowest speed the shortfall eases away at the same rate, so a particle dips
      under the floor instead of being lifted to it. Speed Limit Drag and the 4× guard go;
      Headroom (1 to 4, default 2) and Speed Knee (0.3 to 0.95, default 0.7) are panel values
      the orchestrator moves, with their help and ADR 0267 rows. Tests: the rewritten
      `softLimitsChangeTheSpeedGradually`, a steady push's speed at 30, 60 and 120 fps.
   2. **Turn and speed.** On the soft path a force's part along the velocity is scaled by the
      particle's top speed over the panel's, and its part across is kept whole; the bound's
      wall and a macro-event's spring stay whole. Test: a push across the velocity turns a
      slow flock as far as a fast one's, a push along it speeds the slow one less.
   3. **Calm from the forces.** Force Scale, a `Direction` value with its panel row, which the
      director moves by the pace (calm slowing and the ambience's), the build, the swell and
      the wind-down; with soft limits on, those terms keep a third of their cut on the top
      speed and give the rest to the force scale. The kernel's soft path multiplies every
      steering force but the wall, the macro spring and the events by it; a field form eases
      it to the panel's with the rest of its motion. Tests: the director's split, calm music's
      95th-percentile speed within Headroom × top with the forces weakened, and one wiring
      test that Headroom and Force Scale reach the kernel through the orchestrator, the
      pacing, `DirectedTuning` and the field form's ease.
   4. **Events keep their lift, a few can run.** A hit and a scatter raise the top before the
      clip, so the ceiling follows them; with soft limits on their lift is taken over the
      headroom, so a hit's ceiling is the hard clamp's. Test: a local push on calm music carries
      a few particles past twice the median speed.
   5. **On by default.** Soft Speed Limits on, its help rewritten, the hard clamp the off
      setting; retune what reads speed (the speed and ember palettes, tracer fire, White Hot,
      streak length, Trails End at Speed, the base top speed); re-record the seed-pinned share
      tests and note it in the ADR. Only once 1 to 4 pass. Stills first, off beside on, at
      Vapourspace's Breathe 30 s and 60 s, Wormhole 60 s and Caspa's Louder 39 s, with the
      speeds over the top speed on Breathe and Louder; then measure which of the base top
      speed, the headroom, the knee and the split's scale brings hard techno back inside its
      bounds, before retuning what reads speed.

   Result (slice 5): on by default. The cause of hard techno's looseness with soft limits on
   was the turn/speed split, which on hard music, where the top is above the panel's,
   strengthened every force's part along the velocity up to twofold; a 25% lower top speed, a
   lower headroom or knee, or no `CalmForces` didn't bring it back. The split's scale is capped
   at 1. `aCalmTrackMovesSlowerAndAHardOneDoesnt` reads the top speed times the force scale,
   and the slow trails, the haze's wind and the banks read the top speed times the force scale.

   Result (slice 5, fix round): off by default again, the retune kept for the soft path. Under
   loud forces the soft path let the whole flock run past its top speed (median 1.3 times it,
   against 1.0 clamped), so the circling noise turned it less and the slime gathered it less,
   and a hit's lift, taken over the headroom, gave the bulk half the hard clamp's, which left
   hard techno's forms 15 to 20% tighter. Now most particles' ceiling is their top speed, as
   under the hard clamp, and a quarter, by their own number, may run up to Speed Headroom
   times the unlifted top, fewer the further; the events' lift is the hard clamp's again;
   Speed Knee is 0.9. With soft limits on, every formation's occupancy is the hard clamp's
   within 2% (table in ADR 0294), and five of the six claims that failed pass with their bounds
   as they were. Still short: on a calm signal the lit share's banks don't stand out from an
   even haze (`theLitShareHoldsOnACalmSignal`: contrast 0.797 against 0.795, the margin 0.04),
   so the default stays off; and the range of speeds on calm music is the hard clamp's (median,
   95th percentile and fastest over the frame's top 1.23, 2.15, 3.22 on, 1.23, 2.20, 3.16 off,
   on Breathe), so the slice's aim, a slow bulk with a visible fast few, is not met.

   Result (2026-12-14): the bulk stops at the flock's pace, Force Scale times the top, and the
   knee with it; the fast quarter's ceilings spread evenly up to Speed Headroom times the top,
   and their drive past the knee decays slower, by the cube of the pace over their ceiling, so
   they keep a hit's speed longer. The band, the haze's wind and the formations' and shapes'
   pulls act whole, which fixes `theLitShareHoldsOnACalmSignal`, and the light reads speed over
   the pace (dd983730, 3bbb83f1). With Headroom 3, the 99th percentile over the pace, off
   against on: Breathe 1.94 to 2.54, Louder 1.86 to 2.29, Incandescent 3.35 to 3.49, and the
   calm track's median 0.2645 to 0.244 u/s. Turned on with Headroom 3, five claims failed (the
   stream's fade, the circling noise, the shock's light, the slime's veins, the cells'
   clumping), all from the fast few's slower decay, which carried the fast quarter to its
   ceiling under any steady push (bisection in ADR 0294). Now they coast only while a hit
   lights them or on calm music (c330e2f7), and the five pass with the default on. Over the
   pace, off against on: Breathe 1.93 to 2.06, Louder 1.89 to 2.36, Incandescent 3.40 to 3.51,
   medians within 0.3% on Breathe and Louder and 0.265 to 0.250 u/s on Incandescent. The
   default is still off: Breathe's 2.06 is short of 2.2, and every coast that reaches 2.2 there
   fails the slime's veins at Force Scale 1; at Headroom 3 `calmStaysUnderTheCeilingAndAFewStillRun`
   and the tunnel's `hardTechnoStaysTightWithoutCollapsing` fail too.
   Headroom 3 is not taken (`calmStays` is written for 2). At Headroom 2, with the fast
   ceilings along the square again (78c5e2bd), every claim passes with the default on but
   the tunnel's tightness, 0.1170 against 0.12, which the knee causes (0.1218 with Speed Knee
   1); the default stays off until the knee is settled.
   The knee was not the cause (adb6a820): with no knee for the bulk the tunnel still read
   0.1170, and Speed Knee 1 had passed only because the director wanders the knee past the
   pace. The bulk's floor, eased up, kept a field form's slow particles under it. The bulk is
   now held as the hard clamp holds it, with the pace for the top: no knee, the floor at once,
   and a fall of the pace eased at 64 a second (cut at once, `softLimitsChangeTheSpeedGradually`
   fails; at the few's 16, the shock's light). With the default on at Headroom 2 every claim
   passes (tunnel 0.1214, sphere 0.1246, the shock 1.1009) but
   `theSphereKernelStepsAsTheFieldOnlyOne`, 5.79e-6 against 5e-6: the floor's lift at once
   scales one particle's rounding. An eased lift passes it and leaves the shock at 1.0992 to
   1.0998, so the default stays off. Headroom 2.5 was not tried; 3 fails `calmStays`. Speeds
   at Headroom 2, the 99th percentile over the pace and the median, off against on: Breathe
   1.93, 0.4633 to 1.95, 0.4668; Incandescent 3.41, 0.2653 to 3.24, 0.2401; Louder 1.90,
   0.5988 to 2.02, 0.5979, which meets the speeds' acceptance.

   Result (2026-12-15): on by default at Headroom 2. The owner, asked whether to loosen the one
   rounding bound: "yes do this and turn them on". `sphereRounding`'s velocity bound is 7e-6
   (5.789e-6 measured on this Mac), nothing else changed; `VisualizerTests` with its soak
   tests, `ChoreographyTests` and `VisualizerCorpusTests` pass with the default on, the tunnel
   0.1219 and the sphere 0.1245. Speeds, off against on: Breathe 1.93, 0.4640 to 1.94, 0.4695;
   Incandescent 3.42, 0.2652 to 3.21, 0.2400; Louder 1.91, 0.6056 to 2.03, 0.6063. Stills in
   `.build/item6/on/sheet.png` in the builder's worktree.
7. **Nothing jumps in a frame** (the owner, 2026-12-12, after the fountain's teleport; rule 4).
   Parts 1 and 4 landed (02e4a921, b925eed5); parts 2 and 3 landed as ADR 0306 and the rain's re-entry fix.
   An audit found four more places where the picture changes in one frame. One commit each, each
   with a test that fails on the current code, and stills of the moment before and after:
   - **A third shape dropped from a blend.** The shader has two slots, and `ShapeMix.mixed`
     keeps the two strongest of up to four entries. A change of look that starts while another
     still eases (a new track, a drop, N, a section during a calm drift: `holdsLook` doesn't
     stop these) can hold three shapes. When the new one outweighs the weaker old one, that one
     goes from about a third to 0 in a frame, and every particle on it retargets to the new shape
     at once. ADR 0260 guards the same flaw for a retie (`ShapeDrive`'s `cap`), but not for a
     change of look. The fix: the new shape waits, weighing nothing, until the weakest old one
     has faded out, then rises. On screen the leftover shape dissolves, then the new one wipes in.
     Test: across a change started mid-change, no entry's weight moves more than 0.05 a frame at
     60 fps.
   - **Streams stop dead as their shape leaves.** Rain, the attractor and the fountain raise
     `hold.top` for their held particles at full size until the frame the shape weights reach 0
     (`shapeHold`'s early return), when the clamp cuts their speed at once and they freeze, still
     lit. The fix: scale the shape's `hold.top` by its weight, as its pull is. On screen the
     particles slow over the fade and drift back into the flock. Build it on item 6's clip, whose
     ceiling is a multiple of the same `top`. Test: the largest drop in a particle's speed in one
     frame as the shape fades out stays under a bound.
   - **Rain's re-entry switches on at once.** `shapeWrap` starts when the shape's weight passes
     0.5, and every held particle below the bottom then moves to the top in that frame, a sheet
     appearing in the cloud. The fix: each particle starts wrapping at its own weight, by its
     number, across the fade in. On screen drops start appearing in the cloud a few at a time.
     Implementation plan: `shapeWrap` gates each particle on `0.1 + 0.8 * random01(id * 7u +
     203u)`, a number of its own apart from `shapeNumbers`'s; a test fades rain in over a second
     on the GPU and counts the particles that rise over a shape radius in a frame;
     `NoJumpStills` draws eight frames round the weight's 0.5, before and after.
     Result: built. At 65,536 particles the most that re-enter in one frame of the fade in fell
     from 3,190 (5% of the flock, the frame the weight passed 0.5) to 139 (0.2%), near the
     steady rain's 40 to 70. On the stills the bright sheet that appeared at the top of the
     cloud at a weight of 0.51 is gone; the cloud fills a few drops at a time. Each move is
     still a jump of 1.8 radii for its particle (rule 17), kept as the plan says.
   - **The incoming shape's rise after an interrupted retie.** `ShapeDrive.riseRate` is 2.4 a
     second, 0 to whole in 0.42 s. Slow it to about 1 a second and update ADR 0260's line.
     Result: already landed in b925eed5 (`riseRate` 1, ADR 0260's line amended, a test in
     `FlockShapeTests`); nothing left to build.
   - **Next, if the owner wants them:** a mingle the backstop ends (`DirectorBeats.swift`, the
     band at its cap) moves every particle from its side's forces and shape to the blend's in a
     frame; fade the side ratios out over the unmingle's beat and note it in ADR 0281. The field
     takeover's ease of 2 beats is about 0.5 s to half at 170 BPM; give it a floor of a second.
     The changes rule 4 already allows stay: the one-beat cuts of hard music, a drop's cut, the
     camera's moves.
   - **Streams stop dead, measured** (part 2). On the GPU at 16,384 particles, each particle's
     largest change of speed between two frames at 60 fps, over the frame's top speed
     (`u.motion.y`), and how many particles pass half the top speed in one frame, with Soft
     Speed Limits off and on. A fade is the shape's weight eased from whole to 0 over a second
     after 10 s held (`steerUniforms`, as `rainsReEntryStartsAFewDropsAtATime` fades rain in);
     "steady" is the second before it. Hard music is `DirectorTests.hard` with the director on
     and the rings fixed, frames 600 to 1200.

     | scenario | off: largest, over ½ | on: largest, over ½ | what makes the step |
     |---|---|---|---|
     | jet, fade (steady) | 1.93, 2,111 (0.95, 85) | 4.90, 4,196 (2.36, 247) | the streams' `hold.top`, 2.2 R, whole until the weight is 0; 1.93 is exactly 2.2 R down to the top in the frame it reaches 0 |
     | field-form helix, fade (steady) | 1.00, 239 (0.75, 3) | 2.13, 695 (1.18, 21) | the field's `hold.top` the same way, in the frame the weights reach 0 |
     | rain at full drive, steady | 1.16, 1,284 | 0.38, 0 | `falling`: a drop not of the streams' share, re-entered above the cloud, takes the cloud's branch, its top falls to the flock's, and the hard clamp cuts its speed at once; on, the ceiling eases it at 16 a second |
     | rain at rest, fade | 0.27, 0 | 0.27, 0 | none: its streams fall under the top |
     | attractor, fade (steady) | 0.67, 461 (0.67, 556) | 1.77, 479 (1.62, 562) | free particles beside its dense strands, thrown between the top and the lowest speed by separation (6 over ½ with it off), not the shape's top: its flow is under the top |
     | ribbons, fade | 0.21, 0 | 0.23, 0 | none: the free flock's own steps |
     | hard music, rings | 2.11, 1,206 | 7.18, 16,380 | off: every step over the top is a particle at the grid's edge (`r` 0.98 of the grid), whose outward speed the guard takes in one step; on: steps all through the flock, as the turn-and-speed split scales a struck particle's push by its top over the panel's, up to about 20 |

     Implementation plan, one commit per cause, each with a GPU test that fails without it:
     1. **A shape's top follows its weight.** In `shapeHold` each slot's `top` from
        `shapeDelta` (rain's and the attractor's streams, the jet's stream share) is taken
        times the particle's share of the slot, and the fields' too, and the whole times the
        shapes' weight (`u.shapeLook.w`), as their pulls are. Whole on a steady shape, so its
        picture is unchanged; over a fade the top, and the soft limits' ceiling with it, comes
        down with the pull. Test: the jet faded out, the largest one-frame drop of a held
        particle's speed, off and on.
     2. **A re-entered drop carries its speed into the cloud.** In rain's cloud branch the
        top is the particle's own speed times `exp(-ceilingRate · dt)`, up to its stream's, so
        it slows into the cloud at the soft limits' rate past their ceiling. (Easing the hard
        clamp itself, planned first, was dropped: `softLimitsChangeTheSpeedGradually` pins the
        clamp rescaling every velocity in one step, the comparison setting ADR 0294 keeps.)
        Test: driven rain, the largest one-frame drop, off and on.
     3. **The grid's edge as a force.** A drag on the outward speed in a shell inside the
        grid's reach, growing to the edge, so a thrown particle slows over frames there
        instead of losing its outward speed in one step; the guard stays for what still
        reaches the edge. Test: particles thrown at the edge, the largest one-frame drop.
     Left, with the reason in the result: the attractor's free particles (a force's strength
     beside a dense shape, the flock's own; rule 4 doesn't ask for it), and the split's scale
     with soft limits on, which another branch caps at 1.

     Result (ADR 0306): built, three commits. The largest one-frame drop of a held particle's
     speed as the jet fades out (`aStreamSlowsAsItsShapeFadesOut`, 8,192 particles) fell from
     1.93 to 0.67 of the top, 3.16 to 0.90 with soft limits on; the weight's factor moved into
     `shapeMusicDelta` in the second commit, where each stream's top is set. Driven rain
     (`aReEnteredDropSlowsOverFrames`): 1.14 to 0.50, on 0.22 either way. A burst at the
     grid's edge (`aThrownParticleSlowsBeforeTheGridsEdge`): 2.63 to 0.49, on 4.53 to 2.31,
     the rest the ceiling's own ease past a hit. Each test fails with its line taken out. The
     audit's other rows: the seed at a rebuild and the late frames' cut are left (a panel
     change of the particle count and the frame-time guard, not the music); the rain wrap's
     teleport is kept as part 3 has it; the drawn thump, kick waves and lens went with ADR 0292,
     the sway with its removal; the wave slot cap moved no speed measurably (hard music with
     every kick push at 0 steps as much). No stills: the steady picture is unchanged, and the
     moments that change are single frames of a fade, a re-entry and a throw.
9. **99v-c, the drivers:** the riff, the melody's path, the sweep and the rest as rows in
   `LeadVoice`.
   Built already: slice 1, the riff, the pattern and the surge run live on the beat clock
   (f6a51a4c); slice 3, the riff, sweep, accents and surge as rows (742c9434, ADR 0271). The
   accents and the surge (slice 5) came as rows with their values then, standing down with the
   other leads around a burst (`leadsStandDown`). Unbuilt, in this order, one commit each:
   1. **The synth layer reads the tracker** (slice 2): `ElementLayers` takes the melody's
      confidence from `features.melody`, so a held chord no longer raises the synth layer, and
      `Melody.standing` goes. Test: a drone in the chroma with no tracked melody leaves the layer
      out, a tracked one brings it in.
   2. **The riff's own value** (slice 4): `RiffSteps` holds the melody's key at each change of
      the riff's figure (`RiffReading.changed`), first taken once the figure leads. The riff's
      key for the shape, the orbs' height and its hue (`PitchMap`) read it, so what the riff
      leads steps at its changes and stands still between (rule 13), where the melody's own
      key moves with every note. No new tune: Lead voice scales it. Tests: the held key steps
      only at a change; the riff's shape value holds still over a figure whose notes span an
      octave; a wiring test that the stepped key reaches the form's lean in `Direction`.
   3. **Why the sweep and the surge never lead**: their columns in the trackers' corpus run
      (`VISUALIZER_TRACKERS`), read only, on the tracks the notes name (TMA3, Harry Hunt,
      Göttsching, Josh Wink). A cap or a scale in the driver is fixed; a cause in the
      analysis is reported with its figures and left.
      **Result (2026-12-14), nothing changed in the driver or the analysis.** The trackers'
      run, with the timeline now carrying the resonance's median a second, its 2 s extent,
      the level and four on the floor, over Wormhole, TMA3 and Harry Hunt (Göttsching, Higher
      State and four more were cut for time). The sweep is at or over half its cap on 9 of
      Wormhole's 501 s, 616 of TMA3's 1348 and 186 of Harry Hunt's 304; on 606 of TMA3's 616 the
      extent is 1.5 octaves or more (median 3.7) while the second's median resonance holds at
      290 to 340 Hz. The extent is the min to max of the followed resonance, so a hop that
      reads another harmonic counts as a sweep of several octaves in 2 s, which no filter
      does. Sampled firings, one each 40 s: TMA3 40, 80, 124 s at 336/327/333, 335/331/334,
      338/328/334 Hz (2 s before, at, 2 s after), extent 1.8; 164 to 285 s at 290 to 314 Hz,
      extent 3.5 to 3.9; Harry Hunt 40 to 286 s jumping 317 to 1666 Hz, extent 1.2 to 3.0;
      Wormhole 188 and 489 s at 1400 Hz steady, extent 2.2 and 1.1. None is a filter or pitch
      rising over bars. The surge: Wormhole holds four on the floor on 469 of 501 s and never
      surges, because the riff never leads a second before; TMA3 and Harry Hunt have no beat
      grid. Both caps are under the floor on purpose (`SweepReading.trust`,
      `DrumTracker.kickTrust`), and `theSweepCannotLead`, `theSweepUnderItsFloorNeverLeads` and
      `theSurgeUnderItsFloorNeverLeads` pin them, so lifting either needs the owner. What would
      have to come first: the sweep's extent read robustly (a percentile range, or the
      second's medians over bars) and checked on Higher State's sweeps; the surge read as a
      swell in level over beats rather than a kick after a riff.
      **The extent read robustly (2026-12-14).** The extent is now the travel of the medians
      of eight 0.25 s windows of the 2 s, so a read of another harmonic under about 0.12 s moves
      no median (`SweepTracker.extentWindows`). Four windows were tried first: TMA3 fell to 0 s
      at or over half the cap but Higher State's real sweep fell with it (its peak 0.16 of the
      0.4 cap), as the older windows lag the rise. First 180 s, seconds at or over half the cap
      (0.2): TMA3 120 before, 4 after (146 to 148 s and 179 s, extent 3.2 to 3.5 at 284 to
      322 Hz, jumps lasting longer than a window remain); Higher State 11 before, 3 after.
      Higher State's real rise, 1512 Hz at 163 s to 3449 Hz at 166 s, fired at the cap or near
      it before (confidence 0.39 to 0.40, extent 1.0 to 1.5, jitter included) and reads 0.25, 0.28, 0.30 and 0.10 now (extent
      0.85 to 1.18); the jump-driven firings at 132, 150, 151, 157 to 161 s are gone. Caps, the
      floor and the surge are untouched. Not done: the 0.4 cap and the lead floor are the
      owner's; the extent over 3 octaves with a steady median resonance still happens on TMA3
      where a harmonic holds for a window or more.
   4. **The melody's path** (slice 6): a force in the steer pass that a few percent of the
      particles gather toward, round a point the place's lead's key gives on `PitchMap`'s
      diagonal inside the flock, with a wide, noisy core and no line (organic, not drawn).
      Its weight is a Melody path tune (0 by default until its stills are judged) times the
      place's pull. One uniform lane at the struct's end. Tests: at 0 the picture exact; the
      path's particles gather nearer the point than the rest; the weight reaches the
      uniforms through every stage that can override it.
10. **The pulse, the drums and the build made to read:** a renderer question, since those levers
   show nothing on a still. Research:
   `/Users/dylanfisher/projects/music-player/.build/orchestrator/research/item10-pulse-drums-build.md`.
   Slice 0, measure first, implementation plan:
   - `HitResponse` in `VisualizerCorpus`: a hit reads if `MotionCurve`'s m peaks within −30 to
     +100 ms of it at 1.5 times the median of the quiet around it; the share of kicks, snares
     and hats that read, against as many random times as the null. Logic tests only.
   - Hits from the trackers at one `DrumReading.heard` (0.25), which the reading sheet's drum
     lane uses too; the full corpus run writes `hits.txt` and adds the reads to its figures.
   - `HitStills` (opt-in, `VISUALIZER_HIT_STILLS`): a generated kick, snare and hat track at
     known times through the renderer at 300k, one beat lever on at a time, the table in
     `ablation.txt`; a 12-frame strip of consecutive frames around a kick, levers on and off;
     the same strip for a corpus track by id.
   - No change to the picture; the stale `picture-full.txt` baseline is the orchestrator's to
     rerun.

   Slice 1, the kick as a wave the whole body answers (ADR 0286), implementation plan:
   - `KickWave` (Choreography, new file): a wave on each kick the drum tracker hears at
     `DrumReading.heard` with a low onset within 30 ms, wherever it falls; none on a snare; the
     grid pulse as before where the tracker has heard no kick for 2 beats. Its size is
     `kickWave` times the director's `kick`, so it follows the hardness and is near 0 when
     calm, times one less the share a takeover, a macro-event, a field or a drop move holds,
     and none within `CameraCuts.afterBurstBeats` of a burst (rule 8).
   - `FlockEvents.startWave`: a shock flagged in its unused `shape.w`, from the centre jittered
     by `eventAim`, in a free slot or a wave's own (rule 3). The orbs' low shells shrink by the
     wave's share.
   - `FlockWaveShaders` (new): the front carries what it passes out and back, a displacement
     of a Gaussian's shape added to the position past the speed limit, so it compresses then
     releases with no net drift; a modest light through the existing hit.
   - Values `kickWave` (0.6), `kickWaveSpeed` (3.5 radii/s), `kickWaveWidth` (0.4 radii):
     Tune, TuneHelp, panel, ADR 0267 rows. Logic tests in `KickWaveTests`; one wiring test
     (an exact match at 0, a front that moves the flock at 1); the kick wave alone as a lever
     in `HitStills`.

   Slice 1, redesign round (the wave didn't read, and pushed rings' occupancy past 0.3),
   implementation plan:
   - `HeardKick` (the trigger half of `KickWave`, renamed): one decision, the heard kick while
     kicks are heard, else the grid pulse. The wave and the director's low pulse (`lowOnset`,
     which the light pump, the camera punch and the thump read) both follow it; with no kick
     heard for 2 beats the pulse is today's, bit for bit. The camera cuts keep the grid.
   - The wave's displacement becomes odd across the front (in ahead, out behind), times an
     envelope that rises from 0 as the front leaves its start; a fold cap keeps a front from
     turning particles over. It moves where the particles are drawn, as the thump does, so
     the flock's forces never answer it and the push is zero (moving the particles themselves,
     even net-zero, loosened the rings: 0.310 against 0.284).
   - Its light becomes a non-persisted glow on the compressed band (the comets' and notes'
     `glow`), no hit and no raised top speed. Deeper (about 12% of the radius on a hard kick),
     slower (2 radii a second), Kick Wave default 0.8.
   - `HitStills` counts the waves and pump pulses that land on kicks, off-beat kicks and snares.

   Slice 1b, the kick's wave and thump as forces (the owner, 2026-12-12, rule 17), built
   (ADR 0292).
   The owner compared the drawn wave with the piano's notes: the notes read as physics, the
   wave as a lens. A spike that pushes the particles themselves "is much better". The spike is
   uncommitted in the main checkout's working tree, where the owner runs it, and saved as
   `/Users/dylanfisher/projects/music-player/.build/orchestrator/specs/physical-kick-spike.patch`
   (against 21719432). Implementation plan:
   - **The wave** (`FlockWaveShaders.wavePush`, in the steer pass): a front carries what it
     passes outward at `exp(-x²)` of its distance x from the front in widths, so the
     acceleration is out ahead of the front and back in behind it. A free particle ends as far
     out as the drawn wave's largest move (`waveDepth` times the size) at the speed it had, and
     the flock's forces bring it back.
   - **The thump**: an acceleration out from the center, in proportion to the distance, as the
     thump's share rises, and back in as it falls. The spike's pace (4 distances a second at a
     share of 1) is a guess: set it from stills.
   - **The speed limit**: each raises the particle's top speed by what it adds, only while it
     acts, so the hard clamp keeps the push. No hit is kept.
   - **Delete the drawn versions**: `waveShift` and its calls in `streakOf`, `spriteVertex`
     and `spriteLine`, the thump's scale there (`u.draw.w`), `thumpShare`'s near-plane cap, and
     `FlockEvents.waveFold` if nothing else reads it. The spike's toggle (Physical Kick) goes:
     the forces are the only version.
   - **Directed values** (the owner, 2026-12-12; rule 7): how hard the wave pushes, how hard
     the thump pushes, and how far past the top speed a kick may take a particle are panel
     values the director moves with the song, as it does the others, each with its marker and
     its ADR 0267 row. The spike has one scale for both pushes (Physical Kick Push) and a
     speed allowance fixed at what the push adds: split them into the three values, with the
     allowance as a share of that (0 the hard clamp, 1 the whole push). Kick Wave Speed and
     Kick Wave Width become directed too, unless the stills show the same kick must look the
     same from bar to bar (ADR 0286 kept them fixed for that).
   - **The glow** on the band stays (`waveGlow`).
   - **Measure**: on the spike hard techno's rings framed 0.291 against the bound of 0.3 (0.293
     drawn, 0.284 with no wave), one run, not checked that waves fired in it. Confirm with a
     count of the waves, rerun `HitStills`' table and the 12-frame strips, and scale the push
     by the form's hold only if a form loosens past its bound.
   - **Tests**: a wiring test that a wave moves stored positions and that Kick Wave 0 is the
     old picture (rule 2); `FlockEventsTests.aHeardKicksWaveLightsTheBandAtItsFront` kept. A
     steer-kernel slice, so the soak runs on `mbp2021` before it lands.
   - **ADR**: a new one that supersedes ADR 0286's "moves where the flock is drawn" and its two
     rejections, and records rule 17.
   - **The Lens** (Diagnostics, off by default; Lens Strength, Reach and Twist): the last pass
     bends the picture around each orb, which rule 17 forbids. Remove it and its values in the
     same slice or the next.
   - **The sway** (ADR 0253; the owner, 2026-12-12: "sway gone too - should be recreated in
     physics if we keep it"): the last pass turns, zooms and shifts the composed frame
     (`Sway.swift`, `u.sway`, `Ambience.Frame.sway`). Remove it, in its own slice, with an
     exact match for a frame with no sway. Whether to keep it is open: if kept, it is a slow
     force on the whole flock in the steer pass (a drift and a turn about the view's axis that
     the flock's forces answer), its amounts directed (rule 7), judged on stills and a clip
     against the old sway. The trails then follow the particles, not the frame.
     Implementation plan (the orchestrator, 2026-12-12: remove it now, no replacement in this
     slice):
     - Delete `Sway.swift`, the `u.sway` lane (Swift and MSL; the struct's end untouched),
       the tone pass's move of the frame, `Ambience.Frame.sway` and its wanderer, the
       sleeping flock's sway in `IdleSleep`, the Sway value, its help and ADR 0267's row.
     - Delete `SwayTests` (both its tests test the sway only). One wiring test: with the
       director on over calm music, every pixel the particles light in the scene is lit at
       the same pixel in the frame shown.
     - ADR 0253's sway marked superseded by rule 17. Grep the draw, splat, raster and tone
       passes for any other move of where a particle is drawn.

   Result (slice 1b): the wave (`FlockWaveShaders.wavePush`) and the thump (`KickPush`) push in
   the steer pass, with Kick Wave Push, Thump Push and Kick Speed Allowance directed (defaults 1,
   the spike's); `waveShift`, the drawn thump, its near-plane cap, the fold cap, the spike's
   toggle and the Lens are gone. Kick Wave Speed and Width stay fixed: the push grows with
   their ratio. Hard techno's rings frame 0.288 with 345 waves (bound 0.3); every bounded fog is
   under 0.2. `HitStills` all on reads the kick 0.45 and the off-beat kick 0.00 (0.71 and 0.43
   drawn): a push builds over frames past the measure's 100 ms. On the corpus strips the core
   fills and brightens with the pushes, but no band can be followed across 12 frames.

   Result (the sway's removal, rule 17): done. The tone pass shows each pixel where it was
   drawn; `Sway.swift`, `u.sway`, `Ambience.Frame.sway` and its wanderer, `IdleSleep`'s
   sleeping sway, the Sway value, its help and its ADR 0267 row are gone, and ADR 0253's sway
   is marked superseded. With the director off a frame matches the old one exactly (every value
   of a 960×540 frame at 200k). The sway's wanderer still takes its seeded draws and drops
   them, so the orbit speed and elevation drift after it wander as before: given the sway's
   draws, they had moved `theLitShareHoldsOnACalmSignal` (contrast 0.889 against an even 0.852;
   0.922 against 0.855 with the draws kept).
   `FlockRendererTests.theFrameShownIsTheSceneInPlace` checks that, with the director on over
   calm music, every pixel lit in the scene is lit at the same pixel shown (the sway kept 95%).
   The draw, splat, raster and tone passes move no particle from where it is now; the camera
   punch and the aim's shift of the projection are camera moves and stay. No physics version
   yet: the owner decides.

   Slice 2, the snare (ADR 0296), implementation plan:
   - **The tracker's fault:** a snare struck alone reaches into the kick's band (its body and
     noise leak below 150 Hz), and `shapeOfAKick` let any low rise through whose noise gained
     twice the harmonics, a rule meant for a snare landing with a kick. A low rise is now a
     kick by that rule only if the lows gain more than the snare's body above them (150 to
     600 Hz). A test on the picture's generated bar (`HitBar`, shared with `HitStills`): no
     kick heard on a snare, every kick and snare still heard.
   - **`HeardSnare`** (Choreography): a snare the tracker hears at `DrumReading.heard`, nothing
     from the grid or a mid onset alone, each the other sense from the last. Its size is
     Snare Twist times the director's `kick`, given way and held off a burst or comet as the
     kick's wave is (rule 8), into `Direction.snareTwist`, signed by the sense.
   - **`SnareTwist`** (Visualizer, with its steer-pass function): two thin fronts that leave
     the center one each way along the formations' axis, faster than the kick's wave, turning
     what they pass about the axis by a few degrees and back to its speed as they leave (the
     kick's bipolar profile, tangential), with a glow on the band they turn. One twist at a time; one uniform lane at
     the end of `FlockUniforms` (the twist's angle times Snare Twist Push, its front, its glow
     and Snare Speed Allowance). Fix round: the twist didn't read, so **`SnareSweep`** replaces
     it: a thin plane front that crosses the flock from one side of the frame to the other,
     along the camera's right, so it is always seen side on, and shoves what it passes along
     the camera's up (the kick's bipolar profile, across), each snare the other way, with a
     narrow line of light on the front; two more lanes for the ways.
   - Values: Snare Twist (0.8, driver-owned like Kick Wave), Snare Twist Push and Snare Speed
     Allowance (1 and 1, directed specs appended last): Tune, TuneHelp, panel, ADR 0267 rows.
   - Tests: the tracker test; `HeardSnareTests` (a heard snare fires with alternating sense, an
     unsure or repeated reading doesn't, a burst holds it); one wiring test (a director-heard
     snare turns the stored flock about the axis, Snare Twist 0 is exact). `HitStills` counts
     snare twists, and gains a corpus-track table and the snare lever.

   Result (slice 2): on the generated bar the kick's waves on snares fall from 12 of 53 to 0 of
   41, every kick and snare still heard; twists start on all 28 snares and on no kick. On the
   corpus the fix barely moves the tracker (kicks within 30 ms of a heard snare: 14 Billie
   Jean 206 to 181, 21 56 to 58, 06, 09, 12, 23 and 24 unchanged): Billie Jean's remaining false
   kicks pass the low-led rule, not the one fixed, and are left open. At 300k, all levers on, the
   measure's window: kick 0.45, off-beat 0.00, snare 0.81, null 0.29 (0.45, 0.00, 0.78, 0.29
   with Snare Twist 0, the tip's figures exactly); the twist alone reads the snare 0.85 against
   0.56 all off. A wider window (−30 to +250 ms) changes little but raises every null. The
   wiring test turns the flock by three quarters of the twist's angle, 87% of particles its
   way. Stills (sphere, rings, a mirror, 06): the snare can't be told from the kick, or from
   Snare Twist 0, at sheet size; a twist about the axis is near invisible on a shape round
   about it. Stills and tables in `/Users/dylanfisher/projects/music-player/.build/item10-snare/`.

   Result (slice 2, fix round): the twist became a sweep (`SnareSweep`, ADR 0296): a plane
   front along the camera's right, from 0.7 radii on one side to 1.5 past the center on the
   other, at 7 radii a second, 0.25 wide, shoving what it passes 0.5 radii along the camera's up
   at size 1, each snare the other way, with a line of light 6 bright half the push's width.
   Median size on the generated bar 0.56 (the kick's waves 0.38), on 06 0.64. Stills: on the
   sphere, the rings and the director's mirror a bright vertical band enters at +33 ms, sweeps
   across by +150 ms and leaves the flock shifted behind it, plain at sheet size and unlike the
   kick's frames (a rings kick strip beside it barely moves) or Snare Twist 0; on 06-caspa-louder,
   a dense cloud filling the frame, it does not show. The measure (on / Snare Twist 0 / alone /
   off, kick, snare, hat, null, −30 to +100 ms): sphere 0.98/0.67/0.51/0.57, 0.98/0.63/0.00/0.43,
   0.90/0.63/0.59/0.48, 0.98/0.26/0.00/0.31; rings 0.43/0.59/0.61/0.48, 0.52/0.78/0.02/0.33,
   0.21/0.74/0.61/0.38, 0.29/0.63/0.00/0.17; director 0.45/0.81/0.61/0.50, 0.45/0.78/0.05/0.29,
   0.10/0.59/0.63/0.31, 0.29/0.52/0.02/0.17; 06 snare 0.42 on, 0.58 Snare Twist 0, 0.08 off. The
   sweep's motion lasts a third of a second, so it reads on the hats after the snare and raises
   the quiet's median, lowering the kick's reads. The wiring test shoves the flock the front
   has passed by 83% of the shift, 99% of particles its way. Stills and tables in
   `/Users/dylanfisher/projects/music-player/.build/item10-snare/fix/`.

Slices 3 to 5 and the measure, the build, the hats and the breath, implementation plan (on the
snare's branch, ADRs 0325 to 0328). Each is a force in the steer pass, sized by the director
from a driver-owned panel value with its help and ADR 0267 row, at 0 the old picture exactly,
with one wiring test and one round of stills in `.build/item10-rest/`. Two uniform lanes at the
end of `FlockUniforms`: `pulse` (the build's and the breath's) and `hat`; the size test grows
by 32 bytes.
- **The build that rises** (`BuildRise`): `Direction.rise`, Build Rise times the square of the
  director's build (its `build`, or the lead-in's from a drop reading, whichever is more),
  times one less the calm, given way to a takeover, a macro-event, a field or a drop's move,
  so it falls to 0 at the drop's hit and the flock is let go into the drop's burst. In the
  steer pass it gathers the flock toward its center (a pull in proportion to the distance)
  and winds it about the line of sight (a turn that quickens), so over the build's bars the
  body shrinks and spins faster, and at the drop springs back out. Strip: 06-caspa-louder,
  12 frames spread over the build and past the drop, Build Rise default and 0; the generated
  bar has no build, so its strips are a check that nothing moves there.
- **The hats** (`HeardHat`, `HatSparkle`): a hat the tracker hears at `DrumReading.heard`,
  sized as the snare's, starts a sparkle: a hashed share of the particles, a new share each
  hat, is jolted a small distance each its own way and back within about a tenth of a second,
  and glows while it moves. Scattered points over the whole body, where the kick is a ring
  and the snare a line. One at a time; a hat during one starts none.
- **The pulse's breath** (`PulseBreath`): while the beat clock is locked and no kick is heard
  (`HeardKick`), eased over two beats, the flock breathes out and in once a beat, most out a
  little before the beat, by a force in proportion to the distance from the center, so calm
  and medium music shows the beat where the kick's thump is none. Strip: 02-vapourspace-breathe
  over two beats, Pulse Breath default and 0.
- **The measure's window for forces:** a force peaks 150 to 250 ms after its hit, so the −30
  to +100 ms window undercounts it, and a wide one credits a snare's sweep to the hats after
  it. Beside the old figures, `HitResponse` gains an own read: a hit reads as its own if m's
  peak within −30 to +250 ms is 1.5 times the peak in the same frames of a run with that
  kind's answer off, against as many random times the same way; the cause is the lever, not
  the nearest hit. `HitStills` adds a run with each kind's answer off (Kick Wave, Snare Twist,
  Hat Sparkle) and the own-read table. No bound or corpus figure changes. Logic tests.
- **Re-measure:** the generated bar's tables (sphere, rings, the director's choice), old and own
  reads, after the three slices.

Result (slice 3, the build, ADR 0325): on 06-caspa-louder the director's build ramps over
180 to 192.5 s into the drop; the rise (linear in the build, after the research's square left
the first two thirds under a tenth) goes 0.03 to 0.53 and is 0.07 a second after the drop. Strip
of 12 frames over 178 to 195 s, Build Rise 1 against 0: from the third frame the flock is a
smaller, denser, rounder and brighter ball where Build Rise 0 shows a wider sphere with its edge;
in the last two bars a tight vortex ring with a hollow core, then a compact ball, where Build
Rise 0 is a loose cluster with tails; the drop's frames match. Two frames mid-build fill the
frame in both, unexplained. The turn can't be seen on stills. On 06 a hold letting go at 55 s
took the rise from 0 to 0.35 in a frame, so the rise eases. The generated bar has no build.
Wiring test `aBuildsRiseGathersTheStoredFlock` (mutation: the renderer's `pulse` at 0; mean
radius equal, it fails). Stills in `/Users/dylanfisher/projects/music-player/.build/item10-rest/build/`,
the two earlier rounds beside it.

Result (slice 4, the hats, ADR 0326): a first round (a fifth of the flock, 0.04 radii, a light
of 3) could not be told from Hat Sparkle 0. At 15%, 0.08 radii and a light of 10, on the
generated bar the frames 83 to 117 ms after a hat show a fine fizz of bright points over the
whole body (sphere, the director's mirror), unlike the snare's line or the kick's ring; it lasts
two or three frames. Every sparkle starts 52 ms after its hat, the tracker's lateness, so none
lands within 50 ms of it. Wiring test `aHeardHatsSparkleJoltsAShareOfTheStoredFlock`. Stills
in `.build/item10-rest/hat-sphere/`, `hat-rings/`, `hat-director/`, the first round in
`hat-round1/`.

Result (the measure, ADR 0328): the own read, beside the old tables. Generated bar, all levers
on, kick / snare / hat (null): the measure's window, the director's mirror 0.33 / 0.78 / 0.66
(0.52), the sphere 0.90 / 0.67 / 0.71 (0.60); the wide window, mirror 0.33 / 0.96 / 0.37 (0.67),
sphere 0.76 / 0.93 / 0.12 (0.86); own reads, mirror 0.12 (0.02) / 0.46 (0.21) / 0.29 (0.10),
sphere 0.00 (0.00) / 0.46 (0.14) / 0.48 (0.05), rings 0.31 (0.10) / 0.46 (0.18) / 0.69 (0.17;
the measure's window 0.33 / 0.63 / 0.61, null 0.55). Hat Sparkle alone reads the hats 0.85
(mirror), 0.90 (sphere) and 0.95 (rings) in the measure's window. The own read's nulls are low where the wide
window's are 0.6 to 0.9, and the snare's sweep no longer counts for the hats.

Result (slice 5, the breath, ADR 0327): while the clock is locked and no kick is heard, eased
over two beats, the flock's scale swings 3% out and in once a beat, most out 0.08 beat before
it. At 6% the breath took `theLitShareHoldsOnACalmSignal` under its line 19% of the time
(bound 10%; it passes with Pulse Breath 0), so the depth was halved, which passes. Strip on
02-vapourspace-breathe: its first whole breath after 30 s comes only at 300 s; 12 frames over
two beats there, Pulse Breath 1 against 0, with the camera inside a lit field, can't be told
apart: the breath does not read on stills there. On the generated bar kicks are heard, so it is
off. Wiring test `thePulsesBreathSwingsTheStoredFlock` (mutation: the renderer's `pulse` z and
w at 0; it fails). Stills in `.build/item10-rest/breath/`. Open: a depth that reads without
thinning a calm flock's lit share, and why 02's clock locks so late.

   Round 2 of slices 3 and 5, implementation plan (ADRs 0325 and 0327):
   - **The release:** a drop's burst starts `BuildRelease` with the rise at its frame, a throw
     out from the gathered center that comes in over the tenth of a beat the rise lets go over
     and eases out by 2 beats, times Build Release (new, 0 to 2, default 1). The drop's own
     event (rule 8): none on a drop whose burst starts no shock, given way to a shape, a
     macro-event or a field. Lane `release`; wiring test against Build Release 0, and the
     release starts on the burst's frame.
   - **A climb that reads:** the rise follows the square root of the build, so a third of the
     way in it is over half its end; and the point it gathers to climbs along the camera's up
     with it, so the body rises in the frame bar by bar, a force toward a moving center (lane
     `lift`). The release throws from that center.
   - **A breath that reads:** the scale swing goes. Once a beat a soft front travels out from
     the center through the body, reaching its edge a little before the beat: what it passes
     glows and is pulled a little toward it, so light and density breathe along it and the
     mean radius stays. Lane `breath`; `theLitShareHoldsOnACalmSignal` alone at the default.
   - Stills in `.build/item10-rest/round2/`: 06's span 178 to 195 s and two frames past the
     drop, a second hard track's build, and the breath on 03 against Pulse Breath 0.

Result (round 2 of the build, ADR 0325): on 06-caspa-louder the rise, now the square root of the
build, is 0.17 at 178 s, 0.37 at 181 s (a fifth of the way in), 0.55 at 186 s and 0.72 at 192 s.
Strip of 12 frames over 178 to 195 s and two at 192.6 and 192.9 s, Build Rise 1 against 0: from
the first frame the flock is a smaller ball sitting high in the frame where Build Rise 0 shows a
wide centered sphere, and it climbs to the top edge by 186 s, a plain difference at a glance
through the whole build; in the last two bars a tight ring, then a compact ball, against a loose
cluster with tails. Half a second after the drop the release reads: the flock is thrown wide
across the whole frame, a hollow dim body, where Build Rise 0 shows a dense bright ball in its
haze; at 0.2 s the ball streaks outward all round against tails to one side; from 1 s on the two
match. The two frames mid-build that fill the frame do so in both.
On 18-goldie-inner-city-life (drop at 74.5 s after a 16 s build), 56 to 77 s and two frames at
74.7 and 75.0 s: from 61.7 s the flock is a compact ball high in the frame, climbing to its top
edge by 65 s and drawing smaller to 73 s, where Build Rise 0 is a wide haze filling the frame,
plainly different at a glance. The release does not read there: the drop reading has a stop
before the hit, the lead-in's build falls to 0 in it, so the rise is 0.05 at the burst and
the throw is near nothing; the drop's frames differ mainly in where the ball sits. Open: the
release takes the rise at the burst's frame, as asked, not its peak over the last bar. Wiring tests
`aBuildsRiseGathersTheStoredFlock` (now also the climb along the camera's up; mutation: the
renderer's `lift` at 0 fails it) and `aDropThrowsOutWhatTheBuildGathered` (the release starts
on the burst's frame at 0.67, the rise there; a beat on the stored flock's mean radius is over 1.1 times
that with Build Release 0; mutation: the renderer's `release` at 0, radii equal, fails it).
Stills in `/Users/dylanfisher/projects/music-player/.build/item10-rest/round2/`.

Result (round 2 of the breath, ADR 0327): the scale swing is gone; once a beat a lit front
travels out through the body, with a small pull toward it. `theLitShareHoldsOnACalmSignal`
passes alone with Pulse Breath at its default (load 40). Strip on 03-tma3-incandescent, whose
clock at 60 frames a second holds a whole breath over 139 to 160, 185 to 210 and 230 to 245 s:
12 frames over two beats from 190 s, Pulse Breath 1 against 0, with the camera close inside a
large spiral body. It does not read: the frames can't be told apart at a glance, nor full size
at the front's middle (190.32 s); the band's glow is lost in a body already near its lit
ceiling and seen from inside. 02's late lock: its map has no steady beat, so the clock runs on
the live low onsets, which rise about once a second, under one a beat; a vote needs 10 in 6 s.
At 120 frames a second (the timeline) it locks at 11, 69, 123 and 226 s; the strips step at 60
and take every other cached frame, losing about a third of the rises, and lock first at 300 s.
Not the lock rule, which is unchanged. Wiring test `thePulsesBreathLightsAFrontThroughTheStoredFlock`
(the band 1.2 times brighter than with Pulse Breath 0, the mean radius within 2%; mutation: the
kernel skipping the front, the band 0.60 against 0.60, fails it). Stills in
`/Users/dylanfisher/projects/music-player/.build/item10-rest/round2/breath-03/`.
Result (round 3, the release's hold, ADR 0355): the drop throws the build's peak, held a bar
(4 beats) after the rise falls from it and eased down over a beat, or the rise at the burst,
whichever is more. Logic tests `BuildReleaseTests` (mutations: `start` throwing only the burst's
rise fails the short stop and the director's test; `stepRise` not calling `hold` fails the
director's test). On today's features no corpus drop needs it: 18's rise is 0.96 at the burst
and its release 0.94 (round 2's 0.05 was read after the burst; its reading has no stop), and on
the two drops with a stop (06 at 192.4 s, 23 at 317.2 s) a field holds the flock through the
build, so the rise is under 0.1 and the release gives way to the field. 18's half-second strip
across the drop, Build Release 1 against 0, matches frame for frame: the gathered ball opens to
fill the frame within 0.4 s in both, thrown by the rise letting go and the drop's own burst
(3.0). Stills in `/Users/dylanfisher/projects/music-player/.build/item10-rest/round3/release/`.

Result (the release as a throw of each particle, ADR 0387): the release pushed every particle
alike out from the climbed center, a scale of the body: by the rigidity measure, affine share
0.88/0.86/0.79/0.42 at 0/67/150/400 ms on 06 at 192.4 s and 0.89/0.88/0.89/0.79 on 18 at
74.5 s. Each particle now takes the snare's strength (`throwStrength`) and a turn aside of its
own: 0.14/0.14/0.11/0.04 and 0.15/0.13/0.14/0.04, rms move at 150 ms 0.070 to 0.076 and 0.077
to 0.100. The generated bar has no drop, so 18 stands in for it. Own read against Build
Release 0: 0.00 before and after on both. Wiring tests
`aDropsReleaseThrowsParticlesEachTheirOwnWay` (replaces `aDropThrowsOutWhatTheBuildGathered`;
mutation: every particle alike, 0.46 against a bound of 0.25, fails it) and
`theReleasePushesOnceAndRingsNot`. Stills in
`/private/tmp/claude-501/s/685908227486/scratchpad/release/before/` and `after/`
(`<id>-span.png`).

Result (round 3, the snare as a shear, ADR 0356): the sweep became a shear of the whole flock
along the camera's right by its height along the up, 0.6 radii at size 1, struck over 10 ms
and ringing down at 5 Hz over 0.45 s, each snare the other way, lit as it swings; no new lane
or value. A first try at 0.2 radii did not show on the corpus. Own read against Snare Twist 0
(null), before then after: 06 first 90 s 0.35 (0.06) then 0.65 (0.18), median response 1.34
then 3.08; 18 first 45 s 0.57 (0.00) then 0.43 (0.00), measure's window 0.12 then 0.50; 14
first 45 s 0.25 (0.12) then 0.36 (0.20), measure's window 0.45 then 0.62; the generated bar
0.46 (0.25) then 0.54 (0.29), measure's window 0.81 then 1.00. The director starts a shear on
27 of 14's 78 heard snares, 5 of 18's 8 and 10 of 06's 17 (held off after bursts, given way),
which caps the own read. Half-second spans across a started shear: on 06 and 14 the body skews
and brightens 70 to 120 ms after the snare and swings back, plain against Snare Twist 0; on 18
(size 0.15, a diffuse cloud) only a faint brightening. Wiring test
`aHeardSnaresShearSkewsTheStoredFlock` (mutation: the kernel's `snareShear` returning 0; slope
0, it fails). Stills in `/Users/dylanfisher/projects/music-player/.build/item10-rest/round3/snare/`,
the generated bar's strip in `snare-bar-a2/`, the tables in `snare-before*/` and `snare-after/`.

Result (round 3, the snare's share, 66e7c52b): the shear's low start share was the corpus
render's, not the director's. `CorpusRender.heard` stepped a 60 fps render on every other
120 fps cached frame, and a drum hit the tracker reported in a skipped frame was lost; the live
tap holds every hop's hits since the last call. The director's own timeline at 120 fps starts a
shear on 82 of 06's 86 heard snares, 380 of 14's 382 and 57 of 18's 57; the rest give way to a
field or a macro-event, both of which move the whole body, or fall within 8 beats of a burst,
so the director is unchanged. With the skipped frames' drums merged into the frame drawn: 14
starts 70 of 78 (own read 0.91, null 0.45, median response 4.89), 06's first 90 s 13 of 17
(0.76, null 0.18, 3.11) and 18's first 45 s 7 of 8 (0.57, null 0.00, 2.22). Every corpus figure
for the drums' responses from before 66e7c52b, this item's earlier Results and the ADRs that
quote them included, understates them: the render heard about half the hits.
Tables in `/Users/dylanfisher/projects/music-player/.build/item10-rest/round3/snare-after-merged/`.

Result (round 3, the breath as a swell, ADR 0357): the lit front became a one-sided swell of the
whole body by force, 5% of each particle's distance over the first half of the beat and back
over the rest, less on a beat shorter than 0.6 s, never drawn in past rest, so the lit share
holds (`theLitShareHoldsOnACalmSignal` passes alone). A first round rising over a fifth of the
beat flashed the frame on each beat of 05's 180 BPM clock. Own read against Pulse Breath 0 over
the beats with a whole breath, before then after: 05 at 80 to 90 s, 31 beats, median response
1.03 then 4.48 (reads 0.77, null 0.84, the breath being on every beat); 03 at 140 to 150 s, 8
beats, 0.00 then 0.00, median 1.14 then 1.05, the camera inside the cloud. Wiring test
`thePulsesBreathSwellsTheStoredFlock` (mutation: the push removed, the speed allowance kept; the
flock swells nothing over where it settles, it fails). Half a second across a beat on 05 in
`/Users/dylanfisher/projects/music-player/.build/item10-rest/round3/breath/`, the 10 s strips in
`breath-before2/`, `breath-after2/` and, for the first round, `breath-after/`.

Result (the breath on a fast clock, ADR 0380): a beat under 0.4 s takes one breath over 2 of
the clock's beats, folded by `CameraPattern.Count.stride` as the camera's patterns are, its depth
still the clock's beat's. The swell's turns between swelling and settling a second, before then
after: 120 BPM 3.875 and 3.875, 150 BPM 4.875 and 4.875, 180 BPM 5.875 and 2.875; its deepest
swell is unchanged at each. Tests `theBreathDoesntFlickerOnAFastClock` (mutations: the fold
removed, 5.875 turns against 120's 3.875; the folded beat as z, a swell of 0.05 against 0.0278)
and `theBreathAtAnOrdinaryTempoIsOneABeat` (mutation: the fold reaching a beat under 0.43 s, it
fails at 140 BPM).

Result (round 3, a build under a field takeover, ADR 0358): a field takeover now holds only 0.7
of the build's rise, so a third of its gather and turn shows, and the same rise given way to
all but the field winds the haze's wind, layers, banks and cloud up to twice as fast; the
release no longer gives way to a field, and throws that rise. Both ride on Build Rise. On 23
at 313 to 318 s the rise went from 0 to 0.10 rising to 0.23: the haze gathers, brightens and
winds over the build and is thrown out in streaks at the drop, against a flat haze with Build
Rise 0. 06 at 192.4 s has no field in the 60 fps strip and already reads (rise 0.63 to 0.73).
Wiring tests `aBuildUnderAFieldShowsAndItsDropThrowsTheHaze` (mutation: the release given way to
the field) and `aBuildWindsAFieldsHazeUp` (mutation: the wind not wound up); `AmbienceGPUTests`
passes. Stills in `/Users/dylanfisher/projects/music-player/.build/item10-rest/round3/field-before/`
and `field-after/`.

11. **The rest of the form as a body** (the fourteenth note): edge hardness as a range, place off
   centre, the soft-body explorations, then the coil family.
   Implementation plan (ADR 0330). Where it stands: the flock's bound already draws a softness
   per showing, evenly 0 to 1, and on music that isn't calm takes 0.4 of it; the aim drifts the
   picture off centre when the camera is outside the flock (ADR 0276's body amendments). Each
   slice exits on one round of `Note17Stills` (calm 02 and hard 06 at 12 and 30 s, before and
   after on one sheet, into `.build/item11-12/`) and one wiring test with a named mutation.
   1. **Edge Swing:** the edge moves within a showing with the music, softer in a quiet stretch
      and harder in a loud one, about the showing's drawn softness. `FormBody` eases a push
      from the director's intensity over 2 s (`Frame.swing`, -1 to 1); the renderer adds Edge
      Swing (Look, 0 to 1, default 1, moved by the orchestrator: more on calm music, less on
      hard) times half that push to the drawn softness before the calm share is taken. At 0
      `u.body.x` is the old softness to the bit. Tests: the push follows the intensity (logic),
      and the directed value reaches `u.body.x` through the director and the follow (wiring).
      Result (ADR 0330): built, and its default is now 0, with the lever, its panel row and
      its orchestrator spec kept. At 0.8 it softened every calm look's edge all the time, since
      the push is absolute and a steady calm track's intensity sits low, which thinned the
      cells' clumps: `CellsClumpTests` medians on this Mac were cells 0.2675 and shells 0.1568
      at 69908f22 and 0.2378 and 0.1867 with the swing (mbp2021: 0.2256 and 0.1988, under the
      1.25 ratio). The stills showed the swing barely (`.build/item11-12/edge-after/`).
      - **Follow-up, a swing measured against the music's own level:** the push taken from
        the intensity against its level over 30 s, with a dead band, so music that holds its
        level leaves the edge alone. Tried in
        `.build/item11-12/edge-relative-swing.patch`: cells 0.2721 and shells 0.1980, not yet
        the old figures, since the director's intensity drifts on steady features too.
      - Result, the swing as far as the music isn't calm (ADR 0374): the push times one less
        the ambience's calm gate, so calm music keeps each showing's drawn edge and hard
        music takes the whole swing; Edge Swing's default is 1 again. `CellsClumpTests`
        passes unchanged: cells 0.2682 and shells 0.1753 with it, 0.2505 and 0.1589 without.
        Stills in `.build/item11/swing/` (`sheet.png`, off above on).
   2. **Place off centre for a form framed from outside:** a field form seen from its oblique
      or crossing view takes the aim's drift as the ball does, by Form Drift (Look, 0 to 1);
      inside and among views stay unaimed. At 0 the projection is the old one.
      Measured first with 12's `FigureInFrame` (`.build/item11-12/place/figure.tsv`, 02 and 06
      at 12 and 30 or 40 s): the ball of the free flock and of the lattice sits 0.05 to 0.41
      frame halves off centre by the aim, and the jet, terrain and helix 0.10 to 0.33 by their
      stand, spanning 1.3 to 2.6 frame heights, larger than the frame as ADR 0276 frames them,
      so an aim on them would only push the form out. Not built; the figures read whole near
      the centre (the knot and the strip) are the other branch's.
   3. **To explore, each judged on stills and a clip before it is kept:** a body that is thrown
      by a kick and springs back, squashing along the throw with its volume kept (a force on
      the bound's centre, not a draw offset, rule 17); several bands inside a sphere; tracers
      past a hard edge that don't move the framed reach.
   4. **The coil family:** the helix's strands wound round a coil and looped round themselves,
      clumping into beads along it, from the values `ShapeOrganic` already draws
      (`organicF.w`, `organicG`), as forces in `organicField`.
   Implementation plan for 3 and 4 (ADR 0334, 0335). The plan names three soft-body
   explorations, "a body that is thrown by a kick and springs back, squashing along the throw
   with its volume kept (a force on the bound's centre, not a draw offset, rule 17); several
   bands inside a sphere; tracers past a hard edge that don't move the framed reach", and one
   coil family, "the helix's strands wound round a coil and looped round themselves, clumping
   into beads along it".
   - **The thrown body, built:** `ThrownBody` steps the bound's centre as a damped spring; a
     new kick (the low orb's onset rising) throws it across the view, and while it is out the
     bound is an ellipsoid squashed along the throw, its volume kept. The bound's spring and
     the field forms' guides follow the centre, so the form and the flock move as one body.
     Body Throw (Look, 0 to 1, default 0): at 0 the bound and the guides are the old ones to the
     bit. Drivers: the kick's onset and hardness throw it, its size the panel's.
   - **Several bands inside a sphere and tracers past a hard edge, not built here:** the band
     the owner saw is not pinned to a source yet, and the tracers' escape needs the framed
     reach measured without them first. Each is its own slice.
   - **Tracers past a hard edge, built and dropped (2026-12-15):** a few particles, each on a
     timer of its own, pushed along their way and out past the bound's wall, faster than the
     flock and held less by the bound's spring and band, a force in the steer kernel. On the
     stills (track 24 at 284 to 285 s with the wall held, 5% of the flock as tracers, push 8,
     reach 0.35 of the wall past it) lit share moved 0.004 to 0.006 and nothing crossed the
     rim. The hard-edged disc the owner sees is the grid's guard, at 0.98 of the grid's half
     width, where the steer kernel clamps a particle and the edge brake slows it from 0.75;
     tracers acting at the bound's wall, about 1.0 to 1.2, cannot pass it. The edge band (ADR
     0346) is what removes that disc. A version acting at the guard needs a decision on
     letting particles past the grid first.
   - **The coil family, built** as the helix's guide in `organicField`: its axis wound round a
     coil (`organicG.xy`), each strand looped round itself (`organicG.zw`), the wells swelling
     into beads that travel along it (`organicF.w`), all under the Shape Proportions lever,
     whose 0 keeps the old helix to the bit. Drivers: the bass opens the loops, the intensity
     clumps the beads, the flow carries them. The helix keeps its own views (close, crossing,
     out of frame, as the owner's coil notes ask), not the whole view.
   - **The fur ball,** a force-side change measured on the torus knot and cymatics, kept only
     if `hardTechnoStaysTightWithoutCollapsing` holds.
   - Result, the nova as a thrown body (ADR 0350): a field form whose guide is its core's
     surface, 0.32 to 0.5 of a radius, thrown out in lobes as its shell's timer bursts; on a
     burst the body takes a throw out from the core, each particle at its own strength and most
     toward the lobes, and falls back by the wells; the core spins one way. `NovaForm` draws the
     core, the lobes' reach and the lobing per showing, the bass swelling the core; Nova Burst
     scales the throw. Framed as the sphere is, close and off the centre. Stills in
     `.build/item11-12/nova-forces/` (before untreated, the old nova to the bit): before, the
     flat disc on a haze and on 06 after the drop the old shell filling the frame as a flat
     disc; after, on both tracks a large lit body in depth, warm and cool by side, off the
     centre, and across the kick at 63.35 s lobes thrown out of it in streamers. On 06 the nova
     never bursts before the drop at 55 s. The survey of every formation
     (`.build/item11-12/drawn-survey/`) ranks what still reads drawn: the mirror, the
     attractor, the tunnel, the columns on hard music, the rings on hard music, the sheets.
     The director picks the nova since 2f45eb13. Its light now falls away from its body, which
     takes its fog on hard music from 0.197 to 0.071.

   Result, the hard-edged ball (2026-12-13, [ADR 0345](decisions/0345-where-the-hard-edged-ball-comes-from.md)):
   measured on eleven corpus tracks, the picture's hard ball is 10.0% of the time (calm 7.4%,
   medium 16.2%, hard 7.0%; 16 to 20% on 06, 07, 24 and 26). The bound's softness is not its
   cause: the picture's edge doesn't follow it, and a shell edge with a hard showing one time in
   ten (branch `item11-edge-shell-experiment`, not merged) cut the bound's hard state from 30.6%
   to 3.9% of the time while the picture's hard ball went to 11.4%. The hard balls come from the
   looks that fill the bound and show it whole: the older formations (rings and mirror first)
   26%, the free flock 23%, the cells look 21%, cymatics 6%. Step 4 here, the older formations'
   organic treatment, is where the bound goes next. Stills and samples in
   `/Users/dylanfisher/projects/music-player/.build/item11-edge/` (`after/sheet.png`).

   Result, the hard-edged disc (2026-12-14, [ADR 0346](decisions/0346-the-bounds-band.md)):
   the owner's picture is the flock piled on the grid's guard, a sphere of particles stopped by
   the steer kernel's clamp there, seen from outside; track 24 at 284 and 295 s reproduces it
   with 75% and 66% of the flock at the guard. The bound's band (Edge Band, the director's)
   gives each particle a turn-back radius of its own when the flock is faster than the
   bound's spring can hold, and leaves a slower flock as it was; one showing in ten keeps the
   wall. On eight tracks the disc with a tenth of the flock at the guard went from 2.3% of the
   time to 1.0%, and a tenth of the flock at the guard from 15.0% to 1.7%. Stills in
   `/Users/dylanfisher/projects/music-player/.build/item11-edge/round3/` (`after/sheet.png`).

   - Result, the mirror's planes (ADR 0351): a field form of a kind of its own, no places.
     - The guide is the nearer of two planes crossing at the centre. Each leans 0.7 rad from
       the axis, half a turn apart, so they cross at about 80°. Each bows along its way across,
       turns with the spin, and is a disc of 1.1 radii.
     - The treatment frames them 0.7 rad off the axis, so neither stands edge-on, and fades
       the fold as it takes the camera.
     - The lean and the bow are drawn per showing in `ShapeProportions`; the bass breathes
       the bow.
     - Untreated, the old fold, to the bit.
     - The director's pick is unchanged. The treatment waited at 0 for every showing until
       the owner passed the stills (`ShapeOrganic.awaitingStills`); he has, noting that hard
       music at 30 s is dim.
     - Stills in `.build/item11-12/mirror-forces/`: before, the bright cross of lines on a
       grey haze; after, two lit sheets crossing in depth, warm and cool. On hard music at
       12 s the crossing line runs across the frame. Calm at 30 s, from inside, the folded
       sheets fill the frame.
   - Result, the tunnel's walls (ADR 0352): under the treatment the tunnel shows as a field
     form of a kind of its own, `ShapeKind.walls`, in place of its rings.
     - The guide is a thick tube round an axis bent both ways by two slow waves, the bend and
       the radius drawn per showing and breathing with the bass.
     - The walls carry the flock one way down their length.
     - Seen oblique, crossing or inside, never down the axis, framed 0.9 rad off it.
     - Its guide shares the rebuilt forms' kernel with the mirror's planes, renamed from the
       planes' kernel.
     - Untreated, the old rings, to the bit. The walls waited for the owner's stills; he
       passed them, noting that hard at 12 s, before the drop, is still unformed.
     - Stills in `.build/item11-12/tunnel-forces/`: before, rings face-on and a nearly
       empty calm frame; after, on calm and on hard at 30 s, a curving tube seen at an angle,
       its mouth dark and its wall lit warm and cool. On hard at 12 s, before 06's drop, the
       walls haven't gathered in any view.
   - Result, the mirror's and the tunnel's framing on hard music (ADR 0382): on 06 at 12 s
     both showings drew the inside view, which on music that isn't calm stood at the view
     along, 1.1 radii, inside the planes' 1.1-radius discs and the walls' 1.3 radii of length,
     so the frame showed the stretch nearest the camera. They stand at the oblique view's 1.5
     radii there now; calm music still goes inside. Share of the outline inside the frame,
     before to after: the mirror 0.86 to 0.98 at 12 s and 0.55 to 0.80 at 30 s, the walls
     0.60 to 0.84 and 0.46 to 0.66. The walls at 12 s are still barely gathered (17% of the
     flock within a quarter radius of their guide), a matter of their forces before the drop.
     Stills in `.build/item11/framing/{before,after}/`.
   - Result, the columns' pillars (ADR 0353): under the treatment the columns show as a field
     form of a kind of its own, `ShapeKind.pillars`, their old pull giving way to it.
     - Five (round two: three) pillars on a golden-angle spiral, off any grid, every third thick and the rest
       thin, each a length of its own, bending gently, their scatter and girth drawn per
       showing and the girth breathing with the bass.
     - Framed whole from outside, 1.1 rad off their length, standing in depth.
     - Untreated, the old columns, to the bit; while the pillars await the owner's stills the
       director's columns keep their older treatment and show as before.
     - Stills in `.build/item11-12/columns-rings/columns/`: before, even stripes on black like
       the lattice's; after, on calm one lit pillar in front of softer ones, on hard at 30 s
       dim pillars in depth in a haze. Not passed; round two, three thicker pillars out to 1.2
       radii, in `columns/round2/`, awaits the owner.
   - Result, the rings' hoops (ADR 0354): under the treatment the rings show as a field form
     of a kind of its own, `ShapeKind.hoops`, their old pull giving way to it.
     - Four hoops, two large near the center and two small further out, each tilted its own
       way and wobbling, so they pass through each other in depth; tilts and radii drawn per
       showing, the radii breathing with the bass.
     - Framed whole from outside, 0.7 rad off the axis.
     - Untreated, the old rings, to the bit; while the hoops await their stills the
       director's rings show as before. The owner passed the stills at 12 s, but the hoops
       stay waiting: shown, the calm lit-share soak test's median falls from 0.79 to 0.47
       (bound 0.75), as every field form forced into that run falls short (ADR 0354).
     - Stills in `.build/item11-12/columns-rings/rings/`: before, a stacked striped ball on
       black; after, on hard at 12 s two hoops of two sizes crossing in depth, warm and cool.
     - Measured, not built (2026-12-15): the hoops dim on 06 at 30 s. Not the light: the
       particles' light is 0.45 at 12 s and 0.43 at 30 s, the occupancy light held at 3.95, the
       exposure 1. Not the flock off the guide: 81% and 75% of it within a quarter radius,
       and with the tendrils, looseness and thickness pinned at 0 (27% within a tenth at
       both) the 30 s frame is darker still; depth dimming at 0 changes nothing (99th
       percentile luma 102 to 107). The figure is magnified 1.45 times: the director's field
       of view wander takes the lens from 1.29 to 1.08 rad and the cuts' push between cuts
       the camera from 1.66 to 1.45, so the same particles spread over about twice the
       pixels (99th percentile luma 155 to 102) and the figure overflows the frame (inside
       1.00 to 0.88, span 0.79 to 1.21). A figure read whole keeps its one distance only
       against the build's push (ADR 0302). With the push between cuts held off it too, the
       30 s frame reads 0.96 inside, span 1.06, luma 116, fog 0.036 to 0: better, still a
       haze while the lens wanders. Holding the push and the lens for every figure read
       whole (the knot, the strip, cymatics, the sub-flocks, the pillars, the hoops) changes
       stills the owner passed, so it waits for his decision. Stills and logs in
       `.build/item11/hoops/` (`exp-nopush`, `exp-tight`, `exp-dim0`) and the before in
       `.build/item11/framing/before/`.
   - Result, a hard track's quiet stretch holds a field form present (ADR 0359): on 06 at
     30 s every rebuilt field form was a dim haze. Not a drop's move (06's drop is at 55 s):
     on its quiet intro the prominence wandered to about half and the gathered flock's
     occupancy light fell to 1.
     - On a hardness over 0.3 to 0.45 and an intensity under 0.2 to 0.6 a field form's
       prominence stays at 0.8 or over and its occupancy counts as at least 0.5, about four
       times the ribbons' light; calm music and intense hard music are unchanged to the bit.
     - Stills in `.build/item11-12/hard-dim/{before,after}/sheet.png`.
12. **The rest of 99u:** the second wave of formations and the legibility measures (rule 16).
   Implementation plan (ADR 0331). The legibility measures first, as logic each with a test
   and a named mutation; then the second wave's shapes that are still held by places
   (cymatics, the nova, the sub-flocks) rebuilt as forces, one shape a commit, each framed
   from outside holding the whole figure (ADR 0302's fix round), hard music keeping half the
   hold. The torus knot, the Möbius strip and the attractor are another branch's.
   1. **The figure in the frame** (`FigureInFrame`, Visualizer): from the step's uniforms,
      the form's center and reach projected through the frame's own matrix, the share of the
      figure's outline inside the frame, how much of the frame's height it spans and how far
      its center sits from the frame's. `Note17Stills` prints it a frame and
      `FlockTrackTests`' showings summary its median a showing. Tests per behaviour: a figure
      centred and whole, one past the frame's side, one behind the camera, a span that grows
      as the camera nears.
   2. **Cymatics as forces:** the plate's nodal lines as a field the flock settles into (the
      gradient of f² with a drag across the line), no places; framed from outside, face-on
      turned off its axis.
   3. **The nova as forces:** a shell the flock is thrown out to on a kick and falls back
      from, a radial force with the bound's spring answering it.
   4. **The sub-flocks as forces:** centres the flock is drawn to by its number, chasing and
      merging, with the free flock streaming between them.
   - Result, cymatics (ADR 0332): a field form whose guide is the nearest nodal surface of a
     standing wave in three dimensions, three box modes turned a third each, the note picking
     the wavenumbers, the showing scaling them, the bass breathing the third, the bands
     weighting the three by Cymatics Bands; framed whole from outside. Stills in
     `.build/item11-12/cymatics/` (before in `forces-before/`): before, a flat cream figure of
     strokes on a plate in the middle; after, on 02 at 12 s a body of curved walls in depth
     round a cavity, boxy, with fur round it; at 30 s and on 06 at 30 s a larger fuzzy body
     whose surfaces read faintly, past the frame's height (span 1.09 and 1.10, outline 0.94
     inside), nearer the ball of fur than the target. Tightness on hard techno: occupancy
     0.20, order under the field 0.70.
   - The nova, not landed: as a field form (a shell the timer moves, then three nested shells,
     wells twice as wide, the shell at rest up to 0.72 of a radius) it passed the tightness
     bound (occupancy 0.11 to 0.13) but collapsed the flock on hard techno: occupancy fell under
     5% in over a tenth of the samples, decaying between bursts while the prominence stood near
     1, which the sphere (0.13) and the knot (0.16) don't. Its stills (`.build/item11-12/nova/`,
     the patch beside them) drew a small glassy shell, near black on 06 at 30 s. Its known
     issue stays.
   - Result, the sub-flocks (ADR 0333): a field form whose guide is the nearest point on the
     surface of the nearest of the six chasing balls, wells twice a curve's width; the loop and
     the balls drawn per showing, the balls breathing with the bass; framed whole from
     outside. Stills in `.build/item11-12/subflocks/`: before, three to five small cream or
     colored dots on grain; after, on both tracks a cluster of large furry balls in depth,
     overlapping, hollows showing, warm and cool by side, on 06 at 30 s filling most of the
     frame (span 0.97, outline 0.98 inside). Tightness on hard techno: occupancy 0.14, order
     under the field 0.85.
   - Result, the field forms against their guides (2026-12-19, as measured). `FieldFormSight`
     (`Tests/VisualizerTests`) reads a frame against each rebuilt form's own guide, a Swift twin
     of its shader's: silhouette as the frame's light on the guide's projected figure and the
     figure's pixels lit (`inside`, `filled`), holes as the light per pixel between the
     figure's pixels against on them, depth as the held particles' (within a quarter radius)
     mean light on the near half over the far half, and the share of the figure past the
     bound's reach. `Note17Stills`' `field-*` shots write it to `fieldform.tsv` with an overlay
     a frame (figure red, holes blue); it bounds nothing. The old `nearGuide` twin of the walls
     took the tube's radius for its length and bend, so ADR 0359's and 0382's walls shares
     were read against a shorter tube. Pinned, 500,000 particles, 02 at 12 and 40 s, 06 at 30 s
     (its quiet intro) and 70 s (past the drop); the places shapes' bars for comparison are
     filled over 0.9, holes under 0.1, depth over 1.6:
     - The mirror reads on calm music (filled 0.79 and 0.57, inside 0.87 and 0.91, depth 4.1
       and 3.1, falling from near to far): two lit planes in depth. On 06 at 30 s it is dim
       (filled 0.05, the frame's lit share 0.05); at 70 s the flock spills above the planes
       (inside 0.42) and their lower halves are empty. No holes to read.
     - The tunnel's inside view on calm music reads as a bore (holes 0.03 over 3,857 pixels);
       at 40 s a short lit ring, the wall tight on its guide (0.98 within a quarter radius) but
       only its middle drawn: a third of the guide's 2.6 radii lies past the bound (filled
       0.10). On 06 the walls don't read (inside 0.51 to 0.54, filled 0.10 to 0.12).
     - The pillars don't read in any frame: 57 to 65% of their figure lies past the bound,
       since they stand out to 1.2 radii and reach 1.4 each way, with the shape's radius 0.9
       of the bound's reach; 16 to 32% of the flock is near them (the other forms 50 to 98%),
       filled 0.03 to 0.27, one pillar lit. A trial with them fitted inside (out to 0.7, 0.75
       each way, not kept) took the share past the bound to 0 but the flock near them only
       to 24 to 42%: it gathered at the pillars' ends, where the clamped end is the nearest
       point for the whole space past it. A change of the guide's layout, for the owner.
     - The hoops read on calm music (filled 0.80 and 0.88, depth 2.0 and 4.0) but their holes
       aren't dark (0.81 and 0.89): the four hoops' flesh crosses in depth over each other's
       holes, a ball with hoops in it. On 06 at 30 s dim (filled 0.08); at 70 s inside 0.72,
       the bass's breath carrying half the figure past the bound.
     - Depth reads everywhere but the dim frames on 06 at 30 s (near over far 1.2 for the
       mirror, 0.8 for the walls); elsewhere 1.9 to 21. The holes ratio means little where the
       figure is mostly unlit (the tunnel at 40 s, the pillars).
     - Nothing was built: no miss had a plain local cause that a value fixes. Stills, overlays
       and tables in `/private/tmp/claude-501/s/685908227486/scratchpad/item12/` (`before/`,
       `trial-pillars-fitted/`), not kept. `FlockTrackTests`' time on shape counts a field form
       as always formed: `offShape` measures it against no places.
13. **99u3's third slice**, only if the owner sees mud in a mingle in motion.
14. **The rest of 99v0:** 99v0b (knowing a track as it starts, the beat clock's eased handover),
    99v0c2's grid stored after an onset phase check, 99v0c3 (the labels in the map, the voice
    gate), 99v0d (reading by kind), 99v0e (the score).

    Implementation plan (2026-12-12), slices in the order they build, each naming what it takes
    from the ones before. All are logic slices in `Core/Analysis` and `Core/Choreography`, with
    no GPU work: a test per behaviour on generated signals, each with its named mutation.
    - **A. The beat clock's eased handover (99v0b).** When the clock goes from its live count to
      a map's grid, or from one grid to another without a seek, its phase and beat length ease
      to the grid's over a bar instead of jumping (rule 4); the count takes the grid's numbers
      at once, which moves no beat. Leaving the grid for the live count carries the phase and
      tempo on. A seek still jumps, since the music did. Needs nothing; every later slice that
      hands the director a map or a grid mid-track rests on it.
    - **B. Knowing a track at second 0 (99v0b).** A stored map comes a few frames after the
      track starts. The track's first look waits for it up to half a second, and a map that
      comes in that wait is the track's character at once, measured, so the first look and the
      first bars come from the map, not from the tags and a neutral guess, and the clock
      starts on its grid unless it has already counted a beat (then A eases it). Needs A.
    - **C. The map made ahead, the sketch and the richer prior (99v0b, the rest).** The next
      track in the player's order mapped while this one plays, in the App tier; the sketch of
      an unmapped track; year, `bpm` and sibling maps in the prior; the opening look committed
      once with hysteresis. Needs B, whose wait is what a map made ahead fills; each source
      hands over through A.
    - **D. Music Understanding's grid, stored after an onset phase check (99v0c2).** The map
      keeps the track's low onsets, compactly; the candidate spans of ADR 0279's amendment are
      checked for phase against them the way `BeatGrid.find` scores a grid, and stored as
      `BeatSpans` only where they pass, with a revision bump. The director takes a span as its
      grid where the map has none. Needs A: the spans arrive with the layers, after the deep
      map, and a grid arriving mid-track must ease in.
    - **E. The labels in the map and the voice gate (99v0c3).** `SoundAnalysis`'s labels over
      the file, about 40 at 8 bits a second, kept in the map; the voice gate below macOS 27.
      Needs D's revision bump to share (one re-analysis, not two).
    - **F. Reading by kind (99v0d).** `TrackReading` from the tags, the character, the deep map
      and E's labels, one table row a reading. Needs E: only the labels tell the rock songs
      from the ambient tracks.
    - **G. The score (99v0e).** `SongPlan` laid out whole from the deep map and F's reading,
      each section's look from its own stream, reconciled with what is heard. Needs F, and A
      for a plan arriving mid-song.

    Result (A, ADR 0299): `BeatClock.follow` hands over. A grid taken after the clock counted
    beats, or a different grid, keeps the phase where it would have been and eases it and the
    beat length to the grid's over 4 of its beats; the count takes the grid's numbers at once. A
    seek and a clock that has begun no beat take the grid at once. A plan's first step was a
    seek to the clock, so a map arriving mid-track jumped it even past the clock; it no longer
    is. Handed a map 6 s in, 0.4 of a beat off, the director's phase moves at most 0.004 of a
    beat a frame past its beat at 60 fps (it jumped 0.08 with the clock eased and the first step
    a seek, up to 0.5 before). No stored data changes.

    Result (B): built (f5fcbb5d, ADR 0300) and reverted. The first look waited up to half a
    second for the map and took the map's character at once, so a track played before opened
    on a look from its map; but six existing tests read the first look at the first step (the
    look mingle's `.track` arrival, two of `DirectorPhraseTests`, `aHardTaggedTrackMayOpenHard`,
    `aTrackChangeAlwaysTransitionsToANewLook`, `FreeTimeTests`' calm drift). Next: pick the
    first look at once as now and let a map within its ease re-aim the same change (the look's
    target, not a second change), so those tests hold. ADR 0300 is withdrawn with it.

    Result (B, second design, ADR 0300): the first look is picked at once, as before, and the
    director keeps its looks and draws from just before it. A map that comes while that look
    still eases, and before any other change, makes the same `.track` change again from them
    with the map's character (`TrackCharacter.withMap`), measured, and `LookDirector.reaim` aims
    the easing change at it: one change, eased from where the shape is over the rest of the ease
    or a beat. The palette, orbs, arrangement and geometry keep the first pick's, since a
    palette mid-mix and the discrete axes would jump. A map after the ease changes nothing at
    once; a map at the first step opens as before (the brief's five tests pass untouched). Four
    tests in `SongPlanTests`, each with its mutation. No stored data changes. Not done here:
    re-aiming the palette, which would need a third palette in the mix.

    Slice C waits on the owner: whether the map is made ahead with the visualizer's window
    closed, and the length cap on a track mapped ahead. Nothing of it is built.

    Result (D, ADR 0301): the map keeps its low peaks (`SongMap.lowPeaks`, 10 ms
    steps, about 3 kB for 10 minutes), Music Understanding is asked for its rhythm in the same
    session as its instruments, and its steady spans are stored (`SongMap.beatSpans`) only where
    they pass ADR 0279's gate and then a phase check against the low peaks: a span whose kicks
    fall halfway between its beats fails. `BeatSpans` is the one copy of the span cut and the
    tempo agreement; the corpus tool's `BeatCandidate` reads them from it. **Stored data:**
    `analysisRevision` 3 to 4, so every stored map, and the corpus's cached maps, are made again,
    layers included. The director follows a span where the map has no grid, its own count
    between spans. The phase check's thresholds are unmeasured.

    Result (D, the column): `MusicReport`'s candidate table has a "kept" column, of a passing
    track's spans those `BeatSpans.make` keeps against the map's low peaks ("1 of 2"), and its
    summary names the tracks where the check keeps every span, some, or none. Measuring the
    thresholds is the corpus run on `mbp2021` at this commit, `./scripts/visualizer-corpus
    understanding` (the maps are made again at revision 4), read in `understanding.md`'s
    "Their beats as a candidate grid": the check should keep none or few of the spans on 17, 01
    and 26, which sat half a beat off, and the spans of the tracks whose beats were on.

    Result (E, ADR 0310): SoundAnalysis's 46 labels (`SoundLabels.listed`, moved from the corpus
    tool, one list for both) are kept in the map as `SongMap.sounds`, a byte a label a second,
    28 kB for ten minutes, from the same per-second codes as the tool's table. SoundAnalysis is
    now asked on every Mac, beside Music Understanding on macOS 27, so every map is named; the
    layers are as before. **Stored data:** a new `sounds` key, at revision 4 with D (one
    re-analysis). Not built: the voice gate for the 99w3 detector, which waits on 99w2 and 99w3
    (item 16); the voice layer below macOS 27 was already SoundAnalysis's. The labels' worth on
    full mixes is measured by the same corpus run as D's column.

    Result (F, ADR 0311): `TrackReading`, seven kinds in one table (`Kind.row`: sections,
    events, values, whether drops lead) and the general reading, read as a mix from the tags
    (0.5), SoundAnalysis's names (0.8: the shares of seconds a voice, drums, strings, a piano,
    a jazz band, a crowd, a synthesizer are heard), the deep map's bars where sure (half time
    or doubled by the mids is breaks and bass, else dance) and the character (calm and slow is
    ambient). `SongPlan.reading`; its one consumer is `dropLed`, now the tags' rule or half the
    mix drop-led; the build eases to the longer preparation. The director plans again when the
    names come with the layers, and logs the reading. The manifest gives each of the 30 tracks
    an `expectedReading`, and the understanding report a "Reading by kind" table beside it, a
    report, not a test. No stored data changes. Not built: the rows' sections and events have
    no consumer until G; the weights await that table from the corpus run.

    Result (G, first part, ADR 0312): each section's look, new or a return (the recall folded
    in), is drawn from its own stream, `trackSeed ^ 0x0312_5EC7` and the section's start, and
    leaves the shared stream alone, so no earlier draw changes it. The plan keeps its fired and
    announced events by section start. A plan made again with the deep map logs each event
    still ahead as kept, nudged (by how much) or dropped, matched by start; a drop crossed while
    idle is skipped and logged, never fired late. Section looks of every mapped track change
    once. No stored data changes. Left of G: roles, the gesture budget by rank, builds from
    tension cues, the ending from `fadeStart` and `lastChord`, the lead per section (waits on
    99v0c and `LeadVoice`), a seek easing to the sought section's planned look, `Score.lay` as a
    value with a same-seed test, and the corpus sheet's score beside the marks.

    Implementation plan (G, the rest, 2026-12-13), a commit a part, in this order: 1.
    `Score.lay`, the section times, looks' streams, roots, events and fakes laid as one value
    from the map, the reading and the seed (ADR 0313); 2. a role per section, its place in the
    arc and its part in the kind's row (ADR 0313); 3. the gesture budget by rank and surprise
    (ADR 0314); 4. a build prepared from its riser, roll or filter sweep (ADR 0314); 5. the
    ending from `fadeStart` and `lastChord`, the wind-down eased (ADR 0340); 6. a seek easing
    to the sought section's look once the position settles (ADR 0340). Left: the lead voice per
    section (waits on `LeadVoice`) and the corpus sheet's score beside the marks.

    Result (G, the rest, ADRs 0313, 0314, 0340): `Score.lay(map:reading:seed:)` lays each
    section's start, look time, root and look stream, the events and fakes, the roles and the
    ending as one `Equatable` value; `SongPlan` reads them from it and the director passes its
    `trackSeed`. The same seed lays an equal score, another changes every stream and nothing
    else. A section's look itself is still drawn at its look time from its stream, since it
    reads the look on screen. Roles: an arc (opening, rising, peak, after, ending) and the part
    the reading's top kind calls the section, logged where it is entered. The gesture budget
    ranks events by rise, a rest before and a sure turn of key or tempo: size 1 for the first,
    0.6 up to 3 large gestures where the kind counts drops (1 otherwise), 0.35 past that; every
    event still fires. A build's preparation starts at a sure riser, roll or filter sweep within
    32 beats, still 0 to 1 to the drop. The ending: a sure last chord, else a sure fade start,
    else the old guess, else a cut; the wind-down runs from it, eased over a beat. A seek eases
    to the sought section's look from its stream once the position has stayed half a second.
    No stored data changes; `analysisRevision` stays 4; with no map nothing changes. Eleven
    tests in `SongScoreTests`, each with a named mutation run. Not built: the lead voice per
    section (waits on `LeadVoice`, 99u2) and the corpus sheet's score beside the marks.

    Result (G, the lead per section, ADR 0347): `LeadVoice` is built (99u2), so the score lays
    `leads`, a `LeadVoice.Picks` a section: for the hue, the shape, the orbs and the place, the
    driver the map hears most there (the piano, the voice for the melody and the synthesizer
    for the motif from SoundAnalysis's names over the section, the voice and the drums from the
    layers too, the key from the deep map), tilted by the kinds' values (the rows' `values`,
    read here first) and the section's role, a near tie drawn from the section's own lead
    stream, a return taking its root's picks. The lead voice puts a pick first in its order:
    it leads where over its floor, at the section's start or once heard within it, eased as
    any handover; the log marks it "(score)" and the section's line names the picks. Only
    while the director plans from the map; without one nothing changes. Seven tests in
    `ScoreLeadsTests`, each with a named mutation run. The weights are unmeasured. No stored
    data changes.

    Result (G, the corpus sheet's score): the reading run writes `score.txt` beside
    `marks-report.txt` in each track's `reading/` folder, from the director's plan at the end
    of its timeline run (`SongPlan.scoreSheet(marks:)`): the reading and the plan's summary,
    each event with its gesture (the largest, a large one, or small, past the budget) and the
    build it is prepared from (a cue, or the build-up and its length), the fakes, the ending,
    and a line a section with its start, kind, intensity, role, leads, look time, the section
    it returns to and the owner's marks that fall in it. It reads the cached features
    and map as the run did; nothing else is read or written. One test in `ScoreSheetTests`,
    with its mutation run.
15. **99v2a to 99v2e, the camera:** one rig, shots and moves, patterns, medium and calm, the
    camera's score (99v2e after 99v0e).
    - **Implementation plan** (2026-12-13, ADR 0315, which is the 0268 the plan reserved). The
      parts in order; each slice is logic with a test per behaviour and a named mutation, except
      where it changes the look, which takes one round of `Note17Stills` into `.build/item15/`
      with a before sheet and one wiring test. Sway (rule 17 removed it) and `FormBody.aim`, a
      shift after the projection, stay outside the rig; the depth cue's range and the eye's
      distance come from it.
      1. **99v2a.1, the rig.** `CameraRig` (`Choreography/CameraRig.swift`) owns the orbit's
         angle and elevation, the overhead way and the flow turn the renderer kept, and makes the
         pose from them and its inputs: the move frame (`CameraCuts.Frame`), the look's distance,
         the framing (ADR 0256) and the field forms' distance (ADR 0287), the floor (a
         `CameraFloor` value the renderer feeds from the GPU), the body's aim, the compression's
         aim and the beat's punch on the field of view. The renderer makes one call. Test: a
         copy of the old inline sum against the rig over a grid of inputs, matrices equal.
      2. **99v2a.2, the pose's new values.** A look-at point, a roll and a lens hold (the
         distance moves and the field of view follows, so the subject keeps its size), each 0
         by default; `FlockCamera` gains `target` and `roll` and is bit for bit today's at 0.
         The rig emits the eye's distance from the center and the depth cue's range, which
         `view.zw` and the floor's light read. Tests: zeros are the old matrix; each value acts;
         the depth range follows the eye.
      3. **99v2a.3, one view, no fights.** A director-side run through the rig: every frame
         that isn't a cut moves the eye, the aim and the field of view by less than a bound,
         across shot changes, a track change and a seek; the same seed gives the same poses.
      4. **99v2b.1, shots.** `CameraShot`: a subject (the formation; the focus figure and the
         lead orb when 99u2's figure reaches the camera), a size (far, full, close, inside) and
         an angle about the formation's axis, from the shape's `Formation.views` while one
         shows (rule 16). The next shot differs by 30° or a size unless a jump cut is asked.
      5. **99v2b.2, moves.** `ShotMove` (`CameraMove` is the look's old weights): jump, whip,
         arrival, rotation, stutter, push, pull, roll, pass through, hold and drift as rows of
         curve, length and trails. Eased moves run a minimum-jerk curve that starts at the
         speed the last one left (rule 4). Tests:
         no jump in speed along a chain; a jump clears the trails, an ease and a stutter don't;
         a whip does most of its turn in its first eighth.
      6. **99v2b.3, timing.** A move is scheduled on the beat the clock expects: a jump on the
         frame that contains the beat (`timeToBeat <= dt`), an arrival ends on it, at 60 and
         120 frames a second.
      7. **99v2b.4, wired.** `CameraCuts`' jumps land on shots, so a shape's jumps land on its
         views and keep the 30° rule; its tweens run the moves' curve. Ceilings on the turn's
         and roll's speed over a bar as directed values (Tune, TuneHelp, panel, ADR 0267 rows).
         Stills and a wiring test. The look's `inside`, `push` and `above` weights become shots
         here or in 99v2d.
      8. **99v2c, patterns as data** (after 99v2b): steps of move, length and size over a
         phrase with a form over bars; the two patterns that exist as rows with their frames
         kept; the build, the backbeat (a sure downbeat only), the riff (once 99v-b's driver
         reports a confidence); counts fold by powers of two; the audition keys `k` and `x` and
         a marks file, which needs an AGENTS.md clause from the owner.
      9. **99v2d, medium and calm:** `CameraTier` from `LookDirector.calmLooks` and `hardCuts`
         per section with hysteresis; medium gets rotations and arrivals, jumps only at a
         section's start; calm one continuous path of legs 5 to 30 s whose speed carries through
         the waypoints; the dip to dark only if the owner keeps it.
      10. **99v2e, the camera's score**, after 99v0e (not built): `CameraPlan` from the score's
          sections, `moment.cameraMove` slots and returns.
    - **Result, 99v2a.1** (bcf3cacf): `CameraRig` makes the pose; the renderer makes one call.
      `CameraRigTests.theRigMakesTheOldPicture` holds it to a copy of the old sum, bit for bit,
      over 1,200 frames through every input (mutation: drop the bob, fails).
    - **Result, 99v2a.2** (c8dc85ee): `FlockCamera.target` and `roll`, the rig's lens hold, and
      `Pose.depth`, which `view.zw` and the floor's light read; all 0 by default. Tests
      `theCameraLooksAtItsTarget`, `aRollTurnsThePicture`, `aLensHoldKeepsTheSubjectsSize`
      (within 1% from 1.5 to 3), `theDepthFollowsTheEye`; each fails under its named mutation.
    - **Result, 99v2a.3** (be44f870): driven by the director over 90 s of hard music, a track
      change and a seek, the view turned 0.63 rad in a frame that didn't cut (a return tween
      through the framing's taper band). The rig now turns at most 12 rad/s between frames
      that don't cut (ADR 0315). `DirectorTests.theRigsViewMovesOnlyByACut`: under 0.25 rad,
      10% of distance, 2% of field of view and 0.02 of aim a frame, the same seed the same
      poses (mutation: no ceiling, fails). 2.5 s under load: it steps a director for 125 s.
    - **Result, 99v2b.1** (d66c2fb8): `CameraShot`, not yet drawn by the cuts.
      `CameraShotTests`: a shape's shots are its views (mutation: an off-axis not the view's);
      no cut breaks the 30-degree rule over 8 seeds of every shape and none (mutation: no
      filter); a jump cut turns under 30°; seeded.
    - **Result, 99v2b.2 and .3** (1c447477): `ShotMove`'s rows, curves and timing, not yet
      wired. `ShotMoveTests`: a chain carries its speed (mutation: drop the start speed); a
      whip's first eighth (whip rate 3); only a jump clears trails, calm gets no hard move
      (stutter clears); jumps fire in the frame containing the beat at 60 and 120 fps (fires a
      frame late); each fails under its mutation.
    - **Result, 99v2b.4** (9eaebb63, ADR 0316): while a shape shows, a sequence's jumps land on
      its views (the jet, the terrains and the formations without views keep the old turns; a
      figure read whole keeps its one distance); a sequence's jump fires on the beat the clock
      expects; tweens run minimum-jerk with the speed carried, arrive on a beat and keep under
      the rig's ceiling and a directed Turn ceiling (`Tune.cameraTurnCeiling`, ADR 0267 row).
      `CameraCutsTests` pass unchanged. Wiring test `CameraRigTests.aShapesJumpsLandOnItsViews`
      (mutation: `shotViews` returns none, fails); logic tests `aSequencesJumpsFireOnTheBeatExpected`,
      `aTweenCarriesTheSpeedOfTheOneItCutsIn`, `aTweenKeepsUnderTheCeilingAndArrivesOnABeat`, each
      failed under its mutation. Stills in `.build/item15/` (`sheet-<moment>.png`, before on
      top): Caspa's Louder never cuts (its hardness reads under the cuts' threshold, before and
      after), so the cuts were taken on Kaito's Release Your Body, the helix pinned.
    - **Result, 99v2d** (ADR 0317): `CameraTier` (calm from `calmLooks`, hard by
      `CameraCuts.cuts`, medium otherwise) decided per section with a 0.05 band, replacing the
      per-frame check; medium jumps to a view only at a section's start and turns 8-beat
      rotations on phrase downbeats that arrive on a beat; calm runs `CalmPath`, legs of 5 to
      30 s on a monotone Hermite, its angle one way per track, rolling under a directed Roll
      ceiling (`Tune.cameraRollCeiling`, ADR 0267 row). The dip to dark waits on the owner.
      `CameraTierTests`: the tier holds through a dip and changes at a section's start
      (mutations: no band; deciding every frame), the calm path's waypoint speed, ceilings and
      one way (mutations: zero tangents; no turn clamp; a sign a leg), a medium rotation's 8
      beats and jumps only at a section's start (mutations: the gentle tween's length; a jump
      on any downbeat), no pose jump across tier changes through the rig (mutation: the path
      starts at the front view); each fails under its mutation. `CameraCutsTests` pass
      unchanged.
      Stills in `.build/item15/tiers/` (`sheet-<moment>.png`, before on top): Kaito's cuts
      fire at the same 28 times as before; the shots differ from 29 s on, because the track's
      first 3.7 s read medium (the shown hardness easing up from 0.40) and its section-start
      jump moved the shot later cuts are drawn from. Breathe reads medium: rotations at 9.6,
      25.2 and 44.9 s, the last visible (above the ring to closer and side-on), the π turns
      not (the torus looks alike from both sides). Incandescent reads calm from 1.7 s: the
      path's frames at 40 and 50 s show the torus close, low and cut by the frame's bottom,
      at 60 s from another side, farther; hazy before and after.
    - **Fix round on 99v2d** (ADR 0317's "Measured"): the calm path's angle turn failed
      `AmbienceGPUTests.theLitShareHoldsOnACalmSignal` on rings (contrast 0.865 against the
      even haze's 0.836, under the line 10.96%); split part by part, the turn alone failed and
      the path without it passed. The path now runs only while a shape with views shows, with
      narrower reaches (elevation 0.12, distance 1 to 1.1, roll 0.06, angle 0.02 to 0.05
      rad/s); a track's first 8 s get the old eased change, so Kaito's shots equal the before
      frames. The soak test passes. Stills in `.build/item15/tiers/fix/`.
    - **Result, push across a build** (ADR 0318): the move's distance closes in by 0.2 of
      itself with the director's build and lets go with it after the drop; a figure read
      whole keeps its distance. Wiring test `CameraRigTests.aBuildPushesTheCameraIn` through
      the rig after the floor (mutations: no push; the push on the knot too; each fails).
      On Caspa's Louder the build rises from 0 to 0.57 over 177 to 192 s, the distance
      closes from 0.838 to 0.730, and lets go to 0.814 by 194 s; the stills
      (`sheet-push.png`) show the helix nearer over 184 to 192 s, the drop's look at 193 to
      195 s unchanged.
    - **Result, 99v2c, first part** (ADR 0319): `CameraPattern`, the sequences' patterns as
      rows of steps a beat with their odds; the two old ones reproduce their frames
      (`CameraCutsTests` unchanged), and a jump-and-ease row is new. `CameraPatternTests`: the
      table draws each row by its odds (mutation: the row left out); jump and ease jumps on
      each bar's first beat and eases the two beats to the next, with views and without
      (mutations: the ease a rest; the ease a beat long). Waiting: the audition keys (an
      AGENTS.md clause), the riff row (99v-b's confidence), the backbeat (a sure downbeat's
      parity), the build row (an anchor to the drop); creep, stutter and the fill need no
      one and are next.
    - **Result, 99v2c, second part** (ADR 0342): a row's form is bars laid over the clock's
      phrase; creep, stutter and snap, and the fill are rows; a clock counting faster than 150 a
      minute is folded by twos. The three older rows keep their frames (`CameraCutsTests`,
      `CameraPatternTests` unchanged). `CameraPatternTests`: creep's jumps on beats 0 and 4 and
      eases on 6, 8, 10 and 12 (mutation: its form cut to one bar); the fill's last bar on a
      16-beat phrase, its last two on a 32 (mutation: the form counted by the sequence's bars);
      the stutter's three steps on the 8ths, none a cut, the snap a cut back to the start
      (mutations: steps a beat apart; the snap without a cut); every four beats at 200 a minute
      jumps every 8 of the clock's beats (mutation: no fold); each fails under its mutation. No
      stills: a row is drawn by 5% of sequences, and nothing pins a pattern on a track yet (the
      audition keys).
    - **Result, 99v2e** (ADR 0343): `CameraPlan`, laid in `SongPlan` from the score: each
      section's pattern from its arc and part (a table), far and full sizes before the top
      section and close from it, a different family after it, a breakdown's hold, a return's
      pattern a size closer, a fill ending a section of 16 bars or more whose next changes
      pattern, a fade's pull out to far and a hold after a last chord; while it holds, the push
      between cuts lets go (`aHoldLetsThePushGo`, mutation: the push going on). The cuts take the plan's
      pattern, sizes, fill or hold on a track with a map; without one they draw live.
      `CameraPlanTests`, each failing under its mutation: the arc held back then opened
      (mutations: no sizes held back; the section after the top drawing its whole family), a
      return (drawn anew), the fill (no length bound), the ending (a pull on every ending; no
      hold after the chord), the same seed (streams from the salt alone), the cuts' wiring
      (the pick ignored) and the director's (no pick passed). Not built: the budget for the
      large moves (no move plays them, the score has no `cameraMove` slots), the build's hold
      before a drop, the layers' entrances, the surprise's jump size, a live plan without a
      map. Stills in `.build/item15/rows/plan/` (`sheet-cuts.png`, before on top): Kaito's
      first 40 s cut 5 times against the tip's more, the far size held back before the top
      section reads as haze at 30.5 to 32.5 s, and the fog figure rose at 34 to 40 s (0.15 to
      0.22 against 0).
    - **Fix round on 99v2e** (ADR 0343's "Measured"): the fogged frames stood at far or on a
      creep's arrival from far (eye 1.08, 0.90, 1.27), a sequence running: far was the cause,
      not the hold or the push letting go. Held-back sizes are now full alone
      (`theArcHoldsBackThenOpens`, mutation: far and full held back). Fog figure at 34, 38 and
      40 s: 0, 0, 0 (was 0.15, 0.10, 0.21); 0.017 at 33 s. Stills in
      `.build/item15/rows/plan-fix/sheet-cuts.png` (top the tip, middle the first plan,
      bottom fixed): 31 to 40 s hold a form again; 22 s is near empty and 29 to 30.5 s a
      close, soft mass, 12 s after the last cut.
    - **Fix round on the push** (ADR 0344): the owner's read, the push does not read. The rig
      floored the pushed distance, and on hard music the floor held the eye out: with the push
      off, Caspa's Louder's eye stands at 0.763 at 176 s and 0.749 at 192 s, with it the same.
      The push now scales the floored distance: 0.763 to 0.664 at 192 s (13% nearer), back to
      0.95 by 194 s. `CameraRigTests.aBuildPushesTheCameraIn` runs with a reach the floor binds
      on (mutations: no push; the push before the floor; each fails).
      `AmbienceGPUTests.theLitShareHoldsOnACalmSignal` passes. Stills in
      `.build/item15/rows/push/` (`sheet-push.png`, the push off on top): the helix nearer
      and cut wider by the frame at 190 and 192 s; the drop's frames at 193 s and on alike.
    - **Result, 99v2c, the build, backbeat and riff rows** (ADR 0365): three rows a lead picks,
      odds 0, so every draw takes the row it took before. A sequence locks to the most
      confident lead over four on the floor's: the backbeat on the deep map's sure bar (a bar
      of four of the pattern's beats, or of two where drum and bass's tempo grid halves the
      felt one), its row counted from the sure bar's beat; the riff at the lead voice's 0.5,
      an arrival on the beat after each change of its figure, and in the medium tier in place
      of the phrase's rotations. The build counts back from the planned drop while the score
      prepares for it, the one exception to rule 8's gathering hold: gaps of 4, 2, 1 and a half
      beat, the last beat held, each jump a cut along the line of sight in to 0.8 and back out
      (shots turned the camera's up, which the build's rise climbs along), holding while the
      music rests, no ease back at the drop. Not built: the far jump at the drop
      (the drop's own move frames it) and the push quickening (ADR 0344's push stays).
      `CameraLeadTests`, each failing under its mutation: the build's gaps (the form counted
      forward; no rule 8 exception; the ease back at the drop; jumps on shots; the 8th cutting
      in), the fold (not folded), the burst, the tier and the rest (the build exempt from the
      burst; the rest not held), the backbeat's beats (the sure
      bar's beat left out) and its giving way to the kick and the plan's hold, the lock (the
      kick left out; the riff from any confidence), the riff's turns in a sequence (on every
      beat) and on medium music (never riff-led), the sure bar's beat (no length check; no
      fold). `DirectorSurveyTests.theBuildsSequenceRunsBeforeTheDrop` wires the drop. On the
      corpus survey (`director-survey.md`'s camera's patterns table, sequences started per
      track): the build on 01 (2), 17 (5), 23 (2), 25 (1), 27 (1) and 30 (4), the backbeat on
      27 (5) and 28 (3), the riff on none: no track's riff figure reaches 0.5 where the camera
      moves, as the trackers' run found (under 1% of hops). Stills in `.build/item15/rows2/`
      (`build/sheet.png`, `backbeat/sheet.png`, the row on top, off below).
16. **99w2 to 99w4:** the stereo measure, the centre mask or gate, the stereo and voice visuals.
    - **Implementation plan** (2026-12-13, ADR 0320). The live stereo measure is 99w1's (pan per
      band group, width, onset bias, tested in `LiveAnalyzerTests`); what is missing is the
      same measure off the live path, a voice reading the centre per bin, and pictures. In
      dependency order:
      1. **99w2a, the stereo feed off the live path.** `TrackFeatures` feeds a file's first two
         channels to `LiveAnalyzer.addStereo` (the tap's stereo decimator from 88.2 kHz), so the
         corpus, its stills and the feature cache read pan, width and onset bias as the live
         tap does; a mono file stays on `add`. Tests on generated FLAC: a file with the same
         samples in both channels reads width 0, a tone in one channel reads its side, an
         anti-phase pair reads wide. Hop time measured before and after.
      2. **99w2b, the stand-ins that should fail.** The plan's five in `VocalDetectorTests`: a
         centred sawtooth with 6 Hz vibrato, a tremolo tone, a centred 8 Hz arpeggio, a
         hard-panned voice, a voice at 110 Hz. Each measured; one the detector gets right is a
         test, one it gets wrong a known gap in the ADR, never a test of the wrong answer.
      3. **99w3a, the centre mask or gate.** A weight per bin from how centred the bin is,
         applied to the mid power the voice cues read, on the two FFTs already taken. Measured
         on generated signals before choosing: Avendano's level-only index against a mid and
         side index that also reads phase, and a soft mask against a hard gate per bin. Tests:
         a centred voice over a wide bed reads as a voice and the bed alone doesn't; a centred
         voice beside a hard-panned instrument with vibrato; mono is unchanged.
      4. **99w4a, the stereo visuals as forces and directed values.** New file
         `StereoVisuals` (Choreography): width loosens the spread, eased; each orb group drifts
         toward its band group's pan along the camera's right; a one-sided onset puts the
         kick's shock on its side. Each a panel value the director scales (Tune, TuneHelp,
         panel, ADR 0267 rows), weight 0 the old picture exactly (rule 2). One wiring test, one
         round of stills of a generated stereo track into `.build/item16/`.
      - **Left for later builders:** 99w2c, the owner's measurement tool (a `vocal` corpus mode
        over hand-marked sung spans, after a 0.8 s median: frames right, precision, recall,
        false alarms); 99w3b, the gate by `SoundAnalysis`'s labels or Music Understanding's
        vocals, which waits on 99w2c's figure and on the labels stored in the map (another
        branch); the slow-on, gap-holding confidence and pitch from the salience on the centred
        signal; 99w4b, the voice figure, after the gate.
    - **Result, 99w2a** (the stereo feed): `TrackFeatures` reads two channels; a file with the
      same samples in both reads width under 0.01, one channel alone pan under −0.95 and width
      0.5, an anti-phase pair width over 0.95, at 44.1 and 96 kHz. Every corpus timeline changes
      a little and the feature caches are made again. Test
      `FeatureCacheTests.aFileReadsItsStereoImage`.
    - **Result, 99w2b** (the stand-ins): all five read wrong on 99w1's detector: the centred
      sawtooth with vibrato 0.65, the tremolo tone 0.55 and the 8 Hz arpeggio 0.50 are false
      alarms, the hard-panned voice 0 a miss, the 110 Hz voice 0.35 with its pitch read 127 Hz.
      Known gaps in ADR 0320, no tests.
    - **Result, 99w3a** (the centre mask): Avendano's index, soft, chosen by measurement over a
      phase-aware index and a hard gate (ADR 0320): a voice beside a sawtooth panned hard left
      at twice its level read 0.006 and reads 0.86; the wide pad alone stays at 0.0004, where
      the phase index lifted it to 0.27. The analysis takes 0.56 ms a hop stereo in a debug
      build (0.50 mono; the mask 0.04) of a hop's 5.3 ms. Tests
      `theCentreMaskKeepsTheCentreBinByBin`, `aVoiceBesideAHardPannedInstrumentReadsAsAVoice`.
    - **Result, 99w4a** (the stereo visuals): width to spread and pan to the orbs' lean, two
      panel levers, 0 the old picture exactly. One wiring test,
      `StereoVisualsTests.theStereoImageReachesTheOrbsAndTheSpread`. Stills in `.build/item16/`:
      the analysis reads the hats' side, but the flock isn't seen to lean toward it.
    - **Implementation plan, the second builder** (2026-12-13, ADRs 0321 to 0324). What is left,
      and which of it this builder builds:
      5. **99w4b, the voice figure (built, ADR 0321).** New file `VoiceFigure` (Choreography):
         on once the detector's confidence has held over 0.6 for 0.5 s, off once it has held
         under 0.35 for 1 s, its weight eased in over 1 s and out over 1.5 s, so it disperses
         in a phrase's gaps. While on, a share of the particles, by their own number, springs
         toward places of their own in a loose ball round a point that circles the flock's
         middle slowly at the height `PitchMap` gives the voice's pitch; syllables swell the
         ball, vibrato shimmers it. A force in the steer pass (rule 17, `FlockVoiceShaders`
         beside `FlockPathShaders`), two uniform lanes at the struct's end, a panel lever,
         Voice figure, default 0 until the gate (99w3b) answers the detector's false alarms.
         Logic tests on generated confidences (when it comes on, holds through a gap, goes
         off), one wiring test with a named mutation, and a GPU case that a share gathers.
         The hue and the place the voice may lead (rules 12 to 14) are `LeadVoice`'s, after
         the gate; not here.
      6. **A stereo image that shows (built, ADR 0322).** The orbs' lean didn't read. A force
         per particle along the camera's right: each particle, by its number, belongs to a
         band group and is pushed toward the side its group is panned to, and a mix wider
         than a usual master's pulls the flock's two sides apart. Two uniform lanes, a panel
         lever, Stereo pulls the sides; at 0 the steer pass skips it and the frame is the old
         one to the bit (an exact-match test on the particles).
         Stills decide its default; it ended at 0 (ADR 0322: on the widest mix it empties the
         frame, on a mono one it doesn't show).
      7. **99w2c, the measure (built in the parts that need no owner, ADR 0323).** Corpus mode
         `vocal`: reads a table of sung spans the owner marks (`vocal-spans.tsv` beside the
         corpus), the detector's confidence from each track's cached features, a 0.8 s
         median, and reports frames right, precision, recall and false alarms on the passages
         with no voice, against the 15% gate, in `.build/visualizer-corpus/vocal.md`. A
         track listed with no span is all instrumental, so the false-alarm figure can be read
         on 07, 15 and 19 before any marks. The scoring is unit-tested on a generated
         timeline. Waits on the owner: the sung spans of the voiced tracks.
      8. **99w3b, the gate (built, ADR 0324), once item 14 landed `SongMap.sounds`.** Where the
         map names its sounds, a second with no voice label of `SoundLabels.voice` at
         `heardScore` is heard as no voice; with no names, the detector alone. A logic test
         through the director. Music Understanding's vocals on macOS 27 wait on their being
         stored in the map.
17. **The analysis's known gaps:** a riff that turns on beat 3, slow tracks doubled, 6/8 read as
    four, the meter's confidence.
    - **Implementation plan** (2026-12-12, ADR 0295). Four slices, each a failing test on a
      generated signal first, then the fix, then `AnalysisTrackerTests` and the corpus's
      analysis suites; the corpus's bar and tempo figures are remapped by the orchestrator at
      the end (`corpus-facts.md` Table 1 before, the same table after).
      1. **6/8 read as four:** the low band reads a 6/8's once-a-bar kick as a dotted 8th, four
         to the bar. Where the mid and high peaks fall on two thirds of that grid's beats, the
         bars' grid is the 8th, and the meter's fold reads six. Test: a 6/8 at 150 8ths has
         bars of six at 150; a shuffle keeps its beat.
      2. **The meter's confidence:** a sure meter on a grid whose beats aren't in the music. A
         compound meter the 8th grid can't hold (8ths over 180) keeps the dotted 8th; its
         meter's confidence falls by the compound evidence.
      3. **A riff that turns on beat 3:** a turn every bar at one place is the loop's start, not
         the bar's; where the content over four bars on each side turns elsewhere (a part
         entering), that place votes against it, so the downbeat is unsure or moves.
      4. **Slow tracks doubled:** an open hat on every offbeat at 76 to 90 BPM reads as drum and
         bass's snare. Reproduce, try what tells them apart; if nothing does without a
         redesign, record what was found.
    - **Result, 6/8** (cc13e8a2): reproduced at 120, 150, 165 and 180 8ths a minute, read at 80,
      100, 110 and 120, four to the bar, meter 1.00. Now bars of six on the 8th at each, meter
      1.00; the felt grid (`map.beats`) is unchanged. `BeatGrid.thirds` keeps a shuffle at 90
      and 110 on its beat. Tests `DeepMapTests.aSixEightHasBarsOfSixOnItsEighths`,
      `BeatGridTests.aShuffleKeepsItsBeat`. No corpus track is in 6/8.
    - **Result, the meter's confidence** (bdf3a434): a 6/8 at 200 8ths stays on the dotted 8th at
      133, four to the bar, and read a meter of 1.00; it now reads under 0.5. The confidence
      is still a threshold on power, uncalibrated: the corpus has no meter but four to
      calibrate it on. Test `DeepMapTests.aSixEightTooFastForItsEighthsHasAnUnsureMeter`.
    - **Result, a riff that turns on beat 3** (36b2daa7): a loop of chords turning on beat 3
      under a part entering on beat 1 read beat 3 at 0.50; now 0.00. A loop on 3 with nothing
      entering stays sure and wrong: nothing in the content tells it from chords on 1. Tests
      `DeepMapTests.aLoopTurningOnBeatThreeIsNoSureDownbeat`,
      `aLoopTurningOnTheOneIsASureDownbeat`.
    - **Result, slow tracks doubled:** not fixed. Reproduced (hip-hop at 78 under an open hat on
      every offbeat reads 156, `doubledByMids` 0.74); a reading of the highs that needs the kick
      on every beat didn't separate it, since a snare's body stays among the kicks. It needs a
      reading of the halfway peak's sound (the highs split at about 5 kHz, or the lows under
      100 Hz), a new flux group, and a decision on `drumAndBassIsFeltAtHalfItsTempo(crackOnly:)`,
      whose crack is the same noise as the hat fixture (ADR 0295).
    - **Result, slow tracks doubled, fixed** (ADR 0364, 4bfe4b82): the cause was timing, not
      sound. The kick takes the closed hats on its beats out of the highs, so the summed on-beat
      weight was the snare's alone, on half the beats. Where the louder of each two beats holds
      less kick than the other, the halfway weight must also stand over twice those beats'.
      Hip-hop under an open hat at 78 read 156 (0.70), now 78 (0.00); at 85, 0.27 to 0.00. Drum
      and bass with hats on the felt beats stays 174 (1.00). The corpus's deep map report is
      unchanged on all 31 tracks (27 and 28 at 175, 09 at 80). Tests
      `BeatGridTests.hipHopUnderAnOpenHatOnEveryOffbeatIsNotDoubled`,
      `drumAndBassWithHatsOnTheFeltBeatsIsDoubled`. Margins are narrow: Full Force's kick gap is
      0.05, where the ramp starts.
    - **Result, a bass return** (ADR 0437): Chubrub's first drop at 0:49 is the bass and the
      beat back after 11 s of thinned low end, which the sections read as main. Now a moment of
      the deep map's (`BassReturns`, revision 5), answered on its beat by the kick's own forces,
      no build, no burst. Ten on six tracks of the corpus, each a return by the sheets; none on
      tracks with no grid; the drops unchanged on all 42. At 2 million particles the lit edge
      and fog are unchanged; the answer's affine share, at most 0.18, is under a kick's.
18. **Quality round** over the corpus, then the retrospective.
19. **Performance pass**, many agents: plan, build, review, toward 120 fps at 120 Hz full screen
    in HDR, judged on worst frames beside the mean. Then **a second pass in a fresh context**.
20. **Landing:** the full gate, the phase gate, a minor version bump, `main`.
21. **Deferred until after the performance passes:** 99x (the cursor orb, live mode), 99y1 to 99y3
    (the live recorder, a display each, AirPlay). 99o stays skipped.
22. **Snapshots from the tuning panel** (ADR 0377), the item under Where the work stands.
23. **The owner's snapshots, round 1** (2026-12-15, 38 notes; `./scripts/visualizer-snapshots`
    lists them). A snapshot's note is guidance, as a listening mark is: a moment or a
    behaviour to have more or less of, never a bound or a test, unless the owner says so. The
    eight tracks they were taken on join the corpus (ADR 0273), so each fix is rendered at the
    owner's own moments, before and after, with the quality round's blind judge. In order:
    1. **A sharp feature in every frame**, the more surely the faster the song: a dense thin
       edge, filament or shell against dark. The soft grainy cloud is for a chosen moment (the
       field before a drop), not where a look rests; a frame close in needs a hard edge
       somewhere. A measure of it joins the scorecard. The galaxy has volume of its own, not
       only light. The flat bodies of quality round 1 are this item's first fix.
    2. **Less strobe**, of both kinds: the sparkle and sparks on single particles, and the
       whole frame's light pumping. A measure that tells them apart.
    3. **The picture follows the music:** no pulse once the beat has stopped; a swell on the
       beat, not beside it; a lone heavy kick in a breakdown hits harder; the bass pushes
       harder for 8 to 16 beats after a big drop; a crash is not read as a drop on a track of
       lulls and crashes; a quiet synth swell brightens or saturates slowly; high synth blips
       show as highlights; the colour stays before a drop.
    4. **The camera's pace:** smooth short and medium moves, few cuts, in an opening that leads
       to a drop; after a run of cuts, a stay on a shape with hard edges.
    5. **Trails on a few particles only**, so a fast song is not blurred.
    6. **Leaving the frame** (rule 17's allowance): particles near the bound no longer whip
       round it on slow music; some escape, slow and are gone, and come back dark. A prototype
       for the owner to snapshot.
    7. **Small swimmers:** the head-and-tail cells the flock makes when the song is paused,
       moving round the larger forces while it plays. A prototype for the owner to snapshot.
24. **Full-track analysis as fast as it can be.** The owner, 2026-12-16: "i want to prioritize
    figuring out why track analysis takes so long. on my current connection it can take 5
    minutes or more to do it. lets make sure we try to get full track analysis as fast as
    possible, since that determines the quality of the visualizer. its possible this is the
    slow smb connection, but then i wonder if we can be more efficient preloading the full
    track ahead of time to do analaysis." In order, a commit and an ADR each:
    1. **Measure** (ADR 0418): each map's read, analysis, first part, whole and layer readers'
       seconds, logged and shown in the tuning panel.
    2. **Fetch once, analyse locally** (ADR 0419): on a miss, a file on a network volume is
       copied once, in large reads, to a scratch file of the app's own, which the map and both
       layer readers read; deleted when they end.
    3. **Map the next track ahead** (ADR 0420): once the playing track's map is stored, the
       next two in the queue, one at a time.
    4. **A skip doesn't waste the work** (ADR 0421): a map past its fetch runs on to the store.
    5. **A map of the part fetched so far** (ADR 0427): the decode reads the scratch copy as
       it arrives; partial maps from 30 s of audio, each 10 s more, at most every 5 s; the
       director plans from a partial map to 10 s before its end and live past it, and joins
       again from a longer one. An MP4 with its index at the end waits for its whole fetch.
    6. **Read the playing track once** (ADR 0431): playback decodes a lossless track from its
       map's copy while the copy is fetched, waiting for the copy rather than reading the
       share ahead of it, and reads the share after a seek far past it, a failed fetch, or a
       copy that can't serve, with silence at a track's start bounded at 2 s; the fetch reads
       1 MB at a time. On the simulated shared link at 0.2 MB/s playback ran dry for 239 s
       before and for 3.3 s after, and the director plans from 60 s instead of the end.
    7. **Keep older revisions' maps** (ADR 0436): with no map of this revision stored, the
       newest of the three revisions before that still decodes goes to the director at once,
       marked stale, while this revision's is made; the follower takes the new one at its
       deep map, the store removes the older ones when it stores it, and the panel says "map
       of an older analysis, this one's being made".
25. **An evolving director style.** The owner, 2026-12-16: "instead of choosing new scenes each
    phase, it slowly and organically evolves of time ... a visual journey constantly creating
    new versions of itself exploring and emergent". It comes after the items above and
    after item 26's slices 1 and 2, and is a second style beside today's director, not a
    replacement.
    - **The switch:** a Director Style choice in the tuning panel, Scenes (today's, the
      default) or Evolving, read each frame, so the owner can change it while a track plays
      and compare the two on the same passage. The change between them eases (rule 4). With
      Scenes chosen, no pixel and no test changes (rule 2).
    - **The genome:** the evolving style never picks a `Look`. It keeps one `LookShape`, which
      already holds every look as numbers, with the free looks' conditions (density,
      separation, flow scale, the filaments, the focal shell) as genes beside it. Everything
      downstream reads it as it reads the eased look now.
    - **Mutation and selection:** on a phrase's downbeat it draws a few mutations of the
      genome from the play's seed (below), each moving one gene by a small step, and takes
      the one that fits the music best now (energy, sharpness, the section's kind, the lead
      voice) and is furthest from where the track has lately been. It eases to it over bars.
      A value a driver leads isn't mutated (rule 13).
    - **Through zero:** a formation or palette enters at weight 0 and leaves at weight 0, so
      nothing is cut to. `ShapeMix` holds two shapes and the picture mixes two palettes, so
      each is a relay: A, A and B, B, B and C. The gene pool is the track's cast (rule 15).
    - **What the music does:** it sets the pace and the direction, not the moment of a pick.
      Energy sets the step's size; a build tightens and a breakdown loosens; a drop is one
      large mutation of the look on screen; a section that returns pulls toward the genome
      it had before. Hits, bursts, comets and the camera's cuts stay as they are.
    - **Against mush.** A point between two looks is weaker than either, and a plain wander
      ends at the average of all of them. To try, each behind a value of its own, and kept or
      dropped on stills:
      1. **One leader.** The leading shape or free look holds at least about 0.7 of the look
         except in a crossing. Dwells are long (phrases to sections) and crossings short (a
         phrase), so the time spent in the middle is small.
      2. **Mingle, don't average.** With two formations up, each particle steers by one
         of them (ADR 0281), so both figures stay whole and shear through each other,
         where a blend pulls every particle to a place between.
      3. **Mutate a look's own genes first.** Most steps move what keeps a figure a figure:
         its measures, spacing, axis, coil family, flow scale, the cells' conditions. A step
         that brings in a second formation is the rare one.
      4. **A sharpness floor.** Each genome gets a score from what makes a hard edge in it
         (the formed share, the filaments, the focal shell, the brightness law's power, the
         fine structure), and a mutation under the floor is not taken. When one loosens,
         another must tighten. The floor rises with the music's sharpness (ADR 0426).
      5. **Scored by the picture, offline.** A test run renders a sample of genomes and
         scores each with the sharp-feature measure of item 23.1 and the legibility measures
         of 99u; the scores set the floor's weights in 4, so the director needs no pixels at
         run time.
      6. **Scored by the picture, live** (a prototype, only if 4 and 5 leave mush): a
         contrast figure from the density grid the steer pass already fills, read back a
         few times a second, as the fitness. It costs a readback, and a test can't pin
         it by the seed, since the simulation isn't the same bit for bit from run to run;
         measure both before keeping it.
      7. **Homes.** The cast's looks are places the genome returns to: after some bars away
         from all of them, the pull to the nearest one grows, so it comes to rest on a look
         that is known to read before it leaves again.
    - **A new picture each play.** The owner, 2026-12-16: "the same track should not give
      same picture". The evolving style breaks rule 5 on purpose: the app draws a new seed
      for each play, and the genome carries over from one track to the next, so an album
      is one journey and a track played twice goes two ways. The randomness still comes
      from a `SeededRandom` whose seed is passed in, so a test pins it and one seed gives
      one run. Whether the Scenes style also takes a seed per play is the owner's to say;
      until then it keeps rule 5.
    - **First slice:** the switch, the genome over the free looks and the shape relay, with
      1 to 4. Palette, camera and orbs stay on today's picks. Judged on clips of two or
      three long tracks in both styles, with tests that the genome never jumps in a frame
      and that it is further than a bound from where it was two minutes before. An ADR.
      As built, in part (ADR 0452): the genome over the look's numbers only, behind
      Evolving Style (0 to 1, 0.5), a weight in place of the switch. `EvolvingStyle` takes a
      phrase's downbeat: four candidates, each one gene moved by 6 to 18% of its band by the
      intensity (a drop's first phrase: three genes by 35%), the one furthest from the last
      eight genomes less its distance from a sharpness aim, eased over four bars from the
      genome on screen. Rule 3 holds, as every step moves a look's own genes; rule 4 is the
      mean of six sharp genes, a floor of 0.5 to 0.75 by the music's sharpness, a candidate
      under it taken only if no looser. `Director.evolvedNumbers(over:)` lays it over the
      panel's after the kept looks' in `makeUniforms`. Its random is seeded from the play's
      seed; `startTrack` keeps the genome, in memory, so an album is one journey. Left: the
      switch, the genome over formations and palettes, the shape relay, rules 1 and 2, homes,
      a returning section's pull, the lead voice in the fit, and the clips in both styles.
      Homes and returns, as built (ADR 0453): a home is a promoted look whose reading is near
      the music (`KeptLooks`' nearness), its numbers over the genome's axes. Within 0.25 of a
      home the genome wanders as before; once a phrase finds it further from every home, a
      pull toward the nearest grows over two phrases to the weight of the sharpness aim, and a
      fifth candidate steps the gene furthest from that home toward it. With no home near the
      evolution is the first slice's exactly. A section whose plan root opened on a genome
      this play eases back to it over four bars at its first phrase, then evolves on; without
      a map's returns, nothing. Left: the lead voice in the fit, and the rest above.
      The shape relay, as built (ADR 0454): at a change of formation the director makes on its
      own (a section's, a share's or a stay's, a drift's), the style takes it with the chance
      Evolving Style gives, drawn from its own random, and chooses the formation itself from
      those with an edge the director could pick, never the one on screen nor the last (a free
      look the director picks for the band stays its own: chosen by the relay, the field's
      cloud ended a strip of track 24 as a formless ball), weighed by the
      director's weights, by nearness in character to the formation on screen and three times
      for a near home's. The director's pick is still drawn and discarded, so its later draws
      are unchanged. The hand-over is a mingle over the director's length or 4 bars, at least
      10 s, so the old form leaves at weight 0 as the new one comes in (rules 1 and 2), and a
      near home's palette comes in with it. Drops, takeovers, recalls and the audition keep
      their own. Left: the switch, the camera, the orbs, the lead voice in the fit.
      The camera and the orbs, as built (ADR 0456): at the boundaries the shape relay may take,
      the style draws from a random of its own (`CameraOrbsRelay`) and takes Evolving Style's
      share. Where the director's whole pick, drawn first, moved the look's camera move, its
      orb arrangement or its count, the style keeps the one on screen or steps to a neighbour:
      orbit to push or above, push to orbit or inside; paths to ring or solid, ring to paths,
      line or solid; a count by one within the director's band. Holding weighs as all the open
      steps together, each step as the director weighs it, three times for a near home's.
      Never inside where the director keeps the camera out, only the cast's moves, the panel's
      fixed axes over all. The move eases in through the look's shape, so the style adds no
      cut; the cuts, stays, leads and floor are the director's. Not while paused nor in the
      audition; at 0 nothing is drawn. Phrase cuts on hard music and a new track's look stay
      the director's. On the sheets of tracks 24 and 14 at 500k, camera move changes went from
      0.93 and 0.41 a minute at 0 to 0.75 and 0.20 at 1, arrangement changes from 0.93 and 0.82
      to 0.56 and 0, each change at 1 one step; the stills differ mostly by the shape relay's
      formations. Left: the switch, the lead voice in the fit.
      While paused, as built (ADR 0455). The owner, 2026-12-18: "if i pause it, will the paused
      state keep evolving while paused? it would be interesting if it just kept mutating while
      paused", then: "queue it up with pace being slow to medium slow. values only at first. on
      resume snap back". Before, a paused track froze the genome: with a map the held position
      begins no phrase (with none the clock ran on, and the genome stepped on its phrases). Now,
      paused, it steps on its own clock, one step each 12 s (`PausedDrift.stepSeconds`, for the
      owner to overrule), eased over as long: a quiet phrase's step (6% of a band), with the
      floor and the homes as they stood at the pause, from a random of its own seeded from the
      play's seed and the pause. Values only: no relay, no palette. On resume it eases back to
      the genome the style holds over N's beat (`LookEase.handBeats`, the audition's key ease),
      longer only where a gene has far to go, at 4 s a band (`Snap.perBand`), and the
      evolution goes on as with no pause, the orchestrator's wanderers too.
    - **After item 26's slices 1 and 2.** The looks the owner kept there are the homes of 7,
      and the kept and rejected ones are a second source for the floor's weights in 4 and 5.
26. **Auditioning looks.** The owner, 2026-12-17: "quickly testing out different combinations
    of paramaeters to create looks that we like, and can be saved to inform agents/director
    that these are particularly nice combinations ... simple to control without a bunch of
    sliders ... emergent inbetween states, too, like combining two different looks". Slices 1
    and 2 come before item 25; 3 and 4 may come after its first slice.
    - **What it is:** a mode of the visualizer's window in a development build, worked by
      keys. While it is on, the director's pick of a look is held and the look on screen is
      the owner's; hits, bursts, comets and the camera's cuts run as they do. Leaving it eases
      back to the director's look (rule 4). Off, no pixel and no test changes (rule 2).
    - **The genes:** what a roll may move, defined once as a property of `Tune` (principle
      1): the look's six axes (`Look`), and a few dozen values that make a look's character,
      among them the free looks' conditions, the filaments, the focal shell, the fine
      structure, the trails' lengths and the mingle's values. Not the diagnostics, the tone
      curve, the camera's ceilings or anything a driver leads (rule 13). Item 25's genome
      reads the same set.
    - **The keys** (Shift doesn't matter in this window, and I, T, P, ., D, S, B, C, N, M, U
      and K are taken; these are proposals, the owner's to change):
      - **R** rolls: a few genes move by a small step from the look on screen, eased in
        over about a bar. **G** rolls far: a new formation or palette with it.
      - **Left and Right** step back and forward through the looks rolled this session.
      - **Y** keeps the look on screen and **X** rejects it; both are recorded.
      - **1 to 9** recall a kept look into a slot. There are two slots, A and B, and a
        recall fills the one filled longer ago.
      - **Scrolling** moves the share between A and B, 0 to 1. **W** changes what the
        middle is: a blend (`LookShape.mixed`) or a mingle (ADR 0281), where each particle
        steers by one of the two.
      - **H** breeds: each gene from A or from B, drawn from a seed, with one small roll
        on top, so the result is on neither look nor the line between them.
    - **What a keep holds:** a snapshot (ADR 0377: the frame, every value, the look, the
      camera and the director's reading of the music) with a verdict, kept or rejected; the
      genes' values; and for a blend, a mingle or a bred look its two parents and the share
      or the seed. The reading matters as much as the genes: a look kept on a breakdown says
      nothing about a drop. A note is optional, asked for only with a second key press, so
      keeping takes one key and doesn't pause the song.
    - **Where keeps live:** proposed, the owner's to confirm: beside the snapshots in
      `~/Library/Application Support/MusicPlayerDev/`, in a folder of their own, written as
      snapshots are; an agent promotes the ones worth it to a table checked in with
      `Choreography`. A keep changes nothing in the director until it is promoted. The new
      folder needs a line in AGENTS.md's boundaries and an ADR.
    - **Limits known now:** `ShapeMix` holds two shapes and the picture mixes two palettes,
      so the middle is between two looks, not four; a pad with a look in each corner waits
      on the renderer. The middle of a blend is often weaker than either end (item 25's
      "against mush"); the mingle and breeding are the answers to try, and a rejected middle
      is worth recording.
    - **Slices, in order:**
      1. **Roll and keep: built (ADR 0447).** The genes on `Tune`, the mode with the
         director's pick held, R, G, Left, Right, Y and X, and the keeps' folder. Tests: off
         changes nothing; a roll moves only genes and stays in each one's range; a roll never
         jumps in a frame; one seed gives one sequence of rolls; a keep read back gives the
         same look. As built: the first R or G starts the mode and L leaves it; the keeps'
         folder is the proposal above, taken without waiting for the owner; the note on a
         keep is left for later; the step's sizes are Roll Step and Far Roll Step. Amended
         by ADR 0449: A in place of L, G major only, no Far Roll Step.
      2. **Two slots and the middle: built (ADR 0448).** 1 to 9, the share by scrolling, W.
         A keep of a middle records its parents. Tests: share 0 and 1 are the parents
         exactly; the share eases. As built: 1 is the newest keep kept, and each recall names
         both slots in the director's log; the share closes on the scroll with a 0.25 s time
         constant; numbers mix by the share, the axes are the nearer parent's; the director
         holds the middle as a change from A to B stopped at the share and makes no change of
         its own meanwhile; K during an audition now records the audition's values.
      2b. **The owner's notes on slices 1 and 2: built (ADR 0449).** In the mode the director
         makes no change of look and starts no macro-event or field takeover; hits, bursts, a
         drop's move, the camera's cuts and the directed values run. G changes the formation
         or palette and sometimes the other axes, never a number; R three numbers, never an
         axis. A key's look lands over N's beat, unfloored; leaving keeps its bar. A turns the
         mode on with no roll and off; R, G and 1 to 9 still start it. A label at the top left
         names the scene and what the key did, 3 s then a 0.5 s fade. The panel shows no
         switch: the mode's state lives in the frames.
      3. **Breeding: built.** H. Tests: every gene of a bred look is one parent's but the one
         rolled; one seed gives one child. As built (`LookBreed.swift`): each gene, axis or
         number, is A's or B's by a coin, then R's minor roll moves three numbers by Roll Step;
         the coins come from a child's seed drawn from the mode's seeded random, so a keep's
         parents and seed (`bred` in its JSON) give the child again. It enters the rolls and
         lands over a beat as a roll does; H again breeds another child of the same slots. The
         label: the scene, then `roll 9 · bred: A Alphawave 7:24 × B Resist 1:32`; with fewer
         than two slots, `no breed: 1 to 9 recall kept looks into A and B` and the slots.
         Left over from slice 2: while a scroll moves the share the label shows the middle's
         line, `A … ↔ B … · 40% · blend`, replaced at each percent. And while the mode is on a
         dim `audition` stays under the stats line, in the window only, not in a capture.
      4. **What reads the keeps: built (ADR 0451).** `./scripts/visualizer-looks
         --unreviewed` and `--mark`, as the snapshots' script, for agents; the checked-in table of promoted looks with
         the reading each was kept on and the pairs kept as middles; the Scenes director
         weighing its picks by the table where the reading is near; item 25 taking the
         table's looks as its homes. Behind a panel value that starts at 0 (rules 2 and 7).
         As built: the script lists each keep's verdict, look, reading (the camera's tier, the
         section's kind, the intensity) and a middle's or bred look's parents, and
         `--promote` prints a keep's table entry through `VisualizerKeeps --promote`. The
         table (`PromotedLook.table`) holds the eleven keeps, all kept, none a middle; a
         rejected keep's formation and palette go in `PromotedLook.rejected`, empty for now.
         Near: the same camera tier, the same section kind where the director has a map, and
         an intensity within 0.25 of the kept one. At a change a near look's formation weighs
         1 + 4 × Kept Looks as much, then its palette with that formation and its camera move
         with it; a rejected pair 1 - 0.5 × Kept Looks. Once a change picks a near look's
         formation and palette, its numbers ease in with the look, Kept Looks of the way from
         the panel's, as the base the director moves values around, and ease out with the next
         change. Kept Looks is 0.5 (0 picks as before, bit for bit). Item 25 is left: it can
         take `PromotedLook.read` as its homes.
    - **Judged** by the owner using it for a session on two or three tracks after slice 2:
      whether a roll gives looks worth keeping more often than not, and whether a step is
      too small or too large. The step's sizes are panel values.

27. **The flock as a medium.** The owner, 2026-12-17, on a list of what else to explore
    ("overall behaviors, emergent qualities, physics, flocking"): "i like all 3 of these, lets
    add those to plan where appropriate, making sure we they have appropriate parameters to
    turn on/off or adjust intensity", and "i also like phases of matter". Most answers today
    are forces applied from outside the flock (a ring from the centre, a throw, a pull toward
    a form); these four make the flock a material the music disturbs. Each is a slice with a
    lever whose 0 is the picture before it, bit for bit (rule 2), and whose value the
    director directs (rule 7). Each exits as a visual slice does: stills and strips judged
    blind at the owner's moments, one wiring test, the affine share of each hit, and frame
    time before and after.
    1. **Hits that travel.** A kick, a snare or a piano note enters the body at a point and
       passes from neighbour to neighbour through the density grid, at a speed the director
       sets, so a front crosses the form, bends round holes and reflects at edges. No part
       moves with another, so it cannot be a sheet (the rule against rigid whole-body
       motion), and the point it enters at can be the side it was panned to (item 16's open
       stereo work). Levers: Hits travel (0, every particle at once as now, to 1, wholly
       travelling) and Hit speed (body widths a beat). Built for the kick (ADR 0445): the
       front is a field on the grid (the particles' own velocities carried a throw only about
       0.25 radii past where it started), a step into a dense cell quicker than into a thin
       one and an empty one slowest; half the kicks enter at the dense core, a light that
       spreads from the centre, half at the edge. Hits travel 0, as the blind judge preferred
       the kick at once; Hit speed 3. The owner tries it at 1 live. Not built:
       reflection at the edges, the entry from pan, the snare (two more channels in the field
       and an entry inside its part) and the piano (its answers read the field's distance in
       place of the straight one).
    2. **A flock that holds itself.** The bound's sphere gives way to the flock's own
       attraction at range and repulsion close in, so the outline is what the flock settles
       into: lobes, arms, a body that stretches and splits. It is the physics behind item
       23's note on the bound's shape ("fish bowl"), which this slice answers; that note is
       not built twice. Levers: Self-held (0, the bound as now, to 1, no bound but the
       guard) and Hold range. The guard that brings a lost particle back dark stays.
       Built (`SelfHold`, `SelfHeld`): the bound's spring and band give way by Self-held's
       share, and a particle where the flock is thinner than it settles at climbs the
       density's slope averaged over a cube Hold Range wide (a mip level of a copy of the
       gradient's grid, read once a particle), so it is drawn toward the nearest body of
       particles, not the centre; close in, the separation it already had pushes apart. The
       director gives the share way to a takeover, a macro-event or a field, as the kick's
       wave does, and sets the range from the music's pace: 1.25 times Hold Range on calm
       music, 0.75 on the fastest. The centering pull stays, so the flock stays framed.
       Self-held 0 by default, for the owner to try live (a strip at 1 drew a hard track's body
       as a hard-edged lobed arm, a calm one's a little tighter, but the existing suite was not
       run at a non-zero value); Hold range 0.6 radii. At 0 the flock steps bit for bit as
       before. Not yet a look gene: adding one moves every later roll's draw and needs a
       value in each promoted look, which waits on the owner trying it live.
    3. **Bonds that form and break.** In a quiet passage near neighbours link into strands
       and membranes; a hit tears them and they knit again over bars. It gives thin sharp
       filaments on dark (item 23's first note) and gives the snare pieces to break off
       (item 23's partial scatter). It runs on a share of the particles, as the tracers do,
       for its cost. Levers: Bonds (the share, 0 none), Bond strength, and Knit time.
    4. **Phases of matter.** One directed value, the flock's temperature, read by the
       forces the swarm's mood sets today one by one (noise, alignment, cohesion, the
       separation's reach, damping), with a lattice term at the cold end: frozen, a crystal
       with hard edges; cool, a slow liquid; hot, a gas. How the director uses it:
       - **The track's character sets the range:** a calm track lives between liquid and
         haze, a hard one between crystal and shatter (rule 6).
       - **The section moves it inside the range:** a build cools toward frozen, a drop is
         the melt or the shatter, a breakdown is liquid, intensity is the slow baseline.
         It replaces the mood's separate numbers per section kind with one axis; it adds no
         second answer to a drop.
       - **It is not part of the look:** a look says where matter gathers, the phase how it
         behaves there, so one formation reads three ways.
       - **It couples the three slices above:** in a solid a hit travels fast and cracks
         bonds, in a liquid it ripples, in a gas it scatters.
       - **For items 25 and 26 it is one gene,** continuous, so a mutation is a small step
         and nothing is cut to; a roll in item 26 can move it.
       Levers: Temperature (Director, or held at a value) and Phase range.
28. **Spikes, maybe for later.** The owner, 2026-12-17: each "would need a spike to test";
    the first "should be queued up as a maybe for later". A spike is a few days at most in a
    worktree behind a lever at 0: clips or strips on four corpus tracks (one calm, one hard,
    two between), frame time, and a page saying what it gave, what it cost and how the
    director and item 25 would use it. Nothing lands from a spike unless the owner says so.
    1. **Particles that belong to a part of the sound** (maybe, later): each particle tied
       to a band or to a layer (bass, drums, voice) and answering mostly to it, so the mix
       shows as populations that part, layer and meet. The swimmers are a first step.
    2. **Asymmetric attraction between populations:** one group drawn to a second that
       flees it, the numbers between groups directed by the music. The spike says what the
       director would set (which numbers, on what) and whether item 25 can carry them as
       genes; the owner isn't sure how it fits either.
    3. **Memory in the space:** particles leave a slowly fading trace that later particles
       follow, so a track wears its own paths and minute four is shaped by minute one.
    4. **Anticipation:** the map knows a fill, a stop or a phrase's end is coming; the
       flock leans, tenses or draws in just before it, as it does before a drop.

29. **A slow body under fast accents.** The owner, 2026-12-17: "i really like how the ambient
    style songs are looking now. they have a slower more emergent behavior that isn't
    present as often in faster songs. i wonder if some of that can be used in medium and
    semi-fast songs, too. i imagine some of the overall shape can slow down, but then things
    like color, highlights, drum kicks and snares, little moments of flourish, explosions,
    etc. can be used to keep up the excitement and pace". Today one reading of the track's
    hardness and pace sets both how fast the body moves and changes and how hard the events
    land. This item splits them into two layers the director sets apart:
    - **The body's pace:** how long a look holds, how long a change of look takes (ADR
      0439's ease), the flow's and the orbs' speed, the camera's speed, and how much the
      flock is left to settle into its own structure (swimmers, cells, the calm world's
      slow drift). On a medium or semi-fast track the director may run this slow.
    - **The accents' pace:** colour and its pulse, highlights, the kick, the snare (whole or
      a part, ADR 0442), the piano's answers, flourishes, bursts and drops. These follow
      the music's own pace as now, and carry more of the excitement when the body is slow.
    - **Levers:** Body pace (1 is today's picture, bit for bit; below 1 slows the body's
      layer only; the director directs it per track and per section from the track's
      character, rule 7) and, if the strips ask for it, Accent lift (how much the accents
      gain as the body slows). Rule 6 holds: it brings the calm world's pace to a hard
      track's body, not the calm world's softness to its hits.
    - **Slices:** 1, the split and the lever, judged on strips of medium and semi-fast
      corpus tracks at Body pace 1 against the director's choice, with the kick and snare
      reading no weaker (the owner has said twice that the kick is too soft); 2, which
      ambient behaviours carry over (swimmers and cells as a ground, the slow emergent
      drift), from the owner's liked snapshots ("Mainframe" 2:43, "Resist" 1:32 and 7:10);
      3, the director's rule for when: not every track, and not a whole track.
    - It meets item 25 (a style that evolves across tracks could carry the body's pace) and
      item 27's fourth slice (the flock's temperature is one way to say how settled the
      body is); neither is waited for.

**Notes that still hold.**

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
- **Known at the tip:**
  - **The full gate has not passed end to end.** Its one run, at d54ee8ca, failed `check-test`
    (fixed) and `UPnPOutputTests` ("Address already in use"; 68 of 68 pass alone).
  - **Red soak test:** `hardTechnoStaysTightWithoutCollapsing(.rings)` reads 0.3028 against a
    bound of 0.3 on `mbp2021` and on this Mac, the same every run. Green at 810a6148, red by
    be8df5bc, so a 99u2 landing moved it. The bound does not change without the owner.
  - The share test and round 19 were not checked again at the tip after their cherry-pick.
  - Two director tests stay seed-pinned, too slow per seed for a share test.
  - A splat rise of 0.13 to 0.25 ms on hard, burst and macro since 4e9e983f is not bisected.
  - `VisualizerTests` holds the GPU lock 16 to 18 s against its 12 s budget on a loaded Mac.
  - 99u2's weak points: the place's lead barely shows, the hue changes about 33 times a minute on
    the piano track, the melody leads only in flicks on "Breathe", and the focus hold moved one
    track of three.
  - The drop moves' weak stills, the shockwave's front that does not read on a still, and a
    mingle that only shows in motion are accepted, each noted once.
  - The flock drawn off the main thread (ADR 0278) has not been observed through sleep and wake,
    replay and seek, resize and full screen in a real run.
  - Of the layers' answers only the voice reads. Music Understanding's grid is stored on the
    beat since ADR 0301.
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

**The lattice's dropped frames (2026-12-18, primary Mac, load 2 to 4, 2M, 120 Hz budget
8.33 ms).** The owner's 15 snapshots drop on every formation, so it isn't the lattice. At the
snapshots' conditions (1728 x 1056, headroom 8.33, thinning 4, director on) the harness gives
the GPU 2.2 to 2.6 ms a frame, worst 3.3, none over, for lattice, sheets, cells and columns,
calm and hard; steer 1.1 to 1.4, tile raster 0.5 to 0.7, tone 0.1. Headroom 16 and thinning 1
change nothing. The drawn sprite path is the only thing that reproduces 10 to 12 ms (3456 wide:
Trails on and Streaks sprites together, 9 to 12 ms a frame on every formation, lattice 10.4;
either alone 4.6 to 5.9; Cap the scene 5.6): the owner's snapshots have Trails off, Streaks
joined and the cap off, so they are on the tiles, and the frames the owner's app reports at 5
and 11 ms aren't the harness's. Of the sprite pass 6 ms is vertex and rasterizer setup (8M
vertices, a quad a particle) and 2.7 ms fragments; halving the radius saves 14%. On CPU, debug
against release for one frame at 2M: encode with the director 1.4 against 0.13 ms, the live
analysis 1.3 against 0.05 ms (`ANALYSIS_PERF`, `LiveAnalysisCostTests`), the same GPU time.
Nothing was changed in the picture or the kernels. `VISUALIZER_PERF_THINNING` sets the
density field's thinning in the harness.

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
    The move back is not drawn: the particle is dark while it jumps.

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

      - [x] **99v0a. The reading sheet and the owner's marks.** Built first, so every later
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
      - [x] **99v0c. The deep map.** `SongMap` grows, each item with a confidence, the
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
      - [x] **99v0c4. The song, as the director sees it, in the tuning panel.** The owner, on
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
        - [x] **99v-b. The trackers**, in `Core/Analysis`, with no GPU, each taking one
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
