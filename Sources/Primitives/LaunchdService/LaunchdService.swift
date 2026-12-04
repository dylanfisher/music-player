import Foundation

/// A launchd service in the user's login session, which `launchctl` turns off and on. Turning
/// one off lasts across logins, and needs no administrator; it takes effect at the next login,
/// since a system service can't be stopped from outside (ADR 0229).
public struct LaunchdService: Sendable {
    /// The system's remote control service, which opens Apple Music when the Play key is
    /// pressed and no app is playing.
    public static let remoteControl = LaunchdService(label: "com.apple.rcd")

    static let launchctlPath = "/bin/launchctl"

    public let label: String
    /// Runs `launchctl` with the arguments and returns what it printed; throws when it fails.
    private let run: @Sendable ([String]) throws -> String

    public init(label: String) {
        self.init(label: label, run: Self.launchctl)
    }

    init(label: String, run: @escaping @Sendable ([String]) throws -> String) {
        self.label = label
        self.run = run
    }

    /// The user's login session, as `launchctl` names it.
    static var domain: String { "gui/\(getuid())" }

    /// Whether the service is turned off for the next login.
    public func isDisabled() throws -> Bool {
        let listing = try run(["print-disabled", Self.domain])
        guard let disabled = Self.isDisabled(label, in: listing) else {
            // launchd lists only services whose setting was changed; the rest are on.
            return false
        }
        return disabled
    }

    /// Turns the service off, or back on, from the next login.
    public func setDisabled(_ disabled: Bool) throws {
        _ = try run([disabled ? "disable" : "enable", "\(Self.domain)/\(label)"])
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
