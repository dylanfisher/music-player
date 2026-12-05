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

private let plist = "/System/Library/LaunchAgents/com.apple.rcd.plist"

/// A service whose `launchctl` prints `output`, says the service is loaded or not, and records
/// what it was given.
private func service(
    printing output: String = "", loaded: Bool = true, runs: Runs = Runs()
) -> LaunchdService {
    LaunchdService(label: "com.apple.rcd", plist: plist) { arguments in
        runs.add(arguments)
        if arguments.first == "print", !loaded {
            throw LaunchctlError(
                arguments: arguments, status: LaunchdService.notLoadedStatus, output: "")
        }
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

private let target = "\(LaunchdService.domain)/com.apple.rcd"

@Test func turningOffUnloadsTheServiceFromTheLoginSession() throws {
    let runs = Runs()
    try service(loaded: true, runs: runs).setDisabled(true)
    #expect(runs.all == [["disable", target], ["print", target], ["bootout", target]])
}

@Test func turningOffAServiceNotLoadedOnlyDisablesIt() throws {
    let runs = Runs()
    try service(loaded: false, runs: runs).setDisabled(true)
    #expect(runs.all == [["disable", target], ["print", target]])
}

@Test func turningOnLoadsTheServiceAgain() throws {
    let runs = Runs()
    try service(loaded: false, runs: runs).setDisabled(false)
    #expect(
        runs.all == [
            ["enable", target], ["print", target], ["bootstrap", LaunchdService.domain, plist],
        ])
}

@Test func turningOnALoadedServiceOnlyEnablesIt() throws {
    let runs = Runs()
    try service(loaded: true, runs: runs).setDisabled(false)
    #expect(runs.all == [["enable", target], ["print", target]])
}

@Test func aFailureToReadWhetherItsLoadedThrows() {
    let rcd = LaunchdService(label: "com.apple.rcd", plist: plist) { arguments in
        guard arguments.first == "print" else { return "" }
        throw LaunchctlError(arguments: arguments, status: 1, output: "Bad request.")
    }
    #expect(throws: LaunchctlError.self) { try rcd.setDisabled(true) }
}

@Test func aFailingRunThrowsWithWhatItSaid() {
    let rcd = LaunchdService(label: "com.apple.rcd", plist: plist) { arguments in
        throw LaunchctlError(arguments: arguments, status: 1, output: "Not privileged")
    }
    #expect(throws: LaunchctlError.self) { try rcd.setDisabled(true) }
}

@Test func launchctlReadsTheLoginSession() throws {
    // Reads only: print-disabled changes nothing.
    _ = try LaunchdService.remoteControl.isDisabled()
}
