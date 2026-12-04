import Foundation
import Testing

@testable import LaunchdService

/// The arguments each `launchctl` run was given, for the tests to read.
private final class Runs: @unchecked Sendable {
    private let lock = NSLock()
    private var runs: [[String]] = []
    var all: [[String]] { lock.withLock { runs } }
    func add(_ arguments: [String]) { lock.withLock { runs.append(arguments) } }
}

/// A service whose `launchctl` prints `output` and records what it was given.
private func service(printing output: String = "", runs: Runs = Runs()) -> LaunchdService {
    LaunchdService(label: "com.apple.rcd") { arguments in
        runs.add(arguments)
        return output
    }
}

@Test func readsTheSettingInMacOS26sListing() {
    let listing = """
        	disabled services = {
        		"com.docker.helper" => enabled
        		"com.apple.rcd" => disabled
        	}
        """
    #expect(LaunchdService.isDisabled("com.apple.rcd", in: listing) == true)
    #expect(LaunchdService.isDisabled("com.docker.helper", in: listing) == false)
}

@Test func readsTheSettingInMacOS12sListing() {
    let listing = """
        disabled services = {
        	"com.apple.Siri.agent" => true
        	"com.apple.rcd" => false
        }
        """
    #expect(LaunchdService.isDisabled("com.apple.rcd", in: listing) == false)
    #expect(LaunchdService.isDisabled("com.apple.Siri.agent", in: listing) == true)
}

@Test func aLabelWithTheSameStartIsntTheService() {
    let listing = "\t\"com.apple.rcd.helper\" => disabled\n"
    #expect(LaunchdService.isDisabled("com.apple.rcd", in: listing) == nil)
}

@Test func aServiceNotListedIsOn() throws {
    let runs = Runs()
    let rcd = service(printing: "disabled services = {\n}\n", runs: runs)
    #expect(try rcd.isDisabled() == false)
    #expect(runs.all == [["print-disabled", LaunchdService.domain]])
}

@Test func turningOffAndOnNamesTheServiceInTheLoginSession() throws {
    let runs = Runs()
    let rcd = service(runs: runs)
    try rcd.setDisabled(true)
    try rcd.setDisabled(false)
    let target = "\(LaunchdService.domain)/com.apple.rcd"
    #expect(runs.all == [["disable", target], ["enable", target]])
}

@Test func aFailingRunThrowsWithWhatItSaid() {
    let rcd = LaunchdService(label: "com.apple.rcd") { arguments in
        throw LaunchctlError(arguments: arguments, status: 1, output: "Not privileged")
    }
    #expect(throws: LaunchctlError.self) { try rcd.setDisabled(true) }
}

@Test func launchctlReadsTheLoginSession() throws {
    // Reads only: print-disabled changes nothing.
    _ = try LaunchdService.remoteControl.isDisabled()
}
