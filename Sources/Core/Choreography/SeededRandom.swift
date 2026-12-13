/// Numbers in [0, 1) from a hash of a seed and a count, so a run from the same seed repeats
/// exactly: the director's only randomness (ADR 0246).
package struct SeededRandom {
    private let seed: UInt32
    private var drawn: UInt32 = 0

    package init(seed: UInt32) {
        self.seed = seed
    }

    package mutating func next() -> Float {
        drawn &+= 1
        var x = (drawn &+ seed &* 0x68E3_1DA4) &* 0x9E37_79B9
        x ^= x >> 16
        x &*= 0x7FEB_352D
        x ^= x >> 15
        x &*= 0x846C_A68B
        x ^= x >> 16
        return Float(x) / 4_294_967_296
    }

    /// A pick from `choices`, never `avoiding` or `alsoAvoiding`.
    package mutating func pick<Choice: Equatable>(
        from choices: [Choice], avoiding: Choice?, _ alsoAvoiding: Choice? = nil
    ) -> Choice {
        let allowed = choices.indices.reduce(0) { count, index in
            choices[index] == avoiding || choices[index] == alsoAvoiding ? count : count + 1
        }
        var left = min(Int(next() * Float(allowed)), allowed - 1)
        for choice in choices where choice != avoiding && choice != alsoAvoiding {
            if left == 0 { return choice }
            left -= 1
        }
        preconditionFailure("nothing left to pick from \(choices.count) choices")
    }
}
