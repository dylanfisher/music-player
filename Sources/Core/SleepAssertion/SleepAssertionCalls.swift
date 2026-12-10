import Foundation
import IOKit.pwr_mgt

/// What a `SleepAssertion` keeps from sleeping.
public enum SleepAssertionKind: Sendable, Equatable {
    /// Idle sleep of the system only: the display still sleeps, and closing the lid, choosing
    /// Sleep or a low battery still sleep the Mac (ADR 0197).
    case systemIdle
    /// Idle sleep of the display, which keeps the Mac awake too (ADR 0265).
    case displayIdle

    var ioKitType: CFString {
        switch self {
        case .systemIdle: kIOPMAssertPreventUserIdleSystemSleep as CFString
        case .displayIdle: kIOPMAssertPreventUserIdleDisplaySleep as CFString
        }
    }
}

/// The two IOKit calls behind `SleepAssertion`. Tests pass ones that record what they're asked.
public struct SleepAssertionCalls: Sendable {
    /// Takes an assertion of `kind` named `name`: its ID, or the IOReturn the create failed with.
    public var create:
        @Sendable (_ name: String, _ kind: SleepAssertionKind) ->
            Result<IOPMAssertionID, SleepAssertionFailure>
    public var release: @Sendable (IOPMAssertionID) -> IOReturn

    public init(
        create:
            @escaping @Sendable (String, SleepAssertionKind) -> Result<
                IOPMAssertionID, SleepAssertionFailure
            >,
        release: @escaping @Sendable (IOPMAssertionID) -> IOReturn
    ) {
        self.create = create
        self.release = release
    }

    public static let live = SleepAssertionCalls(
        create: { name, kind in
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(
                kind.ioKitType,
                IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &id)
            return result == kIOReturnSuccess ? .success(id) : .failure(.init(code: result))
        },
        release: { IOPMAssertionRelease($0) })
}

/// An IOKit power call that didn't succeed, by its IOReturn.
public struct SleepAssertionFailure: Error, Equatable, CustomStringConvertible {
    public let code: IOReturn

    public init(code: IOReturn) { self.code = code }

    public var description: String {
        "IOReturn " + String(format: "0x%08x", UInt32(bitPattern: code))
    }
}
