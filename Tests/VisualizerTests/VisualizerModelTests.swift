import Testing

@testable import Visualizer

@Suite struct VisualizerModelTests {
    private func opened() -> VisualizerModel {
        var model = VisualizerModel(particles: 1000)
        model.isOpen = true
        return model
    }

    @Test func itDrawsOnlyWhileItCanBeSeen() {
        var model = VisualizerModel(particles: 1000)
        #expect(!model.isDrawing)
        model.isOpen = true
        #expect(model.isDrawing)
        model.isVisible = false
        #expect(!model.isDrawing)
        model.isVisible = true
        model.isMiniaturized = true
        #expect(!model.isDrawing)
        model.isMiniaturized = false
        #expect(model.isDrawing)
        model.isOpen = false
        #expect(!model.isDrawing)
    }

    @Test func itTapsAllTheTimeItIsOpen() {
        var model = VisualizerModel(particles: 1000)
        #expect(!model.isTapping)
        model.isOpen = true
        model.isVisible = false
        #expect(model.isTapping)
        model.isMiniaturized = true
        #expect(model.isTapping)
        model.isOpen = false
        #expect(!model.isTapping)
    }

    @Test func aStepIsTheTimeSinceTheLastFrameClamped() {
        var model = opened()
        #expect(model.step(now: 10, nominal: 1.0 / 120) == Float(1.0 / 120))
        #expect(abs(model.step(now: 10.01, nominal: 1.0 / 120) - 0.01) < 1e-6)
        #expect(model.step(now: 12, nominal: 1.0 / 120) == Float(VisualizerModel.maxStepSeconds))
        #expect(model.step(now: 11, nominal: 1.0 / 120) == 0)
    }

    @Test func aResumeStepsOneFrameNotThePause() {
        var model = opened()
        _ = model.step(now: 10, nominal: 1.0 / 60)
        model.isVisible = false
        model.isVisible = true
        #expect(model.step(now: 10.02, nominal: 1.0 / 60) == Float(1.0 / 60))
        model.isMiniaturized = true
        model.isMiniaturized = false
        #expect(model.step(now: 500, nominal: 1.0 / 60) == Float(1.0 / 60))
    }

    @Test func theStatsLineShowsWhenToggledAndChangesFourTimesASecond() {
        var model = opened()
        _ = model.step(now: 0, nominal: 1.0 / 60)
        _ = model.step(now: 0.01, nominal: 1.0 / 60)
        #expect(model.statsLine(now: 0.01, headroom: 2) == nil)
        model.toggleStats()
        let line = model.statsLine(now: 0.01, headroom: 2)
        #expect(line?.contains("10.0 ms") == true, "\(line ?? "nil")")
        #expect(line?.contains("100 fps") == true)
        #expect(line?.contains("particles") == true)
        #expect(line?.contains("headroom 2.00") == true)
        #expect(model.statsLine(now: 0.1, headroom: 2) == nil)
        #expect(model.statsLine(now: 0.3, headroom: 2) != nil)
        model.toggleStats()
        #expect(model.statsLine(now: 1, headroom: 2) == nil)
    }
}

@Suite struct ParticleBudgetTests {
    static let nominal = 1.0 / 120

    @Test func twoSecondsOfLateFramesHalveTheCount() {
        var budget = ParticleBudget(count: 1_000_000)
        var halved: Bool
        let late = Self.nominal * 1.5
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 10)
        #expect(!halved)
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 11.9)
        #expect(!halved)
        #expect(budget.count == 1_000_000)
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 12)
        #expect(halved)
        #expect(budget.count == 500_000)
        // The next halving needs two more late seconds.
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 12.5)
        #expect(!halved)
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 14)
        #expect(!halved)
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 16)
        #expect(halved)
        #expect(budget.count == 250_000)
    }

    @Test func anOnTimeFrameStartsTheWaitOver() {
        var budget = ParticleBudget(count: 1_000_000)
        var halved: Bool
        let late = Self.nominal * 1.5
        _ = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 10)
        _ = budget.observe(frameSeconds: Self.nominal * 1.1, nominal: Self.nominal, now: 11)
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 12.5)
        #expect(!halved)
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 14.5)
        #expect(halved)
        // A pause forgets the late run too.
        _ = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 20)
        budget.resume()
        halved = budget.observe(frameSeconds: late, nominal: Self.nominal, now: 22)
        #expect(!halved)
        #expect(budget.count == 500_000)
    }

    @Test func itStopsAtTheFloorAndNeverGrows() {
        var budget = ParticleBudget(count: 150_000)
        var halved: Bool
        let late = Self.nominal * 3
        var now = 0.0
        for _ in 0..<40 {
            _ = budget.observe(frameSeconds: late, nominal: Self.nominal, now: now)
            now += 1
        }
        #expect(budget.count == ParticleBudget.floor)
        for _ in 0..<40 {
            halved = budget.observe(frameSeconds: Self.nominal / 2, nominal: Self.nominal, now: now)
            #expect(!halved)
            now += 1
        }
        #expect(budget.count == ParticleBudget.floor)
    }

    @Test func theModelHalvesOnLateFramesAndShowsTheCount() {
        var model = VisualizerModel(particles: 1_000_000)
        model.isOpen = true
        model.toggleStats()
        var now = 0.0
        while now < 3 {
            _ = model.step(now: now, nominal: Self.nominal)
            now += Self.nominal * 2
        }
        #expect(model.particles == 500_000)
        #expect(
            model.statsLine(now: now, headroom: 1)?.contains(500_000.formatted()) == true)
    }
}
