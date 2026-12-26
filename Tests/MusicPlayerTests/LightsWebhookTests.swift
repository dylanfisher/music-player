import Choreography
import Foundation
import Settings
import Testing

@testable import LocalNetwork
@testable import MusicPlayer

/// What a webhook posted, to a stand-in for Home Assistant.
private actor StandIn {
    private(set) var posts: [(url: String, body: String)] = []
    func take(_ url: LocalURL, _ body: [UInt8]) {
        posts.append((url.description, String(decoding: body, as: UTF8.self)))
    }
}

@MainActor
@Test func theWebhookPostsTheColorOnTheLocalNetworkAlone() async throws {
    let standIn = StandIn()
    let network = NetworkInterface(
        name: "en0", index: 4, address: try #require(IPAddress("192.168.1.5")), prefixLength: 24)
    func webhook(_ text: String) -> LightsWebhook? {
        LightsWebhook(
            LightsAddress(text), interfaces: { [network] },
            post: { await standIn.take($0, $1) })
    }
    var turn = LightTurn()
    let red = try #require(LightColor(SIMD3(1, 0, 0)))
    let taken = turn.take(red, at: 0)
    let color = try #require(taken)
    let home = try #require(webhook(LightsAddress.example))
    home.send(color)
    // The one before is still on its way, so this one isn't sent.
    home.send(color)
    await home.sending?.value
    let away = try #require(webhook("http://192.168.7.10:8123" + LightsAddress.path))
    away.send(color)
    await away.sending?.value

    let posts = await standIn.posts
    #expect(posts.map(\.url) == [LightsAddress.example])
    let body = try #require(posts.first?.body)
    let message = try #require(
        JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])
    let colors = try #require(message["colors"] as? [[String: Double]])
    #expect(abs((colors.first?["x"] ?? 0) - 0.68) < 0.001 && colors.count == 1)
    #expect(message["transition"] as? Double == 0.6)
    #expect(webhook("http://nas.local/api/webhook/visualizer_lights") == nil)
}
