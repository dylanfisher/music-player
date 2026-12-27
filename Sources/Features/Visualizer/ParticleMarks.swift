import Metal

/// What each particle keeps that is no part of its motion: the flash it has caught (`FlashField`),
/// its pigment (`PigmentField`) and its temper (`TemperField`), 4 bytes each, laid out as the particles lie. The sort moves
/// them with the particles (ADR 0622): by identity, each particle's was a read far from the last
/// one's on every step.
final class ParticleMarks {
    enum Kind: CaseIterable { case flash, pigment, temper, hearing }

    /// The buffer indices the sort's kernels take a mark and its spare at, and the particles moved
    /// and the most the buffers hold.
    static let (index, spareIndex, countsIndex) = (25, 26, 27)

    private let device: MTLDevice
    private let capacity: Int
    /// Each made when it is first asked for, zero: no flash, no pigment and the body's temper.
    private var held: [Kind: MTLBuffer] = [:]
    /// What a sort moves a mark into.
    private var spare: MTLBuffer?

    init(device: MTLDevice, capacity: Int) {
        (self.device, self.capacity) = (device, capacity)
    }

    /// The marks of `kind`, if any were made.
    subscript(kind: Kind) -> MTLBuffer? { held[kind] }

    /// The marks of `kind`, made if there are none; nil if the GPU couldn't.
    func make(_ kind: Kind) -> MTLBuffer? {
        if spare == nil { spare = buffer() }
        guard spare != nil else { return nil }
        if held[kind] == nil { held[kind] = buffer() }
        return held[kind]
    }

    private func buffer() -> MTLBuffer? {
        device.makeBuffer(
            length: capacity * MemoryLayout<UInt32>.stride, options: .storageModePrivate)
    }

    /// Moves each mark into the spare by `move`, which encodes the `count` particles' and is given
    /// them bound. The spare takes the mark's place, or with `back` is put back into it by that.
    func encode(
        _ encoder: MTLComputeCommandEncoder, count: Int, back: (() -> Void)? = nil, move: () -> Void
    ) {
        for kind in Kind.allCases {
            guard let mark = held[kind], let spare else { continue }
            var counts = SIMD2(UInt32(count), UInt32(capacity))
            encoder.setBytes(
                &counts, length: MemoryLayout<SIMD2<UInt32>>.size, index: Self.countsIndex)
            encoder.setBuffer(mark, offset: 0, index: Self.index)
            encoder.setBuffer(spare, offset: 0, index: Self.spareIndex)
            move()
            if let back {
                back()
            } else {
                (held[kind], self.spare) = (spare, mark)
            }
        }
    }

    static let source = """
        // Each place's mark, from the particle `sortInvert` gave the place.
        kernel void markTake(const device uint *marks [[buffer(\(index))]],
                             device uint *toMarks [[buffer(\(spareIndex))]],
                             constant uint2 &counts [[buffer(\(countsIndex))]],
                             const device uint *sources [[buffer(\(ParticleSort.sourcesIndex))]],
                             uint at [[thread_position_in_grid]]) {
            // Held inside the buffers, should the places be left from a frame that failed.
            if (at < counts.x) toMarks[at] = marks[min(sources[at], counts.y - 1u)];
        }

        // A slice's marks put back from the front of the spare in its places.
        kernel void markPut(device uint *marks [[buffer(\(index))]],
                            const device uint *fromMarks [[buffer(\(spareIndex))]],
                            constant uint2 &counts [[buffer(\(countsIndex))]],
                            constant uint2 &slice [[buffer(\(ParticleSort.sliceIndex))]],
                            uint at [[thread_position_in_grid]]) {
            if (at < counts.x) marks[sortPlace(at, slice)] = fromMarks[at];
        }

        // Each mark moved back to the index of its particle's identity.
        kernel void markRestore(const device uint *marks [[buffer(\(index))]],
                                device uint *toMarks [[buffer(\(spareIndex))]],
                                constant uint2 &counts [[buffer(\(countsIndex))]],
                                const device uint *identities
                                    [[buffer(\(ParticleSort.identitiesIndex))]],
                                uint id [[thread_position_in_grid]]) {
            if (id < counts.x) toMarks[identities[id]] = marks[id];
        }

        """
}
