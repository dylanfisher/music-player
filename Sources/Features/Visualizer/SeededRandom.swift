/// Numbers in [0, 1) from a hash of a seed and a count, so a run from the same seed repeats
/// exactly: the director's only randomness (ADR 0246).
struct SeededRandom {
    private let seed: UInt32
    private var drawn: UInt32 = 0

    init(seed: UInt32) {
        self.seed = seed
    }

    mutating func next() -> Float {
        drawn &+= 1
        var x = (drawn &+ seed &* 0x68E3_1DA4) &* 0x9E37_79B9
        x ^= x >> 16
        x &*= 0x7FEB_352D
        x ^= x >> 15
        x &*= 0x846C_A68B
        x ^= x >> 16
        return Float(x) / 4_294_967_296
    }
}
