import Choreography

/// One value a snapshot recorded beside the same value from its render (ADR 0410): what the
/// director directed at the owner's frame and at the render's still, by the names the snapshot
/// records them under, and whether they differ by more than `tolerance`. A render that draws a
/// different flock from the owner's at the same look, seed and pose shows here which of the
/// director's values its history changed.
struct DirectedDifference: Equatable {
    var name: String
    /// Nil where one side doesn't record the name.
    var snapshot: SnapshotValue?
    var render: SnapshotValue?

    /// Two numbers differ past this share of the larger of their sizes and 1: 0.1 apart for
    /// the values between 0 and 1 most of the director's are, a tenth for larger ones.
    static let tolerance = 0.1

    var differs: Bool { Self.differ(snapshot, render) }

    static func differ(_ a: SnapshotValue?, _ b: SnapshotValue?) -> Bool {
        guard case .number(let x) = a, case .number(let y) = b else { return a != b }
        return abs(x - y) > tolerance * max(abs(x), abs(y), 1)
    }

    /// Every name either side records, in name order.
    static func rows(snapshot: SnapshotFields, render: SnapshotFields) -> [DirectedDifference] {
        Set(snapshot.keys).union(render.keys).sorted().map {
            DirectedDifference(name: $0, snapshot: snapshot[$0], render: render[$0])
        }
    }

    static let header = "name\tsnapshot\trender\tdiffers"

    /// A line of the table: the name, both values and a mark where they differ.
    var line: String {
        [name, Self.text(snapshot), Self.text(render), differs ? "*" : ""].joined(
            separator: "\t")
    }

    /// A value as the table writes it: "-" where the side doesn't record the name, nothing
    /// where it records it as none.
    static func text(_ value: SnapshotValue?) -> String {
        switch value {
        case nil: "-"
        case .number(let number)?: "\(number)"
        case .flag(let flag)?: "\(flag)"
        case .text(let text)?: text
        case SnapshotValue.none?: ""
        }
    }
}
