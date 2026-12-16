import Choreography

/// The focal shell's light (ADR 0417, `FocalShell`), in Metal: `u.focal` x the band's
/// strength, 0 for none; y its middle's depth from the eye; z its Gaussian's deviation; w the
/// gain that keeps the flock's total light, from the depths the count measured.
enum FlockFocalShaders {
    static let source = """
        constant float focalFloor = \(FocalShell.floor);
        constant uint focalBins = \(FocalShell.depthBins);
        constant float focalReach = \(FocalShell.depthReach);

        // The count's slab for a cell `w` from the eye, about the flock's centre's depth.
        static uint focalSlab(float w, constant FlockUniforms &u) {
            float at = ((w - u.viewProjection[3].w) / focalReach + 1.0) * 0.5;
            return min(uint(saturate(at) * float(focalBins)), focalBins - 1u);
        }

        // What a particle's light at `depth` from the eye is multiplied by: a Gaussian about
        // the band's middle over the floor, times the gain, `u.focal.x` of the way from 1.
        static float focalLight(float depth, constant FlockUniforms &u) {
            if (u.focal.x <= 0.0) return 1.0;
            float off = (depth - u.focal.y) / u.focal.z;
            float weight = focalFloor + (1.0 - focalFloor) * exp(-0.5 * off * off);
            return mix(1.0, weight * u.focal.w, u.focal.x);
        }

        """
}
