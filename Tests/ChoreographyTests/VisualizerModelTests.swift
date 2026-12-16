import Testing

@testable import Choreography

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
        #expect(
            model.step(now: 10, nominal: 1.0 / 120, timestep: .measured, halving: true)
                == Float(1.0 / 120))
        #expect(
            abs(
                (model.step(now: 10.01, nominal: 1.0 / 120, timestep: .measured, halving: true)
                    ?? .nan) - 0.01) < 1e-6)
        #expect(
            model.step(now: 12, nominal: 1.0 / 120, timestep: .measured, halving: true)
                == Float(VisualizerModel.maxStepSeconds))
        #expect(model.step(now: 11, nominal: 1.0 / 120, timestep: .measured, halving: true) == 0)
    }

    @Test func aResumeStepsOneFrameNotThePause() {
        var model = opened()
        _ = model.step(now: 10, nominal: 1.0 / 60, timestep: .measured, halving: true)
        model.isVisible = false
        model.isVisible = true
        #expect(
            model.step(now: 10.02, nominal: 1.0 / 60, timestep: .measured, halving: true)
                == Float(1.0 / 60))
        model.isMiniaturized = true
        model.isMiniaturized = false
        #expect(
            model.step(now: 500, nominal: 1.0 / 60, timestep: .measured, halving: true)
                == Float(1.0 / 60))
    }

    /// Callback times that jitter by up to 1.5 ms around a steady 120 Hz, with one frame
    /// dropped: each step is a whole number of frame intervals, one, or two for the drop.
    @Test func aFixedStepIsWholeFrameIntervals() {
        let nominal = 1.0 / 120
        var model = opened()
        let jitter = [0, 0.0012, -0.0015, 0.0008, -0.0004, 0.0015, -0.001, 0.0003]
        var steps: [Float] = []
        for (frame, offset) in jitter.enumerated() {
            // Frame 5 is dropped: the callback comes one interval late.
            let index = Double(frame) + (frame >= 5 ? 1 : 0)
            steps.append(
                model.step(
                    now: 10 + index * nominal + offset, nominal: nominal, timestep: .fixed,
                    halving: true)
                    ?? .nan)
        }
        let frames = steps.map { Double($0) / nominal }
        #expect(frames.allSatisfy { abs($0 - $0.rounded()) < 1e-4 }, "\(frames)")
        #expect(frames.map { Int($0.rounded()) } == [1, 1, 1, 1, 1, 2, 1, 1])
        #expect(VisualizerModel.wholeFrames(0.0001, nominal: nominal) == nominal)
    }

    @Test func aSmoothedStepFollowsTheAverageInterval() {
        let nominal = 1.0 / 60
        var model = opened()
        var last: Float = 0
        var now = 0.0
        for frame in 0..<200 {
            now += frame.isMultiple(of: 2) ? nominal - 0.002 : nominal + 0.002
            last =
                model.step(now: now, nominal: nominal, timestep: .smoothed, halving: true) ?? .nan
        }
        #expect(abs(Double(last) - nominal) < 0.0005, "\(last)")
    }

    @Test func pausedItStepsOnlyWhenAskedAndThenOneFrame() {
        let nominal = 1.0 / 60
        var model = opened()
        _ = model.step(now: 1, nominal: nominal, timestep: .fixed, halving: true)
        model.isPaused = true
        #expect(model.step(now: 1.1, nominal: nominal, timestep: .fixed, halving: true) == nil)
        model.stepOnce()
        #expect(
            model.step(now: 1.5, nominal: nominal, timestep: .fixed, halving: true)
                == Float(nominal))
        #expect(model.step(now: 1.6, nominal: nominal, timestep: .fixed, halving: true) == nil)
        // The intervals are measured all the same.
        #expect(model.frames.count == 3)
        model.isPaused = false
        #expect(
            model.step(now: 1.6 + nominal, nominal: nominal, timestep: .fixed, halving: true)
                == Float(nominal))
    }

    @Test func withoutHalvingLateFramesKeepTheCount() {
        var model = VisualizerModel(particles: 1_000_000)
        model.isOpen = true
        var now = 0.0
        while now < 5 {
            _ = model.step(now: now, nominal: 1.0 / 120, timestep: .fixed, halving: false)
            now += 1.0 / 30
        }
        #expect(model.particles == 1_000_000)
    }

    @Test func theStatsLineShowsWhenToggledAndChangesFourTimesASecond() {
        var model = opened()
        _ = model.step(now: 0, nominal: 1.0 / 60, timestep: .measured, halving: true)
        _ = model.step(now: 0.01, nominal: 1.0 / 60, timestep: .measured, halving: true)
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

@Suite struct FrameStatsTests {
    @Test func itReportsTheWorstAndSpreadOfTheLastSeconds() {
        var stats = FrameStats()
        #expect(stats.summary(now: 0) == nil)
        // An old hitch, outside the window, then a 60/120 alternation.
        stats.record(interval: 0.1, at: 1)
        var now = 10.0
        for frame in 0..<100 {
            let interval = frame.isMultiple(of: 2) ? 1.0 / 60 : 1.0 / 120
            now += interval
            stats.record(interval: interval, at: now)
        }
        let summary = stats.summary(now: now)
        #expect(summary?.frames == 100)
        #expect(abs((summary?.worstSeconds ?? 0) - 1.0 / 60) < 1e-9)
        #expect(abs((summary?.averageSeconds ?? 0) - 0.0125) < 1e-9)
        #expect(abs((summary?.spreadSeconds ?? 0) - 1.0 / 240) < 1e-9)
    }

    /// A snapshot's pacing (ADR 0410): of the 60 Hz frames of the last 3 s, the two that took
    /// two intervals and the one that took five are dropped, the hitch before the window isn't,
    /// and the step is the last one, clamped. Fails if the dropped frames are counted outside
    /// the window or at a single interval.
    @Test func aSnapshotsPacingCountsTheFramesDropped() {
        let nominal = 1.0 / 60
        var model = VisualizerModel(particles: 1000)
        var now = 1.0
        _ = model.step(now: now, nominal: nominal, timestep: .measured, halving: false)
        // The hitch at frame 5 ends 3.3 s before the last frame.
        for frame in 0..<200 {
            now += [5: 3, 100: 2, 150: 2, 190: 5][frame].map { Double($0) * nominal } ?? nominal
            _ = model.step(now: now, nominal: nominal, timestep: .measured, halving: false)
        }
        let pacing = model.pacing(now: now, nominal: nominal)
        #expect(pacing.dropped == 3)
        #expect(pacing.nominal == nominal)
        #expect(abs((pacing.worstSeconds ?? 0) - 5 * nominal) < 1e-9)
        #expect(pacing.frames > 160 && pacing.frames <= 180)
        #expect(pacing.step == Float(nominal))
        #expect(VisualizerModel(particles: 1000).pacing(now: 0, nominal: nominal).frames == 0)
    }

    /// A snapshot's counts of recent changes (ADR 0410): only those of the last minute count,
    /// at most the latest 64, and the last is timed. Fails if the window or the cap is lost.
    @Test func recentTimesCountTheLastMinute() {
        var times = RecentTimes()
        #expect(times.count(now: 0) == 0 && times.secondsSince(now: 0) == nil)
        for time in [0.0, 30, 59, 100] { times.record(time) }
        #expect(times.count(now: 100) == 2)
        #expect(times.secondsSince(now: 104) == 4)
        for time in 0..<100 { times.record(200 + Double(time) / 10) }
        #expect(times.count(now: 210) == RecentTimes.capacity)
    }

    @Test func theRingKeepsTheLast240OldestFirst() {
        var stats = FrameStats()
        for frame in 0..<300 { stats.record(interval: Double(frame), at: Double(frame)) }
        var seen: [Double] = []
        stats.eachInterval { interval, _ in seen.append(interval) }
        #expect(seen == (60..<300).map(Double.init))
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
            _ = model.step(now: now, nominal: Self.nominal, timestep: .measured, halving: true)
            now += Self.nominal * 2
        }
        #expect(model.particles == 500_000)
        #expect(
            model.statsLine(now: now, headroom: 1)?.contains(
                "\(500_000.formatted()) particles (halved from \(1_000_000.formatted()) for late"
                    + " frames)") == true)
        // Halving turned off draws the count chosen again, and says nothing more.
        _ = model.step(now: now, nominal: Self.nominal, timestep: .measured, halving: false)
        #expect(model.particles == 1_000_000)
        #expect(model.particleNote == nil)
    }

    /// The owner chose 5,000,000 on a Mac whose frames ran late and saw 1,250,000 with no
    /// reason given: with halving off, its default, the count chosen is the count drawn.
    @Test func lateFramesNeverCutAChosenCountWithHalvingOff() {
        var model = VisualizerModel(particles: 5_000_000)
        model.isOpen = true
        var now = 0.0
        while now < 10 {
            _ = model.step(now: now, nominal: Self.nominal, timestep: .smoothed, halving: false)
            now += Self.nominal * 3
        }
        #expect(model.particles == 5_000_000)
        #expect(model.particleNote == nil)
        #expect(!TuningValues().isOn(.halving))
        var values = TuningValues()
        values[.particles] = Double(ParticleChoice.allCases.firstIndex(of: .m5)!)
        #expect(values.particles(tier: ParticleTier.appleBase) == 5_000_000)
        model.refused = 5_000_000
        #expect(
            TuningReadouts.particlesText(model.particles, note: model.particleNote)
                == "\(5_000_000.formatted()) particles (\(5_000_000.formatted()) couldn't be made)")
    }

    /// A GPU busy for most of the interval slows the field, in steps, before frames run late,
    /// says so on the stats line, never touches the count, and steps back once there's room.
    @Test func aBusyGPUSlowsTheFieldAndNotTheParticles() {
        var model = VisualizerModel(particles: 2_000_000)
        model.showsStats = true
        let nominal = 1.0 / 120
        var now = 0.0
        func run(_ gpu: Double, for seconds: Double) {
            let end = now + seconds
            while now < end {
                now += nominal
                _ = model.step(now: now, nominal: nominal, timestep: .smoothed, halving: false)
                model.observe(sample: (gpu, now), nominal: nominal, now: now)
            }
        }
        run(0.5 * nominal, for: 5)
        #expect(model.scale.splatThinning == 1)
        run(0.95 * nominal, for: 0.4)
        #expect(model.scale.splatThinning == 1)
        run(0.95 * nominal, for: 0.4)
        #expect(model.scale.splatThinning == 2)
        run(0.95 * nominal, for: 1)
        #expect(model.scale.splatThinning == 4)
        #expect(model.particles == 2_000_000)
        #expect(
            model.statsLine(now: now, headroom: 1)?.hasSuffix("field from a quarter of the sample")
                == true)
        run(0.7 * nominal, for: 10)
        #expect(model.scale.splatThinning == 4)
        run(0.5 * nominal, for: 10)
        #expect(model.scale.splatThinning == 1)
        #expect(model.scale.note == nil)
    }

    /// A pause, a hidden window or a resume starts the average over, and a sample from before
    /// it, or one never renewed, doesn't step the field down.
    @Test func aStaleSampleDoesNotStepTheFieldDown() {
        let nominal = 1.0 / 120
        var scale = FeatureScale()
        for index in 0..<240 {
            scale.observe(
                gpuSeconds: 0.95 * nominal, sampledAt: 0, nominal: nominal,
                now: 1 + Double(index) * nominal)
        }
        #expect(scale.splatThinning == 1)
        var model = VisualizerModel(particles: 2_000_000)
        var now = 0.0
        func run(_ gpu: Double, for seconds: Double) {
            let end = now + seconds
            while now < end {
                now += nominal
                model.observe(sample: (gpu, now), nominal: nominal, now: now)
            }
        }
        run(0.95 * nominal, for: 0.45)
        model.isVisible = false
        model.isVisible = true
        run(0.95 * nominal, for: 0.1)
        #expect(model.scale.splatThinning == 1)
        run(0.95 * nominal, for: 0.45)
        #expect(model.scale.splatThinning == 2)
    }

    /// A step back that has to be undone at once, because the step saved more than the gap
    /// between the thresholds, is waited for twice as long the next time.
    @Test func aStepBackThatIsUndoneWaitsLongerNextTime() {
        let nominal = 1.0 / 120
        var scale = FeatureScale()
        var now = 0.0
        func run(_ share: Double, for seconds: Double) {
            let end = now + seconds
            while now < end {
                now += nominal
                scale.observe(
                    gpuSeconds: share * nominal, sampledAt: now, nominal: nominal, now: now)
            }
        }
        run(0.95, for: 0.7)
        #expect(scale.level == 1)
        for wait in [3.0, 6.0, 12.0] {
            run(0.5, for: wait - 0.3)
            #expect(scale.level == 1, "\(wait) s")
            run(0.5, for: 0.6)
            #expect(scale.level == 0, "\(wait) s")
            run(0.95, for: 0.7)
            #expect(scale.level == 1)
        }
    }
}
