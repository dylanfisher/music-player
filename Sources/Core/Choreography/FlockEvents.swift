import simd

/// One shock as the shaders read it, all float4s like `Orb`.
package struct Shock: Equatable {
    /// xyz: where it started, w: its radius now, in world units.
    package var center: SIMD4<Float>
    /// x: the outward acceleration at its shell, y: the shell's width, z: how far it lights
    /// what it passes, 0 for a slot with no shock, which the shaders skip; w: 0, or for a
    /// kick's wave (ADR 0286) its front's speed, and then x is its amplitude (`wave`), or for a
    /// burst less its number and 1, which picks each particle's strength and way (ADR 0391).
    package var shape: SIMD4<Float>

    package static let none = Shock(center: .zero, shape: .zero)
}

/// Where a comet the director's pick sent to one side passes (`ImpactPicks`, ADR 0563).
package struct CometAside: Equatable, Sendable, CustomStringConvertible {
    /// The point it passes, from the flock's middle in body radii, its way, a unit way, zero for
    /// none, and its channel's width as a share of a whole comet's.
    package var place = SIMD3<Float>.zero
    package var way = SIMD3<Float>.zero
    package var width: Float = 1

    package init() {}

    var isNone: Bool { way == .zero }
    package var description: String {
        isNone ? "to no side" : "at \(place) way \(way) width \(width)"
    }
}

/// One comet as the shaders read it.
package struct Comet: Equatable {
    /// xyz: its head, w: its radius, in world units.
    package var head: SIMD4<Float>
    /// xyz: the unit direction it flies, w: the acceleration pushing out from its path.
    package var direction: SIMD4<Float>
    /// x: the acceleration dragging along its path, y: how far it lights what it hits, 0 for a
    /// slot with no comet, z: the length of the wake behind its head, w: how much brighter
    /// its head makes what's in it.
    package var shape: SIMD4<Float>
    /// x: how hard it turns what's near its path around the path, y: the length of the path
    /// it has flown, along which it does (ADR 0248).
    package var swirl: SIMD4<Float> = .zero

    package static let none = Comet(head: .zero, direction: .zero, shape: .zero)
}

/// What hits the flock from outside its own steering (ADR 0246): shocks, shells that leave a
/// point and widen, kicking what they pass outward; bursts, a shock from near the center with
/// a scatter that loosens the flock for a few seconds; and comets, bodies that cross the
/// volume on a straight line. Values in, values out, with no Metal or AppKit: the renderer
/// starts a shock at an orb on each rise of its onset, the window's keys and the director
/// start the rest, and the renderer turns them into the arrays the shaders read. The counts
/// are fixed, so the steer pass's cost per particle is too.
package struct FlockEvents {
    package static let shockCount = 6
    package static let cometCount = 2
    /// An onset's pulse must rise this far to count as a new onset: the analysis decays a
    /// pulse over about 0.15 s, so a retrigger soon after an onset rises less and is the same
    /// hit.
    static let minimumRise: Float = 0.5

    /// Whether a pulse that was `before` and is `now` has a new onset in it.
    static func isOnset(_ now: Float, after before: Float) -> Bool {
        now - before > minimumRise
    }

    /// The least time between two onsets' shocks of the mid group, and of the high (ADR 0403):
    /// a hat or a shaker rolling at 6 to 8 onsets a second lit a new shell on most frames'
    /// neighbours, which read as particles flickering. The kick's group has none.
    package static let minorGapSeconds: Float = 0.25
    /// A mid or high onset's shock lights what it passes by this share of what a kick's of the
    /// same size lights, so a minor shell glints where a kick's flashes; its push is the same.
    static let minorLight: Float = 0.45

    private struct RunningShock {
        var center: SIMD3<Float>
        var age: Float
        var size: Float
        /// A burst's shock reaches across the whole grid from wherever it starts.
        var isBurst: Bool
        /// A parting shock of a field takeover's kick (ADR 0257), which may only take a free
        /// slot or another parting shock's.
        var isParting = false
        /// The shock of a field takeover's bar shake, which may only take what a parting shock
        /// may.
        var isShake = false
        /// A kick's wave (ADR 0286), which may only take a free slot or another wave's.
        var isWave = false
        /// What it started with, kept while it runs (rule 3): its speed, its shell's width,
        /// its kick and its life, the seconds until it has gone its reach.
        var speed: Float = 0
        var width: Float = 0
        var kick: Float = 0
        var life: Float = 0
        /// A burst's number, which picks each particle's strength and way (ADR 0391).
        var number: UInt32 = 0
        /// The share of its light it gives what it passes: `minorLight` for a mid or high
        /// onset's, 1 for any other.
        var light: Float = 1
    }

    /// What a comet started with, kept while it runs (rule 3).
    private struct CometValues {
        var radius: Float
        var drag: Float
        var aim: Float
        var wake: Float
        var glow: Float
        var flight: Float
        var spin: Float
        var spinSeconds: Float
        var kick: Float
    }

    private struct RunningComet {
        /// The point it passes closest to the center through, in the unit ball, scaled by the
        /// aim when it's drawn.
        var aim: SIMD3<Float>
        var direction: SIMD3<Float>
        var age: Float
        var size: Float
        var values: CometValues
    }

    private var shocks = [RunningShock?](repeating: nil, count: shockCount)
    private var comets = [RunningComet?](repeating: nil, count: cometCount)
    private var burst: (age: Float, size: Float, isShake: Bool, seconds: Float)?
    /// Each event started counts, and seeds the next one's random place, so a run repeats.
    private var started: UInt32 = 0

    package init() {}
    private var lastOnsets = SIMD3<Float>.zero
    private var wasTapped = false
    /// The seconds since each group's onsets last started shocks.
    private var sinceShocks = SIMD3<Float>(repeating: .infinity)
    /// The share of its light a burst's shock gives on a flat formation shown whole, and the
    /// share it gives now, which the renderer sets each step from the shapes shown
    /// (`burstLight(on:)`): on a thin disc that light traces the arms as a flat drawing (ADR
    /// 0514). Its push, its scatter and every other event's light stay whole.
    static let flatLight: Float = 0.2
    package var burstLight: Float = 1
    /// How far a flat formation shows, 0 to 1, as Form Clarity lets it, set as `burstLight` is.
    /// There a shell that starts goes at `flatPace` of its speed and is `flatWidth` as wide, and
    /// a kick's wave is as narrow (ADR 0531): a hit's light fades over 0.35 s, so behind a front
    /// at the whole speed most of the disc was lit at once, a wash. Its kick, how long it lives
    /// and a burst's whole shock stay.
    package var flat: Float = 0
    static let flatPace: Float = 0.45
    static let flatWidth: Float = 0.6
    /// The values the last step used, which a start between steps reads.
    private var tuning = DirectedTuning(base: TuningValues(), direction: nil)

    /// Starts a shock at `center`, in world units; `size` scales its kick, its reach and,
    /// up to 1, its light. With every slot taken it replaces the one with least left.
    package mutating func startShock(at center: SIMD3<Float>, size: Float) {
        guard size > 0 else { return }
        place(started(RunningShock(center: center, age: 0, size: size, isBurst: false)))
    }

    /// Starts a burst: a shock from a point near the center that reaches the whole flock, and
    /// a scatter, `size` up to 1, that loosens the flock while it lasts.
    package mutating func startBurst(size: Float) {
        guard size > 0 else { return }
        let center = randomInBall() * tuning.float(.eventAim)
        place(
            started(
                RunningShock(center: center, age: 0, size: size, isBurst: true, number: started)))
        burst = (0, size, false, tuning.float(.burstSeconds))
    }

    /// Starts the burst of a field takeover's bar (ADR 0257), which shakes the flock but never
    /// replaces a burst the director or a drop has running, nor one starting this step: it
    /// is skipped then. A running shake of its own is restarted. Its shock takes a free slot
    /// or a takeover's own, never a shock of the director's, a drop's or an orb's; with none,
    /// only its scatter shakes the flock.
    package mutating func startShake(size: Float) {
        guard size > 0 else { return }
        if let burst, !burst.isShake { return }
        burst = (0, size, true, tuning.float(.burstSeconds))
        let center = randomInBall() * tuning.float(.eventAim)
        guard let slot = slot(own: { $0.isParting || $0.isShake }) else { return }
        shocks[slot] = started(
            RunningShock(
                center: center, age: 0, size: size, isBurst: true, isShake: true, number: started))
    }

    /// Starts a kick's wave (ADR 0286, 0292): a front from a point near the center that crosses
    /// the whole flock, carrying what it passes `waveDepth` times `size` outward, and lights the
    /// band at the front.
    /// It takes a free slot or a wave's own, never another shock's.
    package mutating func startWave(size: Float) {
        guard size > 0 else { return }
        guard let slot = slot(own: { $0.isWave }) else { return }
        shocks[slot] = started(
            RunningShock(
                center: randomInBall() * tuning.float(.eventAim), age: 0, size: min(size, 1),
                isBurst: false, isWave: true))
    }

    /// The centre of the kick's wave started this step, nil for none: where a travelling kick
    /// enters at the core (ADR 0445).
    package var newWave: SIMD3<Float>? {
        shocks.first { $0?.isWave == true && $0?.age == 0 }??.center
    }

    /// Starts a shock at a random place near the center, which parts the particles there:
    /// what a kick does inside a field takeover (ADR 0257). `size` as for `startShock`.
    /// It takes a free slot or a parting shock's, never a shock of the director's or a drop's.
    package mutating func startPart(size: Float) {
        guard size > 0 else { return }
        guard let slot = slot(own: { $0.isParting || $0.isShake }) else { return }
        shocks[slot] = started(
            RunningShock(
                center: randomInBall() * tuning.float(.eventAim), age: 0, size: size,
                isBurst: false, isParting: true))
    }

    /// A free slot, or else the shock with least left of those `own` says are the caller's
    /// kind, nil if every slot holds someone else's. A loop, so a kick allocates nothing.
    private func slot(own: (RunningShock) -> Bool) -> Int? {
        var slot: Int?
        var least = Float.infinity
        for index in shocks.indices {
            guard let shock = shocks[index] else { return index }
            guard own(shock) else { continue }
            let rest = left(shock)
            if rest < least { (slot, least) = (index, rest) }
        }
        return slot
    }

    /// Starts a comet across the volume through a point near the center, in a random
    /// direction, or on `path`, a point in the unit ball and a unit way, where the director
    /// drew it (ADR 0501), or on `aside`, which the pick among the impacts drew (ADR 0563);
    /// `size` scales its kick and, up to 1, its light.
    package mutating func startComet(
        size: Float, path: (aim: SIMD3<Float>, way: SIMD3<Float>)? = nil,
        aside: CometAside = CometAside()
    ) {
        guard size > 0 else { return }
        // The aim is a share of Event Aim, and a comet to a side passes where it was sent.
        let path =
            path
            ?? (aside.isNone
                ? nil : (aside.place / max(tuning.float(.eventAim), 0.05), aside.way))
        let values = CometValues(
            radius: tuning.float(.cometRadius) * (aside.isNone ? 1 : aside.width),
            drag: tuning.float(.cometDrag),
            aim: tuning.float(.eventAim), wake: tuning.float(.cometWake),
            glow: tuning.float(.cometGlow), flight: tuning.float(.cometSeconds),
            spin: tuning.float(.cometSpin), spinSeconds: tuning.float(.cometSpinSeconds),
            kick: tuning.float(.cometKick))
        let comet = RunningComet(
            aim: path?.aim ?? randomInBall(), direction: path?.way ?? randomDirection(), age: 0,
            size: size, values: values)
        let slot =
            comets.firstIndex { $0 == nil }
            ?? comets.indices.max { comets[$0]!.age < comets[$1]!.age }!
        comets[slot] = comet
    }

    /// A burst's light while `shapes` show: `flatLight` on a flat formation alone, 1 with none,
    /// between as one eases in or out.
    package static func burstLight(on shapes: ShapeMix) -> Float {
        flatLight + (1 - flatLight) * (1 - flatShare(of: shapes))
    }

    /// How much of `shapes` is a flat formation, 0 to 1.
    package static func flatShare(of shapes: ShapeMix) -> Float {
        min(Formation.flat.reduce(Float(0)) { $0 + shapes.weight(of: $1.shapeKind) }, 1)
    }

    /// How far the last burst's scatter still loosens the flock, from 1 at its start to 0
    /// at its end, easing out at both.
    package var scatter: Float {
        guard let burst else { return 0 }
        let x = min(burst.age / burst.seconds, 1)
        return min(burst.size, 1) * (1 - x * x * (3 - 2 * x))
    }

    /// Ages every event by `dt` with `tuning`'s values and ends those past their life.
    package mutating func advance(dt: Float, tuning: TuningValues) {
        advance(dt: dt, tuning: DirectedTuning(base: tuning, direction: nil))
    }

    /// Ages every event by `dt` with directed or panel tuning values and ends those past their life.
    package mutating func advance(dt: Float, tuning: DirectedTuning) {
        self.tuning = tuning
        for index in shocks.indices {
            guard var shock = shocks[index] else { continue }
            shock.age += dt
            shocks[index] = shock.age < shock.life ? shock : nil
        }
        for index in comets.indices {
            guard var comet = comets[index] else { continue }
            comet.age += dt
            // A comet's swirl outlasts its flight.
            let seconds = comet.values.flight + comet.values.spinSeconds
            comets[index] = comet.age < seconds ? comet : nil
        }
        if var running = burst {
            running.age += dt
            burst = running.age < running.seconds ? running : nil
        }
    }

    /// Starts a shock at each orb whose onset rose since the last call, sized by the rise
    /// times its group's share of `scales`, mid and high onsets' by the minor share too, and
    /// lit by `minorLight` of a kick's; a mid or high onset within `minorGapSeconds` of its
    /// group's last shocks starts none. A step of zero only notes the onsets, so a pause
    /// doesn't keep up a backlog of beats, and so does the first step with something tapped,
    /// where a pulse still decaying from before isn't a new onset.
    package mutating func follow(
        onsets: SIMD3<Float>, isTapped: Bool, orbs: Orbs, dt: Float,
        scales: SIMD3<Float> = SIMD3(repeating: 1)
    ) {
        defer {
            lastOnsets = isTapped ? onsets : .zero
            wasTapped = isTapped
        }
        guard dt > 0, isTapped, wasTapped else { return }
        sinceShocks += SIMD3(repeating: dt)
        for group in 0..<3 {
            let rise = onsets[group] - lastOnsets[group]
            guard Self.isOnset(onsets[group], after: lastOnsets[group]) else { continue }
            let minor = group > 0
            guard !minor || sinceShocks[group] >= Self.minorGapSeconds else { continue }
            let size = (minor ? rise * tuning.float(.minorShocks) : rise) * scales[group]
            guard size > 0 else { continue }
            sinceShocks[group] = 0
            for (index, orb) in orbs.orbs.enumerated() where orbs.onsets[index] == group {
                place(
                    started(
                        RunningShock(
                            center: orb.position, age: 0, size: size, isBurst: false,
                            light: minor ? Self.minorLight : 1)))
            }
        }
    }

    /// Writes the shocks and comets as the shaders read them into `shocks` and `comets`, one
    /// element a slot, `.none` for a slot with no event. In place, so a frame allocates
    /// nothing.
    package func write(shocks: inout [Shock], comets: inout [Comet]) {
        precondition(shocks.count == Self.shockCount && comets.count == Self.cometCount)
        for index in self.shocks.indices {
            guard let shock = self.shocks[index] else {
                shocks[index] = .none
                continue
            }
            if shock.isWave {
                shocks[index] = Self.wave(shock)
                continue
            }
            let fade = 1 - shock.age / shock.life
            let kick = shock.kick * shock.size
            // An acceleration that, over the time the shell takes to pass, adds `kick`.
            let acceleration = kick * shock.speed / (shock.width * Float.pi.squareRoot()) * fade
            let light = shock.isBurst && !shock.isShake ? burstLight : shock.light
            shocks[index] = Shock(
                center: SIMD4(shock.center, shock.speed * shock.age),
                shape: SIMD4(
                    acceleration, shock.width, min(shock.size, 1) * fade * light,
                    shock.isBurst ? -Float(shock.number % 4096 + 1) : 0))
        }
        // From outside the grid on one side to outside it on the other.
        let half = FlockSpace.gridHalfWidth
        for index in self.comets.indices {
            guard let comet = self.comets[index] else {
                comets[index] = .none
                continue
            }
            let values = comet.values
            let (radius, drag, aim, wake, glow) =
                (values.radius, values.drag, values.aim, values.wake, values.glow)
            let (flight, spin, spinSeconds) = (values.flight, values.spin, values.spinSeconds)
            let cometSpeed = 2 * half / flight
            // Past its flight only its swirl is left, fading, the head stopped outside the
            // grid.
            let flying: Float = comet.age < flight ? 1 : 0
            let flown = cometSpeed * min(comet.age, flight)
            let head = comet.aim * aim + comet.direction * (flown - half)
            let acceleration =
                values.kick * comet.size * cometSpeed
                / (radius * Float.pi.squareRoot()) * flying
            let after = max(comet.age - flight, 0) / max(spinSeconds, 1e-3)
            comets[index] = Comet(
                head: SIMD4(head, radius),
                direction: SIMD4(comet.direction, acceleration * (1 - drag)),
                shape: SIMD4(
                    acceleration * drag, min(comet.size, 1) * flying, wake,
                    glow * min(comet.size, 1) * flying),
                swirl: SIMD4(spin * min(comet.size, 1) * max(1 - after, 0), flown, 0, 0))
        }
    }

    /// How far a wave of size 1 carries what it passes, in the flock's radii.
    static let waveDepth: Float = 0.2
    /// How far a wave's front goes from its start, in the flock's radii: past the bound.
    static let waveReach: Float = 1.4
    /// How bright a wave of size 1 makes the band at its front, over its own light: a front is
    /// a band, so it may be bright there and still move the frame's light less than a beat may
    /// (ADR 0248).
    static let waveLight: Float = 1.2

    /// A wave as the shaders read it: its start and its front's radius; how far it carries
    /// what it passes, `waveDepth` times its size; its width; its light; its speed, which flags
    /// it as a wave. `FlockWaveShaders` pushes what it passes outward in the steer pass and
    /// lights the band at the front.
    private static func wave(_ shock: RunningShock) -> Shock {
        Shock(
            center: SIMD4(shock.center, shock.speed * shock.age),
            shape: SIMD4(
                waveDepth * FlockSpace.sphereRadius * shock.size, shock.width,
                waveLight * shock.size, shock.speed))
    }

    package typealias Shapes = (shocks: [Shock], comets: [Comet])

    /// The shocks and comets as the shaders read them, for the tests.
    package var shapes: Shapes {
        var shocks = [Shock](repeating: .none, count: Self.shockCount)
        var comets = [Comet](repeating: .none, count: Self.cometCount)
        write(shocks: &shocks, comets: &comets)
        return (shocks, comets)
    }

    /// `shock` with the values it starts with, the last step's: its speed, width and kick,
    /// and its life, the seconds until it has gone its reach.
    private func started(_ shock: RunningShock) -> RunningShock {
        var shock = shock
        let narrower = 1 + (Self.flatWidth - 1) * flat
        if shock.isWave {
            let radius = FlockSpace.sphereRadius
            shock.speed = tuning.float(.kickWaveSpeed) * radius
            shock.width = tuning.float(.kickWaveWidth) * radius * narrower
            // From its start, so the flock answers the kick at once, to two widths past its
            // reach, where its tail has left every particle.
            shock.life = (Self.waveReach * radius + 2 * shock.width) / shock.speed
            return shock
        }
        shock.speed = tuning.float(.shockSpeed)
        shock.width = tuning.float(.shockWidth)
        shock.kick = tuning.float(shock.isBurst ? .burstKick : .shockKick)
        let reach =
            shock.isBurst
            ? 2 * FlockSpace.gridHalfWidth : tuning.float(.shockReach) * shock.size
        // Never 0, which a faint enough hit's reach rounds to: a step reads `age / life`.
        shock.life = max(reach / shock.speed, .leastNormalMagnitude)
        if !shock.isBurst {
            shock.speed *= 1 + (Self.flatPace - 1) * flat
            shock.width *= narrower
        }
        return shock
    }

    private mutating func place(_ shock: RunningShock) {
        let slot =
            shocks.firstIndex { $0 == nil }
            ?? shocks.indices.min { left(shocks[$0]!) < left(shocks[$1]!) }!
        shocks[slot] = shock
    }

    /// What's left of a shock: its size times the share of its life to come.
    private func left(_ shock: RunningShock) -> Float {
        shock.size * (1 - shock.age / shock.life)
    }

    private mutating func random01() -> Float {
        started &+= 1
        var x = started &* 0x9E37_79B9
        x ^= x >> 16
        x &*= 0x7FEB_352D
        x ^= x >> 15
        x &*= 0x846C_A68B
        x ^= x >> 16
        return Float(x) / 4_294_967_296
    }

    private mutating func randomDirection() -> SIMD3<Float> {
        let z = random01() * 2 - 1
        let angle = random01() * 2 * .pi
        let r = (1 - z * z).squareRoot()
        return SIMD3(r * cos(angle), r * sin(angle), z)
    }

    private mutating func randomInBall() -> SIMD3<Float> {
        randomDirection() * pow(random01(), 1.0 / 3)
    }
}
