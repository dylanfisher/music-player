import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The passes after the steer cost nothing with their levers at 0, which default to 1 since
/// 2026-12-20 (ADR 0483): with the director on over hard music, no step encodes the flash's
/// field, the bound's outline or the forms' variety, the swimmers' step reads no join and no
/// music (ADR 0497), the steer reads no current and no edge patches (ADR 0491), no body splits
/// (ADR 0509), no rings are a cannon (ADR 0511), no hard form stands (ADR 0514), the filaments'
/// field stands (ADR 0520), no body grows (ADR 0525), no bass note moves it (ADR 0542), it keeps its
/// own time (ADR 0547), no line moves the strands (ADR 0554) or has a part of its own (ADR 0557), nothing slams
/// it (ADR 0562), nothing leaves the body (ADR 0573), no color is handed on
/// (ADR 0588), no flock parts from it (ADR 0629), darts (ADR 0636) or is left shaken (ADR 0638), none of it hears a part
/// of the music (ADR 0640), no form spreads by its grid (ADR 0639), no note is driven after the steer (ADR 0593), and no rift runs and the piano's pushes stay in the steer (ADR 0499).
/// Fails if one of them runs at its lever's 0, as a pass, a texture or a branch taken.
@Suite(.largeStack) struct LeverZeroPassesTests {
    @Test func noPassRunsForALeverAtZero() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        for lever in [
            Tune.flashTravel, .boundOutline, .formVariety, .swimmersJoin, .flockOrder, .edgePatches,
            .swimmerMusic, .riftPunch, .cellSplit, .cannon, .hardForms, .filamentTear,
            .ikebana, .bassNotes, .momentum, .catchRelease,
            .quietRest, .lineStrands, .swellStir, .wobbleRock, .shapeMemory,
            .leadLine, .loudLead, .slam, .collision, .snap, .flyby, .largerWorld, .inheritedColor,
            .manyFlocks, .shoaling, .shakenFlocks, .listeningAreas, .formSpread, .circlingFlocks,
            .carriedLight, .sungShape, .turnGlint,
        ] {
            made.tuning[lever] = 0
        }
        // A look that may split, then one that may be a cannon, each drawn wherever one may be
        // (ADRs 0509 and 0511).
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .cells)!)
        var shaping = AudioShaping()
        var steps = 0
        for frame in 0..<480 {
            if frame == 1 {
                made.director.cellSplit.always = true
                made.director.cannon.always = true
                made.director.hardForms.always = true
                made.director.ikebana.always = true
            }
            // A slam, a collision, a snap and a flyby are asked for by hand (ADRs 0562, 0566, 0577).
            if frame % 60 == 30 { made.fire([.slam, .collision, .snap, .flyby][frame / 60 % 4]) }
            if frame == 240 {
                made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
            }
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / 60), mode: .live, smoothingSeconds: 0,
                dt: 1.0 / 60)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            let step = try #require(made.lastStep)
            #expect(step.flash == .zero, "frame \(frame)")
            #expect(!BoundOutlineShaders.runs(step), "frame \(frame)")
            #expect(!BodyGrowthShaders.runs(step), "frame \(frame)")
            #expect(!made.formVariety.runs(step), "frame \(frame)")
            #expect(step.swimJoin.x == 0, "frame \(frame)")
            #expect(step.localOrder.y == 0, "frame \(frame)")
            #expect(step.strandWalk == (.zero, .zero, .zero, .zero, .zero), "frame \(frame)")
            #expect(step.edgePatch == .zero, "frame \(frame)")
            #expect(step.swimMusic == .zero, "frame \(frame)")
            #expect(step.fine.w == 0, "frame \(frame)")
            #expect(step.world == .zero, "frame \(frame)")
            #expect(!made.splitsBody && made.direction?.cellSplit == .init(), "frame \(frame)")
            #expect(made.direction?.cannon == .init(), "frame \(frame)")
            #expect(!PigmentField.runs(made.direction), "frame \(frame)")
            #expect(!TemperField.runs(step), "frame \(frame)")
            #expect(!made.swarmGrid.shoal.isRunning, "frame \(frame)")
            #expect(made.direction?.listening == .init() && !made.listens, "frame \(frame)")
            #expect(step.minglePatch.1.w == 0, "frame \(frame)")
            #expect(!made.swarmGrid.circling.isMade, "frame \(frame)")
            #expect(!made.swarmGrid.carriedLight.isMade, "frame \(frame)")
            #expect(!made.swarmGrid.turnGlint.isMade, "frame \(frame)")
            #expect(!CannonShaders.runs(made.direction?.cannon, step), "frame \(frame)")
            #expect(!MomentumShaders.runs(made.direction?.momentum), "frame \(frame)")
            #expect(!ShapeMemoryShaders.runs(made.direction?.shapeMemory), "frame \(frame)")
            #expect(!SwellSoundShaders.runs(made.direction?.swellSound), "frame \(frame)")
            #expect(!BassNoteShaders.runs(made.direction?.bassNotes), "frame \(frame)")
            #expect(!LeadPartShaders.runs(made.direction), "frame \(frame)")
            #expect(made.direction?.voiceManner.isNone == true, "frame \(frame)")
            #expect(step.voiceLit.0.w == 0, "frame \(frame)")
            #expect(!NoteLeadShaders.runs(step), "frame \(frame)")
            #expect(!SlamShaders.runs(made.slamFrame), "frame \(frame)")
            #expect(made.stagedFrame == .init(), "frame \(frame)")
            #expect(made.direction?.hardForms == .init(), "frame \(frame)")
            #expect(!HardFormShaders.runs(made.direction?.hardForms), "frame \(frame)")
            #expect(made.localTime.kept == nil && step.densityDrag.w == 0, "frame \(frame)")
            #expect(step.riftPunch == .zero && !RiftPunchShaders.runs(step), "frame \(frame)")
            steps += 1
            commands.waitUntilCompleted()
        }
        #expect(steps == 480 && made.sorter.marks[.temper] == nil)
        #expect(made.sorter.marks[.hearing] == nil)
        #expect(made.swarmGrid.formSpread.order == nil)
    }
}
