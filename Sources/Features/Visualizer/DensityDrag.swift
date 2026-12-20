/// Density Drag (ADR 0477): a particle's top and lowest speed follow the density it reads from
/// the grid in the steer, 1 where the flock spread evenly through the sphere would be (the
/// splat's weight, `FlockUniforms.bounds.z`), so at any count a dense body moves slowly and a
/// lone particle or a thrown piece flies, slowing as it rejoins. Read by the steer
/// kernel into the factor the macro events' traits scale its speeds by; a hit's, a kick's and
/// a snare's added speed stays on top. At `FlockUniforms.densityDrag.x` 0 the factor is 1.
enum DensityDrag {
    /// The factor in a sparse cell at the lever's 1, so a lone particle passes the top speed.
    static let sparseFactor: Float = 1.5
    /// The factor in a dense cell at the lever's 1.
    static let denseFactor: Float = 0.3
    /// The density under which a cell counts as sparse, and over which it counts as dense;
    /// between them the factor falls smoothly. On generated hard music at 16k particles a
    /// tenth of the flock reads under 0.7, half under 1.2 and nine tenths under 2.3.
    static let sparseBelow: Float = 0.5
    static let denseAbove: Float = 2.5

    static let source = """
        constant float densityDragSparse = \(sparseFactor);
        constant float densityDragDense = \(denseFactor);
        constant float densityDragFrom = \(sparseBelow);
        constant float densityDragTo = \(denseAbove);

        // The factor a particle's speeds are scaled by in a cell of density `crowd`: 1 at the
        // lever's 0, so the steer's speeds are those without it.
        static float densityDragOf(float crowd, constant FlockUniforms &u) {
            float lever = u.densityDrag.x;
            if (lever <= 0.0) return 1.0;
            float dense = smoothstep(densityDragFrom, densityDragTo, crowd);
            float factor = mix(densityDragSparse, densityDragDense, dense);
            return mix(1.0, factor, lever);
        }

        """
}
