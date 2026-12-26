import Foundation
import LocalNetwork

/// The address of Home Assistant's webhook that takes the visualizer's color, stored as the owner
/// wrote it: `http`, at an IP address, never a host name, which could resolve anywhere
/// (ADR 0039). It must end in the integration's fixed ID. Home Assistant answers any webhook that
/// is asked for by its ID, so another one's address would be a secret, and this isn't kept as one
/// (ADR 0608).
public struct LightsAddress: SettingValue {
    /// The webhook's path, with the ID `visualizer_lights`.
    public static let path = "/api/webhook/visualizer_lights"
    /// The form an address takes.
    public static let example = "http://192.168.1.10:8123" + path

    public struct Endpoint: Equatable, Sendable {
        public let host: IPAddress
        public let port: UInt16
    }

    public var text: String

    public init(_ text: String) { self.text = text }

    public init(from decoder: any Decoder) throws {
        text = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    public static var typeName: String { "a webhook's address" }
    public static var kind: SettingKind { .string }

    /// Where the webhook is; nil for an address that can't be used.
    public var endpoint: Endpoint? {
        guard case .success(let endpoint) = read() else { return nil }
        return endpoint
    }

    public func problem() -> String? {
        guard case .failure(let refusal) = read() else { return nil }
        return refusal.reason
    }

    /// Why this Mac can't reach the address now, on `subnets`; nil when it can. Only the settings
    /// window and the sending ask: the config file stays good on a laptop away from home.
    public func localProblem(on subnets: LocalSubnets) -> String? {
        guard let endpoint, subnets.interface(forHost: endpoint.host) == nil else { return nil }
        return "\(endpoint.host) isn't another device on a network this Mac is on"
    }

    private struct Refusal: Error { var reason: String }

    /// The reasons name the host and never the path, which may hold another webhook's ID.
    private func read() -> Result<Endpoint, Refusal> {
        let form = "it takes the form \(Self.example)"
        guard let parts = URLComponents(string: text), parts.scheme?.lowercased() == "http",
            parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
            let port = UInt16(exactly: parts.port ?? 80), port > 0
        else { return .failure(Refusal(reason: "this isn't a plain http address; \(form)")) }
        let name = parts.host?.trimmingCharacters(in: CharacterSet(charactersIn: "[]")) ?? ""
        guard let host = IPAddress(name) else {
            return .failure(
                Refusal(
                    reason: "\(name.debugDescription) isn't an IP address, and host names aren't"
                        + " taken; \(form)"))
        }
        guard parts.percentEncodedPath == Self.path else {
            return .failure(Refusal(reason: "the address must end in \(Self.path)"))
        }
        return .success(Endpoint(host: host, port: port))
    }
}
