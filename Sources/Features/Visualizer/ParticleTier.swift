import IOKit
import Metal

/// How many particles a Mac draws when the panel's Particles is Device tier (ADR 0248). A count
/// picked in the panel is drawn as picked; this is only the default. Apple silicon scales with
/// its GPU's cores and generation, from 1,000,000 on a base M1; any other GPU, such as the 2015
/// MacBook Pro's Iris, keeps 150,000.
enum ParticleTier {
    static let otherGPU = 150_000
    static let appleBase = 1_000_000
    /// The base M1's GPU cores, which draw `appleBase`.
    static let baseCores = 8
    static let most = 5_000_000

    /// The Apple GPU family generations Metal names, newest first: 10 is the M5's, 9 the M3's
    /// and M4's, 8 the M2's, 7 the M1's. 10 is asked by its raw value, which an older SDK lacks.
    private static let families: [(generation: Int, family: MTLGPUFamily?)] = [
        (10, MTLGPUFamily(rawValue: 1010)), (9, .apple9), (8, .apple8), (7, .apple7),
    ]

    /// How much faster than an M1's a core of each generation draws the flock, from the
    /// clips: an M1 Max draws 1M at 1920×1080 in 5.4 ms; an M5 Max drew 1.25M at 5120×2880
    /// in 6.15 ms.
    private static func speed(generation: Int) -> Double {
        switch generation {
        case ...7: 1
        case 8: 1.15
        case 9: 1.5
        default: 2
        }
    }

    /// The default for an Apple GPU of `generation` with `cores`, nil when not known, or for
    /// another GPU when `generation` is nil: `appleBase` times the generation's speed times
    /// the square root of the cores over the base M1's (the flock's cost also grows with the
    /// screen, which a bigger chip usually drives), rounded down to one of the panel's counts.
    static func count(generation: Int?, cores: Int?) -> Int {
        guard let generation else { return otherGPU }
        let scale =
            speed(generation: generation)
            * (Double(max(cores ?? baseCores, baseCores)) / Double(baseCores)).squareRoot()
        let wanted = min(Int(Double(appleBase) * scale), most)
        return ParticleChoice.allCases.compactMap(\.count).filter { $0 <= wanted }.max()
            ?? appleBase
    }

    static func count(for device: MTLDevice) -> Int {
        // Intel integrated GPUs report unified memory too, so this keys on the Apple GPU
        // families, which only Apple silicon supports on a Mac.
        guard device.supportsFamily(.apple1) else { return otherGPU }
        let generation =
            families.first { $0.family.map(device.supportsFamily) == true }?.generation ?? 7
        return count(generation: generation, cores: gpuCores())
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
