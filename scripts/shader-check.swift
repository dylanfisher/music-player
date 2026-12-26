// Builds every pipeline of `ShaderList`'s list on the Mac it runs on, several times over, and names
// each that fails, hangs or is slow. scripts/shader-check compiles it on that Mac, whose Xcode may
// be as old as 14, so it keeps to that Swift.
//
//   shader-check <folder> <rounds>
//
// <folder> holds list.json and the sources. A compiler that hangs can't be stopped from inside the
// process, so the work runs in children of this one, one for every two of the Mac's processors,
// each with a compiler of its own. One ends itself at a hang and the next goes on after it. The
// driver keeps what it has compiled, so each round renames the entry points
// and compiles again. Exits 1 if a pipeline ever failed or hung.
import Foundation
import Metal

struct List: Decodable {
    struct Library: Decodable {
        var name: String
        var file: String
        var macros: [String]
        var language: UInt?
    }
    struct Steer: Decodable {
        var name: String
        var library: String
        var function: String
        var lean: Bool
        var constants: [Int: UInt32]
    }
    struct Draw: Decodable {
        var library: String
        var vertex: String
        var fragment: String
        var blend: UInt?
        var clearsAlpha: Bool
    }
    var libraries: [Library]
    var kernels: [String: [String]]
    var steerKindIndices: [Int]
    var steers: [Steer]
    var draws: [Draw]
    var pixelFormat: UInt
}

struct Failure: Error, CustomStringConvertible {
    var description: String
}

/// Past `slow` a pipeline is named; past `limit` it counts as hung.
let slow = 10.0
let limit = 45.0
/// A child's status when it ended at a hang.
let hung: Int32 = 3

let arguments = CommandLine.arguments
guard arguments.count >= 3, let totalRounds = Int(arguments[2]), totalRounds > 0 else {
    print("usage: shader-check <folder> <rounds>")
    exit(2)
}
let folder = URL(fileURLWithPath: arguments[1])
let list = try JSONDecoder().decode(
    List.self, from: Data(contentsOf: folder.appendingPathComponent("list.json")))
let entry = try NSRegularExpression(
    pattern: "(?m)^(kernel|vertex|fragment)\\s+\\w+\\s+(\\w+)(?=\\s*\\()")

/// The entry points of a source: what each is, and its name.
func entries(_ source: String) -> [(kind: String, name: String)] {
    let text = source as NSString
    return entry.matches(in: source, range: NSRange(location: 0, length: text.length)).map {
        (text.substring(with: $0.range(at: 1)), text.substring(with: $0.range(at: 2)))
    }
}

func source(of library: List.Library) throws -> String {
    try String(contentsOf: folder.appendingPathComponent(library.file), encoding: .utf8)
}

/// Every pipeline, by library, in an order each child works out alike.
enum Job {
    case kernel(String)
    case steer(List.Steer)
    case draw(List.Draw)

    var name: String {
        switch self {
        case .kernel(let name): return name
        case .steer(let steer): return "steer \(steer.name)"
        case .draw(let draw): return "\(draw.vertex) \(draw.fragment)"
        }
    }
}

/// How many of the rounds build a job: a steer kernel without its idle features' code is one of
/// 930, which take about half an hour, and a frame steps with the whole one if it doesn't build,
/// so those are built in the last round alone.
func rounds(of job: Job) -> Int {
    if case .steer(let steer) = job, steer.lean { return 1 }
    return totalRounds
}

var jobs: [(library: List.Library, job: Job)] = []
let specialized = Set(list.steers.map(\.function))
for (index, library) in list.libraries.enumerated() {
    let found = entries(try source(of: library))
    let draws = list.draws.filter { $0.library == library.name }
    if index == 0 {
        let drawn = Set(draws.flatMap { [$0.vertex, $0.fragment] })
        for (kind, name) in found where kind != "kernel" && !drawn.contains(name) {
            print("ShaderList names no pipeline with \(name): add it")
            exit(2)
        }
    }
    let kernels =
        index == 0
        ? found.filter { $0.kind == "kernel" && !specialized.contains($0.name) }.map(\.name)
        : list.kernels[library.name] ?? []
    jobs += kernels.map { (library, .kernel($0)) }
    jobs += draws.map { (library, .draw($0)) }
    jobs += list.steers.filter { $0.library == library.name }.map { (library, .steer($0)) }
}

/// Builds every `lanes`th of `round`'s jobs from `start` on, a line each, until one hangs.
func build(from start: Int, lanes: Int, round: Int, tag: String) throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    guard let device = MTLCreateSystemDefaultDevice() else { throw Failure(description: "no GPU") }
    var made: (name: String, library: MTLLibrary)?

    func library(_ wanted: List.Library) throws -> MTLLibrary {
        if let made, made.name == wanted.name { return made.library }
        let options = MTLCompileOptions()
        if let language = wanted.language {
            options.languageVersion = MTLLanguageVersion(rawValue: language)!
        }
        options.preprocessorMacros = Dictionary(
            uniqueKeysWithValues: wanted.macros.map { ($0, NSNumber(value: 1)) })
        let text = try source(of: wanted)
        let renamed = entry.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: (text as NSString).length),
            withTemplate: "$0\(tag)")
        let library = try device.makeLibrary(source: renamed, options: options)
        made = (wanted.name, library)
        return library
    }
    func function(_ name: String, in library: MTLLibrary) throws -> MTLFunction {
        guard let function = library.makeFunction(name: name + tag) else {
            throw Failure(description: "no function \(name)")
        }
        // As `FlockRenderer.function`: macOS 12 stops the process at one with constants left unset.
        guard !function.functionConstantsDictionary.isEmpty else { return function }
        return try library.makeFunction(
            name: name + tag, constantValues: MTLFunctionConstantValues())
    }
    func run(_ job: Job, in wanted: List.Library) throws {
        let library = try library(wanted)
        switch job {
        case .kernel(let name):
            _ = try device.makeComputePipelineState(function: function(name, in: library))
        case .steer(let steer):
            let values = MTLFunctionConstantValues()
            for (index, value) in steer.constants {
                if list.steerKindIndices.contains(index) {
                    var kind = value
                    values.setConstantValue(&kind, type: .uint, index: index)
                } else {
                    var flag = value != 0
                    values.setConstantValue(&flag, type: .bool, index: index)
                }
            }
            _ = try device.makeComputePipelineState(
                function: library.makeFunction(
                    name: steer.function + tag, constantValues: values))
        case .draw(let draw):
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = try function(draw.vertex, in: library)
            descriptor.fragmentFunction = try function(draw.fragment, in: library)
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = MTLPixelFormat(rawValue: list.pixelFormat)!
            if let blend = draw.blend.flatMap(MTLBlendFactor.init(rawValue:)) {
                color.isBlendingEnabled = true
                color.sourceRGBBlendFactor = .one
                color.sourceAlphaBlendFactor = draw.clearsAlpha ? .zero : .one
                color.destinationRGBBlendFactor = blend
                color.destinationAlphaBlendFactor = draw.clearsAlpha ? .zero : blend
            }
            _ = try device.makeRenderPipelineState(descriptor: descriptor)
        }
    }

    for index in stride(from: start, to: jobs.count, by: lanes) {
        let (library, job) = jobs[index]
        guard rounds(of: job) == totalRounds || round == totalRounds else {
            print("\(index)\t0\tleft")
            continue
        }
        let ended = DispatchSemaphore(value: 0)
        let began = Date()
        var outcome = "ok"
        DispatchQueue.global().async {
            do { try run(job, in: library) } catch {
                outcome = "FAILED \(error.localizedDescription) \(error)"
                    .replacingOccurrences(of: "\n", with: " ")
            }
            ended.signal()
        }
        let stopped = ended.wait(timeout: .now() + limit) == .timedOut
        print("\(index)\t\(Date().timeIntervalSince(began))\t\(stopped ? "HUNG" : outcome)")
        if stopped { exit(hung) }
    }
}

if arguments.count == 6, let start = Int(arguments[3]), let lanes = Int(arguments[4]),
    let round = Int(arguments[5])
{
    try build(
        from: start, lanes: lanes, round: round,
        tag: "_\(getppid())_\(round)")
    exit(0)
}

/// What the rounds found of a job.
struct Found {
    var built = 0
    var failed: [String] = []
    var hangs = 0
    var longest = 0.0
}
var found = [Found](repeating: Found(), count: jobs.count)
let foundLock = NSLock()
var taken = 0
let lanes = max(ProcessInfo.processInfo.activeProcessorCount / 2, 1)

func title(_ index: Int) -> String { "\(jobs[index].library.name): \(jobs[index].job.name)" }

/// Takes one line of a child's and returns its job, or nil for a line that isn't a job's.
func take(_ line: String) -> Int? {
    let parts = line.split(separator: "\t", maxSplits: 2).map(String.init)
    guard parts.count == 3, let index = Int(parts[0]), let seconds = Double(parts[1]) else {
        return nil
    }
    if parts[2] == "left" { return index }
    foundLock.lock()
    defer { foundLock.unlock() }
    found[index].longest = max(found[index].longest, seconds)
    switch parts[2] {
    case "ok": found[index].built += 1
    case "HUNG": found[index].hangs += 1
    default: found[index].failed.append(parts[2])
    }
    taken += 1
    if taken % 100 == 0 { print("  \(taken) of \(jobs.map { rounds(of: $0.job) }.reduce(0, +)) tried") }
    if parts[2] != "ok" { print("  \(title(index)): \(parts[2].prefix(200))") }
    return index
}

/// Builds `round`'s jobs of `lane` in one child after another.
func buildAll(of lane: Int, round: Int) throws {
    var next = lane
    while next < jobs.count {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: arguments[0])
        child.arguments = [arguments[1], arguments[2], "\(next)", "\(lanes)", "\(round)"]
        let pipe = Pipe()
        child.standardOutput = pipe
        try child.run()
        var last: Int?
        var unread = Data()
        while case let read = pipe.fileHandleForReading.availableData, !read.isEmpty {
            unread += read
            while let end = unread.firstIndex(of: UInt8(ascii: "\n")) {
                let line = String(decoding: unread[unread.startIndex..<end], as: UTF8.self)
                last = take(line) ?? last
                unread = Data(unread[unread.index(after: end)...])
            }
        }
        child.waitUntilExit()
        guard let last, [0, hung].contains(child.terminationStatus) else {
            throw Failure(
                description: "a child ended with status \(child.terminationStatus) "
                    + "after \(title(last ?? next))")
        }
        next = last + lanes
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
let version = ProcessInfo.processInfo.operatingSystemVersionString
print("\(jobs.count) pipelines, \(totalRounds) rounds, \(lanes) at once, \(version)")
for round in 1...totalRounds {
    let began = Date()
    DispatchQueue.concurrentPerform(iterations: lanes) { lane in
        do { try buildAll(of: lane, round: round) } catch {
            print("the check couldn't go on: \(error)")
            exit(2)
        }
    }
    print(String(format: "round %d: %.0f s", round, Date().timeIntervalSince(began)))
}
var bad = 0
for (index, result) in found.enumerated() {
    let name = title(index)
    let expected = rounds(of: jobs[index].job)
    if result.built < expected {
        bad += 1
        print(
            "✗ \(name): built \(result.built) of \(expected), hung \(result.hangs)"
                + (result.failed.first.map { ", \($0.prefix(200))" } ?? ""))
    } else if result.longest > slow {
        print("slow \(name): up to \(Int(result.longest)) s")
    }
}
let longest = found.indices.sorted { found[$0].longest > found[$1].longest }.prefix(3).map {
    String(format: "%@ %.1f s", jobs[$0].job.name, found[$0].longest)
}
print("longest: \(longest.joined(separator: ", "))")
print(bad == 0 ? "✓ every pipeline built each time" : "✗ \(bad) of \(jobs.count) pipelines")
exit(bad == 0 ? 0 : 1)
