import Accelerate

/// Keeps what sits in the centre of a stereo spectrum, bin by bin, for the voice's cues (99w3,
/// ADR 0320). A bin's centre index is Avendano's: twice the geometric mean of the channels'
/// powers over their sum, 1 for a bin as loud in both channels, 0 for one in one channel alone.
/// Each bin's mid and side powers are weighted by the index from `edges`, soft, so an
/// instrument panned hard leaves the voice's bins as they were. The index reads levels only: a
/// wide bed of unrelated sounds at one level is all centre to it, and the detector's own centre
/// cue, the band's side power against its mid, still answers for that. Buffers are made once.
final class CentreMask {
    /// The centre index under which a bin is dropped and over which it is kept whole: a source
    /// panned 80 to 20 has 0.47, one panned 60 to 40 0.92.
    static let edges: (low: Float, high: Float) = (0.5, 0.9)

    private var weight: [Float]
    private var sum: [Float]
    private(set) var mid: [Float]
    private(set) var side: [Float]

    init(bins: Int) {
        weight = [Float](repeating: 0, count: bins)
        sum = [Float](repeating: 0, count: bins)
        mid = [Float](repeating: 0, count: bins)
        side = [Float](repeating: 0, count: bins)
    }

    /// Weighs `midPower` and `sidePower` into `mid` and `side` by the index of `leftPower` and
    /// `rightPower`, each `bins` long.
    func apply(midPower: [Float], sidePower: [Float], leftPower: [Float], rightPower: [Float]) {
        let count = vDSP_Length(weight.count)
        vDSP_vmul(leftPower, 1, rightPower, 1, &weight, 1, count)
        var length = Int32(weight.count)
        vvsqrtf(&weight, weight, &length)
        vDSP_vadd(leftPower, 1, rightPower, 1, &sum, 1, count)
        // Half the sum, so the index is the root over it; never 0, for a silent bin.
        var half: Float = 0.5
        var tiny: Float = 1e-30
        vDSP_vsmsa(sum, 1, &half, &tiny, &sum, 1, count)
        vDSP_vdiv(sum, 1, weight, 1, &weight, 1, count)
        for bin in weight.indices {
            weight[bin] = smoothstep(Self.edges.low, Self.edges.high, weight[bin])
        }
        vDSP_vmul(midPower, 1, weight, 1, &mid, 1, count)
        vDSP_vmul(sidePower, 1, weight, 1, &side, 1, count)
    }

}
