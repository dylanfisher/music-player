import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Light that holds (ADR 0252): the ceiling on white, trails that leave after a change of track
/// or once they stop being drawn, and dark trails.
@Suite(.serialized, .largeStack) struct LightCeilingTests {
    static let fps: Float = 60

    /// A renderer of `count` slow particles, every one trailing, with the director off.
    static func trailing(count: Int = 4096, speed: Float = 0.05) throws -> FlockRenderer {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.topSpeed] = Double(speed)
        renderer.tuning[.lowestSpeed] = Double(speed * 0.8)
        // Spread over the frame, so the trails can fill it.
        renderer.tuning[.spread] = 1
        renderer.tuning[.cameraDistance] = Tune.cameraDistance.range.lowerBound
        // Every particle a tracer, so the slow trails' share is the ambience's whole one
        // (ADR 0434).
        renderer.tuning[.tracers] = 1
        var ambience = Ambience.Frame()
        ambience.trail = 1
        ambience.trailShare = 1
        ambience.trailSpread = 0
        ambience.trailSeconds = 4
        renderer.ambience = ambience
        return renderer
    }

    /// Draws `seconds` of frames at `fps`, then the sum of what the slow trails hold.
    static func run(
        _ renderer: FlockRenderer, into target: MTLTexture, seconds: Float,
        each: (Int) -> Void = { _ in }
    ) throws -> Float {
        var commands = try #require(renderer.makeCommandBuffer())
        for frame in 0..<Int(seconds * fps) {
            each(frame)
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / fps, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            commands = try #require(renderer.makeCommandBuffer())
        }
        var sum: Float = 0
        for (index, value) in try renderer.readSlowTrails().enumerated() where index % 4 != 3 {
            sum += value
        }
        return sum
    }

    /// Skipping the tiles the slow trails hold nothing in changes no bit of what they hold or of
    /// the picture (ADR 0530), with light and dark trails laid down, thinned and fading, while
    /// some tiles are bare and others not. A bare tile taken for one with no new segment fails it.
    @Test func skippingBareTilesChangesNoBit() throws {
        let made = try [true, false].map { skips in
            let renderer = try Self.trailing(count: 2048)
            renderer.ambience.darkShare = 0.5
            renderer.ambience.trailSeconds = 0.5
            renderer.tuning[.whiteCeiling] = 0
            let tiles = try #require(renderer.trailTiles)
            tiles.skipsBare = skips
            return (renderer, try renderer.makeTarget(width: 1000, height: 500))
        }
        var mixed = false
        for (frames, share) in [(20, Float(0.05)), (40, 0.01), (40, 0)] {
            var held: [[Float]] = []
            var pictures: [[Float]] = []
            for (renderer, target) in made {
                renderer.ambience.trailShare = share
                _ = try Self.run(renderer, into: target, seconds: Float(frames) / Self.fps)
                held.append(try renderer.readSlowTrails())
                pictures.append(try renderer.pixels(of: target))
            }
            #expect(held[0].contains { $0 > 0 }, "no trails at \(share)")
            #expect(held[0] == held[1] && pictures[0] == pictures[1], "at \(share)")
            var lit = Set<Int>()
            for (index, value) in held[0].enumerated() where value > 0 {
                let (row, column) = (index / 4 / 1000, index / 4 % 1000)
                lit.insert(row / LineTiles.tileSide * 32 + column / LineTiles.tileSide)
            }
            mixed = mixed || (1..<500).contains(lit.count)
        }
        #expect(mixed, "every tile was lit, or none")
    }

    /// At a fast display's rate a big flock's trails are listed every other frame, for the tiles of
    /// that frame and of the next (ADR 0605), and hold the light they do when every tile is listed
    /// and added to in each: while drawn, after they fade, and with a second display, which takes
    /// the list, drawn between.
    @Test(arguments: [false, true]) func trailsListedEveryOtherFrameHoldTheSameLight(
        second: Bool
    ) throws {
        var held: [[Float]] = []
        for skips in [false, true] {
            let renderer = try Self.trailing(count: 20_000)
            renderer.ambience.trailSeconds = 0.5
            renderer.tuning[.whiteCeiling] = 0
            renderer.halfSteer.least = 1
            // Without the skip no tile rests either.
            try #require(renderer.trailTiles).skipsBare = skips
            let (width, height) = (640, 360)
            let target = try renderer.makeTarget(width: width, height: height)
            let targets = ViewTargets()
            var sums: [Float] = []
            for frame in 0..<200 {
                if frame == 160 { renderer.ambience.trailShare = 0 }
                let commands = try #require(renderer.makeCommandBuffer())
                let tone = try #require(
                    renderer.encodeScene(
                        width: width, height: height, features: FlockRendererTests.quiet,
                        dt: 1.0 / 120, headroom: 1, on: commands))
                renderer.encodeTone(tone, into: target, on: commands)
                if second {
                    renderer.encodeView(
                        of: tone, ViewPart(width: width, height: height), headroom: 1,
                        dt: 1.0 / 120, targets: targets, into: target, on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                if frame > 156 && frame < 160 || frame > 196 {
                    sums.append(try renderer.readSlowTrails().reduce(0, +))
                }
            }
            #expect(renderer.trailTurns.turn != 0)
            held.append(sums)
        }
        for (whole, byTurns) in zip(held[0], held[1]) {
            #expect(whole > 0 && abs(byTurns / whole - 1) < 0.05, "\(byTurns) against \(whole)")
        }
    }

    /// The live focus figure is the drawn light's (99u2, ADR 0271): read from the pixels the
    /// tone pass counts, it agrees with the corpus's figure of the same frame, with the scene
    /// drawn at the target's size and with it capped smaller. At 1280 by 720 each frame cell
    /// holds the same number of counted pixels. Fails if the pass counts pixels rather than
    /// their light (`float luma = 1.0;` in `toneFragment`), or places them by the scene's size
    /// (`float2 target = max(u.view.xy, 1.0);`).
    @Test func theLiveFocusFigureIsTheDrawnLights() throws {
        for capped in [false, true] {
            let renderer = try Self.trailing(count: 100_000)
            renderer.tuning[.sceneCap] = capped ? 1 : 0
            renderer.tuning[.sceneMegapixels] = Tune.sceneMegapixels.range.lowerBound
            let target = try renderer.makeTarget(width: 1280, height: 720)
            #expect(renderer.sceneScale(width: 1280, height: 720) < 1 || !capped)
            _ = try Self.run(renderer, into: target, seconds: 0.5)
            let live = try #require(renderer.focus)
            let grid = try FrameGrid(
                device: renderer.device, columns: LightGrid.columns, rows: LightGrid.rows,
                lit: LightGrid.litLuminance, nearWhite: LightCeiling.nearWhite,
                pastel: LightGrid.pastelChannel, imageWidth: PictureDescriptors.width,
                imageHeight: PictureDescriptors.height)
            let cells = try grid.makeGridBuffer()
            let read = try #require(renderer.makeCommandBuffer())
            grid.encodeGrid(of: target, into: cells, on: read)
            read.commit()
            read.waitUntilCompleted()
            let corpus = try #require(
                FocusFigure.of(
                    pooling: grid.cells(cells).luminance, columns: LightGrid.columns,
                    rows: LightGrid.rows))
            #expect(corpus.gini > 0.1, "\(corpus)")
            #expect(
                abs(live.gini - corpus.gini) < 0.05 && abs(live.compact - corpus.compact) < 0.05,
                "capped \(capped): live \(live), corpus \(corpus)")
        }
    }

    /// The trails a calm track left go within a short fade once the next track starts, though
    /// its particles are too fast to draw any; and they go as quickly, with no change of
    /// track, once the trails stop being drawn: neither stays, dim and still, behind the
    /// picture.
    @Test func oldTrailsLeaveAfterAChangeOfTrackOrOnceTheyStop() throws {
        for changesTrack in [true, false] {
            let renderer = try Self.trailing()
            let target = try renderer.makeTarget(width: 320, height: 180)
            renderer.follow(
                track: VisualizedTrack(title: "calm", artist: nil, genre: nil), seed: 1)
            let held = try Self.run(renderer, into: target, seconds: 4)
            #expect(held > 1, "the calm trails hold \(held)")
            renderer.tuning[.topSpeed] = 0.8
            renderer.tuning[.lowestSpeed] = 0.6
            if changesTrack {
                renderer.follow(
                    track: VisualizedTrack(title: "hard", artist: nil, genre: nil), seed: 2)
            } else {
                renderer.ambience.trail = 0
            }
            let left = try Self.run(renderer, into: target, seconds: 1.5)
            #expect(
                left < 0.05 * held,
                "\(left) of \(held) left 1.5 s on, \(changesTrack ? "a new track" : "trails off")")
        }
    }

    /// A frame driven to clip, its trails lit past white over most of it, comes back under
    /// White Ceiling by the trails' and the picture's light coming down; then, the picture
    /// steady, its exposure holds where it is instead of pumping.
    @Test func aClippedFrameComesBackUnderTheCeilingAndHolds() throws {
        let renderer = try Self.trailing(count: 300_000)
        // White trails: a strong color counts for less (ADR 0567).
        renderer.tuning[.saturation] = 0
        renderer.ambience.trail = 10
        let ceiling = Float(Tune.whiteCeiling.defaultValue)
        let target = try renderer.makeTarget(width: 320, height: 180)
        renderer.tuning[.whiteCeiling] = 1
        _ = try Self.run(renderer, into: target, seconds: 6)
        renderer.tuning[.whiteCeiling] = Double(ceiling)
        var whites: [Float] = []
        var stops: [Float] = []
        _ = try Self.run(renderer, into: target, seconds: 10) { _ in
            whites.append(renderer.whiteCount.white ?? 0)
            stops.append(renderer.lightCeiling.stops)
        }
        let first = whites.prefix(Int(Self.fps / 2)).max() ?? 0
        #expect(first > 1.5 * ceiling, "the frame starts \(first) near white")
        let last = whites.suffix(Int(2 * Self.fps))
        #expect(
            last.allSatisfy { $0 <= ceiling + 0.02 }, "\(last.max() ?? 0) near white at the end")
        let held = stops.suffix(Int(3 * Self.fps))
        let swing = (held.max() ?? 0) - (held.min() ?? 0)
        #expect(swing < 0.1, "the exposure swung \(swing) stops over the last 3 s")
    }

    /// With the frame full of trails a share of the trailing particles draws dark, and where
    /// their darkness is whole the picture is black; a share of 0 lays none.
    @Test func darkTrailsCutBlackLinesIntoAFullFrame() throws {
        for share in [0.0, 1.0] {
            let renderer = try Self.trailing(count: 300_000)
            renderer.ambience.trail = 10
            renderer.ambience.darkShare = Float(share) * 0.3
            let target = try renderer.makeTarget(width: 320, height: 180)
            _ = try Self.run(renderer, into: target, seconds: 10)
            let trails = try renderer.readSlowTrails()
            let picture = try renderer.pixels(of: target)
            var dark = 0
            var black = 0
            for pixel in 0..<(trails.count / 4) where trails[4 * pixel + 3] >= 1 {
                dark += 1
                if max(picture[4 * pixel], picture[4 * pixel + 1], picture[4 * pixel + 2]) < 1e-3 {
                    black += 1
                }
            }
            if share == 0 {
                #expect(dark == 0, "\(dark) dark pixels with Dark Trails at 0")
            } else {
                #expect(
                    renderer.ceilingFrame.fullness > 0.5,
                    "fullness \(renderer.ceilingFrame.fullness)")
                #expect(dark > 50, "\(dark) dark pixels")
                #expect(black == dark, "\(black) of \(dark) fully dark pixels black")
            }
        }
    }

    /// Even with Dark Trails at 0, overlapping slow trails compress smoothly rather than blowing
    /// out to clipping white slabs in HDR while highlights still reach above 1.
    @Test func heavyTrailsWithoutDarkTrailsStayControlledInHDR() throws {
        for headroom: Float in [4, 16] {
            let renderer = try Self.trailing(count: 300_000)
            renderer.ambience.trail = 10
            renderer.ambience.darkShare = 0
            renderer.tuning[.whiteCeiling] = 1
            // The usual cap (ADR 0532): the room past it is `HighlightRoomWiringTests`'.
            renderer.tuning[.hdrHighlights] = 0
            let target = try renderer.makeTarget(width: 320, height: 180)
            var commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<Int(4 * Self.fps) {
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.quiet, dt: 1 / Self.fps,
                    headroom: headroom, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                commands = try #require(renderer.makeCommandBuffer())
            }
            let pixels = try renderer.pixels(of: target)
            let peak =
                stride(from: 0, to: pixels.count, by: 4).map {
                    max(pixels[$0], pixels[$0 + 1], pixels[$0 + 2])
                }.max() ?? 0
            #expect(peak > 1.0 && peak <= 3.05, "headroom \(headroom) peak \(peak)")
        }
    }

    /// `rolledOff` from the shaders at each of `values` (brightest, knee, headroom).
    static func rolledOff(_ values: [SIMD3<Float>]) throws -> [Float] {
        let device = try FlockRenderer.systemDevice()
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        let probe = """
            kernel void probeRollOff(constant float3 *in [[buffer(0)]],
                                     device float *out [[buffer(1)]],
                                     uint id [[thread_position_in_grid]]) {
                out[id] = rolledOff(in[id].x, in[id].y, in[id].z);
            }
            """
        let library = try device.makeLibrary(source: FlockShaders.source + probe, options: options)
        let pipeline = try device.makeComputePipelineState(
            function: FlockRenderer.function("probeRollOff", in: library))
        let input = try #require(
            device.makeBuffer(
                bytes: values, length: values.count * MemoryLayout<SIMD3<Float>>.stride,
                options: .storageModeShared))
        let output = try #require(
            device.makeBuffer(length: values.count * 4, options: .storageModeShared))
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(input, offset: 0, index: 0)
        encoder.setBuffer(output, offset: 0, index: 1)
        encoder.dispatchThreads(
            MTLSize(width: values.count, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let pointer = output.contents().bindMemory(to: Float.self, capacity: values.count)
        return Array(UnsafeBufferPointer(start: pointer, count: values.count))
    }

    /// The highlights' roll-off leaves light under the knee alone, leaves the knee at slope 1,
    /// so a gradient through it neither flattens nor bands, and nears its cap, two units over
    /// the knee and never past the headroom.
    @Test func theHighlightsRollOffWithoutAKinkAndStayUnderTheirCap() throws {
        for headroom: Float in [1.5, 2, 4, 16] {
            let knee = FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.initial))
            let cap = min(headroom, knee + FlockRenderer.highlightRoom)
            let points: [Float] = [knee - 0.1, knee, knee + 0.01, knee + 0.02, knee + 100]
            let out = try Self.rolledOff(points.map { SIMD3($0, knee, headroom) })
            #expect(abs(out[0] - (knee - 0.1)) < 1e-5 && abs(out[1] - knee) < 1e-5)
            let slope = (out[2] - out[1]) / 0.01
            let next = (out[3] - out[2]) / 0.01
            #expect(
                slope > 0.98 && abs(next - slope) < 0.02, "slope \(slope), \(next) at \(headroom)")
            #expect(out[4] <= cap + 1e-4 && out[4] > cap - 0.01, "\(out[4]) against \(cap)")
        }
    }

    /// A pixel for `toneLight`: the scene's light, the part of its mean channel hits added,
    /// the orbs' light, how far the accent is held to the flock's curve and the light around
    /// it for Dense Light.
    struct Toned {
        var sampled: SIMD3<Float>
        var accent: Float = 0
        var orbs: SIMD3<Float> = .zero
        var held: Float = 0
        var around: Float = 0
    }

    /// The tone pass before the HDR accents (99t6): the orbs' light added to the scene's
    /// before one curve, kept here to hold the new one to it at headroom 1.
    static let oldTone = """
        static float3 oldToneLight(float3 sampled, float3 orbLight, constant FlockUniforms &u) {
            float3 light = clamp(sampled, 0.0, 60000.0) + orbLight;
            float headroom = u.tone.x;
            float knee = u.tone.y;
            float brightest = max(light.r, max(light.g, light.b));
            float sdr = 1.0 - smoothstep(1.0, sdrHeadroomEnd, headroom);
            if (sdr > 0.0 && brightest > 0.0) {
                float peak = smoothstep(0.0, sdrPeakLight, brightest);
                float gain = mix(1.0, mix(sdrExposureFloor, 1.0, peak), sdr);
                light *= gain;
                brightest *= gain;
            }
            if (u.tint.z > 0.0 && brightest > knee) {
                float t = smoothstep(knee, knee + 1.0, brightest);
                light -= min(light.r, min(light.g, light.b)) * (0.85 * u.tint.z * t);
                float3 ramp = mix(float3(0.45, 0.2, 1.0), float3(1.0, 0.5, 0.1), t);
                float kept = max(light.r, max(light.g, light.b));
                light = mix(light, ramp * kept, 0.4 * u.tint.z * t);
                brightest = max(light.r, max(light.g, light.b));
            }
            if (brightest > knee) light *= rolledOff(brightest, knee, headroom) / brightest;
            return light;
        }

        kernel void probeTone(constant float4 *in [[buffer(0)]],
                              constant FlockUniforms &u [[buffer(1)]],
                              device float4 *out [[buffer(2)]],
                              uint id [[thread_position_in_grid]]) {
            float4 scene = in[3u * id];
            float4 orbs = in[3u * id + 1u];
            float around = in[3u * id + 2u].x;
            out[2u * id] = float4(toneLight(scene.xyz, scene.w, orbs.w, orbs.xyz, around, u),
                                  0.0);
            out[2u * id + 1u] = float4(oldToneLight(scene.xyz, orbs.xyz, u), 0.0);
        }
        """

    /// Each pixel through `toneLight` at `headroom`, with the panel's knee and accent margin,
    /// the tint at `tint` and Dense Light at `dense`, as the accents' library draws it, and
    /// through the old tone pass, which the library without the accents keeps: (new, old).
    static func toned(
        _ pixels: [Toned], headroom: Float, tint: Float = 0,
        margin: Float = Float(Tune.accentMargin.defaultValue), dense: Float = 0
    ) throws -> [(new: SIMD3<Float>, old: SIMD3<Float>)] {
        let device = try FlockRenderer.systemDevice()
        let library = try device.makeLibrary(
            source: FlockShaders.source + oldTone,
            options: FlockPipelines.compileOptions(accents: true))
        let pipeline = try device.makeComputePipelineState(
            function: FlockRenderer.function("probeTone", in: library))
        var uniforms = try FlockRenderer(device: device, particleCount: 64).makeUniforms(
            FlockRendererTests.quiet, dt: 0, headroom: headroom, width: 64, height: 64)
        uniforms.tone = SIMD4(
            headroom, FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.defaultValue)),
            1, 1)
        uniforms.tint.z = tint
        uniforms.raster.z = margin
        uniforms.dense.x = dense
        let values = pixels.flatMap {
            [SIMD4($0.sampled, $0.accent), SIMD4($0.orbs, $0.held), SIMD4($0.around, 0, 0, 0)]
        }
        let input = try #require(
            device.makeBuffer(
                bytes: values, length: values.count * MemoryLayout<SIMD4<Float>>.stride,
                options: .storageModeShared))
        let output = try #require(
            device.makeBuffer(
                length: values.count * MemoryLayout<SIMD4<Float>>.stride,
                options: .storageModeShared))
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(input, offset: 0, index: 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 1)
        encoder.setBuffer(output, offset: 0, index: 2)
        encoder.dispatchThreads(
            MTLSize(width: pixels.count, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let out = output.contents().bindMemory(to: SIMD4<Float>.self, capacity: values.count)
        return (0..<pixels.count).map {
            let new = out[2 * $0]
            let old = out[2 * $0 + 1]
            return (SIMD3(new.x, new.y, new.z), SIMD3(old.x, old.y, old.z))
        }
    }

    /// Pixels at every level from dark to past the cap, white and colored, with no accent,
    /// some and all of their light an accent, with orbs and without, held and not.
    static var everyPixel: [Toned] {
        var pixels: [Toned] = []
        for level: Float in [0, 0.2, 0.6, 0.95, 1.5, 3, 8, 40, 1e5] {
            for hue in [SIMD3<Float>(1, 1, 1), SIMD3(1, 0.4, 0.1), SIMD3(0.2, 0.5, 1)] {
                let sampled = hue * level
                let mean = (sampled.x + sampled.y + sampled.z) / 3
                for accent in [0, 0.5 * mean, mean] {
                    for orbs in [SIMD3<Float>.zero, SIMD3(2.5, 1.2, 0.4)] {
                        for held: Float in [0, 1] {
                            pixels.append(
                                Toned(sampled: sampled, accent: accent, orbs: orbs, held: held))
                        }
                    }
                }
            }
        }
        return pixels
    }

    /// Where the accents have no room, under a headroom of about 3.1, the accents' tone is the
    /// one from before 99t6, which the library without them keeps, to the bit, with the tint
    /// and without: the switch from one library's pipelines to the other's shows no jump.
    @Test func withNoRoomForAccentsTheToneIsTheOldOne() throws {
        for tint: Float in [0, 1] {
            for headroom: Float in [1, 2.5, 3.05] {
                let room = FlockRenderer.accentRoom(
                    knee: FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.initial)),
                    headroom: headroom, margin: Float(Tune.accentMargin.defaultValue))
                #expect(room <= 0, "room \(room) at \(headroom)")
                let accented = try Self.toned(Self.everyPixel, headroom: headroom, tint: tint)
                #expect(accented.allSatisfy { $0.new == $0.old }, "at \(headroom), \(tint)")
            }
        }
    }

    /// Dense Light (ADR 0285) at 0 is the tone with no light around any pixel, to the bit,
    /// however bright the light around it. At 1, a blue core's pixels, with the light around
    /// them far over the knee, come under the old plateau and the flock's cap, keep their order
    /// a clear step apart and stay bluer than the old tone left them, and at HDR headrooms
    /// above SDR white; a spark with dark surroundings is as it was, and a gap in the core, under
    /// the knee, is darker and never brighter (ADR 0579). Of two cores each as bright as its
    /// surroundings, the one ten times denser ends over a twentieth of the room brighter. Fails
    /// with `denser` returning its light, with the white scaled as the color (`denseWhite` 1) or
    /// with no rise (`denseRise` 0).
    @Test func denseLightBringsACoreUnderTheCapAndLeavesASparkAlone() throws {
        let blue = SIMD3<Float>(0.2, 0.5, 1)
        for headroom: Float in [1, 3.2, 8] {
            let around = Self.everyPixel.map { pixel -> Toned in
                var dense = pixel
                dense.around = 1e3
                return dense
            }
            let off = try Self.toned(Self.everyPixel, headroom: headroom, tint: 1, dense: 0)
            let offAround = try Self.toned(around, headroom: headroom, tint: 1, dense: 0)
            #expect(zip(off, offAround).allSatisfy { $0.new == $1.new }, "at \(headroom)")

            let knee = FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.defaultValue))
            let cap = min(headroom, knee + FlockRenderer.highlightRoom)
            let levels: [Float] = [8, 16, 32]
            let core = levels.map { Toned(sampled: blue * $0, around: 16) }
            let spark = Toned(sampled: blue * 32, around: 0.1)
            let dim = Toned(sampled: blue * (0.9 * knee), around: 16)
            let on = try Self.toned(core + [spark, dim], headroom: headroom, dense: 1)
            let plain = try Self.toned(core + [spark, dim], headroom: headroom, dense: 0)
            let tops = on.prefix(3).map { $0.new.max() }
            for (index, top) in tops.enumerated() {
                #expect(
                    top < plain[index].new.max() - 0.05 * (cap - knee), "\(tops) at \(headroom)")
                #expect(top < cap - 0.02 * (cap - knee), "\(tops) at \(headroom)")
                let saturation = { (light: SIMD3<Float>) in light.min() / light.max() }
                #expect(saturation(on[index].new) < saturation(plain[index].new) - 0.01)
            }
            #expect(tops[0] + 0.02 * (cap - knee) < tops[1] && tops[1] < tops[2], "\(tops)")
            if headroom > 3 { #expect(tops[0] > 1, "\(tops) at \(headroom)") }
            #expect(on[3].new == plain[3].new, "at \(headroom)")
            #expect(on[4].new.max() < 0.8 * plain[4].new.max(), "\(on[4]) at \(headroom)")

            let cores = try Self.toned(
                [4, 40].map { Toned(sampled: blue * $0, around: $0) }, headroom: headroom,
                dense: 1
            ).map { $0.new.max() }
            #expect(cores[1] > cores[0] + 0.05 * (cap - knee), "\(cores) at \(headroom)")
        }
    }

    /// On an HDR screen the hits' and the orbs' light passes the flock's cap, the knee plus
    /// `highlightRoom`, where the flock's never does, and comes back to it where it lights a
    /// whole area (`held`).
    @Test func theAccentsPassTheFlocksCap() throws {
        for headroom: Float in [3.2, 8] {
            let cap = 1 + FlockRenderer.highlightRoom
            let mass = Toned(sampled: SIMD3(repeating: 1e4))
            // A dense pixel a hit lit: four times the light, three quarters of it the hit's.
            let hit = Toned(sampled: SIMD3(repeating: 8), accent: 6)
            let orb = Toned(sampled: .zero, orbs: SIMD3(repeating: 6))
            var held = hit
            held.held = 1
            let out = try Self.toned([mass, hit, orb, held], headroom: headroom).map {
                $0.new.max()
            }
            // The flock's roll-off nears the cap as `knee + room * (1 - exp(-x / room))` and
            // the pixel is then scaled to it, which on some GPUs rounds an ulp over.
            #expect(out[0] <= cap + 1e-4, "the mass at \(headroom): \(out[0])")
            #expect(out[1] > cap + 0.02, "a hit at \(headroom): \(out[1])")
            #expect(out[2] > cap + 0.02, "an orb at \(headroom): \(out[2])")
            #expect(out[3] <= cap + 1e-4, "a held hit at \(headroom): \(out[3])")
        }
    }

    /// Below a headroom of about 3.1 the accents' peak is the flock's cap, both the headroom
    /// itself: a hit and the mass end at the same top, which neither passes.
    @Test func underTheFlocksCapTheAccentsShareItsTop() throws {
        for headroom: Float in [2, 2.5] {
            let mass = Toned(sampled: SIMD3(repeating: 1e4))
            let hit = Toned(sampled: SIMD3(repeating: 1e4), accent: 9000)
            let out = try Self.toned([mass, hit], headroom: headroom).map { $0.new.max() }
            #expect(abs(out[1] - out[0]) < 1e-3, "\(out) at \(headroom)")
            #expect(out[1] <= headroom && out[1] > headroom - 1e-3, "\(out) at \(headroom)")
        }
    }

    /// `accentHeld` over a 400 by 300 frame whose alpha is `accent` everywhere, at `pixels`.
    static func held(accent: Float, at pixels: [SIMD2<Float>]) throws -> [Float] {
        let device = try FlockRenderer.systemDevice()
        let probe = """
            kernel void probeHeld(texture2d<float, access::sample> accents [[texture(0)]],
                                  constant float2 *pixels [[buffer(0)]],
                                  constant FlockUniforms &u [[buffer(1)]],
                                  device float *out [[buffer(2)]],
                                  uint id [[thread_position_in_grid]]) {
                float2 pixel = pixels[id];
                float own = accents.read(uint2(pixel)).a;
                out[id] = accentHeld(own, 0.0, pixel, accents, u);
            }
            """
        let library = try device.makeLibrary(
            source: FlockShaders.source + probe,
            options: FlockPipelines.compileOptions(accents: true))
        let pipeline = try device.makeComputePipelineState(
            function: FlockRenderer.function("probeHeld", in: library))
        let (width, height) = (400, 300)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        let texels = [SIMD4<Float>](repeating: SIMD4(1, 1, 1, accent), count: width * height)
        texture.replace(
            region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: texels,
            bytesPerRow: width * MemoryLayout<SIMD4<Float>>.stride)
        var uniforms = try FlockRenderer(device: device, particleCount: 64).makeUniforms(
            FlockRendererTests.quiet, dt: 0, headroom: 8, width: width, height: height)
        uniforms.raster = SIMD4(0, 1, 0.1, 0)
        uniforms.tone.z = 1
        let output = try #require(
            device.makeBuffer(length: pixels.count * 4, options: .storageModeShared))
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setBytes(pixels, length: pixels.count * MemoryLayout<SIMD2<Float>>.stride, index: 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 1)
        encoder.setBuffer(output, offset: 0, index: 2)
        encoder.dispatchThreads(
            MTLSize(width: pixels.count, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let pointer = output.contents().bindMemory(to: Float.self, capacity: pixels.count)
        return Array(UnsafeBufferPointer(start: pointer, count: pixels.count))
    }

    /// A hit over the whole frame is held as much at its edges and corners as at its center,
    /// so its peak is the same there; and an alpha past half float's largest holds it, with
    /// no NaN.
    @Test func aWholeFrameHitIsHeldToItsEdges() throws {
        let pixels: [SIMD2<Float>] = [
            SIMD2(200.5, 150.5), SIMD2(0.5, 150.5), SIMD2(399.5, 150.5), SIMD2(200.5, 0.5),
            SIMD2(0.5, 0.5), SIMD2(399.5, 299.5), SIMD2(2.5, 297.5),
        ]
        for accent in [Float(2), .infinity] {
            let held = try Self.held(accent: accent, at: pixels)
            #expect(held.allSatisfy { $0 == held[0] }, "\(held) with \(accent)")
            #expect(held[0] == 1, "\(held) with \(accent)")
        }
    }

    /// As above in the lines' tiles, where the light around is taken once a block of pixels
    /// (`LookAround`): on a frame whose last blocks lie part over its edge, a hit over the whole
    /// frame is held whole at every edge and corner, and a struck pixel alone in the dark is not
    /// held. In a tall frame, whose surroundings are taken every two blocks, too. Fails with a
    /// block's points off the frame counted (`blockPoint` without its `min`),
    /// or with the ring's points off it (`ringOf` without its `continue`).
    @Test(arguments: [302, 2102]) func aWholeFrameHitIsHeldToItsEdgesInTheTiles(height: Int) throws
    {
        let width = 398
        let low = Float(height) - 0.5
        let pixels: [SIMD2<Float>] = [
            SIMD2(200.5, 150.5), SIMD2(0.5, 150.5), SIMD2(397.5, 150.5), SIMD2(200.5, 0.5),
            SIMD2(200.5, low), SIMD2(0.5, 0.5), SIMD2(397.5, low), SIMD2(2.5, low - 2),
        ]
        for accent in [Float(2), .infinity] {
            let held = try Self.heldInTiles(
                (width, height), at: pixels, accent: { _, _ in accent })
            #expect(held.allSatisfy { $0.held == 1 }, "\(held) with \(accent)")
            #expect(
                held.allSatisfy { abs($0.around / min(accent, 60000) - 1) < 1e-3 },
                "\(held) with \(accent)")
        }
        let spark = try Self.heldInTiles(
            (width, height), at: pixels, accent: { x, y in x == 200 && y == 150 ? 2 : 0 })
        #expect(spark[0].held == 0, "\(spark)")
    }

    /// The accent light `lookAround` finds round each of `pixels` and how far `accentHeld` holds
    /// them by it, over a frame of `size` drawn in the tiles with `accent` in its alpha.
    static func heldInTiles(
        _ size: (width: Int, height: Int), at pixels: [SIMD2<Float>],
        accent: (Int, Int) -> Float
    ) throws -> [(held: Float, around: Float)] {
        let device = try FlockRenderer.systemDevice()
        let probe = """
            kernel void probeAccentBlocks(texture2d<float, access::read> scene [[texture(0)]],
                                          texture2d<half, access::write> blocks [[texture(1)]],
                                          uint2 at [[thread_position_in_grid]]) {
                uint2 last = uint2(scene.get_width(), scene.get_height()) - 1u;
                float4 accents;
                for (uint near = 0; near < 4u; near++)
                    accents[near] = scene.read(blockPoint(at, near, last)).a;
                blocks.write(half4(blockFigures(float4(0.0), accents), 0.0h, 0.0h), at);
            }
            kernel void probeTiledHeld(texture2d<float, access::sample> scene [[texture(0)]],
                                       texture2d<float, access::sample> looked [[texture(2)]],
                                       constant float2 *pixels [[buffer(0)]],
                                       device float2 *out [[buffer(1)]],
                                       constant FlockUniforms &u [[buffer(2)]],
                                       uint2 at [[thread_position_in_grid]]) {
                float2 pixel = pixels[at.x];
                float around = lookedAt(looked, looked, pixel, u).y;
                float own = scene.read(uint2(pixel)).a;
                out[at.x] = float2(accentHeld(own, around, pixel, scene, u), around);
            }
            """
        let library = try device.makeLibrary(
            source: FlockShaders.tileSource + probe,
            options: FlockPipelines.compileOptions(accents: true))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: size.width, height: size.height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        let scene = try #require(device.makeTexture(descriptor: descriptor))
        let texels = (0..<size.width * size.height).map {
            SIMD4<Float>(1, 1, 1, accent($0 % size.width, $0 / size.width))
        }
        scene.replace(
            region: MTLRegionMake2D(0, 0, size.width, size.height), mipmapLevel: 0,
            withBytes: texels, bytesPerRow: size.width * MemoryLayout<SIMD4<Float>>.stride)
        descriptor.pixelFormat = .rg16Float
        descriptor.width = (size.width + LookAround.side - 1) / LookAround.side
        descriptor.height = (size.height + LookAround.side - 1) / LookAround.side
        descriptor.usage = [.shaderRead, .shaderWrite]
        let blocks = try #require(device.makeTexture(descriptor: descriptor))
        (descriptor.width, descriptor.height) = LookAround.size(
            width: size.width, height: size.height)
        let looked = try #require(device.makeTexture(descriptor: descriptor))
        var uniforms = try FlockRenderer(device: device, particleCount: 64).makeUniforms(
            FlockRendererTests.quiet, dt: 0, headroom: 8, width: size.width, height: size.height)
        uniforms.raster = SIMD4(1, 0, 0.1, 0)
        uniforms.tone.z = 1
        let output = try #require(
            device.makeBuffer(length: pixels.count * 8, options: .storageModeShared))
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let grid = MTLSize(width: blocks.width, height: blocks.height, depth: 1)
        // No tile known to be dark.
        let bare = try #require(
            device.makeBuffer(
                length: 4 * LineTiles.tiles(width: size.width, height: size.height),
                options: .storageModeShared))
        for (name, threads) in [
            ("probeAccentBlocks", grid), ("lookAround", grid),
            ("probeTiledHeld", MTLSize(width: pixels.count, height: 1, depth: 1)),
        ] {
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(
                try device.makeComputePipelineState(
                    function: FlockRenderer.function(name, in: library)))
            encoder.setTexture(scene, index: 0)
            encoder.setTexture(blocks, index: 1)
            encoder.setTexture(looked, index: 2)
            encoder.setBytes(
                pixels, length: pixels.count * MemoryLayout<SIMD2<Float>>.stride, index: 0)
            encoder.setBuffer(output, offset: 0, index: 1)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setBuffer(bare, offset: 0, index: LineTiles.bareIndex)
            encoder.dispatchThreadgroups(
                threads, threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
            encoder.endEncoding()
        }
        commands.commit()
        commands.waitUntilCompleted()
        let read = output.contents().bindMemory(to: SIMD2<Float>.self, capacity: pixels.count)
        return (0..<pixels.count).map { (read[$0].x, read[$0].y) }
    }

    /// Drawn at headroom 1, a frame with struck particles is the same to the bit whether the
    /// accents were drawn into the scene's alpha, for a second tone at 8, or not: the
    /// accents' draw pipelines leave the color as it was and the SDR tone reads no alpha. In
    /// the tiles and by the hardware.
    @Test(arguments: [false, true]) func atHeadroomOneTheDrawnAccentsChangeNothing(
        hardware: Bool
    ) async throws {
        try await FlockPipelines.accentsBuilt()
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 65536)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.trails] = hardware ? 1 : 0
        let target = try renderer.makeTarget(width: 240, height: 160)
        let second = try renderer.makeTarget(width: 240, height: 160)
        let steps = try #require(renderer.makeCommandBuffer())
        for _ in 0..<60 {
            renderer.encodeStep(features: FlockRendererTests.loud, dt: 1.0 / 60, on: steps)
        }
        try Self.strike(renderer, every: 8, on: steps)
        steps.commit()
        func frame(accents: Bool) throws -> [Float] {
            renderer.secondTone = accents ? (second, 8) : nil
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 0, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.pixels(of: target)
        }
        let plain = try frame(accents: false)
        let accented = try frame(accents: true)
        #expect(plain.contains { $0 > 0.5 })
        #expect(accented == plain)
    }

    /// A run at headroom 1 throughout, as on an SDR screen, never compiles the HDR accents'
    /// library, even with struck particles; the first frame with room for them starts it.
    @Test func atHeadroomOneTheAccentsAreNeverCompiled() throws {
        let device = try FlockRenderer.systemDevice()
        let pipelines = try FlockPipelines(device: device)
        let renderer = try FlockRenderer(device: device, particleCount: 4096, pipelines: pipelines)
        renderer.tuning[.director] = 0
        let target = try renderer.makeTarget(width: 120, height: 80)
        func frame(_ headroom: Float) throws {
            let commands = try #require(renderer.makeCommandBuffer())
            try Self.strike(renderer, every: 8, on: commands)
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: headroom,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        for _ in 0..<30 { try frame(1) }
        #expect(!pipelines.accents.wasAsked)
        try frame(8)
        #expect(pipelines.accents.wasAsked)
    }

    /// A headroom that rises past the accents' room mid-run, as when the window moves to an
    /// XDR screen or the brightness goes down, switches the frame to the accents' pipelines
    /// with no jump under the knee: a struck flock's pixels that were under it are what they
    /// were, to a half's rounding, and the struck particles pass the flock's cap. Drawn in
    /// the tiles and by the hardware.
    @Test(arguments: [false, true]) func aHeadroomChangeMakesNoJumpUnderTheKnee(hardware: Bool)
        async throws
    {
        try await FlockPipelines.accentsBuilt()
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 65536)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.hitLight] = Tune.hitLight.range.upperBound
        // Trails keep the scene, which the tiles don't draw; a step of 0 starts it over.
        renderer.tuning[.trails] = hardware ? 1 : 0
        let target = try renderer.makeTarget(width: 480, height: 320)
        let steps = try #require(renderer.makeCommandBuffer())
        for _ in 0..<60 {
            renderer.encodeStep(features: FlockRendererTests.loud, dt: 1.0 / 60, on: steps)
        }
        try Self.strike(renderer, every: 64, on: steps)
        steps.commit()
        func frame(_ headroom: Float) throws -> [Float] {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 0, headroom: headroom,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.pixels(of: target)
        }
        let before = try frame(3.05)
        let after = try frame(3.3)
        let again = try frame(3.05)
        #expect(again == before, "the same frame drawn twice differs")
        var under = 0
        var worst: Float = 0
        for pixel in stride(from: 0, to: before.count, by: 4)
        where max(before[pixel], before[pixel + 1], before[pixel + 2]) < 1 {
            under += 1
            for channel in pixel..<pixel + 3 {
                worst = max(worst, abs(after[channel] - before[channel]))
            }
        }
        #expect(under > 1000)
        #expect(worst <= 1e-3, "a pixel under the knee moved by \(worst)")
        let cap = 1 + FlockRenderer.highlightRoom
        #expect(after.contains { $0 > cap + 0.02 }, "no accent past the cap")
        #expect(!before.contains { $0 > cap + 1e-3 })
    }

    /// With Trails on, the trail a run kept while it drew without the accents, at headroom 1,
    /// isn't read as accent light once the headroom is 8: the first frame with the accents is
    /// the frame of a run that had them all along, to the bit. Read as accent light, the plain
    /// pipelines' alpha brightened the kept flock's brightest pixels by up to 0.19.
    @Test func aTrailKeptWithoutTheAccentsIsNoAccent() async throws {
        try await FlockPipelines.accentsBuilt()
        func run(from first: Float) throws -> [Float] {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16384)
            renderer.tuning[.director] = 0
            renderer.tuning.silenceSwarm()
            renderer.tuning[.trails] = 1
            // The highlights' room opens at headroom 8 alone (ADR 0532).
            renderer.tuning[.hdrHighlights] = 0
            let target = try renderer.makeTarget(width: 240, height: 160)
            for frame in 0..<20 {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.loud, dt: 1.0 / 60,
                    headroom: frame < 19 ? first : 8, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            return try renderer.pixels(of: target)
        }
        let switched = try run(from: 1)
        let throughout = try run(from: 8)
        #expect(throughout.contains { $0 > 1.5 }, "no pixel well past the knee")
        let moved = zip(switched, throughout).map { abs($0 - $1) }.max() ?? .nan
        #expect(moved == 0, "the first frame with the accents moved a pixel by \(moved)")
    }

    /// Sets every `every`th particle's hit (the lights' alpha) to a whole one, the rest to
    /// none (none at all for 0), on `commands`.
    static func strike(_ renderer: FlockRenderer, every: Int, on commands: MTLCommandBuffer)
        throws
    {
        let count = renderer.lights.length / MemoryLayout<SIMD4<UInt16>>.stride
        let hits = (0..<count).map {
            SIMD4<UInt16>(0, 0, 0, every > 0 && $0 % every == 0 ? 0x3C00 : 0)
        }
        let shared = try #require(
            renderer.device.makeBuffer(
                bytes: hits, length: renderer.lights.length, options: .storageModeShared))
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: shared, sourceOffset: 0, to: renderer.lights, destinationOffset: 0,
            size: renderer.lights.length)
        blit.endEncoding()
    }

    /// A flock stepped a second on a loud signal, then every `every`th particle hit as hard as
    /// a hit goes (none for 0), then a frame drawn at `headroom`, and with `second` also by the
    /// second tone: each frame's brightest value and the share of its lit pixels (over 0.1)
    /// past the flock's cap.
    /// `dense` draws four times the particles into a quarter of the pixels, several a pixel
    /// where the flock is, as 2 million are at full size; otherwise a pixel holds one or none.
    static func struck(every: Int, headroom: Float, second: Float? = nil, dense: Bool = false)
        throws -> [(brightest: Float, past: Float)]
    {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: dense ? 262_144 : 65536)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        // The strongest hit the panel allows, so a few struck particles reach well into the
        // 0.1 of room past the flock's cap at headroom 3.2 whatever the frame's spread.
        renderer.tuning[.hitLight] = Tune.hitLight.range.upperBound
        let (width, height) = dense ? (240, 160) : (480, 320)
        let target = try renderer.makeTarget(width: width, height: height)
        let steps = try #require(renderer.makeCommandBuffer())
        for _ in 0..<60 {
            renderer.encodeStep(features: FlockRendererTests.loud, dt: 1.0 / 60, on: steps)
        }
        // The hit is the lights' alpha, which the next step fades from.
        try Self.strike(renderer, every: every, on: steps)
        let other = try second.map { (try renderer.makeTarget(width: width, height: height), $0) }
        renderer.secondTone = other
        renderer.encodeFrame(
            into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: headroom,
            on: steps)
        steps.commit()
        steps.waitUntilCompleted()
        let cap = 1 + FlockRenderer.highlightRoom
        return try ([target] + (other.map { [$0.0] } ?? [])).map {
            let pixels = try renderer.pixels(of: $0)
            let values = stride(from: 0, to: pixels.count, by: 4).map {
                max(pixels[$0], pixels[$0 + 1], pixels[$0 + 2])
            }
            return (
                values.max() ?? .nan,
                Float(values.filter { $0 > cap + 0.01 }.count)
                    / Float(max(values.filter { $0 > 0.1 }.count, 1))
            )
        }
    }

    /// Drawn: a few struck particles' pixels pass the flock's cap at headroom 3.2 and 8, from
    /// the lines' tiles through the scene's alpha to the last pass, where the unstruck flock's
    /// don't; a hit across the whole of a dense flock passes it in under a fifth of the flock's
    /// pixels, at its rims and between its clumps, where without the hold (`accentHeld`) nearly
    /// all of them do; and the second tone splits the accents at its own headroom, the
    /// screen's at 1.
    @Test func aHitsLightPassesTheFlocksCapWhereItIsSmall() async throws {
        try await FlockPipelines.accentsBuilt()
        let cap = 1 + FlockRenderer.highlightRoom
        for headroom: Float in [3.2, 8] {
            let unstruck = try Self.struck(every: 0, headroom: headroom)[0]
            let few = try Self.struck(every: 64, headroom: headroom)[0]
            let all = try Self.struck(every: 1, headroom: headroom, dense: true)[0]
            #expect(unstruck.brightest <= cap, "unstruck at \(headroom): \(unstruck)")
            #expect(few.brightest > cap + 0.02, "a few struck at \(headroom): \(few)")
            #expect(all.past < 0.2, "all struck at \(headroom): \(all)")
        }
        let frames = try Self.struck(every: 64, headroom: 1, second: 8)
        #expect(frames[0].brightest <= 1, "the screen's: \(frames[0])")
        #expect(frames[1].brightest > cap + 0.02, "the second tone's: \(frames[1])")
    }

    /// Dense Light reaches the tone pass from the panel (ADR 0285): a dense flock, several
    /// particles a pixel, drawn twice from one state, at Dense Light's default and at 0. At the
    /// default its densest pixels come down, a gap among them under the knee too, and none goes
    /// up; most of what is under the knee, with nothing bright round it, is as it was, to the bit. The counts the ceiling and the director read, near white and the focus
    /// cells, are the same to the count, so over frames where the ceiling acts the exposure
    /// stays as at 0. Fails with the uniform left unset
    /// (`uniforms.dense` at zero), or with the counts reading the light Dense Light drew
    /// (`float3 counted = light;` and nothing after it).
    @Test func denseLightReachesTheTonePass() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 262_144)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        let target = try renderer.makeTarget(width: 240, height: 160)
        let steps = try #require(renderer.makeCommandBuffer())
        for _ in 0..<60 {
            renderer.encodeStep(features: FlockRendererTests.loud, dt: 1.0 / 60, on: steps)
        }
        steps.commit()
        // The frame's pixels and the white count's counters, copied once the count is read.
        func frame(_ dense: Double) throws -> (pixels: [Float], counts: [UInt32]) {
            renderer.tuning[.denseLight] = dense
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 0, headroom: 1,
                on: commands)
            let read = DispatchSemaphore(value: 0)
            let counts = Counts()
            commands.addCompletedHandler { [whiteCount = renderer.whiteCount] _ in
                let buffer = whiteCount.buffer.contents().bindMemory(
                    to: UInt32.self, capacity: WhiteCount.counters)
                counts.values = Array(
                    UnsafeBufferPointer(start: buffer, count: WhiteCount.counters))
                read.signal()
            }
            commands.commit()
            commands.waitUntilCompleted()
            read.wait()
            return (try renderer.pixels(of: target), counts.values)
        }
        let (off, offCounts) = try frame(0)
        let (on, onCounts) = try frame(Tune.denseLight.defaultValue)
        let slots = WhiteCount.slots
        let whites = offCounts[slots..<2 * slots].reduce(0, +)
        #expect(whites > 0 && offCounts == onCounts, "\(whites) near white at 0")
        let knee = FlockRenderer.knee(headroom: 1, share: Float(Tune.knee.defaultValue))
        var (lowered, raised, under, movedUnder) = (0, 0, 0, 0)
        for pixel in stride(from: 0, to: off.count, by: 4) {
            let before = max(off[pixel], off[pixel + 1], off[pixel + 2])
            let after = max(on[pixel], on[pixel + 1], on[pixel + 2])
            if after < before - 0.01 { lowered += 1 }
            if after > before + 1e-3 { raised += 1 }
            if before < knee {
                under += 1
                if on[pixel..<pixel + 3] != off[pixel..<pixel + 3] { movedUnder += 1 }
            }
        }
        #expect(lowered > 50 && raised == 0, "\(lowered) lowered, \(raised) raised")
        #expect(
            under > 1000 && movedUnder < under / 5, "\(movedUnder) of \(under) under the knee moved"
        )
    }

    /// The counters a command buffer's handler copied out.
    final class Counts: @unchecked Sendable {
        var values: [UInt32] = []
    }

    /// No pixel passes the headroom, with the panel's margin and with none, but by a float's
    /// rounding in the flock's roll-off, which the half-float target takes off.
    @Test func theAccentsNeverPassTheHeadroom() throws {
        for headroom: Float in [1.5, 3.2, 8] {
            for margin: Float in [0, Float(Tune.accentMargin.defaultValue)] {
                let out = try Self.toned(
                    Self.everyPixel, headroom: headroom, tint: 1, margin: margin)
                let brightest = out.map { $0.new.max() }.max() ?? .nan
                #expect(
                    brightest <= headroom * (1 + 1e-6),
                    "\(brightest) at \(headroom), margin \(margin)")
            }
        }
    }
}

extension FlockPipelines {
    /// Waits for the HDR accents' pipelines on the system's device, which a frame with room
    /// for them only starts compiling, for a test or a run that draws them from its first
    /// frame.
    static func accentsBuilt() async throws {
        let accents = try forDevice(FlockRenderer.systemDevice()).accents
        guard await accents.built() != nil else {
            throw VisualizerError(description: "The HDR accents' pipelines didn't compile.")
        }
    }
}
