import Foundation
import Log

private let logger = moduleLogger()

/// The queue and transport, driving one `Output`. Every change goes out on `updates()`, which the
/// UI, media keys and remote all read.
public actor PlaybackEngine {
    public private(set) var state = PlaybackState()
    private var output: any Output
    /// The outputs whose events are read, each once, by identity. Only the current one's count.
    private var reading: Set<ObjectIdentifier> = []
    private let shuffled: @Sendable ([Int]) -> [Int]
    private var queue = PlayQueue()
    private var subscribers: [UUID: AsyncStream<PlaybackUpdate>.Continuation] = [:]
    private var lastItemID: OutputItem.ID = 0
    /// What the output has loaded, and what it has been told comes next, as positions in the
    /// queue's play order.
    private var currentItem: (id: OutputItem.ID, position: Int)?
    /// Mirrors what the output was last told comes next. `entry` is the index into the queue, so
    /// a change of order that leaves the same track next isn't sent again.
    private var nextItem: (id: OutputItem.ID, position: Int, entry: Int)?
    /// Set when the current item failed, so its end skips on rather than repeating it.
    private var currentFailed = false
    /// Where to pick up after the device was lost, since the output dropped everything.
    private var resumeSeconds: Double?
    /// The output lost while in use, after `fallBack(to:)`: its return moves playback back to it.
    private var lostOutput: (any Output)?
    /// When a loss paused what played, until Play, Pause or Stop: the lost output's return
    /// within `resumeWithinSeconds` plays again.
    private var pausedByLossAt: Double?
    private let now: @Sendable () -> Double
    /// Tracks that failed since one last started. Once it reaches `failureLimit`, or the queue's
    /// length, the engine stops instead of trying more.
    private var failuresInARow: [FailedTrack] = []
    /// Failed tracks in a row that stop playback. A run of failures usually has one cause, such
    /// as a share that went offline, which every track after them would hit too.
    static let failureLimit = 3
    /// The position `play()` starts from when nothing is loaded.
    private var cursor = 0
    /// Changes whenever the queue is replaced or edited, so a late `play(starting:completing:)`
    /// can tell the queue it was filling is gone.
    private var queueGeneration = 0
    /// Set from `play(starting:completing:)` until its queue arrives: the queue is the one track,
    /// so the output reaching its end isn't the end of the queue.
    private var completing = false
    /// The item that finished while `completing`, handled once the queue is whole.
    private var finishedEarly: OutputItem.ID?
    /// Tracks that failed while `completing`, published once the queue is whole, with their
    /// entries in it, so a fix plays the track the user chose and not the queue's first.
    private var failedEarly: [FailedTrack] = []
    /// Next or Previous pressed while `completing`, applied to the whole queue.
    private var heldSkip: Skip?
    /// Play Next and Add to Queue called while `completing`, applied in order to the whole queue.
    private var heldEdits: [() -> Void] = []

    private enum Skip { case next, previous }
    /// "Previous" within this many seconds of a track's start goes back a track; later, it
    /// restarts the track.
    private static let restartThresholdSeconds = 3.0
    /// How long after a loss the output's return resumes what the loss paused: a receiver whose
    /// network restarts is back within a minute, and one switched off and on again later
    /// shouldn't start playing by itself (ADR 0229).
    static let resumeWithinSeconds = 120.0

    /// `shuffled` returns its argument in a random order, and `now` is the time in seconds;
    /// tests pass fixed ones.
    public init(
        output: any Output, shuffled: @escaping @Sendable ([Int]) -> [Int] = { $0.shuffled() },
        now: @escaping @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.output = output
        self.shuffled = shuffled
        self.now = now
        reading.insert(ObjectIdentifier(output))
        Self.read(output, into: self)
    }

    /// Hands `output`'s events to the engine as they come, for as long as it's open.
    private nonisolated static func read(_ output: any Output, into engine: PlaybackEngine) {
        let events = output.events
        let id = ObjectIdentifier(output)
        Task { [weak engine] in
            for await event in events {
                await engine?.handle(event, from: id)
            }
            await engine?.closed(id)
        }
    }

    /// The current output has closed, so nothing will change again; another one closing
    /// changes nothing.
    private func closed(_ id: ObjectIdentifier) {
        reading.remove(id)
        if id == ObjectIdentifier(output) { finishUpdates() }
    }

    /// Plays through `newOutput` from now on: what's loaded moves to it at the position it had,
    /// playing or paused as it was, and the old output is stopped. Events from any output but
    /// the current one are ignored, so the old one can stay open to be used again.
    /// When it replaces a lost output, or keeps the fallback from one as the choice, the loss is
    /// over: the device reads connected, and `outputChanged` says so.
    public func use(_ newOutput: any Output) {
        pausedByLossAt = nil
        let replacesLost = state.device == .lost && (newOutput !== output || lostOutput != nil)
        move(to: newOutput)
        guard replacesLost else { return }
        state.device = .connected
        publish(.outputChanged)
    }

    /// The output in use moved by itself to a device the user chose in place of the lost one,
    /// as `DeviceOutput` does when a pick ends its fallback: the loss is over, and
    /// `outputChanged` says so (ADR 0223).
    public func lossEnded() {
        guard state.device == .lost else { return }
        state.device = .connected
        publish(.outputChanged)
    }

    /// `use(_:)` without its change of device state.
    private func move(to newOutput: any Output) {
        lostOutput = nil
        guard newOutput !== output else { return }
        let resume = currentItem.map { ($0.position, resumeSeconds ?? position() ?? 0) }
        unload()
        output = newOutput
        if reading.insert(ObjectIdentifier(newOutput)).inserted {
            Self.read(newOutput, into: self)
        }
        guard let (position, seconds) = resume else { return }
        load(position, startSeconds: seconds, playing: state.status == .playing)
    }

    /// Plays through `fallback` after the output in use was lost, paused where the loss left
    /// it, until Play. The lost output isn't stopped, so it goes on watching for its return (a
    /// renderer asks whether it answers), and when it reports one, playback moves back to it,
    /// paused or playing as it is then (ADR 0223). `use(_:)` ends the fallback. Returns false,
    /// moving nothing, when the output in use isn't lost or is `fallback`.
    @discardableResult
    public func fallBack(to fallback: any Output) -> Bool {
        guard state.device == .lost, fallback !== output else { return false }
        lostOutput = output
        output = fallback
        if reading.insert(ObjectIdentifier(fallback)).inserted { Self.read(fallback, into: self) }
        publish(.fellBack)
        return true
    }

    /// Ends a fallback by going back to the output lost, which is lost still, as when the user
    /// picks it again: what the fallback plays stops, paused where it is, and nothing loads
    /// until the lost output reports its return or Play is pressed. Its return is then handled
    /// as any lost output's (ADR 0223).
    public func backToLost() {
        guard let lost = lostOutput else { return }
        let resume = currentItem.map { ($0, resumeSeconds ?? position() ?? 0) }
        lostOutput = nil
        unload()
        output = lost
        if let (item, seconds) = resume {
            currentItem = item
            resumeSeconds = seconds
            cursor = item.position
        }
        pauseForLoss()
        state.device = .lost
        publish(.deviceLost)
    }

    /// Whether playback is on the output `fallBack(to:)` moved it to.
    public var isFallenBack: Bool { lostOutput != nil }

    /// Every change from now on, starting with the current state.
    public func updates() -> AsyncStream<PlaybackUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: PlaybackUpdate.self, bufferingPolicy: .bufferingNewest(256))
        let id = UUID()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.unsubscribe(id) } }
        continuation.yield(PlaybackUpdate(state: state, event: nil, positionSeconds: position()))
        return stream
    }

    private func unsubscribe(_ id: UUID) { subscribers[id] = nil }

    /// The output has closed, so nothing will change again.
    private func finishUpdates() {
        for continuation in subscribers.values { continuation.finish() }
        subscribers = [:]
    }

    /// Stops playback and replaces the queue. `first` is the index `play()` starts at.
    public func setQueue(_ urls: [URL], first: Int = 0) {
        unload()
        replaceQueue(urls, first: first)
    }

    /// Replaces the queue and points `play()` at `first`, leaving the output as it is.
    private func replaceQueue(_ urls: [URL], first: Int) {
        queueGeneration += 1
        completing = false
        finishedEarly = nil
        failedEarly = []
        heldSkip = nil
        heldEdits = []
        failuresInARow = []
        cursor = queue.replace(with: urls, first: first, shuffled: shuffled) ?? 0
        state.queue = urls
        state.order = queue.order
        state.currentIndex = urls.isEmpty ? nil : queue.entry(at: cursor)
        state.status = .stopped
        publish(.queueChanged)
    }

    /// Plays `url` now and fills in the rest of the queue as soon as `rest` returns it, so
    /// resolving a queue as long as the library (`first` is the index of `url` in it) doesn't
    /// delay the first sample. The returned task ends when the queue is whole, and throws when
    /// `rest` does or no longer has `url` at `first`. A new queue, or an edit to this one, before
    /// that leaves the task with nothing to do.
    public func play(
        starting url: URL,
        completing rest: @escaping @Sendable () async throws -> (urls: [URL], first: Int)
    ) -> Task<Void, any Error> {
        // The output isn't stopped: the load that follows replaces what it plays, so it keeps
        // the device open instead of closing and reopening it (ADR 0078).
        forgetLoaded()
        replaceQueue([url], first: 0)
        completing = true
        play()
        let generation = queueGeneration
        return Task {
            let (urls, first): ([URL], Int)
            do {
                (urls, first) = try await rest()
            } catch {
                abandon(generation)
                throw error
            }
            try complete(generation, urls: urls, first: first, starting: url)
        }
    }

    private func complete(_ generation: Int, urls: [URL], first: Int, starting url: URL) throws {
        guard generation == queueGeneration else { return }
        guard urls.indices.contains(first), urls[first] == url else {
            abandon(generation)
            throw PlaybackError.startedTrackMissing(url)
        }
        completing = false
        let position = queue.replace(with: urls, first: first, shuffled: shuffled)!
        // Everything that failed so far was the one track, entry 0 of its queue.
        failuresInARow = failuresInARow.map {
            FailedTrack(url: $0.url, entry: first, problem: $0.problem)
        }
        failedEarly = failedEarly.map {
            FailedTrack(url: $0.url, entry: first, problem: $0.problem)
        }
        if let current = currentItem { currentItem = (current.id, position) }
        cursor = position
        // The output may hold the started track as its next (repeat modes). Keep it when the
        // whole queue wants the same track next, so its start isn't taken for a stale item.
        if let stale = nextItem {
            nextItem = nil
            let wanted = queue.position(after: position, natural: true)
            if let wanted, queue.url(at: wanted) == url {
                nextItem = (stale.id, wanted, queue.entry(at: wanted))
            } else if wanted == nil {
                output.setNext(nil)
            }
        }
        state.queue = urls
        state.order = queue.order
        state.currentIndex = queue.entry(at: position)
        sendNext()
        publish(.queueChanged)
        releaseHeld(skipping: true)
    }

    /// The queue isn't coming: carry on with the one track, and what happened meanwhile.
    private func abandon(_ generation: Int) {
        guard generation == queueGeneration, completing else { return }
        completing = false
        releaseHeld(skipping: false)
    }

    /// Replays what was held while the queue was being read: failures, edits in order, then a
    /// Next or Previous if one was pressed (which stands in for the track's end), else the end.
    private func releaseHeld(skipping: Bool) {
        for track in failedEarly {
            publish(.trackFailed(track.url, entry: track.entry, track.problem))
        }
        failedEarly = []
        // Edits clear what is pending when they end a window, so take it first.
        let edits = heldEdits
        heldEdits = []
        let skip = heldSkip
        heldSkip = nil
        let finished = finishedEarly
        finishedEarly = nil
        for edit in edits { edit() }
        if skipping, let skip {
            switch skip {
            case .next: next()
            case .previous: previous()
            }
        } else if let finished, currentItem?.id == finished {
            handle(.finished(finished))
        }
    }

    public func play() {
        pausedByLossAt = nil
        switch state.status {
        case .playing: return
        case .paused where currentItem != nil && resumeSeconds == nil:
            output.play()
        case .paused, .stopped:
            guard !queue.order.isEmpty else { return }
            failuresInARow = []
            load(currentItem?.position ?? cursor, startSeconds: resumeSeconds ?? 0, playing: true)
        }
        state.status = .playing
        publish(.resumed)
    }

    public func pause() {
        pausedByLossAt = nil
        guard state.status == .playing else { return }
        output.pause()
        state.status = .paused
        publish(.paused)
    }

    public func togglePause() {
        state.status == .playing ? pause() : play()
    }

    public func stop() {
        pausedByLossAt = nil
        guard state.status != .stopped else { return }
        if let currentItem { cursor = currentItem.position }
        unload()
        state.status = .stopped
        publish(.stopped)
    }

    public func next() {
        if completing {
            heldSkip = .next
            return
        }
        guard let from = currentItem?.position ?? (queue.order.isEmpty ? nil : cursor) else {
            return
        }
        guard let position = queue.position(after: from, natural: false) else {
            stop()
            return
        }
        move(to: position)
    }

    public func previous() {
        if completing, (position() ?? 0) <= Self.restartThresholdSeconds {
            heldSkip = .previous
            return
        }
        guard let from = currentItem?.position ?? (queue.order.isEmpty ? nil : cursor) else {
            return
        }
        if let seconds = position(), seconds > Self.restartThresholdSeconds {
            seek(toSeconds: 0)
        } else if let position = queue.position(before: from) {
            move(to: position)
        } else {
            seek(toSeconds: 0)
        }
    }

    /// Loads the track at `position`, playing if playback was, or just points the queue at it when
    /// stopped.
    private func move(to position: Int) {
        failuresInARow = []
        switch state.status {
        case .stopped:
            cursor = position
            state.currentIndex = queue.entry(at: position)
            publish(.queueChanged)
        case .playing, .paused:
            load(position, startSeconds: 0, playing: state.status == .playing)
        }
    }

    public func seek(toSeconds seconds: Double) {
        guard currentItem != nil || resumeSeconds != nil else { return }
        let seconds = max(0, seconds)
        if resumeSeconds != nil {
            resumeSeconds = seconds
        } else {
            output.seek(toSeconds: seconds)
        }
        publish(.seeked(seconds: seconds))
    }

    public func setRepeat(_ mode: RepeatMode) {
        guard mode != queue.repeatMode else { return }
        queue.repeatMode = mode
        state.repeatMode = mode
        sendNext()
        publish(.repeatChanged)
    }

    public func setShuffle(_ on: Bool) {
        guard on != queue.shuffle else { return }
        let position = queue.setShuffle(
            on, keeping: currentItem?.position ?? (queue.order.isEmpty ? nil : cursor),
            shuffled: shuffled)
        if let position {
            if let id = currentItem?.id { currentItem = (id, position) } else { cursor = position }
        }
        state.shuffle = on
        state.order = queue.order
        sendNext()
        publish(.shuffleChanged)
    }

    // MARK: Queue edits. Positions count through `state.order`.

    /// Plays the track at `position` in play order now.
    public func play(at position: Int) {
        guard queue.order.indices.contains(position) else { return }
        move(to: position)
        play()
    }

    /// Plays the queue's entry `entry` now, as Next does, when the queue is `urls`, the list
    /// as it was set and unedited: a play from the list the queue came from then keeps the
    /// queue, what's shuffled and the next track the output has open. Returns false, changing
    /// nothing, for another queue, or one still being read (ADR 0097).
    public func play(entry: Int, ifQueueIs urls: [URL]) -> Bool {
        guard !completing, queue.entries == urls,
            let position = queue.order.firstIndex(of: entry)
        else { return false }
        play(at: position)
        return true
    }

    /// Queues `urls` to play straight after the current track, or after the one `play()` would
    /// start with.
    public func playNext(_ urls: [URL]) {
        if completing {
            heldEdits.append { [self] in playNext(urls) }
            return
        }
        guard !urls.isEmpty else { return }
        let after = queue.order.isEmpty ? -1 : (currentItem?.position ?? cursor)
        applyEdit(queue.insert(urls, at: after + 1))
    }

    /// Queues `urls` after the current track and the tracks already queued after it, before the
    /// rest of the list playback started in.
    public func addToQueue(_ urls: [URL]) {
        if completing {
            heldEdits.append { [self] in addToQueue(urls) }
            return
        }
        guard !urls.isEmpty else { return }
        let after = queue.order.isEmpty ? -1 : (currentItem?.position ?? cursor)
        applyEdit(queue.insert(urls, at: queue.endOfQueued(after: after)))
    }

    /// Moves the tracks at `positions` to just before `destination`, counted before the move.
    public func moveQueueItems(_ positions: IndexSet, to destination: Int) {
        guard (0...queue.order.count).contains(destination) else { return }
        applyEdit(queue.move(positions, to: destination))
    }

    /// Removes the tracks at `positions`. Removing the current track moves on to the one after it,
    /// as `next()` would, or stops when none is left.
    public func removeQueueItems(_ positions: IndexSet) {
        applyEdit(queue.remove(positions))
    }

    /// `edit`'s move or removal, by positions in play order, when the queue is still `urls` in
    /// `order`, as the web remote read it; false, changing nothing, once it changed, so the
    /// positions can't name other tracks than the remote meant.
    public func edit(_ edit: QueueEdit, ifQueueIs urls: [URL], order: [Int]) -> Bool {
        guard state.queue == urls, state.order == order else { return false }
        switch edit {
        case .move(let from, let before): moveQueueItems([from], to: before)
        case .remove(let at): removeQueueItems([at])
        }
        return true
    }

    /// Follows the current, next and starting tracks to their new positions after an edit.
    private func applyEdit(_ moved: [Int?]) {
        queueGeneration += 1
        // A move or removal counts positions in the one-track queue the user saw, so it ends
        // the window: the late queue is dropped, and what was held is replayed after it.
        let endsWindow = completing
        completing = false
        state.queue = queue.entries
        state.order = queue.order
        if let nextItem {
            if let position = moved[nextItem.position] {
                self.nextItem = (nextItem.id, position, queue.entry(at: position))
            } else {
                // Gone from the queue, but the output still has it: `sendNext` replaces it.
                self.nextItem = (nextItem.id, -1, -1)
            }
        }
        if let current = currentItem {
            if let position = moved[current.position] {
                currentItem = (current.id, position)
                cursor = position
                state.currentIndex = queue.entry(at: position)
                sendNext()
            } else if let following = moved[(current.position + 1)...].lazy.compactMap({ $0 })
                .first
            {
                load(following, startSeconds: 0, playing: state.status == .playing)
            } else {
                cursor = 0
                unload()
                state.status = .stopped
                state.currentIndex = queue.order.isEmpty ? nil : queue.entry(at: 0)
            }
        } else {
            cursor =
                moved.indices.contains(cursor)
                ? moved[cursor] ?? moved[cursor...].lazy.compactMap({ $0 }).first ?? 0 : 0
            state.currentIndex = queue.order.isEmpty ? nil : queue.entry(at: cursor)
        }
        publish(.queueChanged)
        if endsWindow { releaseHeld(skipping: false) }
    }

    /// The queue, the current entry, how far into it, and whether it plays, as `restore` takes
    /// them.
    public func spot() -> PlaybackSpot {
        PlaybackSpot(
            queue: state.queue, index: state.currentIndex,
            seconds: currentItem == nil && resumeSeconds == nil ? 0 : position() ?? 0,
            status: state.status)
    }

    /// Replaces the queue with `spot`'s and points it at its entry, paused at its seconds,
    /// without loading anything: no device opens and no file is read until Play, which loads
    /// the entry there. For the play state saved at quit (ADR 0095). `durationSeconds`, from
    /// the index, shows the track's length meanwhile. Ignored once a queue is set, so a play
    /// the user started first stays.
    public func cue(_ spot: PlaybackSpot, durationSeconds: Double?) {
        guard state.queue.isEmpty, let index = spot.index, spot.queue.indices.contains(index)
        else { return }
        replaceQueue(spot.queue, first: index)
        resumeSeconds = spot.seconds
        state.durationSeconds = durationSeconds
        state.status = .paused
        publish(.paused)
    }

    /// Replaces the queue with `spot`'s and loads its entry at its seconds, playing or paused as
    /// it was. A stopped spot stops on its entry. A load replaces what the output plays, so the
    /// device stays open, as in `play(starting:completing:)`.
    public func restore(_ spot: PlaybackSpot) {
        guard let index = spot.index, spot.status != .stopped else {
            setQueue(spot.queue, first: spot.index ?? 0)
            return
        }
        forgetLoaded()
        replaceQueue(spot.queue, first: index)
        load(cursor, startSeconds: spot.seconds, playing: spot.status == .playing)
        state.status = spot.status
        publish(spot.status == .playing ? .resumed : .paused)
    }

    /// Linear amplitude from 0 to 1, for outputs that have a volume.
    public func setVolume(_ gain: Double) throws {
        guard output.hasVolume else { throw PlaybackError.noVolume }
        output.setVolume(gain)
    }

    /// Seconds into the current track, or nil when nothing is loaded.
    public func position() -> Double? {
        if let resumeSeconds { return resumeSeconds }
        guard let position = output.position(),
            position.item == currentItem?.id || position.item == nextItem?.id
        else { return nil }
        return position.seconds
    }

    /// The files that play after the track loaded, in play order, at most `count`: what plays
    /// next as the queue stands, wrapping under repeat all, never the loaded track again; none
    /// with nothing loaded. The visualizer maps them ahead (ADR 0420).
    public func upcoming(_ count: Int) -> [URL] {
        guard let current = currentItem?.position else { return [] }
        var urls: [URL] = []
        var position = current
        while urls.count < count, let next = queue.position(after: position, natural: false),
            next != current
        {
            urls.append(queue.url(at: next))
            position = next
        }
        return urls
    }

    /// Where playback is with which item it belongs to and whether it plays, for the
    /// visualizer's map (ADR 0249): at a gapless change the position can be the next item's
    /// before the engine has heard it started, and the same file played twice is two items.
    /// Nil when nothing is loaded or only a restored position is.
    public func playedPosition() -> PlayedPosition? {
        guard resumeSeconds == nil, let position = output.position() else { return nil }
        let queued: Int
        if let currentItem, position.item == currentItem.id {
            queued = currentItem.position
        } else if let nextItem, position.item == nextItem.id {
            queued = nextItem.position
        } else {
            return nil
        }
        return PlayedPosition(
            seconds: position.seconds, item: position.item, url: queue.url(at: queued),
            isPlaying: state.status == .playing)
    }

    private func load(_ position: Int, startSeconds: Double, playing: Bool) {
        lastItemID += 1
        currentItem = (lastItemID, position)
        nextItem = nil
        currentFailed = false
        resumeSeconds = nil
        cursor = position
        state.currentIndex = queue.entry(at: position)
        state.durationSeconds = nil
        output.load(
            OutputItem(id: lastItemID, url: queue.url(at: position)), startSeconds: startSeconds,
            playing: playing)
        sendNext()
    }

    /// Tells the output what follows the current item as the queue stands now, unless it already
    /// has that track: replacing a next track the output has queued costs it work.
    private func sendNext() {
        guard let currentItem, resumeSeconds == nil else { return }
        guard let position = queue.position(after: currentItem.position, natural: true) else {
            guard nextItem != nil else { return }
            nextItem = nil
            output.setNext(nil)
            return
        }
        let entry = queue.entry(at: position)
        if let nextItem, nextItem.entry == entry {
            self.nextItem = (nextItem.id, position, entry)
            return
        }
        handOver(position)
    }

    /// Makes the track at `position` the output's next one.
    private func handOver(_ position: Int) {
        lastItemID += 1
        nextItem = (lastItemID, position, queue.entry(at: position))
        output.setNext(OutputItem(id: lastItemID, url: queue.url(at: position)))
    }

    /// A loss pauses what plays, and notes when, for the output's return to resume it.
    private func pauseForLoss() {
        guard state.status == .playing else { return }
        state.status = .paused
        pausedByLossAt = now()
    }

    /// The lost output returned: what the loss paused plays again, if it came back soon enough
    /// and nobody has pressed Play, Pause or Stop or chosen another device since (ADR 0229).
    private func resumeAfterLoss(_ resuming: Bool) {
        guard let since = pausedByLossAt else { return }
        pausedByLossAt = nil
        guard resuming, state.status == .paused, now() - since <= Self.resumeWithinSeconds else {
            return
        }
        play()
    }

    private func unload() {
        if currentItem != nil || resumeSeconds != nil { output.stop() }
        forgetLoaded()
    }

    /// Forgets what the output has loaded without stopping it, for a `load` that replaces it.
    private func forgetLoaded() {
        currentItem = nil
        nextItem = nil
        resumeSeconds = nil
        state.durationSeconds = nil
    }

    private func handle(_ event: OutputEvent, from id: ObjectIdentifier) {
        if let lostOutput, id == ObjectIdentifier(lostOutput) {
            guard case .deviceReturned(let resuming) = event else { return }
            move(to: lostOutput)
            if state.device == .lost { state.device = .returned }
            resumeAfterLoss(resuming)
            return publish(.deviceReturned)
        }
        guard id == ObjectIdentifier(output) else { return }
        handle(event)
    }

    func handle(_ event: OutputEvent) {
        switch event {
        case .trackStarted(let id, let info):
            if let nextItem, id == nextItem.id {
                currentItem = (nextItem.id, nextItem.position)
                self.nextItem = nil
                currentFailed = false
                sendNext()
            } else if id != currentItem?.id {
                return
            }
            failuresInARow = []
            let index = queue.entry(at: currentItem!.position)
            state.currentIndex = index
            state.durationSeconds = info.durationSeconds
            state.outputFormat = info.outputFormat
            state.device = .connected
            publish(.trackStarted(index: index))
        case .trackEnded(let id):
            guard let currentItem, id == currentItem.id else { return }
            publish(.trackEnded(index: queue.entry(at: currentItem.position)))
        case .formatChanged(let id, let change):
            guard id == currentItem?.id || id == nextItem?.id else { return }
            state.outputFormat = change.to
            publish(.formatChanged(change))
        case .trackFailed(let id, let error):
            let failed: Int
            if let currentItem, id == currentItem.id {
                failed = currentItem.position
                currentFailed = true
            } else if let nextItem, id == nextItem.id {
                failed = nextItem.position
            } else {
                return
            }
            let track = FailedTrack(
                url: queue.url(at: failed), entry: queue.entry(at: failed),
                problem: PlaybackProblem(error))
            failuresInARow.append(track)
            logger.error(
                "\(track.url.path, privacy: .private(mask: .hash)): \(logText(error, without: track.url.path), privacy: .public)"
            )
            if completing {
                failedEarly.append(track)
            } else {
                publish(.trackFailed(track.url, entry: track.entry, track.problem))
            }
            if id == nextItem?.id { skip(after: failed) }
        case .finished(let id):
            guard let currentItem, id == currentItem.id else { return }
            if completing {
                finishedEarly = id
                return
            }
            if currentFailed {
                self.nextItem = nil
                skip(after: currentItem.position)
                if let nextItem {
                    load(nextItem.position, startSeconds: 0, playing: state.status == .playing)
                    return
                }
            } else if let nextItem {
                // The output ran out before it saw the next item.
                load(nextItem.position, startSeconds: 0, playing: state.status == .playing)
                return
            }
            let stoppedRun = failuresInARow.count >= Self.failureLimit
            // Stopped by a run of failures, Play tries the run's first track again; at the
            // queue's end, Play starts from the top.
            cursor =
                stoppedRun
                ? failuresInARow.first.flatMap { queue.order.firstIndex(of: $0.entry) } ?? 0 : 0
            self.currentItem = nil
            self.nextItem = nil
            state.currentIndex = queue.order.isEmpty ? nil : queue.entry(at: cursor)
            state.status = .stopped
            state.durationSeconds = nil
            if stoppedRun {
                let error = PlaybackError.failedInARow(failuresInARow)
                // Each track's error is on its own line, without its path; a cause's message
                // can be an error's whole text, so the run's line has only the count.
                logger.error(
                    "\(PlaybackProblem.failedInARow(self.failuresInARow.count), privacy: .public)")
                publish(.failed(PlaybackProblem(error)))
            } else {
                publish(.finished)
            }
        case .underrun(let frames):
            publish(.underrun(frames: frames))
        case .deviceLost(let id, let seconds):
            // The output may have moved on to the next item before the engine heard it start.
            if let nextItem, id == nextItem.id {
                currentItem = (nextItem.id, nextItem.position)
                cursor = nextItem.position
                state.currentIndex = nextItem.entry
            }
            if let currentItem, id == currentItem.id {
                resumeSeconds = seconds
            } else if currentItem != nil {
                resumeSeconds = 0
            }
            nextItem = nil
            pauseForLoss()
            state.device = .lost
            publish(.deviceLost)
        case .deviceReturned(let resuming):
            guard state.device == .lost else { return }
            state.device = .returned
            resumeAfterLoss(resuming)
            publish(.deviceReturned)
        case .fellBack: publish(.fellBack)
        case .seekFailed(let id, let seconds):
            guard id == currentItem?.id else { return }
            logger.error("a seek failed; playback stays at \(seconds) s")
            publish(.seeked(seconds: seconds))
        case .transportChanged(let id, let playing):
            guard id == currentItem?.id, resumeSeconds == nil else { return }
            if playing, state.status == .paused {
                state.status = .playing
                publish(.resumed)
            } else if !playing, state.status == .playing {
                state.status = .paused
                publish(.paused)
            }
        case .failed(let id, let error):
            guard id == nil || id == currentItem?.id || id == nextItem?.id else { return }
            if let currentItem { cursor = currentItem.position }
            currentItem = nil
            nextItem = nil
            resumeSeconds = nil
            state.status = .stopped
            logger.error("output failed: \(error, privacy: .public)")
            publish(.failed(PlaybackProblem(error)))
        }
    }

    /// Points `next` past a track that failed. Gives up after `failureLimit` failures in a row,
    /// or once every track in the queue has failed, so a queue of unplayable files ends instead
    /// of looping.
    private func skip(after position: Int) {
        guard failuresInARow.count < min(Self.failureLimit, queue.order.count),
            let following = queue.position(after: position, natural: false)
        else {
            nextItem = nil
            output.setNext(nil)
            return
        }
        handOver(following)
    }

    private func publish(_ event: PlaybackEvent) {
        let update = PlaybackUpdate(state: state, event: event, positionSeconds: position())
        for continuation in subscribers.values { continuation.yield(update) }
    }
}
