import Choreography
import Foundation
import LocalNetwork
import Log
import Settings

private let logger = moduleLogger()

/// Posts the visualizer's color to Home Assistant's webhook on the local network, as
/// `{"colors":[{"x":0.3,"y":0.3}],"transition":0.6}` (ADR 0608). The receiver puts the lights back
/// once the posts stop, so nothing is sent when the music or the app does.
@MainActor
final class LightsWebhook {
    typealias Post = @Sendable (LocalURL, [UInt8]) async throws -> Void

    private struct Message: Encodable {
        let colors: [LightColor]
        let transition: Double
    }

    private struct Unreachable: Error, CustomStringConvertible {
        let description: String
    }

    let address: LightsAddress
    private let endpoint: LightsAddress.Endpoint
    private let interfaces: @Sendable () throws -> [NetworkInterface]
    private let request: Post
    /// The post on its way.
    private(set) var sending: Task<Void, Never>?
    /// The last post's problem, so one that lasts is logged once.
    private var problem: String?

    /// Nil for an address that can't be used, which the settings refuse. Tests give the interfaces
    /// and take the posts.
    init?(
        _ address: LightsAddress,
        interfaces: @escaping @Sendable () throws -> [NetworkInterface] = {
            try currentInterfaces()
        },
        post: @escaping Post = { url, body in
            _ = try await LocalHTTPClient.post(
                url, fields: [(HTTPWord.contentType, HTTPWord.json)], body: body)
        }
    ) {
        guard let endpoint = address.endpoint else { return nil }
        self.address = address
        self.endpoint = endpoint
        self.interfaces = interfaces
        request = post
    }

    /// Throws when this Mac can't reach `address` now. One that can't be used at all passes, since
    /// the settings say why.
    static func check(_ address: LightsAddress) throws {
        if let problem = address.localProblem(on: LocalSubnets(try currentInterfaces())) {
            throw Unreachable(description: problem)
        }
    }

    /// Posts a color and its fade, unless the post before is still on its way.
    func send(_ next: LightTurn.Send) {
        guard sending == nil else { return }
        sending = Task {
            var failure: String?
            do {
                try await post(next)
            } catch {
                failure = "\(error)"
            }
            if let failure, failure != problem {
                logger.error("couldn't send the visualizer's color to the lights: \(failure)")
            }
            problem = failure
            sending = nil
        }
    }

    private func post(_ next: LightTurn.Send) async throws {
        let subnets = LocalSubnets(try interfaces())
        guard let interface = subnets.interface(forHost: endpoint.host) else {
            throw Unreachable(description: address.localProblem(on: subnets) ?? "no interface")
        }
        let url = try LocalURL(
            host: endpoint.host, port: endpoint.port, path: LightsAddress.path, on: interface)
        let body = try JSONEncoder().encode(
            Message(colors: [next.color], transition: next.fadeSeconds))
        try await request(url, Array(body))
    }
}
