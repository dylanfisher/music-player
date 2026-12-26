import Choreography
import Foundation
import LocalNetwork
import Log

private let logger = moduleLogger()

/// Posts the visualizer's colors to `--visualizer-lights`'s URL, a Home Assistant webhook on the
/// local network, as `{"colors":[{"x":0.3,"y":0.3}]}`. The receiver puts the lights back once
/// the posts stop, so nothing is sent when the music or the app does.
@MainActor
final class LightsWebhook {
    struct BadURL: Error, CustomStringConvertible {
        let text: String
        var description: String {
            "\(Flag.visualizerLights.rawValue) needs an http URL at an IP address, not \(text)"
        }
    }

    private struct Message: Encodable {
        let colors: [LightColor]
    }

    private let host: IPAddress
    private let port: UInt16
    private let path: String
    private var isSending = false
    /// The last post's problem, so one that lasts is logged once.
    private var problem: String?

    init(_ text: String) throws {
        guard let parts = URLComponents(string: text), parts.scheme == "http",
            let host = parts.host.flatMap({ IPAddress($0) }),
            let port = UInt16(exactly: parts.port ?? 80), port > 0,
            parts.path.hasPrefix("/"), parts.user == nil, parts.query == nil,
            parts.fragment == nil
        else { throw BadURL(text: text) }
        (self.host, self.port, path) = (host, port, parts.percentEncodedPath)
    }

    /// Posts `colors`, unless the post before is still on its way.
    func send(_ colors: [LightColor]) {
        guard !isSending else { return }
        isSending = true
        Task {
            var failure: String?
            do {
                try await post(colors)
            } catch {
                failure = "\(error)"
            }
            if let failure, failure != problem {
                logger.error("couldn't send the visualizer's colors to the lights: \(failure)")
            }
            problem = failure
            isSending = false
        }
    }

    private func post(_ colors: [LightColor]) async throws {
        guard let interface = LocalSubnets(try currentInterfaces()).interface(forHost: host)
        else { throw OffSubnet(host: host) }
        let url = try LocalURL(host: host, port: port, path: path, on: interface)
        let body = try JSONEncoder().encode(Message(colors: colors))
        _ = try await LocalHTTPClient.post(
            url, fields: [(HTTPWord.contentType, HTTPWord.json)], body: Array(body))
    }

    private struct OffSubnet: Error, CustomStringConvertible {
        let host: IPAddress
        var description: String { "\(host) isn't on a local network this Mac is on" }
    }
}
