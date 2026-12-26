import Metal

/// The frame's last pass, which maps the scene into its target, apart from the rest, so that a
/// frame can take its drawable once the rest is on the GPU (ADR 0524).
extension FlockRenderer {
    /// What the last pass reads of the frame `encodeScene` encoded. The trails, the look around
    /// and the orbs are the renderer's own still, so the pass goes before its next step.
    struct Tone {
        var uniforms: FlockUniforms
        /// The uniforms the flock was stepped with, which another display's view is made from
        /// (ADR 0533).
        var stepped: FlockUniforms
        var scene: MTLTexture
        /// The particles' scene, nil when they weren't drawn in tiles.
        var tiled: MTLTexture?
        var accented: FlockAccentPipelines.Built?
    }

    /// Encodes the last pass of the frame `tone` is of into `target`, of the size it was made
    /// for, and into `secondTone`'s.
    func encodeTone(_ tone: Tone, into target: MTLTexture, on commands: MTLCommandBuffer) {
        var tone = tone
        tone.uniforms.ceiling.z = extraRoom(tone.uniforms)
        pass("tone", commands) { encode(tone, into: target, on: $0) }
        guard let (second, headroom) = secondTone else { return }
        var again = tone
        again.uniforms.tone = Self.secondTone(
            tone.uniforms.tone, headroom: headroom, share: tuning.float(.knee))
        again.uniforms.ceiling.z = extraRoom(again.uniforms)
        encode(again, into: second, on: commands)
    }

    private func encode(_ tone: Tone, into target: MTLTexture, on commands: MTLCommandBuffer) {
        // The tiles nothing lights are left the black the target is cleared to.
        let darks =
            tonesByTile && tone.tiled != nil && tone.uniforms.raster.y < 0.5
            ? lineTiles?.bare : nil
        tonePass.colorAttachments[0].texture = target
        tonePass.colorAttachments[0].loadAction = darks == nil ? .dontCare : .clear
        defer { tonePass.colorAttachments[0].texture = nil }
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: tonePass) else { return }
        let accented = Self.accentTone(tone.uniforms, tone.accented)
        encoder.setFragmentTexture(tone.scene, index: 0)
        encoder.setFragmentTexture(slowTrails ?? tone.scene, index: 1)
        var toned = tone.uniforms
        setOrbReaches(encoder.setFragmentBytes, &toned, index: 5)
        encoder.setFragmentBytes(&toned, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        setOrbs(encoder.setFragmentBytes, index: 1)
        setTiled(encoder.setFragmentTexture, tone.tiled, or: tone.scene)
        encoder.setFragmentBuffer(trailRaster ?? positions, offset: 0, index: 3)
        encoder.setFragmentBuffer(trailTiles?.bare ?? positions, offset: 0, index: 7)
        if let darks {
            setOrbReaches(encoder.setVertexBytes, &toned, index: 5)
            encoder.setVertexBytes(&toned, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            setOrbs(encoder.setVertexBytes, index: 1)
            encoder.setVertexBuffer(darks, offset: 0, index: 6)
            encoder.setVertexBuffer(lineTiles?.held?.bare ?? darks, offset: 0, index: 8)
            encoder.setVertexBuffer(trailTiles?.bare ?? positions, offset: 0, index: 7)
            let pipelines = accented?.tiledTone ?? pipelines.tiledTonePipeline
            for (index, pipeline) in [pipelines.whole, pipelines.plain].enumerated() {
                var plain = UInt32(index)
                encoder.setRenderPipelineState(pipeline)
                encoder.setVertexBytes(&plain, length: 4, index: 9)
                encoder.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                    instanceCount: LineTiles.tiles(width: target.width, height: target.height))
            }
        } else {
            encoder.setRenderPipelineState(accented?.tone ?? tonePipeline)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
    }
}
