import Foundation

/// A snapshot's values by name (ADR 0377), each name a path of stored properties as the source
/// spells them, joined with dots, an element's index in brackets.
package typealias SnapshotFields = [String: SnapshotValue]

/// One value a snapshot records (ADR 0377): a number, a flag, a word, or none. A number that
/// isn't finite is recorded as its text, "nan" or "inf", since JSON has no number for it.
package enum SnapshotValue: Codable, Equatable, Sendable {
    case number(Double)
    case flag(Bool)
    case text(String)
    case none

    package init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .none
            // Not a flag: a number or a word, tried next.
        } else if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
            // Not a number: a word, which throws if it isn't one either.
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let number): try container.encode(number)
        case .flag(let flag): try container.encode(flag)
        case .text(let text): try container.encode(text)
        case .none: try container.encodeNil()
        }
    }

    /// The deepest a value is read: past it a value is recorded by its type's name.
    static let deepest = 12

    /// Every value stored in `value`, read by reflection, so a field added to a type is
    /// recorded without a list to keep up: each under `name`, then the property's name. An
    /// enum records its case, and its payload under the case's name; an optional with nothing
    /// in it, none.
    package static func fields(of value: Any, named name: String) -> SnapshotFields {
        var fields: SnapshotFields = [:]
        add(value, name, depth: 0, to: &fields)
        return fields
    }

    private static func add(
        _ value: Any, _ name: String, depth: Int, to fields: inout SnapshotFields
    ) {
        switch value {
        case let flag as Bool:
            fields[name] = .flag(flag)
            return
        case let number as Float:
            // Its shortest decimal, 1.5023282 rather than the double nearest it.
            fields[name] = recorded(Double("\(number)") ?? Double(number))
            return
        case let number as any BinaryFloatingPoint:
            fields[name] = recorded(Double(number))
            return
        case let number as any BinaryInteger:
            fields[name] = .number(Double(number))
            return
        case let text as String:
            fields[name] = .text(text)
            return
        case let vector as any SIMD:
            for (index, element) in elements(of: vector).enumerated() {
                add(element, "\(name)[\(index)]", depth: depth + 1, to: &fields)
            }
            return
        default: break
        }
        guard depth < deepest else {
            fields[name] = .text("\(type(of: value))")
            return
        }
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            guard let some = mirror.children.first else {
                fields[name] = SnapshotValue.none
                return
            }
            add(some.value, name, depth: depth, to: &fields)
        case .enum:
            guard let payload = mirror.children.first, let label = payload.label else {
                fields[name] = .text("\(value)")
                return
            }
            fields[name] = .text(label)
            add(payload.value, joined(name, label), depth: depth + 1, to: &fields)
        case .collection, .set, .dictionary:
            for (index, child) in mirror.children.enumerated() {
                add(child.value, "\(name)[\(index)]", depth: depth + 1, to: &fields)
            }
        default:
            guard !mirror.children.isEmpty else {
                fields[name] = .text("\(value)")
                return
            }
            for (index, child) in mirror.children.enumerated() {
                add(
                    child.value, joined(name, child.label ?? ".\(index)"), depth: depth + 1,
                    to: &fields)
            }
        }
    }

    private static func elements<Vector: SIMD>(of vector: Vector) -> [Any] {
        vector.indices.map { vector[$0] }
    }

    private static func recorded(_ number: Double) -> SnapshotValue {
        number.isFinite ? .number(number) : .text("\(number)")
    }

    /// `label` under `name`: a tuple's labels, ".0" and on, already start with the dot.
    private static func joined(_ name: String, _ label: String) -> String {
        if name.isEmpty { return label.hasPrefix(".") ? String(label.dropFirst()) : label }
        return label.hasPrefix(".") ? name + label : name + "." + label
    }
}
