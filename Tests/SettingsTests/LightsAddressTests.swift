import Testing

@testable import LocalNetwork
@testable import Settings

@Test func theLightsAreOffAndHaveNoAddressByDefault() {
    #expect(AppSettings().visualizerLights.defaultValue == false)
    #expect(AppSettings().visualizerLightsAddress.defaultValue == nil)
}

@Test func aLightsAddressIsAWebhookAtAnIPAddress() throws {
    let home = LightsAddress(LightsAddress.example)
    #expect(home.problem() == nil)
    #expect(home.endpoint?.host == IPAddress("192.168.1.10") && home.endpoint?.port == 8123)
    let six = LightsAddress("http://[fd00::10]/api/webhook/visualizer_lights")
    #expect(six.endpoint?.host == IPAddress("fd00::10") && six.endpoint?.port == 80)
}

/// Each refusal says what is wrong, and none repeats a path, which may hold another webhook's ID.
@Test(arguments: [
    ("https://192.168.1.10/api/webhook/visualizer_lights", "isn't a plain http address"),
    ("192.168.1.10", "isn't a plain http address"), ("lights", "isn't a plain http address"),
    ("", "isn't a plain http address"),
    ("http://me@192.168.1.10/api/webhook/visualizer_lights", "isn't a plain http address"),
    ("http://nas.local:8123/api/webhook/visualizer_lights", "host names aren't taken"),
    ("http://192.168.1.10:8123/api/webhook/a1b2c3", "must end in /api/webhook/visualizer_lights"),
    ("http://192.168.1.10:8123", "must end in /api/webhook/visualizer_lights"),
])
func anAddressThatDoesntPassSaysWhy(text: String, why: String) {
    let address = LightsAddress(text)
    let problem = address.problem() ?? ""
    #expect(problem.contains(why), "\(problem)")
    #expect(!problem.contains("a1b2c3"))
    #expect(address.endpoint == nil)
}

@Test func anAddressOffThisMacsNetworksIsAProblemNowAndNotInTheFile() throws {
    let network = NetworkInterface(
        name: "en0", index: 4, address: try #require(IPAddress("192.168.1.5")), prefixLength: 24)
    let subnets = LocalSubnets([network])
    #expect(LightsAddress(LightsAddress.example).localProblem(on: subnets) == nil)
    let away = LightsAddress("http://192.168.7.10:8123" + LightsAddress.path)
    #expect(away.problem() == nil)
    #expect(away.localProblem(on: subnets)?.contains("192.168.7.10") == true)
}
