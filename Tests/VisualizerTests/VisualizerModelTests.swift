import Testing

@testable import Visualizer

@Suite struct VisualizerModelTests {
    private func opened() -> VisualizerModel {
        var model = VisualizerModel()
        model.isOpen = true
        return model
    }

    @Test func itDrawsOnlyWhileItCanBeSeen() {
        var model = VisualizerModel()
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
        var model = VisualizerModel()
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
        #expect(model.statsLine(now: 0.01, particles: 1000, headroom: 2) == nil)
        model.toggleStats()
        let line = model.statsLine(now: 0.01, particles: 1000, headroom: 2)
        #expect(line?.contains("10.0 ms") == true, "\(line ?? "nil")")
        #expect(line?.contains("100 fps") == true)
        #expect(line?.contains("particles") == true)
        #expect(line?.contains("headroom 2.00") == true)
        #expect(model.statsLine(now: 0.1, particles: 1000, headroom: 2) == nil)
        #expect(model.statsLine(now: 0.3, particles: 1000, headroom: 2) != nil)
        model.toggleStats()
        #expect(model.statsLine(now: 1, particles: 1000, headroom: 2) == nil)
    }
}
