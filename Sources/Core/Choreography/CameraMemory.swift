/// What the camera remembers of a section's first showing (plan entry 4x, ADR 0583). The owner:
/// "camera memory should also be a potential option, but not a rule". Where a section returns, it may
/// take its earlier moves again, as they were, nearer, mirrored or slower, or do something new. How
/// much a track remembers is drawn for it, and is nothing for three in ten. Laid with the camera's
/// plan (`CameraPlan.lay`), so it is the same for the same map and seed.
struct CameraMemory {
    /// What a return does with its first showing.
    enum Recall: String, CaseIterable, Sendable {
        case new, same, nearer, mirrored, slower
    }

    /// Where the track is: the section, and for a return the one it goes back to and what it does
    /// with it.
    struct Visit: Equatable {
        var section: Int
        var root: Int?
        var recall = Recall.new
    }

    static let salt: UInt32 = 0x0583_4E30
    /// The log's words for a move brought back, before how.
    static let note = "camera brings back: "
    /// A track remembers by 1.4 times a draw less this.
    static let forgets: Float = 0.4
    /// How often each way of bringing a showing back is drawn, against the others.
    static let weights: [(Recall, Float)] = [
        (.same, 0.3), (.nearer, 0.25), (.mirrored, 0.25), (.slower, 0.2),
    ]
    /// The moves kept of a showing, the share of the distance a nearer one ends at, the nearest it
    /// comes, and how many times as long a slower one takes.
    static let kept = 6
    static let nearer: Float = 0.8
    static let nearest: Float = 0.6
    static let slower: Float = 1.6

    private struct Showing {
        var moves: [CameraCourse.Move] = []
        var rare: CameraRare.Kind?
    }

    private var showings: [Int: Showing] = [:]
    private(set) var visit: Visit?
    private var next = 0
    private var rareDue = false
    /// What the last destination was brought back as, nil for a new one, and how many were.
    private(set) var last: Recall?
    private(set) var count = 0
    /// What was brought back this step, for the log.
    var brought: Recall?

    /// How much a track whose streams start at `seed` remembers, 0 to 1.
    static func remembers(_ seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ salt)
        return max((1 + forgets) * random.next() - forgets, 0)
    }

    /// What a return from the stream `seed` does, on a track that `remembers` so much.
    static func recall(_ seed: UInt32, remembers: Float) -> Recall {
        var random = SeededRandom(seed: seed ^ salt &+ 1)
        guard random.next() < remembers else { return .new }
        var left = random.next() * weights.reduce(0) { $0 + $1.1 }
        for (recall, weight) in weights {
            left -= weight
            if left < 0 { return recall }
        }
        return .same
    }

    /// The track is at `visit`, nil with no map or with the memory off.
    mutating func enter(_ visit: Visit?) {
        guard visit != self.visit else { return }
        self.visit = visit
        (next, last, rareDue) = (0, nil, visit?.recall != .new)
        if let visit { showings[visit.section] = Showing() }
    }

    private var root: Showing? {
        guard let visit, visit.recall != .new else { return nil }
        return visit.root.flatMap { showings[$0] }
    }

    /// The next move to bring back, changed as the return changes it; nil for none.
    mutating func take() -> CameraCourse.Move? {
        last = nil
        guard let root, let recall = visit?.recall, next < root.moves.count else { return nil }
        var move = root.moves[next]
        next += 1
        count += 1
        (last, brought) = (recall, recall)
        if recall == .mirrored { move.turn = -move.turn }
        if recall == .nearer { move.distance = max(move.distance * Self.nearer, Self.nearest) }
        return move
    }

    /// The rare move the first showing had, once a return.
    mutating func takeRare() -> CameraRare.Kind? {
        guard rareDue else { return nil }
        rareDue = false
        return root?.rare
    }

    mutating func noted(_ move: CameraCourse.Move) {
        guard let section = visit?.section,
            showings[section, default: Showing()].moves.count < Self.kept
        else { return }
        showings[section, default: Showing()].moves.append(move)
    }

    mutating func noted(_ kind: CameraRare.Kind) {
        guard let section = visit?.section else { return }
        showings[section, default: Showing()].rare = kind
    }

    /// What an eased move's seconds are multiplied by.
    var lengthens: Float { last == .slower ? Self.slower : 1 }
}

extension CameraCuts {
    /// The one of `places` nearest to where the next remembered move goes, for a cut or an unhurried
    /// move of `seconds`; nil with none to bring back.
    mutating func recalled(_ places: [CameraCourse.Place], over seconds: Float?) -> Int? {
        guard seconds.map({ $0 >= CameraPace.most }) ?? true, let move = memory.take() else {
            return nil
        }
        let to = CameraCourse.Place(
            angle: frame.angle + move.turn, elevation: move.elevation, distance: move.distance)
        return places.indices.min {
            places[$0].isFar(from: to) < places[$1].isFar(from: to)
        }
    }
}
