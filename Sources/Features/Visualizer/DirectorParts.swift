extension Director {
    /// The value of `rank`, counted from 0 at the lowest, in `values`. By counting, since
    /// sorting a copy would allocate on the draw path.
    static func ranked(_ rank: Int, in values: [Float]) -> Float {
        for candidate in values {
            var below = 0
            var equal = 0
            for value in values {
                if value < candidate { below += 1 } else if value == candidate { equal += 1 }
            }
            if below <= rank && rank < below + equal { return candidate }
        }
        preconditionFailure("no value of rank \(rank) in \(values.count)")
    }

    /// A value that follows its target by a share each step.
    struct Eased {
        var value: Float
        var target: Float

        init(_ value: Float) {
            self.value = value
            target = value
        }

        mutating func step(_ share: Float) { value += (target - value) * share }
    }
}
