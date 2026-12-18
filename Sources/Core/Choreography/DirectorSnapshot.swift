/// What a snapshot records of the director at the frame drawn (ADR 0377), read from its own
/// state, as the trace is (`DirectorTrace`).
extension Director {
    /// The look on screen and the change that brought it.
    package var snapshotLook: SnapshotFields {
        SnapshotValue.fields(of: lookStatus, named: "")
    }

    /// The camera's tier's name in `snapshotCamera`, which a promoted look reads (ADR 0451).
    static let tierField = "tier"

    /// The camera's plan: the shot it landed on, the sequence running and its pattern, the
    /// row in force, the eased move, the stutter, the calm path, the tier, and what the cuts
    /// gave this frame.
    package var snapshotCamera: SnapshotFields {
        var fields = SnapshotValue.fields(of: cuts.shot, named: "shot")
        let parts: [(String, Any)] = [
            ("sequence", cuts.activeSequence as Any), ("tween", cuts.tween as Any),
            ("stutter", cuts.stutter as Any), ("calmPath", cuts.path as Any),
            (Self.tierField, cuts.tier as Any), ("move", cuts.frame),
        ]
        for (name, part) in parts {
            fields.merge(SnapshotValue.fields(of: part, named: name)) { first, _ in first }
        }
        return fields
    }

    /// The music's reading after the step that gave `direction`: the trace (the intensity,
    /// the character with its calm, the tempo, the leads and the cast), the section the plan
    /// is in, and the track's reading.
    package func snapshotReading(_ direction: Direction) -> SnapshotFields {
        var fields = SnapshotValue.fields(of: trace(direction), named: "")
        if let plan {
            let index = plan.section
            fields["section.index"] = .number(Double(index))
            if plan.map.sections.indices.contains(index) {
                fields.merge(SnapshotValue.fields(of: plan.map.sections[index], named: "section")) {
                    first, _ in first
                }
            }
            fields.merge(SnapshotValue.fields(of: plan.reading, named: "trackReading")) {
                first, _ in
                first
            }
        }
        return fields
    }
}
