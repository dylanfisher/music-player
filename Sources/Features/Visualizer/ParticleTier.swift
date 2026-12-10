import Choreography
import IOKit
import Log
import Metal

private let logger = moduleLogger()

extension ParticleTier {
    /// The Apple GPU family generations Metal names, newest first: 10 is the M5's, 9 the M3's
    /// and M4's, 8 the M2's, 7 the M1's. 10 is asked by its raw value, which an older SDK lacks.
    private static let families: [(generation: Int, family: MTLGPUFamily?)] = [
        (10, MTLGPUFamily(rawValue: 1010)), (9, .apple9), (8, .apple8), (7, .apple7),
    ]

    static func count(for device: MTLDevice) -> Int {
        // Intel integrated GPUs report unified memory too, so this keys on the Apple GPU
        // families, which only Apple silicon supports on a Mac.
        guard device.supportsFamily(.apple1) else { return otherGPU }
        let generation =
            families.first { $0.family.map(device.supportsFamily) == true }?.generation ?? 7
        let cores = gpuCores()
        if cores == nil {
            logger.notice("the GPU's core count is unreadable; taking \(unknownCores) cores")
        }
        return count(generation: generation, cores: cores)
    }

    /// The Apple GPU's core count, from the IORegistry, nil when it doesn't say.
    static func gpuCores() -> Int? {
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault, IOServiceMatching("AGXAccelerator"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(
            service, "gpu-core-count" as CFString, kCFAllocatorDefault, 0)
        return value?.takeRetainedValue() as? Int
    }
}
