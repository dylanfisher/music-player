import Metal

/// Which half of a big flock's lines a frame draws anew, on a display of 90 Hz or more (ADR
/// 0606). The last pass adds the other half's as the frame before drew it, so the picture holds
/// every line, half of them where they were 8 ms ago or so. Working out, listing and adding up
/// a line is most of what drawing a particle costs. A half is every other block of the steer's
/// (`HalfSteer.block`), and the one that takes its forces in the frame is in it, so what a hit
/// moves is drawn at once.
struct LineTurns {
    /// Draws every line each frame, for the tests and the perf lane to hold the two apart.
    var isOff = false
    /// 1 or 2 for the half of the last step, 0 for the whole flock.
    private(set) var turn: UInt32 = 0
    /// The steps so far, so a half drawn in the last one can be told from an older one.
    private(set) var steps = 0

    /// The longest a half is held, in seconds: a frame late by more draws every line where it is.
    static let longest: Float = 1.0 / 50

    /// The buffer index of the turn in the lines' kernels.
    static let index = 29

    /// The particles changed places, and with them halves: some of those the held half has are in
    /// the drawn one now, and some in neither, so the next frame draws both.
    mutating func reorder() { steps += 1 }

    /// Moves on by a step of `u`, the steer's uniforms, where a big enough flock `takes` turns.
    mutating func step(_ u: FlockUniforms, takes: Bool, tick: Float?) {
        guard u.motion.x > 0 else { return }
        steps += 1
        let step = u.motion.x - u.dense.z
        guard takes, !isOff, tick ?? step < TrailTurns.longest, step < Self.longest
        else {
            turn = 0
            return
        }
        let (parts, part) = Int(u.dense.w).quotientAndRemainder(dividingBy: HalfSteer.laneParts)
        turn = parts > 0 && parts % 2 == 0 ? UInt32(part % 2) + 1 : turn == 1 ? 2 : 1
    }

    static let source = """
        // Whether particle `id`'s line is drawn anew in the frame of `turn` (`LineTurns`).
        static bool drawnAnew(uint id, uint turn) {
            return turn == 0u || id / \(HalfSteer.block)u % 2u == turn - 1u;
        }

        """
}

extension FlockRenderer {
    /// Encodes the lines of `half` of the flock (`LineTurns`) in the tiles, and the other half's too
    /// where the last frame didn't draw them, or drew them from elsewhere; gives their picture, or
    /// nil where the tiles couldn't be made.
    func encodeLines(
        _ uniforms: FlockUniforms, into lineTiles: LineTiles, scene: MTLTexture,
        range: SIMD2<UInt32>, accented: LineTiles.Accented?, carry: LineTiles.Carry?, half: UInt32,
        on commands: MTLCommandBuffer
    ) -> MTLTexture? {
        func encode(_ half: UInt32, _ carry: LineTiles.Carry?, step: Int) -> Bool {
            var lineUniforms = uniforms
            let encoded = lineTiles.encode(
                on: commands, uniforms: &lineUniforms,
                particles: (positions, velocities, previous, lights), slots: slots,
                identities: identities, count: particleCount, width: scene.width,
                height: scene.height, range: range, accented: accented, carry: carry, half: half,
                step: step, stages: tileStages("particles", commands))
            if encoded { drewCarried(carry) }
            return encoded
        }
        var carry = carry
        let step = lineTurns.steps
        let isHeld =
            half == 0
            || pose?.cut != true
                && lineTiles.holdsOther(
                    than: half, step: step, width: scene.width, height: scene.height)
        if !isHeld {
            guard encode(3 - half, carry, step: step - 1) else { return nil }
            carry = carryInTiles(uniforms, on: commands)
        } else if half > 0, let made = carry, carried.leaves(otherThan: half, made) {
            carry?.half = half
        }
        return encode(half, carry, step: step) ? lineTiles.scene : nil
    }

    /// Binds for the last pass, or a count of what it draws, the lines `tiled` and the half held, each
    /// with the light around; where the lines weren't drawn in tiles they go unread, and are `scene`.
    func setTiled(
        _ set: (_ texture: MTLTexture?, _ index: Int) -> Void, _ tiled: MTLTexture?,
        or scene: MTLTexture
    ) {
        set(tiled ?? scene, 2)
        set(lineTiles?.around ?? scene, 3)
        set(lineTiles?.held?.scene ?? scene, 4)
        set(lineTiles?.held?.around ?? scene, 5)
    }
}
