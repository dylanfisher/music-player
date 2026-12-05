import Foundation

/// The track table's column titles the user chose in place of the app's, by column name:
/// `{"communityRating": "Rating"}` (ADR 0239). A column not listed keeps its own title.
public struct ColumnTitles: SettingValue {
    public var titles: [TrackColumn: String]

    public init(_ titles: [TrackColumn: String] = [:]) { self.titles = titles }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        var titles: [TrackColumn: String] = [:]
        for (name, title) in try container.decode([String: String].self) {
            guard let column = TrackColumn(rawValue: name) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "\(name) isn't a track column")
            }
            titles[column] = title
        }
        self.titles = titles
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(
            Dictionary(uniqueKeysWithValues: titles.map { ($0.key.rawValue, $0.value) }))
    }

    public static var typeName: String { "column titles by track column name" }
    public static var kind: SettingKind { .windowState }

    public func problem() -> String? {
        for (column, title) in titles.sorted(by: { $0.key.rawValue < $1.key.rawValue })
        where title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(column.rawValue): the title is empty"
        }
        return nil
    }
}
