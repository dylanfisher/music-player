import Choreography
import CommandLineErrors
import Foundation

// Writes a keep, verdict kept, from each of the owner's snapshots named (ADR 0447), so the
// looks he liked seed the audition's keeps:
//   VisualizerKeeps <snapshot folder>... [--keeps <folder>]
// It reads each snapshot's JSON and PNG and writes only a new folder in the keeps' folder,
// by default visualizer-keeps beside the snapshots; it never changes a snapshot. A snapshot
// that lacks a value a keep needs is named with what it lacks, and nothing is written for it;
// one already kept is skipped.
//   VisualizerKeeps --promote <keep folder>...
// prints, for each keep named, the entry for the table of promoted looks
// (`PromotedLooks.swift`, ADR 0451): a kept look's genes, the reading it was kept on and for a
// middle its pair; a rejected one's formation and palette, for the table's `rejected`. It
// reads the keeps only and writes nothing.
var folders: [URL] = []
var keepsFolder: URL?
var promoting = false
var arguments = CommandLine.arguments.dropFirst()
while let argument = arguments.popFirst() {
    switch argument {
    case "--promote": promoting = true
    case "--keeps":
        guard let value = arguments.popFirst() else {
            fail(FlagMessage.missingValue(argument, FlagMessage.folder))
        }
        keepsFolder = URL(fileURLWithPath: value, isDirectory: true)
    case let flag where flag.hasPrefix("--"): fail(FlagMessage.unknown(flag))
    default: folders.append(URL(fileURLWithPath: argument, isDirectory: true))
    }
}
guard !folders.isEmpty else {
    fail(promoting ? "name a keep's folder" : "name a snapshot's folder", exitCode: 2)
}

if promoting {
    do {
        for folder in folders {
            let keep = try LookKeep.decoded(
                Data(
                    contentsOf: folder.appendingPathComponent(
                        VisualizerSnapshots.keepName, isDirectory: false)))
            print(try PromotedLook.source(of: keep, name: folder.lastPathComponent))
        }
    } catch {
        fail("\(error)")
    }
    exit(0)
}

let standard = VisualizerSnapshots.standard(commit: nil).keeps
let keeps = VisualizerSnapshots(folder: keepsFolder ?? standard.folder, commit: nil)

/// The snapshots the keeps there already hold, by the time each was taken and its note.
func kept() throws -> [(Date, String)] {
    guard FileManager.default.fileExists(atPath: keeps.folder.path) else { return [] }
    return try FileManager.default.contentsOfDirectory(
        at: keeps.folder, includingPropertiesForKeys: nil
    ).compactMap { folder in
        let json = folder.appendingPathComponent(VisualizerSnapshots.keepName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: json.path) else { return nil }
        let keep = try LookKeep.decoded(Data(contentsOf: json))
        return (keep.snapshot.taken, keep.snapshot.note)
    }
}

var failed = false
do {
    var already = try kept()
    for folder in folders {
        let name = folder.lastPathComponent
        let snapshot = try VisualizerSnapshot.decoded(
            Data(
                contentsOf: folder.appendingPathComponent(
                    VisualizerSnapshots.jsonName, isDirectory: false)))
        if already.contains(where: { $0 == snapshot.taken && $1 == snapshot.note }) {
            print("\(name): already kept")
            continue
        }
        let keep: LookKeep
        do {
            keep = try LookKeep.seeded(from: snapshot, verdict: .kept)
        } catch let missing as LookGenes.Missing {
            print("\(name): not kept, \(missing)")
            failed = true
            continue
        }
        let png = try Data(
            contentsOf: folder.appendingPathComponent(
                VisualizerSnapshots.pngName, isDirectory: false))
        let made = try keeps.save(keep, png: png)
        already.append((snapshot.taken, snapshot.note))
        print("\(name): kept in \(made.path)")
    }
} catch {
    fail("\(error)")
}
if failed { exit(1) }
