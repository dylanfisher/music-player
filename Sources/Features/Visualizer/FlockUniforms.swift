import simd

/// What every flock shader reads each frame, passed with `setBytes`. `FlockShaders` declares
/// the same struct; every field is a float4 or a float4x4, so Swift and Metal lay it out alike
/// with no padding to keep in step.
struct FlockUniforms {
    /// x: cells per side, y: slices per atlas row, z: the grid's half width in world units,
    /// w: particles.
    var grid: SIMD4<Float>
    /// x: alignment, y: the density force, z: the density the flock settles at, w: the flow
    /// field's pull.
    var steer: SIMD4<Float>
    /// x: the step in seconds, y: the top speed, z: the lowest speed, w: seconds since the
    /// start, which moves the flow field.
    var motion: SIMD4<Float>
    /// x: the bounding sphere's radius, y: its pull, z: what one particle adds to its cell,
    /// w: the flow field's speed.
    var bounds: SIMD4<Float>
    var viewProjection: simd_float4x4
    /// x: one particle's brightness, y: its point size in pixels, z and w: the distances
    /// over which it fades from full to a fifth.
    var look: SIMD4<Float>
    /// rgb: the particles' color in linear light.
    var tint: SIMD4<Float>
    /// x: the screen's headroom, y: the knee below which light passes unchanged.
    var tone: SIMD4<Float>
}
