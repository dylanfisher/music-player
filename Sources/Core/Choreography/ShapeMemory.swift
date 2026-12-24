import Foundation
import simd

/// What hits on the flock leave in it (ADR 0551), a property of it on any track and no count of
/// anything: a hit may leave a dent, a tear or a piece pulled loose, by its size and by chance,
/// and often leaves nothing. Each mark heals at a pace of its own, drawn, and drifts round the
/// shape as it does. A later hit may deepen one, close it or turn a tear into a loose piece. The
/// more there is, the less is added and the sooner all of it heals, so the shape is never
/// covered in them. Values in, values out; the pushes are the renderer's
/// (`ShapeMemoryShaders`).
struct ShapeMemory {
    /// How much is remembered at most: the marks at once, and their depths together past which
    /// all heal faster.
    static let most = 4
    static let enough: Float = 1.2
    static let crowded: Float = 4
    /// The chance a whole hit leaves a mark, and one meets a mark that is there.
    static let leaves: Float = 0.52
    static let meets: Float = 0.36
    /// A hit under the first leaves nothing, and over the second is whole.
    static let sizes: ClosedRange<Float> = 0.12...0.9
    /// The size of a comet, and of a whole kick, many of which come.
    static let comet: Float = 0.4
    static let kick: Float = 0.2
    /// The seconds a mark heals to a third over.
    static let heals: ClosedRange<Float> = 7...36
    /// The seconds it opens over, and in calm music, and a closed one closes over.
    static let opens: Float = 0.25
    static let calmOpens: Float = 1.6
    static let closes: Float = 1.2
    /// The seconds what is left takes to go once another look comes.
    static let leftSeconds: Float = 5
    private static let salt: UInt32 = 0x0551_3A2C

    /// A hit now: its size, 0 for none, and the way it goes, on the camera's frame, nil to draw.
    struct Hit {
        var size: Float = 0
        var way: SIMD3<Float>?
    }

    private(set) var frame = ShapeMemoryFrame()
    /// What each mark's depth goes toward, and the seconds it heals over.
    private var aims = [Float](repeating: 0, count: most)
    private var healing = [Float](repeating: 1, count: most)
    private var random = SeededRandom(seed: salt)
    private var formation: Formation?

    mutating func startTrack(seed: UInt32) {
        // What the last track left goes on healing.
        random = SeededRandom(seed: seed ^ Self.salt)
    }

    private mutating func within(_ range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    /// Steps `dt` under a `hit` on a flock that is `open`, 0 where something else holds it, in a
    /// `formation` that goes round by `spin` radians a second, in music as `calm` as this.
    /// Returns what a hit did, for the log.
    mutating func step(
        _ hit: Hit, formation: Formation, open: Float, spin: Float, calm: Float, dt: Float
    ) -> String? {
        guard dt > 0 else { return nil }
        if formation != self.formation {
            if self.formation != nil {
                for index in healing.indices {
                    healing[index] = min(healing[index], Self.leftSeconds)
                }
            }
            self.formation = formation
        }
        let said = hit.size > 0 && open > 0.5 ? take(hit, calm: calm) : nil
        let crowd = max(aims.reduce(0, +) - Self.enough, 0)
        for index in aims.indices where aims[index] > 0 || frame.marks[index].depth > 0 {
            var mark = frame.marks[index]
            aims[index] -=
                aims[index] * SongCues.share(dt, healing[index] / (1 + Self.crowded * crowd))
            if aims[index] < 0.04 { aims[index] = 0 }
            mark.before = mark.depth
            let aim = aims[index] * min(max(open, 0), 1)
            let seconds =
                aim > mark.depth ? Self.opens + (Self.calmOpens - Self.opens) * calm : Self.closes
            mark.depth += (aim - mark.depth) * SongCues.share(dt, seconds)
            mark.seconds += dt
            mark.turned += (mark.drift + 0.5 * spin) * dt
            // A piece pulled loose goes out and comes back as it heals.
            if mark.kind == .piece {
                mark.out += (0.75 * mark.depth.squareRoot() - mark.out) * SongCues.share(dt, 2.5)
            }
            if aims[index] == 0, mark.depth < 0.005 { mark = ShapeMemoryFrame.Mark() }
            frame.marks[index] = mark
        }
        return said
    }

    private mutating func take(_ hit: Hit, calm: Float) -> String? {
        let size = TrackCharacter.smooth(hit.size, Self.sizes) * (1 - 0.5 * calm)
        // Drawn whether they are needed or not, so one hit's outcome doesn't move the next's.
        let (meets, leaves, does) = (random.next(), random.next(), random.next())
        let room = 1 - min(aims.reduce(0, +) / Float(Self.most - 1), 1)
        let there = aims.indices.filter { aims[$0] > 0.05 }
        if !there.isEmpty, meets < Self.meets * size {
            let index = there[min(Int(random.next() * Float(there.count)), there.count - 1)]
            if does < 0.4 {
                healing[index] = min(healing[index], within(1...3))
                return "a \(frame.marks[index].kind) closes"
            }
            aims[index] = min(aims[index] + (0.25 + 0.4 * random.next()) * size * room, 1)
            if frame.marks[index].kind == .tear, does > 0.75 {
                (frame.marks[index].kind, frame.marks[index].out) = (.piece, 0)
                frame.marks[index].radius *= 0.55
                return "a tear comes loose"
            }
            return "a \(frame.marks[index].kind) deepens"
        }
        guard leaves < Self.leaves * size * room,
            let slot = aims.indices.first(where: {
                aims[$0] == 0 && frame.marks[$0].depth < 0.02
            })
        else { return nil }
        let kind: ShapeMemoryFrame.Kind = does < 0.42 ? .dent : does < 0.76 ? .tear : .piece
        frame.marks[slot] = made(kind, by: hit, size: size)
        aims[slot] = min((0.5 + 0.5 * size) * (0.75 + 0.4 * random.next()), 1)
        // Many heal soon and a few stay long.
        let long = random.next()
        healing[slot] =
            Self.heals.lowerBound * pow(Self.heals.upperBound / Self.heals.lowerBound, long)
        return "leaves a \(kind), \(Int(healing[slot])) s"
    }

    private mutating func made(
        _ kind: ShapeMemoryFrame.Kind, by hit: Hit, size: Float
    ) -> ShapeMemoryFrame.Mark {
        // Where the hit comes from, near enough, or anywhere, mostly to a side that shows.
        let angle = 2 * Float.pi * random.next()
        let depth = 1.1 * random.next() - 0.45
        let across = (1 - depth * depth).squareRoot()
        var side = SIMD3(across * cos(angle), across * sin(angle), depth)
        if let way = hit.way { side = simd_normalize(0.6 * side - way) }
        var mark = ShapeMemoryFrame.Mark()
        mark.kind = kind
        mark.seed = Float(Int(random.next() * 4095) + 1)
        mark.drift = (random.next() - 0.5) * 0.14
        // A tear runs along the way out, so it opens to the edge, tilted.
        let tilt = SIMD3(random.next() - 0.5, random.next() - 0.5, random.next() - 0.5)
        let along = simd_cross(side, SIMD3(-sin(angle + 1.2), cos(angle + 1.2), 0.35) + tilt)
        mark.way =
            kind == .tear && simd_length(along) > 0.05 ? simd_normalize(along) : side
        switch kind {
        case .dent:
            mark.radius = within(0.3...0.5) * (0.75 + 0.35 * size)
            mark.place = within(0.55...0.85) * side
        case .tear:
            mark.radius = within(0.55...0.95)
            mark.place = within(0.25...0.6) * side
        case .piece:
            mark.radius = within(0.2...0.34)
            mark.place = within(0.45...0.7) * side
        }
        return mark
    }
}

/// What the renderer takes of the flock's marks each frame (`ShapeMemory`).
package struct ShapeMemoryFrame: Equatable, Sendable, CustomStringConvertible {
    package enum Kind: Int, Sendable { case dent, tear, piece }

    package struct Mark: Equatable, Sendable {
        package var kind = Kind.dent
        /// Its middle from the body's, in body radii, and the way it faces or a tear parts, a
        /// unit: on the camera's frame as it was made.
        package var place = SIMD3<Float>.zero
        package var way = SIMD3<Float>(1, 0, 0)
        package var radius: Float = 0
        /// How deep it is now and a step before, 0 to 1.
        package var depth: Float = 0
        package var before: Float = 0
        /// How far it has turned round the formations' axis, and a loose piece has gone out.
        package var turned: Float = 0
        package var out: Float = 0
        package var seed: Float = 0
        var drift: Float = 0
        var seconds: Float = 0
    }

    package var marks = [Mark](repeating: Mark(), count: ShapeMemory.most)

    package init() {}

    package var amount: Float { marks.map(\.depth).max() ?? 0 }
    package var description: String {
        let there = marks.filter { $0.depth > 0 }
        return there.isEmpty
            ? "no marks" : there.map { "\($0.kind) \($0.depth)" }.joined(separator: " ")
    }
}

extension Director {
    /// Steps what the flock remembers (`ShapeMemory`) on what hits it this frame.
    @inline(never) mutating func stepShapeMemory(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let lever = min(base.float(.shapeMemory), 1)
        guard lever > 0 else {
            if dropMoves.memory.frame != ShapeMemoryFrame() { dropMoves.memory = ShapeMemory() }
            return
        }
        var hit = ShapeMemory.Hit()
        if direction.burst > 0 {
            hit.size = direction.burst / max(base.float(.directorBurst), 0.1)
            if direction.dropAct.amount > 0 { hit.way = direction.dropAct.way }
        } else if direction.comet > 0 {
            hit.size = ShapeMemory.comet
        } else if direction.kickWave > 0 {
            hit.size = ShapeMemory.kick * min(direction.kickWave, 1)
            if direction.hitTravel.out > 0 { hit.way = -direction.hitTravel.way }
        }
        let said = dropMoves.memory.step(
            hit, formation: looks.look.formation,
            open: isIdle ? 0 : lever * (1 - min(max(heldShare(direction), 0), 1)),
            spin: direction.momentum.spin, calm: shown.calm, dt: dt)
        if let said { note("the shape: \(said)") }
        direction.shapeMemory = dropMoves.memory.frame
    }
}
