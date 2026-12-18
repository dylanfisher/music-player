import Choreography

/// Longer strands on the lattice and the columns (round 4, Alphawave 2:09: "exaggerate the
/// length of the strands ... a more dense center, and then long dispersed strands going off
/// the viewport"). Under the Form and Field lever a line's particles break into strands where
/// its element's waves along the line turn: its pull swells and thins and lets go in gaps, and
/// its stream changes way, every few tenths of a radius (`oneBodyElement`), and the stirring
/// current carries them off the line. The lever, `u.lines.x`, stretches those waves along
/// the line, speeds the stream along it and damps motion across it, all forces: a strand runs
/// longer before it breaks and stays thin. At 0 the kernel takes none of it.
enum StrandLength {
    /// How many times longer a line's waves run at the lever's whole, less one.
    static let stretch: Float = 3
    /// The share of the line's stream added at the lever's whole.
    static let stream: Float = 1
    /// The drag across a line at the lever's whole, per second, by the particle's nearness.
    static let drag: Float = 4

    /// The uniform's lane, `lines.x`: the director's Strand Length, 0 to 1.
    static func uniform(_ lever: Float) -> Float { min(max(lever, 0), 1) }

    /// What `oneBodyFormation` calls on a lattice's line or a column with the lever over 0.
    static let source = """
        // Strand Length (`StrandLength`): what a line's place along it, `key.z`, is divided
        // by, its stream multiplied by and its drag across raised by, at the lever `s`.
        constant float strandStretch = \(stretch);
        constant float strandStream = \(stream);
        constant float strandDrag = \(drag);

        static void strandLonger(float s, thread float3 &key, thread float &stream,
                                 thread float &drag) {
            key.z /= 1.0 + strandStretch * s;
            stream *= 1.0 + strandStream * s;
            drag += strandDrag * s;
        }

        """
}
