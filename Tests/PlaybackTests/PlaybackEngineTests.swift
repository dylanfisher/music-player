import Foundation
import Testing

@testable import Fixtures
@testable import Playback

private let urls = (0..<3).map { URL(fileURLWithPath: "/music/\($0).flac") }
private let info = TrackInfo(durationSeconds: 200, outputFormat: "test format")

private struct Broken: Error, CustomStringConvertible {
    var description: String { "broken file" }
}

/// Records what the engine asks of it. Most tests feed events to the engine directly; those
/// about which output an event came from yield them on `events` through `emit`.
private final class FakeOutput: Output, @unchecked Sendable {
    enum Call: Equatable {
        case load(OutputItem.ID, URL, startSeconds: Double, playing: Bool)
        case setNext(OutputItem.ID?, URL?)
        case play, pause, stop
        case seek(Double)
        case volume(Double)
    }

    let events: AsyncStream<OutputEvent>
    let emit: AsyncStream<OutputEvent>.Continuation
    let hasVolume: Bool
    var playedAudio: (any PlayedAudio)? { nil }
    private let lock = NSLock()
    private var recorded: [Call] = []
    private var reported: OutputPosition?

    init(hasVolume: Bool = false) {
        self.hasVolume = hasVolume
        (events, emit) = AsyncStream.makeStream(of: OutputEvent.self)
    }

    /// Returns the calls since the last time, and forgets them.
    func takeCalls() -> [Call] {
        lock.withLock {
            defer { recorded = [] }
            return recorded
        }
    }

    func setPosition(_ position: OutputPosition?) { lock.withLock { reported = position } }

    private func record(_ call: Call) { lock.withLock { recorded.append(call) } }

    func load(_ item: OutputItem, startSeconds: Double, playing: Bool) {
        record(.load(item.id, item.url, startSeconds: startSeconds, playing: playing))
    }
    func setNext(_ item: OutputItem?) { record(.setNext(item?.id, item?.url)) }
    func play() { record(.play) }
    func pause() { record(.pause) }
    func stop() { record(.stop) }
    func seek(toSeconds seconds: Double) { record(.seek(seconds)) }
    func setVolume(_ gain: Double) { record(.volume(gain)) }
    func position() -> OutputPosition? { lock.withLock { reported } }
    func close() {}
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = 1000.0
    var now: Double { lock.withLock { time } }
    func advance(_ seconds: Double) { lock.withLock { time += seconds } }
}

private func playing(
    _ urls: [URL], _ output: FakeOutput, clock: Clock = Clock()
) async -> PlaybackEngine {
    let engine = PlaybackEngine(output: output, shuffled: { $0.reversed() }, now: { clock.now })
    await engine.setQueue(urls)
    await engine.play()
    return engine
}

@Test func playsTheQueueInOrderHandingOverEachNextTrack() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    #expect(
        output.takeCalls() == [
            .load(1, urls[0], startSeconds: 0, playing: true), .setNext(2, urls[1]),
        ])

    await engine.handle(.trackStarted(1, info))
    await engine.handle(.trackStarted(2, info))
    #expect(output.takeCalls() == [.setNext(3, urls[2])])
    #expect(await engine.state.currentIndex == 1)
    #expect(await engine.state.durationSeconds == 200)

    await engine.handle(.trackStarted(3, info))
    // The output's next track was used up, so there's nothing to clear.
    #expect(output.takeCalls() == [])
    await engine.handle(.finished(3))
    #expect(await engine.state.status == .stopped)
    #expect(await engine.state.currentIndex == 0)
}

@Test func updatesStartWithTheStateAndCarryEachEvent() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let updates = await engine.updates()
    await engine.setQueue(urls)
    await engine.play()
    await engine.handle(.trackStarted(1, info))
    await engine.pause()

    var events: [PlaybackEvent?] = []
    for await update in updates {
        events.append(update.event)
        if update.event == .paused {
            #expect(update.state.status == .paused)
            break
        }
    }
    #expect(events == [nil, .queueChanged, .resumed, .trackStarted(index: 0), .paused])
    #expect(output.takeCalls().last == .pause)
}

@Test func previousRestartsATrackPastThreeSecondsAndGoesBackBeforeThat() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.next()
    _ = output.takeCalls()
    await engine.handle(.trackStarted(3, info))
    _ = output.takeCalls()

    output.setPosition(OutputPosition(item: 3, seconds: 10))
    await engine.previous()
    #expect(output.takeCalls() == [.seek(0)])

    output.setPosition(OutputPosition(item: 3, seconds: 1))
    await engine.previous()
    #expect(
        output.takeCalls() == [
            .load(5, urls[0], startSeconds: 0, playing: true), .setNext(6, urls[1]),
        ])
}

@Test func eventsAboutAReplacedItemAreIgnored() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.next()
    _ = output.takeCalls()

    // Item 2 was the next track before the skip replaced everything.
    await engine.handle(.trackStarted(2, info))
    await engine.handle(.finished(1))
    #expect(output.takeCalls() == [])
    #expect(await engine.state.status == .playing)
    #expect(await engine.state.durationSeconds == nil)
}

@Test func aNextTrackThatFailsIsSkipped() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    _ = output.takeCalls()
    await engine.handle(.trackFailed(2, Broken()))
    #expect(output.takeCalls() == [.setNext(3, urls[2])])
}

@Test func aCurrentTrackThatFailsMovesOnWhenItFinishes() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.setRepeat(.one)
    _ = output.takeCalls()
    await engine.handle(.trackFailed(1, Broken()))
    await engine.handle(.finished(1))
    // Repeat one would replay the broken track; a failure skips on instead.
    #expect(
        output.takeCalls() == [
            .setNext(4, urls[1]), .load(5, urls[1], startSeconds: 0, playing: true),
            .setNext(6, urls[1]),
        ])
}

@Test func aQueueOfBrokenFilesEndsInsteadOfLooping() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.setRepeat(.all)
    var id = 1
    for _ in 0..<2 {
        await engine.handle(.trackFailed(id, Broken()))
        await engine.handle(.finished(id))
        id += 3  // the skip, then the load and its next
    }
    #expect(await engine.state.status == .stopped)
}

@Test func aFinishThatRacedTheNextTrackLoadsIt() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    await engine.handle(.finished(1))
    #expect(
        output.takeCalls() == [
            .load(3, urls[1], startSeconds: 0, playing: true), .setNext(4, urls[2]),
        ])
}

/// The visualizer's position names the item and file it belongs to, the next one's at a
/// gapless change, and whether it plays.
@Test func thePlayedPositionNamesItsItemAndWhetherItPlays() async {
    let output = FakeOutput()
    let engine = await playing(urls, output, clock: Clock())
    await engine.handle(.trackStarted(1, info))
    output.setPosition(OutputPosition(item: 1, seconds: 12))
    #expect(
        await engine.playedPosition()
            == PlayedPosition(seconds: 12, item: 1, url: urls[0], isPlaying: true))
    output.setPosition(OutputPosition(item: 2, seconds: 0.1))
    #expect(
        await engine.playedPosition()
            == PlayedPosition(seconds: 0.1, item: 2, url: urls[1], isPlaying: true))
    await engine.pause()
    #expect(await engine.playedPosition()?.isPlaying == false)
    output.setPosition(OutputPosition(item: 99, seconds: 3))
    #expect(await engine.playedPosition() == nil)
}

@Test func losingTheDevicePausesAndItsReturnResumesWhereItWas() async {
    let output = FakeOutput()
    let clock = Clock()
    let engine = await playing(urls, output, clock: clock)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    #expect(await engine.state.status == .paused)
    #expect(await engine.state.device == .lost)
    #expect(await engine.position() == 42)
    _ = output.takeCalls()

    clock.advance(PlaybackEngine.resumeWithinSeconds)
    let seen = await published(engine) { await engine.handle(.deviceReturned()) }
    #expect(seen.map(\.event) == [.resumed, .deviceReturned])
    #expect(seen.last?.state.status == .playing)
    #expect(
        output.takeCalls() == [
            .load(3, urls[0], startSeconds: 42, playing: true), .setNext(4, urls[1]),
        ])
    await engine.handle(.trackStarted(3, info))
    #expect(await engine.state.device == .connected)
}

@Test func aDeviceBackAfterTheResumeWindowStaysPausedUntilPlay() async {
    let output = FakeOutput()
    let clock = Clock()
    let engine = await playing(urls, output, clock: clock)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    _ = output.takeCalls()
    clock.advance(PlaybackEngine.resumeWithinSeconds + 1)
    await engine.handle(.deviceReturned())
    #expect(await engine.state.device == .returned)
    #expect(await engine.state.status == .paused)
    #expect(output.takeCalls() == [])
    await engine.play()
    #expect(output.takeCalls().first == .load(3, urls[0], startSeconds: 42, playing: true))
}

@Test func aPauseDuringTheLossKeepsTheReturnPaused() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    // Paused already, the press still says the owner wants it paused.
    await engine.pause()
    _ = output.takeCalls()
    await engine.handle(.deviceReturned())
    #expect(await engine.state.status == .paused)
    #expect(output.takeCalls() == [])
}

@Test func aDeviceLostWhilePausedStaysPausedOnItsReturn() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.pause()
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    _ = output.takeCalls()
    await engine.handle(.deviceReturned())
    #expect(await engine.state.status == .paused)
    #expect(output.takeCalls() == [])
}

@Test func aSpotReadsThePlaceAndRestoringItLoadsThereWithoutStopping() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.next()
    output.setPosition(OutputPosition(item: 3, seconds: 42))
    let spot = await engine.spot()
    #expect(spot == PlaybackSpot(queue: urls, index: 1, seconds: 42, status: .playing))

    await engine.setQueue([urls[2]])
    await engine.play()
    _ = output.takeCalls()
    await engine.restore(spot)
    // The load replaces what plays, so the device isn't stopped in between.
    #expect(
        output.takeCalls() == [
            .load(6, urls[1], startSeconds: 42, playing: true), .setNext(7, urls[2]),
        ])
    #expect(await engine.state.queue == urls)
    #expect(await engine.state.currentIndex == 1)
    #expect(await engine.state.status == .playing)
}

@Test func aPausedSpotRestoresPausedAndAStoppedOneStops() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    _ = output.takeCalls()
    await engine.restore(PlaybackSpot(queue: urls, index: 2, seconds: 7, status: .paused))
    #expect(output.takeCalls() == [.load(3, urls[2], startSeconds: 7, playing: false)])
    #expect(await engine.state.status == .paused)

    await engine.restore(PlaybackSpot(queue: [], index: nil, seconds: 0, status: .stopped))
    #expect(output.takeCalls() == [.stop])
    #expect(await engine.state.status == .stopped)
    #expect(await engine.state.queue.isEmpty)
    #expect(
        await engine.spot() == PlaybackSpot(queue: [], index: nil, seconds: 0, status: .stopped))
}

@Test func aCuedSpotLoadsNothingUntilPlayLoadsItAtItsSeconds() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output, shuffled: { $0 })
    await engine.cue(
        PlaybackSpot(queue: urls, index: 1, seconds: 83, status: .paused), durationSeconds: 200)
    #expect(output.takeCalls().isEmpty)
    #expect(await engine.state.status == .paused)
    #expect(await engine.state.currentIndex == 1)
    #expect(await engine.state.durationSeconds == 200)
    #expect(await engine.position() == 83)
    #expect(
        await engine.spot() == PlaybackSpot(queue: urls, index: 1, seconds: 83, status: .paused))

    await engine.seek(toSeconds: 90)
    #expect(output.takeCalls().isEmpty)
    await engine.play()
    #expect(
        output.takeCalls() == [
            .load(1, urls[1], startSeconds: 90, playing: true), .setNext(2, urls[2]),
        ])
    #expect(await engine.state.status == .playing)
}

@Test func aCueAfterAQueueWasSetChangesNothing() async {
    let output = FakeOutput()
    let engine = await playing([urls[2]], output)
    _ = output.takeCalls()
    await engine.cue(
        PlaybackSpot(queue: urls, index: 0, seconds: 5, status: .paused), durationSeconds: nil)
    #expect(output.takeCalls().isEmpty)
    #expect(await engine.state.queue == [urls[2]])
    #expect(await engine.state.status == .playing)
}

@Test func repeatOneHandsOverTheSameTrackAgain() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    _ = output.takeCalls()
    await engine.setRepeat(.one)
    #expect(output.takeCalls() == [.setNext(3, urls[0])])
}

@Test func shuffleReordersWhatComesNext() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    _ = output.takeCalls()
    await engine.setShuffle(true)
    // Reversed after the current track: 0, 2, 1.
    #expect(output.takeCalls() == [.setNext(3, urls[2])])
}

@Test func playingAnEntryOfTheSameQueueKeepsItAsNextDoes() async {
    let skipped = FakeOutput()
    let skipping = await playing(urls, skipped)
    await skipping.handle(.trackStarted(1, info))
    _ = skipped.takeCalls()
    await skipping.next()

    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    #expect(await !engine.play(entry: 1, ifQueueIs: Array(urls.prefix(2))))
    #expect(await !engine.play(entry: 1, ifQueueIs: urls.reversed()))
    #expect(output.takeCalls() == [])
    #expect(await engine.play(entry: 1, ifQueueIs: urls))
    // The same load of the next track Next makes, which the device output takes from the
    // next track it has open.
    let calls = output.takeCalls()
    #expect(calls == skipped.takeCalls())
    #expect(calls == [.load(3, urls[1], startSeconds: 0, playing: true), .setNext(4, urls[2])])
    #expect(await engine.state.queue == urls)
    #expect(await engine.state.currentIndex == 1)

    // An edited queue isn't the list any more.
    let extra = URL(fileURLWithPath: "/music/extra.flac")
    await engine.playNext([extra])
    _ = output.takeCalls()
    #expect(await !engine.play(entry: 2, ifQueueIs: urls))
    #expect(output.takeCalls() == [])
    #expect(await engine.state.queue == [urls[0], urls[1], extra, urls[2]])
}

@Test func playingAnEntryOfTheSameQueueKeepsItsShuffle() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.setShuffle(true)
    let order = await engine.state.order
    _ = output.takeCalls()
    #expect(await engine.play(entry: 2, ifQueueIs: urls))
    #expect(await engine.state.order == order)
    #expect(await engine.state.currentIndex == 2)
    let loaded = output.takeCalls().compactMap { call -> URL? in
        guard case .load(_, let url, _, _) = call else { return nil }
        return url
    }
    #expect(loaded == [urls[2]])
}

@Test func nextPastTheLastTrackStops() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(1)), output)
    _ = output.takeCalls()
    await engine.next()
    #expect(output.takeCalls() == [.stop])
    #expect(await engine.state.status == .stopped)
}

@Test func volumeNeedsAnOutputThatHasOne() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    await #expect(throws: PlaybackError.self) { try await engine.setVolume(0.5) }

    let output = FakeOutput(hasVolume: true)
    try await PlaybackEngine(output: output).setVolume(0.5)
    #expect(output.takeCalls() == [.volume(0.5)])
}

@Test func anOutputFailureStops() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.failed(1, Broken()))
    #expect(await engine.state.status == .stopped)
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(3, urls[0], startSeconds: 0, playing: true))
}

@Test func aRepeatOrShuffleChangeThatKeepsTheNextTrackSendsNothing() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    _ = output.takeCalls()
    let updates = await engine.updates()
    await engine.setRepeat(.all)
    await engine.setRepeat(.all)
    await engine.setShuffle(false)
    #expect(output.takeCalls() == [])
    var events: [PlaybackEvent?] = []
    for await update in updates {
        events.append(update.event)
        if events.count == 2 { break }
    }
    #expect(events == [nil, .repeatChanged])
}

@Test func losingTheDeviceRightAfterTheNextTrackStartedResumesThatTrack() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    // The output started item 2 and lost the device before the engine heard of the start.
    await engine.handle(.deviceLost(2, positionSeconds: 5))
    #expect(await engine.state.currentIndex == 1)
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(3, urls[1], startSeconds: 5, playing: true))
}

@Test func choosingATrackGivesTheQueueAnotherChanceAfterFailures() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.setRepeat(.all)
    // Track 1 fails, and so does the next one queued after it.
    await engine.handle(.trackFailed(1, Broken()))
    await engine.handle(.trackFailed(2, Broken()))
    _ = output.takeCalls()
    // Choosing a track starts the count again, so a failure there still moves on.
    await engine.next()
    let loaded = output.takeCalls()
    guard case .load(let id, _, _, _) = loaded.first else {
        Issue.record("expected a load, got \(loaded)")
        return
    }
    await engine.handle(.trackFailed(id, Broken()))
    await engine.handle(.finished(id))
    #expect(output.takeCalls().contains { if case .load = $0 { true } else { false } })
}

@Test func updatesEndWhenTheOutputCloses() async {
    let (events, continuation) = AsyncStream.makeStream(of: OutputEvent.self)
    let output = ClosingOutput(events: events)
    let engine = PlaybackEngine(output: output)
    let updates = await engine.updates()
    continuation.finish()
    var count = 0
    for await _ in updates { count += 1 }
    #expect(count == 1)
}

/// An output whose event stream the test ends.
private final class ClosingOutput: Output, @unchecked Sendable {
    let events: AsyncStream<OutputEvent>
    let hasVolume = false
    var playedAudio: (any PlayedAudio)? { nil }
    init(events: AsyncStream<OutputEvent>) { self.events = events }
    func load(_ item: OutputItem, startSeconds: Double, playing: Bool) {}
    func setNext(_ item: OutputItem?) {}
    func play() {}
    func pause() {}
    func stop() {}
    func seek(toSeconds seconds: Double) {}
    func setVolume(_ gain: Double) {}
    func position() -> OutputPosition? { nil }
    func close() {}
}

@Test func playNextQueuesAfterTheCurrentTrackAndHandsItOver() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    let extra = URL(fileURLWithPath: "/music/extra.flac")
    await engine.playNext([extra])
    #expect(output.takeCalls() == [.setNext(3, extra)])
    let state = await engine.state
    #expect(state.order.map { state.queue[$0] } == [urls[0], extra, urls[1], urls[2]])
    #expect(state.currentIndex == 0)
}

@Test func queuedTracksPlayBeforeTheRestOfTheList() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    let (next1, next2, added1, added2) = (
        URL(fileURLWithPath: "/music/next1.flac"), URL(fileURLWithPath: "/music/next2.flac"),
        URL(fileURLWithPath: "/music/added1.flac"), URL(fileURLWithPath: "/music/added2.flac")
    )
    await engine.addToQueue([added1])
    await engine.playNext([next1])
    await engine.addToQueue([added2])
    await engine.playNext([next2])
    var state = await engine.state
    // The latest Play Next goes first; adds keep the order they came in.
    #expect(
        state.order.map { state.queue[$0] }
            == [urls[0], next2, next1, added1, added2, urls[1], urls[2]])
    #expect(state.currentIndex == 0)
    // Once the queued tracks have played, an add goes straight after the current track again.
    await engine.play(at: 4)
    let added3 = URL(fileURLWithPath: "/music/added3.flac")
    await engine.addToQueue([added3])
    state = await engine.state
    #expect(
        state.order.map { state.queue[$0] }
            == [urls[0], next2, next1, added1, added2, added3, urls[1], urls[2]])
}

@Test func addingToAStoppedQueueGoesAfterTheTrackPlayWouldStart() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls, first: 1)
    let extra = URL(fileURLWithPath: "/music/extra.flac")
    await engine.addToQueue([extra])
    let state = await engine.state
    #expect(state.order.map { state.queue[$0] } == [urls[0], urls[1], extra, urls[2]])
}

@Test func movingTracksKeepsTheCurrentOnePlaying() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    // The current track moves to the end; nothing follows it, so the output's next is cleared.
    await engine.moveQueueItems([0], to: 3)
    #expect(output.takeCalls() == [.setNext(nil, nil)])
    var state = await engine.state
    #expect(state.order.map { state.queue[$0] } == [urls[1], urls[2], urls[0]])
    #expect(state.currentIndex == 2)
    #expect(state.status == .playing)
    // Moving another track in after it makes that the next one.
    await engine.moveQueueItems([0], to: 3)
    #expect(output.takeCalls() == [.setNext(3, urls[1])])
    state = await engine.state
    #expect(state.order.map { state.queue[$0] } == [urls[2], urls[0], urls[1]])
}

@Test func removingTheNextTrackReplacesItAndRemovingTheCurrentOneMovesOn() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    await engine.removeQueueItems([1])
    #expect(output.takeCalls() == [.setNext(3, urls[2])])
    await engine.removeQueueItems([0])
    #expect(output.takeCalls() == [.load(4, urls[2], startSeconds: 0, playing: true)])
    var state = await engine.state
    #expect(state.queue == [urls[2]])
    #expect(state.currentIndex == 0)
    await engine.removeQueueItems([0])
    state = await engine.state
    #expect(state.queue.isEmpty)
    #expect(state.status == .stopped)
    #expect(state.currentIndex == nil)
}

@Test func playAtJumpsToAPositionInPlayOrder() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls)
    await engine.play(at: 2)
    #expect(output.takeCalls().first == .load(1, urls[2], startSeconds: 0, playing: true))
    #expect(await engine.state.status == .playing)
    #expect(await engine.state.currentIndex == 2)
}

@Test func aSeekIsPublishedWithWhereItWentAndNothingLoadedPublishesNothing() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let updates = await engine.updates()
    await engine.setQueue(urls)
    await engine.seek(toSeconds: 30)
    await engine.play()
    await engine.seek(toSeconds: -5)
    await engine.seek(toSeconds: 42)

    var events: [PlaybackEvent?] = []
    for await update in updates {
        events.append(update.event)
        if update.event == .seeked(seconds: 42) { break }
    }
    #expect(
        events == [nil, .queueChanged, .resumed, .seeked(seconds: 0), .seeked(seconds: 42)])
}

@Test func eachUpdateCarriesThePositionWhenItWasPublished() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls)
    await engine.play()
    await engine.handle(.trackStarted(1, info))
    output.setPosition(OutputPosition(item: 1, seconds: 12))
    let updates = await engine.updates()
    await engine.pause()
    output.setPosition(OutputPosition(item: 1, seconds: 99))
    await engine.play()

    var positions: [Double?] = []
    for await update in updates {
        positions.append(update.positionSeconds)
        if update.event == .resumed { break }
    }
    #expect(positions == [12, 12, 99])
}

@Test func playAndPauseTwiceDoNothingTheSecondTime() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    await engine.pause()
    await engine.pause()
    #expect(output.takeCalls() == [.pause])
    #expect(await engine.state.status == .paused)
    await engine.play()
    await engine.play()
    #expect(output.takeCalls() == [.play])
    #expect(await engine.state.status == .playing)
}

@Test func aSeekWhileTheDeviceIsLostIsPublishedAndKeptForResuming() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 20))
    let updates = await engine.updates()
    await engine.seek(toSeconds: 50)
    #expect(await engine.position() == 50)
    for await update in updates where update.event != nil {
        #expect(update.event == .seeked(seconds: 50))
        #expect(update.positionSeconds == 50)
        break
    }
}

// MARK: State and events after each command, found missing by mutation testing (ADR 0027).

/// The updates published from now until `act` is done, ended by an underrun the test sends.
private func published(
    _ engine: PlaybackEngine, _ act: () async -> Void
) async -> [PlaybackUpdate] {
    let updates = await engine.updates()
    await act()
    await engine.handle(.underrun(frames: -1))
    var seen: [PlaybackUpdate] = []
    for await update in updates {
        if update.event == .underrun(frames: -1) { break }
        if update.event != nil { seen.append(update) }
    }
    return seen
}

@Test func aNewQueueStopsWhatPlayedAndStartsWhereItSays() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    let other = (0..<3).map { URL(fileURLWithPath: "/other/\($0).flac") }
    let updates = await published(engine) { await engine.setQueue(other, first: 2) }
    #expect(output.takeCalls() == [.stop])
    #expect(updates.map(\.event) == [.queueChanged])
    let state = await engine.state
    #expect(state.queue == other && state.order == [0, 1, 2])
    #expect(state.currentIndex == 2 && state.status == .stopped && state.durationSeconds == nil)
    #expect(await engine.position() == nil)
    await engine.play()
    #expect(output.takeCalls().first == .load(3, other[2], startSeconds: 0, playing: true))
}

@Test func togglePausePausesAndResumes() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    _ = output.takeCalls()
    await engine.togglePause()
    #expect(await engine.state.status == .paused)
    await engine.togglePause()
    #expect(await engine.state.status == .playing)
    #expect(output.takeCalls() == [.pause, .play])
}

@Test func stopIsPublishedAndPlayStartsTheSameTrackAgain() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.next()
    let updates = await published(engine) { await engine.stop() }
    #expect(updates.map(\.event) == [.stopped])
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(5, urls[1], startSeconds: 0, playing: true))
}

@Test func previousAtExactlyThreeSecondsGoesBackAndAtTheFirstTrackRestarts() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    output.setPosition(OutputPosition(item: 1, seconds: 2))
    let updates = await published(engine) { await engine.previous() }
    #expect(output.takeCalls() == [.seek(0)])
    #expect(updates.map(\.event) == [.seeked(seconds: 0)])
    await engine.next()
    await engine.handle(.trackStarted(3, info))
    _ = output.takeCalls()
    output.setPosition(OutputPosition(item: 3, seconds: 3))
    await engine.previous()
    #expect(output.takeCalls().first == .load(5, urls[0], startSeconds: 0, playing: true))
}

@Test func nextWhileStoppedMovesTheCursorAndSaysSo() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls)
    let updates = await published(engine) { await engine.next() }
    #expect(updates.map(\.event) == [.queueChanged])
    #expect(updates.last?.state.currentIndex == 1)
    #expect(await engine.state.currentIndex == 1)
    #expect(output.takeCalls().isEmpty)
}

@Test func repeatAndShuffleAreInTheState() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output, shuffled: { $0.reversed() })
    await engine.setQueue(urls)
    let updates = await published(engine) {
        await engine.setRepeat(.all)
        await engine.setShuffle(true)
    }
    #expect(updates.map(\.event) == [.repeatChanged, .shuffleChanged])
    let state = await engine.state
    #expect(state.repeatMode == .all && state.shuffle && state.order == [0, 2, 1])
}

@Test func playNextIntoAnEmptyQueueStartsIt() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.playNext(urls)
    #expect(await engine.state.queue == urls)
    #expect(await engine.state.currentIndex == 0)
}

@Test func tracksMoveToTheStartOfTheQueue() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls)
    await engine.moveQueueItems([2], to: 0)
    #expect(await engine.state.queue == [urls[2], urls[0], urls[1]])
}

@Test func removingTheCurrentTrackPlaysTheOneThatFollowedIt() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    await engine.removeQueueItems([0])
    #expect(output.takeCalls().first == .load(3, urls[1], startSeconds: 0, playing: true))
}

@Test func removingTheLastTrackWhilePlayingStopsAtTheStart() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls, first: 2)
    await engine.play()
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    await engine.removeQueueItems([2])
    #expect(output.takeCalls() == [.stop])
    let state = await engine.state
    #expect(state.status == .stopped && state.currentIndex == 0)
    await engine.play()
    #expect(output.takeCalls().first == .load(2, urls[0], startSeconds: 0, playing: true))
}

@Test func editsWhileStoppedKeepTheTrackPlayWouldStart() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls, first: 2)
    let updates = await published(engine) { await engine.removeQueueItems([0]) }
    #expect(updates.map(\.event) == [.queueChanged])
    #expect(await engine.state.currentIndex == 1)
    await engine.play()
    #expect(output.takeCalls().first == .load(1, urls[2], startSeconds: 0, playing: true))
}

@Test func theRemovedNextTrackIsReplacedEvenWhenTheNewOneHasItsNumber() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls, first: 2)
    await engine.setRepeat(.all)
    await engine.play()
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    // The next track wraps to the first, which goes; the new first is next.
    await engine.removeQueueItems([0])
    #expect(output.takeCalls() == [.setNext(3, urls[1])])
}

@Test func thePositionIsOnlyThatOfTheTracksTheEngineLoaded() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    output.setPosition(OutputPosition(item: 1, seconds: 5))
    #expect(await engine.position() == 5)
    output.setPosition(OutputPosition(item: 2, seconds: 6))
    #expect(await engine.position() == 6)
    output.setPosition(OutputPosition(item: 9, seconds: 7))
    #expect(await engine.position() == nil)
}

@Test func movingOnClearsTheOldTracksDurationAndPointsAtTheNewOne() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.next()
    let state = await engine.state
    #expect(state.durationSeconds == nil && state.currentIndex == 1)
}

@Test func aStartedTrackSetsTheFormatAndAFormatChangeUpdatesIt() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    let updates = await published(engine) {
        await engine.handle(.trackStarted(1, info))
        await engine.handle(.formatChanged(1, FormatChange(from: "a", to: "b", switchSeconds: nil)))
        await engine.handle(.trackEnded(1))
    }
    #expect(
        updates.map(\.event) == [
            .trackStarted(index: 0),
            .formatChanged(FormatChange(from: "a", to: "b", switchSeconds: nil)),
            .trackEnded(index: 0),
        ])
    #expect(updates[0].state.outputFormat == "test format")
    #expect(await engine.state.outputFormat == "b")
}

@Test func theQueueFinishedLeavesNothingLoaded() async {
    let output = FakeOutput()
    let engine = await playing([urls[0]], output)
    await engine.handle(.trackStarted(1, info))
    output.setPosition(OutputPosition(item: 1, seconds: 199))
    await engine.handle(.finished(1))
    let state = await engine.state
    #expect(state.status == .stopped && state.durationSeconds == nil && state.currentIndex == 0)
    #expect(await engine.position() == nil)
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(2, urls[0], startSeconds: 0, playing: true))
}

@Test func theDeviceLostOnTheNextTrackResumesThatTrackAtTheStartOfTheOthers() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    // Lost with no item named: the current track picks up from its start.
    await engine.handle(.deviceLost(nil, positionSeconds: 30))
    #expect(await engine.position() == 0)
    _ = output.takeCalls()
    await engine.play()
    #expect(
        output.takeCalls() == [
            .load(3, urls[0], startSeconds: 0, playing: true), .setNext(4, urls[1]),
        ])
}

@Test func anOutputFailureNamingAnotherItemIsIgnored() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.failed(9, Broken()))
    #expect(await engine.state.status == .playing)
    await engine.handle(.failed(nil, Broken()))
    #expect(await engine.state.status == .stopped)
    #expect(await engine.position() == nil)
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(3, urls[0], startSeconds: 0, playing: true))
}

@Test func playbackStopsAfterAFewFailedTracksInARowAndSaysSoOnce() async {
    let five = (0..<5).map { URL(fileURLWithPath: "/music/\($0).flac") }
    let output = FakeOutput()
    let engine = await playing(five, output)
    let updates = await engine.updates()
    var id = 1
    for _ in 0..<PlaybackEngine.failureLimit {
        await engine.handle(.trackFailed(id, Broken()))
        await engine.handle(.finished(id))
        id += 3  // the skip, then the load and its next
    }
    #expect(await engine.state.status == .stopped)
    // The first track's, and one for each failure but the last.
    let loads = output.takeCalls().filter { if case .load = $0 { true } else { false } }
    #expect(loads.count == PlaybackEngine.failureLimit)
    // Ends the events below should playback still be going.
    await engine.stop()

    var events: [PlaybackEvent] = []
    for await update in updates {
        guard let event = update.event else { continue }
        events.append(event)
        if case .failed = event { break }
        if event == .stopped { break }
    }
    #expect(events.filter { if case .trackFailed = $0 { true } else { false } }.count == 3)
    guard case .failed(let problem) = events.last else {
        Issue.record("no failure: \(events)")
        return
    }
    // One cause, and the tracks it stopped, so the dialog says why rather than how many.
    #expect(problem.message == "3 tracks in a row couldn't play: broken file")
    #expect(
        problem.causes
            == [
                PlaybackProblem.Cause(
                    message: "broken file", fix: nil, tracks: Array(five[..<3]), entries: [0, 1, 2])
            ])
    #expect(!events.contains(.finished))
}

private struct Unplayable: PlaybackFailure {
    var why: String
    var fix: PlaybackFix?
    var description: String { "Unplayable(\(why))" }
    var userMessage: String { why }
}

/// Tracks failing in a row for one reason carry it and its fix; for several, each with the
/// tracks it stopped, and no fix.
@Test func tracksFailingInARowGroupTheirCauses() {
    let urls = (0..<3).map { URL(fileURLWithPath: "/music/\($0).dsf", isDirectory: false) }
    let hog = Unplayable(why: "hog mode is off", fix: .turnOnHogMode(deviceUID: "ADI-2"))
    let one = PlaybackProblem(
        PlaybackError.failedInARow(
            urls.enumerated().map {
                FailedTrack(url: $1, entry: $0, problem: PlaybackProblem(hog))
            })
    )
    #expect(one.message == "3 tracks in a row couldn't play: hog mode is off")
    #expect(one.fix == .turnOnHogMode(deviceUID: "ADI-2"))
    #expect(one.causes.map(\.tracks) == [urls])

    let damaged = PlaybackProblem(Unplayable(why: "the file is damaged"))
    let two = PlaybackProblem(
        PlaybackError.failedInARow([
            FailedTrack(url: urls[0], entry: 0, problem: PlaybackProblem(hog)),
            FailedTrack(url: urls[1], entry: 1, problem: damaged),
            FailedTrack(url: urls[2], entry: 2, problem: PlaybackProblem(hog)),
        ]))
    #expect(two.message == "3 tracks in a row couldn't play, for 2 different reasons")
    #expect(two.fix == nil)
    #expect(
        two.causes == [
            .init(
                message: "hog mode is off", fix: .turnOnHogMode(deviceUID: "ADI-2"),
                tracks: [urls[0], urls[2]], entries: [0, 2]),
            .init(message: "the file is damaged", fix: nil, tracks: [urls[1]], entries: [1]),
        ])
    #expect(two.detail.contains("1.dsf: Unplayable(the file is damaged)"))

    // Causes that differ but share one fix still offer it.
    let other = Unplayable(why: "hog mode is off here", fix: .turnOnHogMode(deviceUID: "ADI-2"))
    let shared = PlaybackProblem(
        PlaybackError.failedInARow([
            FailedTrack(url: urls[0], entry: 0, problem: PlaybackProblem(hog)),
            FailedTrack(url: urls[1], entry: 1, problem: PlaybackProblem(other)),
        ]))
    #expect(shared.causes.count == 2 && shared.fix == .turnOnHogMode(deviceUID: "ADI-2"))
}

@Test func whenEveryTrackHasFailedTheNextIsCleared() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.handle(.trackFailed(1, Broken()))
    _ = output.takeCalls()
    await engine.handle(.trackFailed(2, Broken()))
    #expect(output.takeCalls() == [.setNext(nil, nil)])
}

@Test func failuresInARowStartAgainWithANewQueueAPlayOrAStartedTrack() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setRepeat(.all)
    await engine.setQueue(Array(urls.prefix(2)))
    await engine.play()
    // The next track fails once: the engine hands over the first again, as repeat all wraps.
    await engine.handle(.trackFailed(2, Broken()))
    #expect(output.takeCalls().last == .setNext(3, urls[0]))
    await engine.setQueue(Array(urls.prefix(2)))
    await engine.play()
    _ = output.takeCalls()
    await engine.handle(.trackFailed(5, Broken()))
    #expect(output.takeCalls() == [.setNext(6, urls[0])])
    await engine.stop()
    await engine.play()
    _ = output.takeCalls()
    await engine.handle(.trackFailed(8, Broken()))
    #expect(output.takeCalls() == [.setNext(9, urls[0])])

    // Three tracks: failures between two that start don't add up.
    let three = PlaybackEngine(output: output)
    await three.setRepeat(.all)
    await three.setQueue(urls)
    await three.play()
    await three.handle(.trackStarted(1, info))
    await three.handle(.trackFailed(2, Broken()))
    await three.handle(.trackStarted(3, info))
    await three.handle(.trackFailed(4, Broken()))
    _ = output.takeCalls()
    await three.handle(.trackFailed(5, Broken()))
    #expect(output.takeCalls() == [.setNext(6, urls[2])])
}

@Test func removingTheTrackPlayWouldStartFromTheEndGoesBackToTheStart() async {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setQueue(urls, first: 2)
    await engine.removeQueueItems([2])
    #expect(await engine.state.currentIndex == 0)
}

@Test func aTrackChosenAfterOneFailedFinishesNormally() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.trackFailed(1, Broken()))
    await engine.next()
    await engine.handle(.trackStarted(3, info))
    _ = output.takeCalls()
    await engine.handle(.finished(3))
    #expect(output.takeCalls().isEmpty)
    #expect(await engine.state.status == .stopped)
}

@Test func aNextTrackStartedAfterAFailedOneFinishesNormally() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.trackFailed(1, Broken()))
    await engine.handle(.trackStarted(2, info))
    _ = output.takeCalls()
    await engine.handle(.finished(2))
    #expect(output.takeCalls().isEmpty)
}

@Test func aNewQueueForgetsWhereALostDeviceWasAndTheOldNextTrack() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.setQueue(urls)
    output.setPosition(OutputPosition(item: 2, seconds: 4))
    #expect(await engine.position() == nil)
    await engine.play()
    await engine.handle(.trackStarted(3, info))
    await engine.handle(.deviceLost(3, positionSeconds: 30))
    await engine.setQueue(urls)
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(5, urls[0], startSeconds: 0, playing: true))
}

@Test func afterTheLastTrackFinishesPlayStartsAtTheFirst() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.trackStarted(2, info))
    output.setPosition(OutputPosition(item: 2, seconds: 199))
    await engine.handle(.finished(2))
    #expect(await engine.position() == nil)
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(3, urls[0], startSeconds: 0, playing: true))
}

@Test func anOutputFailureForgetsTheTracksAndWhereTheDeviceWasLost() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    output.setPosition(OutputPosition(item: 2, seconds: 3))
    await engine.handle(.failed(nil, Broken()))
    #expect(await engine.position() == nil)
    output.setPosition(OutputPosition(item: 1, seconds: 3))
    #expect(await engine.position() == nil)
    await engine.play()
    await engine.handle(.deviceLost(3, positionSeconds: 30))
    await engine.handle(.failed(nil, Broken()))
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(5, urls[0], startSeconds: 0, playing: true))
}

@Test func aNextTrackGivenUpOnIsntReportedAsPlaying() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.handle(.trackFailed(1, Broken()))
    await engine.handle(.trackFailed(2, Broken()))
    output.setPosition(OutputPosition(item: 2, seconds: 1))
    #expect(await engine.position() == nil)
}

@Test func afterAQueueFinishesFromALaterTrackPlayStartsAtTheFirst() async {
    let output = FakeOutput()
    let engine = await playing(Array(urls.prefix(2)), output)
    await engine.next()
    await engine.handle(.trackStarted(3, info))
    await engine.handle(.finished(3))
    _ = output.takeCalls()
    await engine.play()
    #expect(output.takeCalls().first == .load(4, urls[0], startSeconds: 0, playing: true))
}

@Test func shufflingThatKeepsTheNextTrackFollowsItToItsNewPlace() async {
    let output = FakeOutput()
    let four = (0..<4).map { URL(fileURLWithPath: "/music/\($0).flac") }
    // Shuffling around entry 1 puts entry 2, already next, straight after it.
    let engine = PlaybackEngine(
        output: output, shuffled: { $0 == [0, 2, 3] ? [2, 0, 3] : $0 })
    await engine.setQueue(four, first: 1)
    await engine.play()
    await engine.handle(.trackStarted(1, info))
    await engine.setShuffle(true)
    #expect(await engine.state.order == [1, 2, 0, 3])
    await engine.handle(.trackStarted(2, info))
    #expect(await engine.state.currentIndex == 2)
}

@Test func aLateStartOfTheNextTrackAfterTheDeviceWasLostIsIgnored() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 30))
    await engine.handle(.trackStarted(2, info))
    #expect(await engine.state.currentIndex == 0)
    #expect(await engine.position() == 30)
}

/// Waits up to `waitLimit` for `check` to hold, and fails saying what it was waiting for.
private func eventually(_ what: String, _ check: @escaping @Sendable () async -> Bool) async {
    let deadline = Date().addingTimeInterval(waitLimit)
    while Date() < deadline {
        if await check() { return }
        try? await Task.sleep(nanoseconds: 2_000_000)
    }
    Issue.record("timed out waiting for \(what)")
}

@Test func anotherOutputTakesOverWhereTheTrackWasAndTheOldOneIsStopped() async {
    let device = FakeOutput()
    let renderer = FakeOutput()
    let engine = await playing(urls, device)
    await engine.handle(.trackStarted(1, info))
    device.setPosition(OutputPosition(item: 1, seconds: 37))
    _ = device.takeCalls()

    await engine.use(renderer)
    #expect(device.takeCalls() == [.stop])
    #expect(
        renderer.takeCalls() == [
            .load(3, urls[0], startSeconds: 37, playing: true), .setNext(4, urls[1]),
        ])
    await engine.pause()
    #expect(renderer.takeCalls() == [.pause])
    #expect(device.takeCalls() == [])

    // Paused, it moves back paused.
    renderer.setPosition(OutputPosition(item: 3, seconds: 40))
    await engine.use(device)
    #expect(renderer.takeCalls() == [.stop])
    #expect(
        device.takeCalls() == [
            .load(5, urls[0], startSeconds: 40, playing: false), .setNext(6, urls[1]),
        ])
    #expect(await engine.state.status == .paused)
}

@Test func withNothingLoadedSwitchingOutputsSendsNothing() async {
    let device = FakeOutput()
    let renderer = FakeOutput()
    let engine = PlaybackEngine(output: device)
    await engine.setQueue(urls)
    await engine.use(renderer)
    await engine.use(renderer)
    #expect(device.takeCalls() == [])
    #expect(renderer.takeCalls() == [])
    await engine.play()
    #expect(renderer.takeCalls().first == .load(1, urls[0], startSeconds: 0, playing: true))
}

@Test func onlyTheCurrentOutputsEventsCount() async {
    let device = FakeOutput()
    let renderer = FakeOutput()
    let engine = await playing(urls, device)
    await engine.use(renderer)
    // The old output reports what it had: the engine has moved on, so it changes nothing.
    device.emit.yield(.failed(nil, Broken()))
    renderer.emit.yield(.trackStarted(3, info))
    await eventually("the renderer's track to start") {
        await engine.state.durationSeconds == 200
    }
    #expect(await engine.state.status == .playing)

    // Back on the device, the renderer's events are the ones ignored.
    await engine.use(device)
    renderer.emit.yield(.failed(nil, Broken()))
    device.emit.yield(.trackStarted(5, TrackInfo(durationSeconds: 99, outputFormat: nil)))
    await eventually("the device's track to start") {
        await engine.state.durationSeconds == 99
    }
    #expect(await engine.state.status == .playing)
}

/// Playing on `renderer`, which is lost 42 s into the first track, and the engine fallen back
/// to `device`.
private func fallenBack(
    _ renderer: FakeOutput, to device: FakeOutput, clock: Clock = Clock()
) async -> PlaybackEngine {
    let engine = await playing(urls, renderer, clock: clock)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    _ = renderer.takeCalls()
    await engine.fallBack(to: device)
    return engine
}

@Test func aLostOutputFallsBackPausedAndPlaysThereOnlyOnPlay() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = PlaybackEngine(output: renderer)
    let updates = await Updates(engine)
    await engine.setQueue(urls)
    await engine.play()
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    _ = renderer.takeCalls()
    #expect(await engine.fallBack(to: device))
    // The lost output isn't stopped, so it goes on watching for its return.
    #expect(renderer.takeCalls() == [])
    #expect(device.takeCalls() == [])
    #expect(await engine.state.status == .paused)
    #expect(await engine.state.device == .lost)
    #expect(await engine.position() == 42)
    #expect(await eventually { updates.events.last == .fellBack })

    await engine.play()
    #expect(
        device.takeCalls() == [
            .load(3, urls[0], startSeconds: 42, playing: true), .setNext(4, urls[1]),
        ])
    #expect(renderer.takeCalls() == [])
}

@Test func theLostOutputsReturnMovesPlaybackBackAndResumes() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = await fallenBack(renderer, to: device)
    let updates = await Updates(engine)
    renderer.emit.yield(.deviceReturned())
    #expect(await eventually { updates.events == [.resumed, .deviceReturned] })
    #expect(device.takeCalls() == [.stop])
    #expect(
        renderer.takeCalls() == [
            .load(3, urls[0], startSeconds: 42, playing: false), .setNext(4, urls[1]), .play,
        ])
    #expect(await engine.state.status == .playing)
}

@Test func theLostOutputsLateReturnMovesPlaybackBackStillPaused() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let clock = Clock()
    let engine = await fallenBack(renderer, to: device, clock: clock)
    clock.advance(PlaybackEngine.resumeWithinSeconds + 1)
    let updates = await Updates(engine)
    // The lost output's other events don't count.
    renderer.emit.yield(.failed(nil, Broken()))
    renderer.emit.yield(.deviceReturned())
    await eventually("playback back on the renderer") { await engine.state.device == .returned }
    #expect(updates.events == [.deviceReturned])
    #expect(device.takeCalls() == [.stop])
    #expect(
        renderer.takeCalls() == [
            .load(3, urls[0], startSeconds: 42, playing: false), .setNext(4, urls[1]),
        ])
    #expect(await engine.state.status == .paused)
    await engine.play()
    #expect(renderer.takeCalls() == [.play])
}

@Test func theLostOutputsReturnTakesOverWhatPlaysOnTheFallback() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = await fallenBack(renderer, to: device)
    await engine.play()
    await engine.handle(.trackStarted(3, info))
    device.setPosition(OutputPosition(item: 3, seconds: 50))
    _ = device.takeCalls()
    let updates = await Updates(engine)
    renderer.emit.yield(.deviceReturned())
    #expect(await eventually { updates.events == [.deviceReturned] })
    #expect(device.takeCalls() == [.stop])
    #expect(
        renderer.takeCalls() == [
            .load(5, urls[0], startSeconds: 50, playing: true), .setNext(6, urls[1]),
        ])
    #expect(await engine.state.status == .playing)
    #expect(await engine.state.device == .connected)
}

@Test func choosingAnotherOutputEndsTheFallback() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = await fallenBack(renderer, to: device)
    await engine.use(device)
    renderer.emit.yield(.deviceReturned())
    // Long enough for the return to have been handled.
    try? await Task.sleep(nanoseconds: 100_000_000)
    #expect(renderer.takeCalls() == [])
    #expect(await engine.state.device == .connected)
}

@Test func anotherOutputInPlaceOfALostOneIsConnected() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = await playing(urls, renderer)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    let seen = await published(engine) { await engine.use(device) }
    #expect(seen.map(\.event) == [.outputChanged])
    #expect(seen.map(\.state.device) == [.connected])
    #expect(await engine.state.device == .connected)
    #expect(await engine.state.status == .paused)
    #expect(device.takeCalls().first == .load(3, urls[0], startSeconds: 42, playing: false))
}

@Test func goingBackToTheLostOutputKeepsItLostUntilItReturns() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = await fallenBack(renderer, to: device)
    await engine.play()
    await engine.handle(.trackStarted(3, info))
    device.setPosition(OutputPosition(item: 3, seconds: 50))
    _ = device.takeCalls()
    let seen = await published(engine) { await engine.backToLost() }
    #expect(seen.map(\.event) == [.deviceLost])
    #expect(seen.map(\.state.device) == [.lost])
    #expect(seen.map(\.state.status) == [.paused])
    #expect(device.takeCalls() == [.stop])
    #expect(renderer.takeCalls() == [])
    #expect(await engine.position() == 50)
    // Its return is the current output's, and Play loads there where it was.
    renderer.emit.yield(.deviceReturned())
    await eventually("the return") { await engine.state.device == .returned }
    await engine.play()
    #expect(renderer.takeCalls().first == .load(5, urls[0], startSeconds: 50, playing: true))
}

@Test func onlyALostOutputFallsBack() async {
    let renderer = FakeOutput()
    let device = FakeOutput()
    let engine = await playing(urls, renderer)
    await engine.handle(.trackStarted(1, info))
    _ = renderer.takeCalls()
    let moved = await engine.fallBack(to: device)
    #expect(!moved)
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    let ontoItself = await engine.fallBack(to: renderer)
    #expect(!ontoItself)
    await engine.play()
    #expect(renderer.takeCalls().first == .load(3, urls[0], startSeconds: 42, playing: true))
    #expect(device.takeCalls() == [])
}

@Test func anOutputThatFellBackOnItsOwnIsPublished() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    await engine.handle(.deviceLost(1, positionSeconds: 42))
    let seen = await published(engine) { await engine.handle(.fellBack) }
    #expect(seen.map(\.event) == [.fellBack])
    #expect(seen.map(\.state.device) == [.lost])
    #expect(seen.map(\.state.status) == [.paused])
}

@Test func aFailedSeekIsCorrectedToWherePlaybackIs() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    let seen = await published(engine) {
        await engine.seek(toSeconds: 90)
        await engine.handle(.seekFailed(1, positionSeconds: 12))
        // About an item since replaced: ignored.
        await engine.handle(.seekFailed(7, positionSeconds: 3))
    }
    #expect(seen.map(\.event) == [.seeked(seconds: 90), .seeked(seconds: 12)])
}

@Test func theEngineFollowsAnOutputThatPausedOrPlayedOnItsOwn() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()
    let seen = await published(engine) {
        await engine.handle(.transportChanged(1, playing: false))
        await engine.handle(.transportChanged(1, playing: false))
        await engine.handle(.transportChanged(1, playing: true))
        await engine.handle(.transportChanged(2, playing: false))
    }
    #expect(seen.map(\.event) == [.paused, .resumed])
    #expect(await engine.state.status == .playing)
    // Nothing is sent back to the output: it already plays as the engine now says.
    #expect(!output.takeCalls().contains { $0 == .play || $0 == .pause })
}

// MARK: Starting before the queue is read

/// Lets a test hold back the rest of a queue until it chooses.
private actor Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var open = false

    func wait() async {
        if open { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        open = true
        continuation?.resume()
        continuation = nil
    }
}

@Test func startsTheClickedTrackBeforeTheRestOfTheQueueIsRead() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[1]) {
        await gate.wait()
        return (urls, 1)
    }
    let alone = await engine.state
    #expect(alone.status == .playing)
    #expect(alone.queue == [urls[1]])
    guard case .load(_, let url, _, true)? = output.takeCalls().first else {
        Issue.record("expected the clicked track to be loaded, playing")
        return
    }
    #expect(url == urls[1])

    await gate.release()
    try await filling.value
    let whole = await engine.state
    #expect(whole.queue == urls)
    #expect(whole.currentIndex == 1)
    #expect(output.takeCalls() == [.setNext(2, urls[2])])
}

@Test func aQueuePlayedAtOnceReplacesWhatPlaysWithoutStoppingTheOutput() async throws {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    await engine.handle(.trackStarted(1, info))
    _ = output.takeCalls()

    let filling = await engine.play(starting: urls[2]) { ([urls[2]], 0) }
    try await filling.value
    #expect(output.takeCalls() == [.load(3, urls[2], startSeconds: 0, playing: true)])
    #expect(await engine.state.status == .playing)
    // The replaced track's end is the output's old news.
    await engine.handle(.finished(1))
    #expect(await engine.state.status == .playing)

    await engine.setQueue(urls)
    #expect(output.takeCalls() == [.stop])
}

@Test func aQueueThatArrivesAfterANewQueueIsDropped() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    let other = [URL(fileURLWithPath: "/music/other.flac")]
    await engine.setQueue(other)
    await gate.release()
    try await filling.value
    #expect(await engine.state.queue == other)
}

@Test func aTrackThatFailsBeforeTheQueueArrivesMovesOnOnceItDoes() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    await engine.handle(.trackFailed(1, Broken()))
    await engine.handle(.finished(1))
    #expect(await engine.state.status == .playing)

    await gate.release()
    try await filling.value
    let loads = output.takeCalls().compactMap { call -> URL? in
        if case .load(_, let url, _, _) = call { url } else { nil }
    }
    #expect(loads == [urls[0], urls[1]])
    #expect(await engine.state.status == .playing)
}

/// A DSD album played from its third track with hog mode off: the refusal comes before the
/// queue does, and the failure is still about the third entry, so the fix plays that one.
@Test func aFailureBeforeTheQueueArrivesNamesTheEntryInIt() async throws {
    let five = (0..<5).map { URL(fileURLWithPath: "/music/\($0).dsf") }
    let hog = Unplayable(why: "hog mode is off", fix: .turnOnHogMode(deviceUID: "ADI-2"))
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let updates = await Updates(engine)
    let gate = Gate()
    let filling = await engine.play(starting: five[2]) {
        await gate.wait()
        return (five, 2)
    }
    await engine.handle(.trackFailed(1, hog))
    await engine.handle(.finished(1))
    await gate.release()
    try await filling.value
    for _ in 1..<PlaybackEngine.failureLimit {
        let loaded = output.takeCalls().compactMap { call -> OutputItem.ID? in
            if case .load(let id, _, _, _) = call { id } else { nil }
        }
        let id = try #require(loaded.last)
        await engine.handle(.trackFailed(id, hog))
        await engine.handle(.finished(id))
    }
    #expect(
        await eventually {
            updates.events.contains { if case .failed = $0 { true } else { false } }
        })

    let failed = updates.events.compactMap { event -> Int? in
        if case .trackFailed(_, let entry, _) = event { entry } else { nil }
    }
    #expect(failed == [2, 3, 4])
    guard case .failed(let problem) = updates.events.last else {
        Issue.record("no failure: \(updates.events)")
        return
    }
    #expect(problem.causes.map(\.entries) == [[2, 3, 4]])
    // Stopped on the track the run started with, so Play tries it again.
    let state = await engine.state
    #expect(state.status == .stopped && state.currentIndex == 2)
    _ = output.takeCalls()
    await engine.play(at: try #require(state.order.firstIndex(of: 2)))
    #expect(output.takeCalls().first == .load(8, five[2], startSeconds: 0, playing: true))
}

@Test func aQueueThatLacksTheStartedTrackIsReported() async {
    let engine = PlaybackEngine(output: FakeOutput())
    let filling = await engine.play(starting: urls[0]) { ([urls[1], urls[2]], 0) }
    await #expect(throws: PlaybackError.self) { try await filling.value }
}

private struct NoQueue: Error {}

/// The engine's updates, from now on, kept for the test to read.
private final class Updates: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [PlaybackEvent] = []

    init(_ engine: PlaybackEngine) async {
        let stream = await engine.updates()
        Task {
            for await update in stream {
                if let event = update.event { lock.withLock { seen.append(event) } }
            }
        }
    }

    var events: [PlaybackEvent] { lock.withLock { seen } }
}

/// Waits up to `waitLimit` until `condition` holds.
private func eventually(_ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(waitLimit)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return condition()
}

@Test func aQueueThatCouldntBeReadLeavesTheTrackToEndNormally() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    let updates = await Updates(engine)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        throw NoQueue()
    }
    await engine.handle(.finished(1))
    await gate.release()
    await #expect(throws: NoQueue.self) { try await filling.value }
    #expect(await engine.state.status == .stopped)
    #expect(await eventually { updates.events.contains(.finished) })
}

/// A failure held for the queue goes out once the queue isn't coming, about the one track.
@Test func aFailureBeforeAQueueThatCouldntBeReadIsStillReported() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    let updates = await Updates(engine)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        throw NoQueue()
    }
    await engine.handle(.trackFailed(1, Broken()))
    await engine.handle(.finished(1))
    #expect(!updates.events.contains { if case .trackFailed = $0 { true } else { false } })
    await gate.release()
    await #expect(throws: NoQueue.self) { try await filling.value }
    #expect(
        await eventually {
            updates.events.contains(.trackFailed(urls[0], entry: 0, PlaybackProblem(Broken())))
        })
}

@Test func aQueueWithoutTheStartedTrackLeavesItToEndNormally() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    let updates = await Updates(engine)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return ([urls[1], urls[2]], 0)
    }
    await engine.handle(.finished(1))
    await gate.release()
    await #expect(throws: PlaybackError.self) { try await filling.value }
    #expect(await engine.state.status == .stopped)
    #expect(await eventually { updates.events.contains(.finished) })
}

@Test func nextBeforeTheQueueArrivesMovesOnInTheWholeQueue() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    await engine.next()
    #expect(await engine.state.status == .playing)
    await gate.release()
    try await filling.value
    let loads = output.takeCalls().compactMap { call -> URL? in
        if case .load(_, let url, _, _) = call { url } else { nil }
    }
    #expect(loads == [urls[0], urls[1]])
}

@Test func previousBeforeTheQueueArrivesMovesBackInTheWholeQueue() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[1]) {
        await gate.wait()
        return (urls, 1)
    }
    await engine.previous()
    #expect(await engine.state.status == .playing)
    await gate.release()
    try await filling.value
    let loads = output.takeCalls().compactMap { call -> URL? in
        if case .load(_, let url, _, _) = call { url } else { nil }
    }
    #expect(loads == [urls[1], urls[0]])
}

@Test func tracksQueuedBeforeTheQueueArrivesJoinTheWholeOne() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    let extra = URL(fileURLWithPath: "/music/extra.flac")
    await engine.addToQueue([extra])
    await gate.release()
    try await filling.value
    let state = await engine.state
    #expect(state.queue.count == urls.count + 1)
    #expect(state.queue[state.order[1]] == extra)
}

@Test func theStartedTrackStaysTheNextOneWhenTheWholeQueueWantsItNext() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    await engine.setRepeat(.all)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return ([urls[0]], 0)
    }
    _ = output.takeCalls()
    await gate.release()
    try await filling.value
    #expect(output.takeCalls().isEmpty)
    await engine.handle(.trackStarted(2, info))
    #expect(output.takeCalls() == [.setNext(3, urls[0])])
}

private func loadedURLs(_ output: FakeOutput) -> [URL] {
    output.takeCalls().compactMap { call -> URL? in
        if case .load(_, let url, _, _) = call { url } else { nil }
    }
}

@Test func aTrackEndHeldWithAQueuedTrackStillMovesOn() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    let extra = URL(fileURLWithPath: "/music/extra.flac")
    await engine.addToQueue([extra])
    await engine.handle(.finished(1))
    await gate.release()
    try await filling.value
    #expect(loadedURLs(output) == [urls[0], extra])
    #expect(await engine.state.status == .playing)
}

@Test func aTrackEndHeldWithAMoveEndsPlaybackWhenThereIsNothingNext() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    await engine.handle(.finished(1))
    await engine.moveQueueItems([0], to: 1)
    #expect(await engine.state.status == .stopped)
    await gate.release()
    try await filling.value
}

@Test func aNewQueueDropsWhatWasHeldForTheOldOne() async throws {
    let engine = PlaybackEngine(output: FakeOutput())
    let updates = await Updates(engine)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    await engine.addToQueue([URL(fileURLWithPath: "/music/extra.flac")])
    let other = [URL(fileURLWithPath: "/music/other.flac")]
    await engine.setQueue(other)
    await gate.release()
    try await filling.value
    #expect(await engine.state.queue == other)
    #expect(updates.events.filter { $0 == .queueChanged }.count == 2)
}

@Test func nextHeldWithTheTrackEndSkipsOneTrack() async throws {
    let output = FakeOutput()
    let engine = PlaybackEngine(output: output)
    let gate = Gate()
    let filling = await engine.play(starting: urls[0]) {
        await gate.wait()
        return (urls, 0)
    }
    await engine.next()
    await engine.handle(.finished(1))
    await gate.release()
    try await filling.value
    #expect(loadedURLs(output) == [urls[0], urls[1]])
}

@Test func aRemoteEditRunsOnlyOnTheQueueItWasMadeFor() async {
    let output = FakeOutput()
    let engine = await playing(urls, output)
    let read = await engine.state
    #expect(await engine.edit(.move(0, before: 3), ifQueueIs: read.queue, order: read.order))
    var state = await engine.state
    #expect(state.order.map { state.queue[$0] } == [urls[1], urls[2], urls[0]])
    // The queue changed since `read`, so the same positions would name other tracks.
    #expect(!(await engine.edit(.remove(0), ifQueueIs: read.queue, order: read.order)))
    state = await engine.state
    #expect(state.queue.count == 3)
    #expect(await engine.edit(.remove(0), ifQueueIs: state.queue, order: state.order))
    #expect((await engine.state).queue.count == 2)
}

/// What plays next, for the visualizer's maps ahead (ADR 0420): in play order, at most the
/// count asked, wrapping under repeat all but never to the track loaded, and none with
/// nothing loaded.
@Test func upcomingIsWhatPlaysNext() async {
    let output = FakeOutput()
    let stopped = PlaybackEngine(output: output, shuffled: { $0 })
    await stopped.setQueue(urls)
    #expect(await stopped.upcoming(2).isEmpty)
    let engine = await playing(urls, output)
    #expect(await engine.upcoming(1) == [urls[1]])
    #expect(await engine.upcoming(5) == [urls[1], urls[2]])
    await engine.play(at: 1)
    #expect(await engine.upcoming(2) == [urls[2]])
    await engine.setRepeat(.all)
    #expect(await engine.upcoming(5) == [urls[2], urls[0]])
}
