import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The forces a part of the flock at a time (ADR 0536, ADR 0558).
@Suite(.serialized, .largeStack) struct HalfSteerTests {
    static func flock(count: Int = 65536, inParts: Bool = true) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        made.tuning[.director] = 1
        made.halfSteer.least = 1
        made.halfSteer.isOff = !inParts
        return made
    }

    static func step(_ made: FlockRenderer, _ frames: Range<Int>, fps: Double = 120) throws {
        var shaping = AudioShaping()
        for frame in frames {
            let commands = try #require(made.makeCommandBuffer())
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / fps), mode: .live,
                smoothingSeconds: made.tuning[.audioSmoothing], dt: 1 / fps)
            made.encodeStep(features: features, dt: Float(1 / fps), on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
    }

    /// Fails if a push's frames fall to one part and not another: over any turn each part takes
    /// every step's share of it.
    @Test func eachPartTakesTheWholePush() throws {
        let made = try Self.flock()
        try Self.step(made, 0..<1)
        var u = try #require(made.lastStep)
        u.motion.x = 1.0 / 120
        u.hits.x = 0.9
        var steps = [Float(0), 0, 0, 0, 8, 20, 6, 0, 0, 0, 0].map { push -> FlockUniforms in
            var step = u
            (step.snare.x, step.kickThrow.x) = (push, 2 * push)
            return step
        }
        // One late frame keeps the parts.
        steps[5].motion.x = 1.0 / 60
        let whole = steps.reduce(Float(0)) { $0 + $1.snare.x * $1.motion.x }
        var given = [Float](repeating: 0, count: 4)
        var kicked = given
        var flock = HalfSteer()
        (flock.least, flock.tick) = (1, 1.0 / 120)
        for (index, step) in steps.enumerated() {
            let next = flock.next(step)
            let part = try #require(next)
            flock.stepped(step, inParts: true)
            let turn = Int(part.dense.w) % HalfSteer.laneParts
            #expect(turn == index % 4 && HalfSteer.share(part) == 0.25)
            given[turn] += part.snare.x * part.motion.x
            kicked[turn] += part.kickThrow.x * part.motion.x
            #expect(abs(part.hits.x - pow(0.9, Float(min(index + 1, 4)))) < 1e-6)
        }
        for turn in 0..<4 {
            #expect(abs(given[turn] - whole) < 1e-4 * whole, "\(given) of \(whole)")
            #expect(abs(kicked[turn] - 2 * whole) < 1e-4 * whole)
        }
    }

    /// Fails if a kick's strikes and the turns after them give a part less or more of a push than
    /// the turns alone, or a part waits longer for it than with a hit's own short turns.
    @Test func strikesAndTurnsTogetherGiveTheWholePush() throws {
        let made = try Self.flock()
        try Self.step(made, 0..<1)
        var u = try #require(made.lastStep)
        (u.motion.x, u.kick.x) = (1.0 / 120, 1)
        var flock = HalfSteer()
        (flock.least, flock.tick) = (1, 1.0 / 120)
        let pushes =
            [Float](repeating: 0, count: 8) + [9, 20, 6, 3] + [Float](repeating: 0, count: 12)
        var given = [Float](repeating: 0, count: 6)
        // A rift's, by a pass that takes the seconds its hits cover.
        var parted = given
        var heard = [Int](repeating: 99, count: 6)
        for (index, push) in pushes.enumerated() {
            (u.kickThrow.x, u.rifts.0.w) = (push, push)
            flock.hears(strike: true, hit: index == 8, plain: true, seconds: 1.0 / 120)
            let next = flock.next(u)
            for part in [next].compactMap({ $0 }) + flock.struck.map(\.u) {
                #expect(Int(part.dense.w) / HalfSteer.laneParts == 6)
                let turn = Int(part.dense.w) % HalfSteer.laneParts
                given[turn] += part.kickThrow.x * part.motion.x
                parted[turn] += part.rifts.0.w * part.motion.x * (1 - part.swimMusic.z)
                if part.kickThrow.x > 0 { heard[turn] = min(heard[turn], index - 8) }
            }
            flock.stepped(u, inParts: true)
        }
        let whole = pushes.reduce(0, +) / 120
        #expect(given.allSatisfy { abs($0 - whole) < 1e-4 * whole }, "\(given) of \(whole)")
        #expect(parted.allSatisfy { abs($0 - whole) < 1e-4 * whole }, "\(parted) of \(whole)")
        #expect(heard.max() == 1, "\(heard)")
    }

    /// Fails if a particle stands still for a step, or takes its forces every step or never.
    @Test func everyParticleMovesEachStepAndTakesItsTurn() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try Self.flock()
        try Self.step(made, 0..<120)
        // A strike changes a velocity between turns.
        made.halfSteer.strikes = false
        // The crowd's balance, which every particle takes each step, is off: a change of velocity
        // is then a turn's.
        made.steerUniforms = { ($0.steer.y, $0.flock.x) = (0, 0) }
        let deadline = Date() + 60
        var frame = 120
        var steered: [Set<Int>] = []
        while steered.count < 4, Date() < deadline {
            let (at, v) = (try made.readPositions(), try made.readVelocities())
            try Self.step(made, frame..<(frame + 1))
            frame += 1
            let (then, now) = (try made.readPositions(), try made.readVelocities())
            let turned = Set(v.indices.filter { v[$0] != now[$0] })
            guard turned.count < v.count * 3 / 10 else { continue }
            steered.append(turned)
            let moving = v.indices.filter { simd_length(v[$0].lowHalf) > 0.05 }
            let still = moving.filter { at[$0].lowHalf == then[$0].lowHalf }
            #expect(still.count < v.count / 1000, "\(still.count) stood still")
        }
        #expect(steered.count == 4)
        let all = steered.reduce(into: Set<Int>()) { $0.formUnion($1) }
        #expect(all.count == steered.reduce(0) { $0 + $1.count }, "a particle took two turns")
        #expect(all.count > 65536 * 98 / 100)
    }

    /// Fails if the parts loosen, tighten, slow or speed the flock: over 3 s of hard music it is as
    /// wide and as fast as stepped whole.
    @Test func partsKeepTheFlocksShapeAndPace() async throws {
        try await FlockPipelines.accentsBuilt()
        var wide: [Float] = []
        var fast: [Float] = []
        for inParts in [false, true] {
            let made = try Self.flock(inParts: inParts)
            var (radius, speed) = (Float(0), Float(0))
            for part in 0..<12 {
                try Self.step(made, (part * 30)..<(part * 30 + 30))
                let (at, v) = (try made.readPositions(), try made.readVelocities())
                let count = Float(at.count)
                radius += at.reduce(0) { $0 + simd_length(SIMD3($1.x, $1.y, $1.z)) } / count
                speed += v.reduce(0) { $0 + simd_length(SIMD3($1.x, $1.y, $1.z)) } / count
            }
            wide.append(radius / 12)
            fast.append(speed / 12)
        }
        print("steer in parts: mean radius \(wide), mean speed \(fast), whole then in parts")
        #expect(abs(wide[1] / wide[0] - 1) < 0.05 && abs(fast[1] / fast[0] - 1) < 0.08)
    }

    /// How far a kick stands out from the motion round it: the fast particles' speed at its peak, in
    /// the 40 ms after it starts, over their speed 130 ms after, the mean of sixteen kicks.
    static func punch(inParts: Bool, strikes: Bool = true) throws -> Float {
        let made = try flock(inParts: inParts)
        // The body's kick: the flocks that live by themselves have a step of their own (ADR 0629).
        made.tuning[.manyFlocks] = 0
        // And the steer's own: the areas' answer goes by the time since the hit (ADR 0640).
        made.tuning[.listeningAreas] = 0
        made.halfSteer.strikes = strikes
        var (kicks, frame, since) = ([Float](), 0, Int.max / 2)
        var peak: Float = 0
        var struck = 0
        while kicks.count < 16, frame < 2400 {
            var live = DirectorTests.hard(Double(frame) / 120)
            let beat = 120 * 60.0 / 138
            if Int(Double(frame) / beat) != Int(Double(frame - 1) / beat) {
                live.drums.kick = 0.8
                live.drums.kickConfidence = 0.9
            }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: live, dt: 1.0 / 120, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if !made.halfSteer.struck.isEmpty { struck += 1 }
            since += 1
            if frame > 360, since > 16, made.direction?.kickWave ?? 0 > 0.2 {
                (since, peak) = (0, 0)
            }
            if [2, 3, 4, 16].contains(since) {
                let speeds = try made.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
                    .sorted()
                let fast = speeds[speeds.count * 95 / 100]
                if since == 16 { kicks.append(peak / fast) } else { peak = max(peak, fast) }
            }
            frame += 1
        }
        try #require(kicks.count == 16, "\(kicks.count) kicks")
        #expect((struck >= 40) == (inParts && strikes), "\(struck) strikes")
        return kicks.reduce(0, +) / 16
    }

    /// Fails if stepping the flock in parts smears a kick, as it did before a hit shortened the
    /// turns: the owner found the drums soft while the flock's mean pace was as before. Also if the
    /// strikes between turns (`HitStrike`) don't run, or make it stand out less than short turns do.
    @Test func aKickStandsOutInPartsAsItDoesWhole() async throws {
        try await FlockPipelines.accentsBuilt()
        let (whole, parts) = (try Self.punch(inParts: false), try Self.punch(inParts: true))
        let short = try Self.punch(inParts: true, strikes: false)
        print("a kick's peak over its trough: \(whole) whole, \(parts) in parts, \(short) short")
        #expect(whole > 1.02)
        #expect(parts - 1 > 0.8 * (short - 1))
        // 0.56 of it with short turns.
        #expect(parts - 1 > 0.65 * (whole - 1))
    }

    /// How far the fast particles' speed rises in the 0.4 s after `event` and a kick with it and
    /// each 0.1 s after, over its speed before, the mean of four.
    static func rise(_ event: FlockRenderer.HandEvent, strikes: Bool) throws -> Float {
        let made = try flock()
        made.halfSteer.strikes = strikes
        var (rises, struck): (Float, Int) = (0, 0)
        try step(made, 0..<240)
        for round in 0..<4 {
            let start = 240 + round * 96
            func fast() throws -> Float {
                let speeds = try made.readVelocities().map { simd_length($0.lowHalf) }.sorted()
                return speeds[speeds.count * 95 / 100]
            }
            let before = try fast()
            made.fire(event)
            var most: Float = 0
            for frame in start..<(start + 48) {
                made.directing = { if frame % 12 == 0 { $0.kickWave = 0.6 } }
                try step(made, frame..<(frame + 1))
                if !made.halfSteer.struck.isEmpty { struck += 1 }
                if frame % 3 == 2 { most = max(most, try fast()) }
            }
            rises += most / before / 4
            made.directing = nil
            try step(made, (start + 48)..<(start + 96))
        }
        #expect((struck > 0) == strikes, "\(event): \(struck) strikes")
        return rises
    }

    /// Fails if a drop's hits come softer with the turns kept long and the strikes between them
    /// (`HitStrike`) than with short turns, as before the strikes held them.
    @Test(arguments: [FlockRenderer.HandEvent.burst, .comet, .slam, .detonation])
    func aDropHitsAsHardByStrikes(_ event: FlockRenderer.HandEvent) async throws {
        try await FlockPipelines.accentsBuilt()
        let (new, old) = (
            try Self.rise(event, strikes: true), try Self.rise(event, strikes: false)
        )
        print("\(event) raises the fast particles to \(new) by strikes, \(old) by short turns")
        // A chain finds its own way through the flock (ADR 0594), so two runs of it part: 0.6 of the
        // other once, 0.97 the time before.
        #expect(new - 1 > (event == .detonation ? 0.4 : 0.8) * (old - 1))
    }

    /// A hit is felt by the whole flock sooner: the turns are short from the step it starts for a few
    /// steps, then as before.
    @Test func aHitShortensTheTurns() {
        var flock = HalfSteer()
        flock.tick = 1.0 / 120
        func parts(hit: Bool) -> Int {
            flock.hears(strike: true, hit: hit, seconds: 1.0 / 120)
            return flock.parts(particles: 2_000_000, seconds: 1.0 / 120)
        }
        #expect(parts(hit: false) == 4)
        #expect(parts(hit: true) == 2)
        let after = (0..<30).map { _ in parts(hit: false) }
        #expect(after.prefix(6).allSatisfy { $0 == 2 } && after.last == 4, "\(after)")
        // One that strikes can give between the turns leaves them long.
        flock.hears(strike: true, hit: true, plain: true, seconds: 1.0 / 120)
        #expect(flock.parts(particles: 2_000_000, seconds: 1.0 / 120) == 6)
    }

    /// Fails if the parts don't follow the display's rate, or a small flock or a slow display
    /// steps in parts.
    @Test func thePartsFollowTheDisplay() throws {
        var flock = HalfSteer()
        for (rate, parts) in [(Float(24), 1), (30, 1), (60, 2), (90, 3), (120, 4), (240, 8)] {
            flock.tick = 1 / rate
            #expect(flock.parts(particles: 2_000_000, seconds: 1 / rate) == parts, "\(rate) Hz")
        }
        #expect(flock.parts(particles: 999_999, seconds: 1.0 / 240) == 1)
        #expect(flock.parts(particles: 2_000_000, seconds: 0) == 1)
        let made = try Self.flock()
        try Self.step(made, 0..<1)
        var held = try #require(made.lastStep)
        held.motion.x = 1.0 / 60
        (flock.least, flock.tick) = (1, 1.0 / 120)
        flock.stepped(held, inParts: true)
        #expect(flock.parts(particles: held.grid.w, seconds: 1.0 / 60) == 2)
    }

    /// Fails if a block's shares of the crowd's balance over a turn aren't the turn's steps, or come
    /// in every step on a fast display (ADR 0595).
    @Test(arguments: [2, 3, 4, 8]) func eachBlockTakesItsWholeBalance(_ parts: Int) throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 64)
        let library = try made.device.makeLibrary(
            source: FlockShaders.source + """
                kernel void probeShares(device float *out [[buffer(0)]],
                                        constant FlockUniforms &u [[buffer(2)]],
                                        uint at [[thread_position_in_grid]]) {
                    out[at] = balanceShares(at * \(HalfSteer.block)u, u);
                }
                """, options: FlockPipelines.compileOptions(accents: false))
        let pipeline = try made.device.makeComputePipelineState(
            function: FlockRenderer.function("probeShares", in: library))
        let out = try #require(made.device.makeBuffer(length: 4 * 24, options: .storageModeShared))
        for rate in [Float(60), 120] {
            var u = made.makeUniforms(
                FlockRendererTests.quiet, dt: 1 / rate, headroom: 1, width: 64, height: 64)
            var whole = [Float](repeating: 0, count: 24)
            for step in 0..<parts {
                (u.motion.x, u.dense.z) = (Float(parts) / rate, Float(parts - 1) / rate)
                u.dense.w = Float(parts * HalfSteer.laneParts + step)
                let commands = try #require(made.makeCommandBuffer())
                let encoder = try #require(commands.makeComputeCommandEncoder())
                encoder.setComputePipelineState(pipeline)
                encoder.setBuffer(out, offset: 0, index: 0)
                encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 2)
                encoder.dispatchThreadgroups(
                    MTLSize(width: 1, height: 1, depth: 1),
                    threadsPerThreadgroup: MTLSize(width: 24, height: 1, depth: 1))
                encoder.endEncoding()
                commands.commit()
                commands.waitUntilCompleted()
                let shares = out.contents().bindMemory(to: Float.self, capacity: 24)
                for block in 0..<24 { whole[block] += shares[block] }
                #expect(shares[step] == (rate > 90 && parts % 2 == 0 ? 2 : 1))
            }
            #expect(whole.allSatisfy { $0 == Float(parts) }, "\(rate) Hz: \(whole)")
        }
    }

    /// Fails if a part sees the density grid at only a few places in its cell (ADR 0277): each
    /// part's own shifts are as even as a flock's stepped whole.
    @Test(arguments: [1, 2, 3, 4, 6, 8]) func eachPartSeesTheGridEvenly(_ parts: Int) {
        var shift = SIMD4<Float>.zero
        var seen: [SIMD4<Float>] = []
        for step in 0..<(parts * 16) {
            shift = GridSplat.shifted(shift, parts: parts)
            if step % parts == 0 { seen.append(shift) }
        }
        for axis in 0..<3 {
            let sorted = seen.map { $0[axis] }.sorted()
            let gaps = zip(sorted, sorted.dropFirst() + [sorted[0] + 1]).map { $1 - $0 }
            #expect((gaps.max() ?? 1) < 0.3, "axis \(axis): \(gaps.max() ?? 1)")
        }
    }
}
