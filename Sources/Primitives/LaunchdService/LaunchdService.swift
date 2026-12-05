import Foundation

/// A launchd service in the user's login session, which `launchctl` turns off and on. Turning
/// one off lasts across logins, and needs no administrator; it also unloads the service from
/// the session, since a disabled one that's still loaded is started again on demand (ADR 0229,
/// 0230).
public struct LaunchdService: Sendable {
    /// The system's remote control service, which opens Apple Music when the Play key is
    /// pressed and no app is playing.
    public static let remoteControl = LaunchdService(
        label: "com.apple.rcd", plist: "/System/Library/LaunchAgents/com.apple.rcd.plist")

    static let launchctlPath = "/bin/launchctl"
    /// The status `launchctl print` ends with for a service that isn't loaded.
    static let notLoadedStatus: Int32 = 113

    public let label: String
    /// The service's property list, which loads it into the session again.
    public let plist: String
    /// Runs `launchctl` with the arguments and returns what it printed; throws when it fails.
    private let run: @Sendable ([String]) throws -> String

    public init(label: String, plist: String) {
        self.init(label: label, plist: plist, run: Self.launchctl)
    }

    init(label: String, plist: String, run: @escaping @Sendable ([String]) throws -> String) {
        self.label = label
        self.plist = plist
        self.run = run
    }

    /// The user's login session, as `launchctl` names it.
    static var domain: String { "gui/\(getuid())" }

    /// Whether the service is turned off.
    public func isDisabled() throws -> Bool {
        let listing = try run(["print-disabled", Self.domain])
        guard let disabled = Self.isDisabled(label, in: listing) else {
            // launchd lists only services whose setting was changed; the rest are on.
            return false
        }
        return disabled
    }

    /// Turns the service off, or back on, from now on: off unloads it from the session, and on
    /// loads it again. Neither loads or unloads a service that already is.
    public func setDisabled(_ disabled: Bool) throws {
        let target = "\(Self.domain)/\(label)"
        _ = try run([disabled ? "disable" : "enable", target])
        switch (disabled, try isLoaded()) {
        case (true, true): _ = try run(["bootout", target])
        case (false, false): _ = try run(["bootstrap", Self.domain, plist])
        default: break
        }
    }

    /// Whether the service is loaded in the login session.
    func isLoaded() throws -> Bool {
        do {
            _ = try run(["print", "\(Self.domain)/\(label)"])
            return true
        } catch let error as LaunchctlError where error.status == Self.notLoadedStatus {
            return false
        }
    }

    /// What `launchctl print-disabled` says of `label`: true for disabled, false for enabled,
    /// nil when it isn't listed. Its lines read `"com.apple.rcd" => disabled`, and on macOS 12
    /// `"com.apple.rcd" => true`.
    static func isDisabled(_ label: String, in listing: String) -> Bool? {
        for line in listing.split(separator: "\n") {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2,
                parts[0].trimmingCharacters(in: .whitespaces) == "\"\(label)\""
            else { continue }
            switch parts[1].trimmingCharacters(in: .whitespaces) {
            case "disabled", "true": return true
            case "enabled", "false": return false
            default: continue
            }
        }
        return nil
    }

    @Sendable private static func launchctl(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchctlPath, isDirectory: false)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw LaunchctlError(
                arguments: arguments, status: process.terminationStatus,
                output: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return text
    }
}

/// `launchctl` ended with a failure status.
struct LaunchctlError: Error, CustomStringConvertible {
    let arguments: [String]
    let status: Int32
    let output: String

    var description: String {
        "launchctl \(arguments.joined(separator: " ")) failed with status \(status)"
            + (output.isEmpty ? "" : ": \(output)")
    }
}
