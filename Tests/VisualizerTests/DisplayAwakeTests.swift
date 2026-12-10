import Testing

@testable import Choreography
@testable import Fixtures
@testable import Visualizer

@MainActor
@Test func theDisplayAssertionIsTakenOnceWhileShownAndReleasedWhenHiddenMinimizedOrClosed() {
    let fake = FakeSleepAssertions()
    let awake = DisplayAwake(calls: fake.calls)
    awake.update(open: true, visible: false, miniaturized: false)
    #expect(fake.created == [])
    for _ in 0..<3 { awake.update(open: true, visible: true, miniaturized: false) }
    #expect(fake.created == [DisplayAwake.reason])
    #expect(fake.createdKinds == [.displayIdle])
    #expect(fake.held == 1)
    awake.update(open: true, visible: false, miniaturized: false)
    #expect(fake.held == 0)
    awake.update(open: true, visible: true, miniaturized: false)
    awake.update(open: true, visible: true, miniaturized: true)
    #expect(fake.held == 0)
    awake.update(open: true, visible: true, miniaturized: false)
    #expect(fake.held == 1)
    awake.update(open: false, visible: false, miniaturized: false)
    #expect(fake.held == 0)
    #expect(fake.created.count == 3)
    #expect(fake.most == 1)
    #expect(fake.badReleases == 0)
}
