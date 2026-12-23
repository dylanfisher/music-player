import Foundation
import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// Writes the shaders' sources and every pipeline the app makes from them on a Mac whose GPU
/// isn't Apple's, for `scripts/shader-check` to build there: only when `VISUALIZER_SHADER_LIST`
/// names the folder. The line tiles, made on Apple GPUs alone, aren't in it. It draws nothing.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SHADER_LIST"] != nil))
struct ShaderList {
    /// What `scripts/shader-check.swift` decodes, with the same names.
    struct List: Encodable {
        struct Library: Encodable {
            var name: String
            var file: String
            var macros: [String]
            /// The language version's raw value; nil for the compiler's own.
            var language: UInt?
        }
        struct Steer: Encodable {
            var name: String
            var library: String
            /// Without the code of idle features (ADR 0505).
            var lean: Bool
            var constants: [Int: UInt32]
        }
        struct Draw: Encodable {
            var library: String
            var vertex: String
            var fragment: String
            /// The destination's blend factor's raw value; nil for no blending.
            var blend: UInt?
            var clearsAlpha = false
        }
        /// The first library's kernels are all built; another's only where `kernels` names them.
        var libraries: [Library]
        var kernels: [String: [String]]
        var steerName: String
        var steerKindIndex: Int
        var steers: [Steer]
        var draws: [Draw]
        var pixelFormat: UInt
    }

    @Test func writeTheList() throws {
        let folder = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_SHADER_LIST"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, source) in [
            ("flock", FlockShaders.source), ("grid", FrameGrid.source),
            ("clip", ClipShaders.source),
        ] {
            try source.write(
                to: folder.appendingPathComponent("\(name).metal"), atomically: true,
                encoding: .utf8)
        }
        func library(_ name: String, _ options: MTLCompileOptions) -> List.Library {
            List.Library(
                name: name, file: "flock.metal",
                macros: (options.preprocessorMacros ?? [:]).keys.sorted(),
                language: options.languageVersion.rawValue)
        }
        let lit = [
            ("drawVertex", "drawFragment", MTLBlendFactor.one),
            ("spriteVertex", "spriteFragment", .one), ("screenVertex", "toneFragment", nil),
            ("screenVertex", "fadeFragment", .blendColor),
        ]
        func draws(_ name: String, clearsAlpha: Bool) -> [List.Draw] {
            lit.map { vertex, fragment, blend in
                List.Draw(
                    library: name, vertex: vertex, fragment: fragment, blend: blend?.rawValue,
                    clearsAlpha: clearsAlpha && blend == .blendColor)
            }
        }
        let trail = List.Draw(
            library: "flock", vertex: "trailVertex", fragment: "trailFragment",
            blend: MTLBlendFactor.one.rawValue)
        let list = List(
            libraries: [
                library("flock", FlockPipelines.compileOptions(accents: false)),
                library("accents", FlockPipelines.compileOptions(accents: true)),
                library("rebuilt", FlockPipelines.rebuiltOptions()),
                List.Library(name: "grid", file: "grid.metal", macros: []),
                List.Library(name: "clip", file: "clip.metal", macros: []),
            ],
            kernels: [
                "accents": ["countWhites"], "grid": ["lightGrid", "reducedImage"],
                "clip": ["clipSDR", "clipHLG"],
            ],
            steerName: FlockPipelines.steerName, steerKindIndex: FlockPipelines.steerFieldKindIndex,
            steers: SteerKernel.ordered.flatMap { kernel in
                Self.idle.map { idle in
                    List.Steer(
                        name: "\(kernel.variant)\(kernel.pinned.map { " \($0)" } ?? "")"
                            + "\(kernel.mingle ? " mingle" : "") without \(idle.rawValue)",
                        library: kernel.variant == .rebuilt ? "rebuilt" : "flock",
                        lean: !idle.isEmpty,
                        constants: FlockPipelines.steerCode(kernel, idle: idle))
                }
            },
            draws: draws("flock", clearsAlpha: false) + [trail]
                + draws("accents", clearsAlpha: true),
            pixelFormat: FlockRenderer.pixelFormat.rawValue)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(list).write(to: folder.appendingPathComponent("list.json"))
    }

    /// The idle features `SteerIdle.init` can find, on the whole flock and on the packed body:
    /// none first, the whole kernel; the melody's, the drums' and the sides' in every mix, with
    /// the rare group's and the older formations' together or with neither.
    static let idle: [SteerIdle] = [[], .packed].flatMap { (packed: SteerIdle) in
        [[], [.rare, .forms]].flatMap { (others: SteerIdle) in
            [[], .sides].flatMap { (sides: SteerIdle) in
                [[], .notes, .drums, [.notes, .drums]].map { (heard: SteerIdle) in
                    packed.union(others).union(sides).union(heard)
                }
            }
        }
    }
}
