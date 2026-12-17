@testable import Choreography
@testable import VisualizerCorpus

/// Directed values a snapshot's render holds at the snapshot's own (ADR 0410), so a render can
/// show which of them make the owner's flock differ from its own: each name as the snapshot
/// records it, a name ending in a dot every name under it.
enum SnapshotForce {
    typealias Path = WritableKeyPath<Direction, Float>
    /// Sets one value, a number or a vector's element, in a direction.
    typealias Setter = (inout Direction, Float) -> Void

    static var paths: [String: Setter] {
        var floats: [String: Path] = [
            "spread": \.spread, "topSpeed": \.topSpeed, "lowestSpeed": \.lowestSpeed,
            "forceScale": \.forceScale, "speedSpread": \.speedSpread, "flowSpeed": \.flowSpeed,
            "orbAttraction": \.orbAttraction, "orbSpin": \.orbSpin,
            "flowStrength": \.flowStrength, "flowScale": \.flowScale, "light": \.light,
            "spin": \.spin, "flow": \.flow, "swarmJitter": \.swarmJitter,
            "cellEscape": \.cellEscape, "cellExplode": \.cellExplode,
            "planetGravity": \.planetGravity, "excitationWaves": \.excitationWaves,
            "field.weight": \.field.weight, "field.pulse": \.field.pulse,
        ]
        let ambience: [String: WritableKeyPath<Ambience.Frame, Float>] = [
            "steer": \.steer, "sparse": \.sparse, "fill": \.fill, "calm": \.calm,
            "windSpeed": \.windSpeed, "layers": \.layers, "cloud": \.cloud,
            "cloudScale": \.cloudScale, "cloudSeconds": \.cloudSeconds, "bank": \.bank,
            "bankScale": \.bankScale, "bankLevel": \.bankLevel, "veils": \.veils,
            "settle": \.settle, "separation": \.separation, "white": \.white, "reach": \.reach,
            "formationPull": \.formationPull, "mirror": \.mirror, "distance": \.distance,
            "light": \.light, "aim": \.aim, "spread": \.spread, "pace": \.pace,
        ]
        for (name, path) in ambience { floats["ambience." + name] = Self.under(\.ambience, path) }
        let orchestrated: [String: WritableKeyPath<ParameterOrchestrator.Values, Float>] = [
            "alignment": \.alignment, "cohesion": \.cohesion, "separation": \.separation,
            "crowdDensity": \.crowdDensity, "centerPull": \.centerPull,
            "spreadDensity": \.spreadDensity, "spreadSeparation": \.spreadSeparation,
            "spreadFlowScale": \.spreadFlowScale, "spreadFlowSpeed": \.spreadFlowSpeed,
            "formationPull": \.formationPull, "speedSpread": \.speedSpread,
            "speedKnee": \.speedKnee, "selfStir": \.selfStir, "orbRepulsion": \.orbRepulsion,
        ]
        for (name, path) in orchestrated {
            floats["orchestrated." + name] = Self.under(\.orchestrated, path)
        }
        let swarm: [String: WritableKeyPath<SwarmPhysics.Frame, Float>] = [
            "noise": \.noise, "alignment": \.alignment, "slime": \.slime, "cells": \.cells,
            "gravity": \.gravity, "wave": \.wave, "species": \.species,
            "circling": \.circling,
        ]
        let body: [String: WritableKeyPath<FormBody.Frame, Float>] = [
            "nearer": \.nearer, "softness": \.softness, "hardness": \.hardness,
            "swing": \.swing, "band": \.band, "apart": \.apart, "parts": \.parts,
            "held": \.held,
        ]
        for (name, path) in body { floats["body." + name] = Self.under(\.body, path) }
        for (name, path) in swarm { floats["swarm." + name] = Self.under(\.swarm, path) }
        // The form a showing draws: its axis and measures, and the field forms' values.
        let measures: [String: WritableKeyPath<FormationMeasures, Float>] = [
            "split": \.split, "uneven": \.uneven, "stiffness": \.stiffness,
            "circulation": \.circulation, "spin": \.spin, "seed": \.seed,
            "structure": \.structure, "drag": \.drag, "bend": \.bend, "drift": \.drift,
        ]
        for (name, path) in measures {
            floats["look.geometry.measures." + name] = Self.under(\.look.geometry.measures, path)
        }
        floats["look.geometry.spacing"] = \.look.geometry.spacing
        let organic: [String: WritableKeyPath<ShapeOrganic.Frame, Float>] = [
            "size": \.size, "formSize": \.formSize, "distance": \.distance,
            "alongAxis": \.alongAxis, "formRadii": \.formRadii, "follow": \.follow,
            "turn": \.turn,
        ]
        for (name, path) in organic {
            floats["shapeOrganic." + name] = Self.under(\.shapeOrganic, path)
        }
        let vectors: [(String, WritableKeyPath<Direction, SIMD4<Float>>)] = [
            ("shapeOrganic.a", \.shapeOrganic.a), ("shapeOrganic.b", \.shapeOrganic.b),
            ("shapeOrganic.c", \.shapeOrganic.c), ("shapeOrganic.d", \.shapeOrganic.d),
            ("shapeOrganic.e", \.shapeOrganic.e), ("shapeOrganic.f", \.shapeOrganic.f),
            ("shapeOrganic.g", \.shapeOrganic.g), ("shapeOrganic.bend", \.shapeOrganic.bend),
            ("shapeOrganic.form", \.shapeOrganic.form), ("shapeParams", \.shapeParams),
        ]
        var paths = floats.mapValues { path -> Setter in { $0[keyPath: path] = $1 } }
        for (name, path) in vectors {
            for index in 0..<4 { paths["\(name)[\(index)]"] = { $0[keyPath: path][index] = $1 } }
        }
        for index in 0..<3 {
            paths["look.geometry.axis[\(index)]"] = { $0.look.geometry.axis[index] = $1 }
        }
        for index in 0..<2 { paths["body.aim[\(index)]"] = { $0.body.aim[index] = $1 } }
        return paths
    }

    static func under<Part>(
        _ part: WritableKeyPath<Direction, Part>, _ path: WritableKeyPath<Part, Float>
    ) -> Path {
        part.appending(path: path)
    }

    /// `asked` with each name ending in a dot widened to every name under it; throws naming
    /// one there is no path for.
    static func names(_ asked: [String]) throws -> [String] {
        let paths = Self.paths
        return try asked.flatMap { name -> [String] in
            if name == "field.kind" { return [name] }
            if name.hasSuffix(".") {
                let under = paths.keys.filter { $0.hasPrefix(name) }.sorted()
                guard !under.isEmpty else { throw CorpusError.badSnapshot("nothing under \(name)") }
                return under + (name == "field." ? ["field.kind"] : [])
            }
            guard paths[name] != nil else { throw CorpusError.badSnapshot("can't force \(name)") }
            return [name]
        }
    }

    /// Throws naming the first of `names` that `fields`, a snapshot's `frame.directed`, has
    /// no value for.
    static func check(_ names: [String], in fields: SnapshotFields) throws {
        for name in names {
            switch (name, fields[name]) {
            case ("field.kind", .text(let kind)?)
            where FieldTakeover.Kind.allCases.contains(where: { $0.name == kind }):
                continue
            case (_, .number?) where name != "field.kind": continue
            default: throw CorpusError.badSnapshot("the snapshot has no \(name) to force")
            }
        }
    }

    /// `direction` with the values `names` names set to those in `fields`, which `check`
    /// passed.
    static func apply(_ names: [String], from fields: SnapshotFields, to direction: inout Direction)
    {
        let paths = Self.paths
        for name in names {
            switch (name, fields[name]) {
            case ("field.kind", .text(let kind)?):
                if let found = FieldTakeover.Kind.allCases.first(where: { $0.name == kind }) {
                    direction.field.kind = found
                }
            case (_, .number(let value)?):
                paths[name]?(&direction, Float(value))
            default: break
            }
        }
    }
}
