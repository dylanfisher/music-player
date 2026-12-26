import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// What the shaders do with the color expansion (ADR 0258): the harmonies, heat turned to
/// color, the depth hue, the density ramp, the layers' accents and the lightning.
@Suite(.serialized, .largeStack) struct ColorShaderTests {
    static let particles = 65536

    /// A renderer with the director off, `configure`d, stepped `frames` frames with no audio.
    static func renderer(
        frames: Int = 240, _ configure: (FlockRenderer) -> Void = { _ in }
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        configure(made)
        let commands = try #require(made.makeCommandBuffer())
        for _ in 0..<frames {
            made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
        return made
    }

    static func rgb(_ light: SIMD4<Float>) -> SIMD3<Float> { SIMD3(light.x, light.y, light.z) }

    /// The lit particles' mean whiteness, the lowest channel over the highest, and the mean
    /// of their light.
    static func whiteness(_ lights: [SIMD4<Float>]) -> (white: Float, light: Float) {
        var white: Float = 0
        var light: Float = 0
        var count: Float = 0
        for value in lights.map(rgb) where value.max() > 1e-4 {
            white += value.min() / value.max()
            light += value.x + value.y + value.z
            count += 1
        }
        return (white / count, light / count)
    }

    /// A color's hue, 0 to 1, from its channels.
    static func hue(_ c: SIMD3<Float>) -> Float {
        let high = c.max()
        let chroma = high - c.min()
        guard chroma > 1e-5 else { return 0 }
        var h: Float
        if high == c.x {
            h = (c.y - c.z) / chroma
        } else if high == c.y {
            h = 2 + (c.z - c.x) / chroma
        } else {
            h = 4 + (c.x - c.y) / chroma
        }
        h /= 6
        return h - h.rounded(.down)
    }

    /// The centers, in twelfths of the wheel, of the runs of twelfths that each hold over a
    /// twentieth of the saturated particles.
    static func clusters(_ lights: [SIMD4<Float>]) -> [Float] {
        var bins = [Float](repeating: 0, count: 12)
        var total: Float = 0
        for value in lights.map(rgb) where value.max() > 1e-4 {
            guard (value.max() - value.min()) / value.max() > 0.5 else { continue }
            bins[min(Int(Self.hue(value) * 12), 11)] += 1
            total += 1
        }
        let marked = bins.map { $0 > 0.05 * total }
        // Start after a gap, so no run is split by the wrap.
        guard let gap = marked.firstIndex(of: false) else { return [] }
        var runs: [Float] = []
        var start: Int?
        for offset in 1...12 {
            let index = (gap + offset) % 12
            if marked[index], start == nil { start = offset }
            if !marked[index] || offset == 12, let from = start {
                let end = marked[index] ? offset : offset - 1
                runs.append(
                    (Float(gap) + Float(from + end) / 2 + 0.5).truncatingRemainder(dividingBy: 12))
                start = nil
            }
        }
        return runs
    }

    func palette(_ palette: Palette) -> (FlockRenderer) -> Void {
        { $0.tuning[.palette] = Double(Palette.allCases.firstIndex(of: palette)!) }
    }

    /// The palettes' own split, with the Formation Light at 0: under it a free flock is toned
    /// by side as well (ADR 0396), which `theFormationLightTonesAFreeComplementBySide` pins.
    @Test func complementAndTriadSplitTheFlockIntoTwoAndThreeHues() throws {
        for (kind, count) in [(Palette.complement, 2), (Palette.triad, 3)] {
            let lights = try Self.renderer {
                self.palette(kind)($0)
                $0.tuning[.formationLight] = 0
            }.readLights()
            let found = Self.clusters(lights).sorted()
            #expect(found.count == count, "\(kind): \(found)")
            guard found.count == count else { continue }
            // Evenly round the wheel, within half a twelfth.
            for (first, second) in zip(found, found.dropFirst() + [found[0] + 12]) {
                #expect(abs((second - first) - 12 / Float(count)) < 1.5, "\(kind): \(found)")
            }
        }
    }

    /// Under the Formation Light a free flock in the complement is toned by side (ADR 0396), as
    /// an older formation is (ADR 0298), so a dense stretch keeps a hue instead of adding its
    /// particles' opposite hues up to gray: the particles on the light's side lean warmer, red
    /// over blue, than those on the other by over 0.2 of their light. Fails if the free looks
    /// aren't relit, where the complement's two hues lie the same on both sides.
    @Test func theFormationLightTonesAFreeComplementBySide() throws {
        let renderer = try Self.renderer(palette(.complement))
        let u = try #require(renderer.lastStep)
        let view = SIMD3(u.noteShape.x, u.noteShape.y, u.noteShape.z)
        let way = SIMD3(u.shapeLight.x, u.shapeLight.y, u.shapeLight.z)
        let aside = way - simd_dot(way, view) * view
        var warmth: [Bool: (sum: Float, count: Float)] = [:]
        for (light, position) in zip(try renderer.readLights(), try renderer.readPositions()) {
            let color = Self.rgb(light)
            guard color.max() > 1e-4 else { continue }
            let lit = simd_dot(SIMD3(position.x, position.y, position.z), aside) > 0
            let was = warmth[lit] ?? (0, 0)
            warmth[lit] = (was.sum + (color.x - color.z) / color.max(), was.count + 1)
        }
        let near = try #require(warmth[true])
        let far = try #require(warmth[false])
        let gap = near.sum / near.count - far.sum / far.count
        #expect(u.form == .zero && u.shapeLight.w > 0)
        #expect(gap > 0.2, "warmth on the light's side over the other's \(gap)")
    }

    @Test func shadowsAreCoolWhereSlowAndWarmWhereFast() throws {
        let renderer = try Self.renderer(palette(.shadows))
        let lights = try renderer.readLights()
        let speeds = try renderer.readVelocities().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
        let order = speeds.indices.sorted { speeds[$0] < speeds[$1] }
        func warmth(_ indices: ArraySlice<Int>) -> Float {
            let values = indices.map { Self.rgb(lights[$0]) }.filter { $0.max() > 1e-4 }
            return values.map { ($0.x - $0.z) / $0.max() }.reduce(0, +) / Float(values.count)
        }
        let slow = warmth(order[0..<order.count / 4])
        let fast = warmth(order[(order.count * 3 / 4)...])
        #expect(slow < -0.2 && fast > slow + 0.3, "slow \(slow), fast \(fast)")
    }

    @Test func heatTurnsToColorInsteadOfWhite() throws {
        func run(_ share: Double) throws -> (white: Float, light: Float) {
            let lights = try Self.renderer {
                $0.tuning[.heat] = 1
                $0.tuning[.whiteHot] = 0
                $0.tuning[.heatColor] = share
            }.readLights()
            return Self.whiteness(lights)
        }
        let white = try run(0)
        let color = try run(1)
        #expect(color.white < white.white - 0.05, "\(color) against \(white)")
        #expect(color.light > 0.8 * white.light, "\(color) against \(white)")
    }

    @Test func heatToColorAddsNoNearWhite() throws {
        func nearWhite(_ share: Double) throws -> Int {
            let lights = try Self.renderer {
                $0.tuning[.heat] = 1
                $0.tuning[.whiteHot] = 0
                $0.tuning[.heatColor] = share
            }.readLights()
            return lights.filter { Self.rgb($0).max() >= 0.9 }.count
        }
        let plain = try nearWhite(0)
        let colored = try nearWhite(0.6)
        #expect(plain > 0, "the scene has no light near white to compare")
        #expect(colored <= plain, "\(colored) near white against \(plain)")
    }

    /// The intensity's whiteness turns to color with Heat to Color, as the heat's wash does.
    @Test func theIntensitysWhitenessTurnsToColor() throws {
        func run(_ share: Double) throws -> (white: Float, light: Float) {
            let lights = try Self.renderer {
                $0.tuning[.heat] = 0
                $0.tuning[.heatColor] = share
                $0.whiteness = 0.5
            }.readLights()
            return Self.whiteness(lights)
        }
        let white = try run(0)
        let color = try run(1)
        #expect(color.white < white.white - 0.05, "\(color) against \(white)")
    }

    /// A struck particle with no hue gets no brighter for Heat to Color: there is no color to
    /// turn its wash to.
    @Test func aStruckGrayParticleGetsNoBrighterForHeatToColor() throws {
        func struck(_ share: Double) throws -> (light: Float, count: Int) {
            let renderer = try Self.renderer {
                $0.tuning[.saturation] = 0
                $0.tuning[.depthHue] = 0
                $0.tuning[.heatColor] = share
            }
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.events.startShock(at: renderer.orbs.orbs[0].position, size: 1)
            for _ in 0..<8 { renderer.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands) }
            commands.commit()
            commands.waitUntilCompleted()
            let hit = try renderer.readLights().filter { $0.w > 0.2 }
            return (hit.map { Self.rgb($0).max() }.reduce(0, +), hit.count)
        }
        let plain = try struck(0)
        let colored = try struck(0.6)
        #expect(plain.count > 100 && colored.count == plain.count, "\(plain), \(colored)")
        #expect(colored.light < plain.light * 1.01, "\(colored.light) against \(plain.light)")
    }

    /// Tracer fire shows a packed body none of which is fast enough to be hot, and leaves the loose
    /// particles dark.
    @Test func tracerFireLightsThePackedParticles() throws {
        let (packed, loose) = try packedAndLoose(.tracer)
        #expect(packed > 4 * loose, "\(packed), \(loose)")
    }

    /// Embers show a packed body too slow to be hot, and leave the loose particles dark.
    @Test func embersLightThePackedParticles() throws {
        let (packed, loose) = try packedAndLoose(.ember)
        #expect(packed > 4 * loose, "\(packed), \(loose)")
    }

    /// The median light of a slow flock's packed particles and of its loose ones in `palette`.
    private func packedAndLoose(_ palette: Palette) throws -> (packed: Float, loose: Float) {
        let renderer = try Self.renderer(frames: 60) {
            self.palette(palette)($0)
            $0.tuning[.heat] = 0
        }
        let settle = try #require(renderer.lastStep).steer.z
        var (packed, loose): ([Float], [Float]) = ([], [])
        for (light, velocity) in zip(try renderer.readLights(), try renderer.readVelocities()) {
            let crowd = velocity.w / settle - 1
            if crowd > 0.6 { packed.append(Self.rgb(light).max()) }
            if crowd < 0 { loose.append(Self.rgb(light).max()) }
        }
        #expect(packed.count > 500 && loose.count > 500, "\(packed.count), \(loose.count)")
        func usual(_ lights: [Float]) -> Float { lights.sorted()[lights.count / 2] }
        return (usual(packed), usual(loose))
    }

    /// A layer's accent keeps the palette's brightness: on the dark tracer palette no accented
    /// particle is brighter than it was.
    @Test func theLayersAccentsKeepTheirPalettesBrightness() throws {
        func lights(_ accents: SIMD3<Float>) throws -> [SIMD4<Float>] {
            try Self.renderer {
                $0.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .tracer)!)
                $0.tuning[.heat] = 0
                $0.colors.accents = accents
            }.readLights()
        }
        let plain = try lights(.zero)
        let accented = try lights(SIMD3(0.1, 0.1, 0.1))
        let brighter = zip(plain, accented).filter {
            Self.rgb($1).max() > Self.rgb($0).max() * 1.01 + 1e-4
        }.count
        #expect(brighter == 0, "\(brighter) accented particles brighter than the palette")
    }

    @Test func nearParticlesAreWarmAndFarOnesCool() throws {
        func correlation(_ depthHue: Double) throws -> Float {
            let renderer = try Self.renderer {
                $0.tuning[.depthHue] = depthHue
                $0.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .mono)!)
                $0.tuning[.monoAccents] = 1
            }
            let lights = try renderer.readLights()
            let view = try #require(renderer.lastStep).viewProjection
            let positions = try renderer.readPositions()
            var pairs: [(Float, Float)] = []
            for (light, position) in zip(lights, positions) where light.x + light.z > 1e-4 {
                let depth = (view * SIMD4(position.x, position.y, position.z, 1)).w
                pairs.append((depth, (light.x - light.z) / (light.x + light.z)))
            }
            let n = Float(pairs.count)
            let meanA = pairs.map(\.0).reduce(0, +) / n
            let meanB = pairs.map(\.1).reduce(0, +) / n
            let both = pairs.map { ($0.0 - meanA) * ($0.1 - meanB) }.reduce(0, +)
            let a = pairs.map { ($0.0 - meanA) * ($0.0 - meanA) }.reduce(0, +)
            let b = pairs.map { ($0.1 - meanB) * ($0.1 - meanB) }.reduce(0, +)
            return both / (a * b).squareRoot()
        }
        let off = try correlation(0)
        let on = try correlation(1)
        #expect(abs(off) < 0.1 && on < -0.5, "off \(off), on \(on)")
    }

    /// The mean whiteness of the lit pixels of a frame drawn at `densityRamp`, from a flock
    /// stacked on a small target with light to spare.
    static func stacked(_ densityRamp: Double) throws -> Float {
        let renderer = try Self.renderer(frames: 60) {
            $0.tuning[.densityRamp] = densityRamp
            $0.tuning[.brightness] = 1
            $0.tuning[.heat] = 0
            $0.tuning[.saturation] = 0.3
        }
        let target = try renderer.makeTarget(width: 24, height: 16)
        let commands = try #require(renderer.makeCommandBuffer())
        renderer.encodeFrame(
            into: target, features: FlockRendererTests.quiet, dt: 1.0 / 60, headroom: 1,
            on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let pixels = try renderer.pixels(of: target)
        var white: Float = 0
        var count: Float = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let value = SIMD3(pixels[index], pixels[index + 1], pixels[index + 2])
            guard value.max() > 0.8 else { continue }
            white += value.min() / value.max()
            count += 1
        }
        #expect(count > 10, "\(count) lit pixels")
        return white / max(count, 1)
    }

    @Test func theDensityRampTakesTheWhiteOutOfAnOverlap() throws {
        let off = try Self.stacked(0)
        let on = try Self.stacked(1)
        #expect(on < 0.8 * off, "\(on) against \(off)")
    }

    @Test func theLayersHoldOneHueAndRecolorAShareOfTheParticles() throws {
        let plain = try Self.renderer().readLights()
        let bare = try Self.renderer { $0.colors.richness = 0 }.readLights()
        #expect(Self.whiteness(bare).white > Self.whiteness(plain).white + 0.2)
        let hues = Set(Self.clusters(bare).map { Int($0) })
        #expect(hues.count <= 1, "\(hues)")
        let accented = try Self.renderer {
            $0.colors.accents = SIMD3(0.2, 0, 0)
        }.readLights()
        let changed = zip(plain, accented).filter {
            simd_length(Self.rgb($0) - Self.rgb($1)) > 1e-3
        }.count
        let share = Float(changed) / Float(plain.count)
        #expect(abs(share - 0.2) < 0.03, "\(share)")
    }

    /// The slow trails' red against blue, after drawing for a few seconds and then fading for
    /// a few more, `cooling` the panel's value, with the lines drawn in tiles or not.
    static func cooled(_ cooling: Double, tiles: Bool) throws -> (drawn: Float, faded: Float) {
        let renderer = try LightCeilingTests.trailing()
        renderer.rasterizes = renderer.rasterizes && tiles
        renderer.tuning[.trailCooling] = cooling
        renderer.tuning[.tailFade] = 0
        renderer.colors.warmth = 1
        let target = try renderer.makeTarget(width: 320, height: 180)
        func ratio() throws -> Float {
            var sums = SIMD3<Float>.zero
            for (index, value) in try renderer.readSlowTrails().enumerated() where index % 4 != 3 {
                sums[index % 4] += value
            }
            return sums.x / max(sums.z, 1e-6)
        }
        _ = try LightCeilingTests.run(renderer, into: target, seconds: 3)
        let drawn = try ratio()
        renderer.ambience.trail = 0
        _ = try LightCeilingTests.run(renderer, into: target, seconds: 3)
        return (drawn, try ratio())
    }

    @Test func slowTrailsCoolInColorAsTheyFadeOnEitherPath() throws {
        for tiles in [true, false] {
            let still = try Self.cooled(0, tiles: tiles)
            let cooled = try Self.cooled(1, tiles: tiles)
            #expect(abs(still.faded / still.drawn - 1) < 0.15, "tiles \(tiles): \(still)")
            #expect(cooled.faded > 1.5 * cooled.drawn, "tiles \(tiles): \(cooled)")
        }
    }

    @Test func lightningShowsOnABigAccentAndLightsOnlyParticles() throws {
        func frame(weight: Double) throws -> (active: Bool, pixels: [Float], lights: [SIMD4<Float>])
        {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16_384)
            renderer.tuning[.director] = 0
            renderer.tuning.silenceSwarm()
            renderer.tuning[.chainLightning] = weight
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.3), level: 0.5, onsets: .zero, isTapped: true)
            features.accents.accentStrength = 1
            features.accents.hiHatPulse = 1
            let target = try renderer.makeTarget(width: 320, height: 180)
            var pixels: [Float] = []
            for _ in 0..<20 {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: 1.0 / 60, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                pixels = try renderer.pixels(of: target)
            }
            return (renderer.lightning.isActive, pixels, try renderer.readLights())
        }
        let off = try frame(weight: 0)
        let on = try frame(weight: 1)
        #expect(!off.active && on.active)
        // Particles along the grid front flash much brighter; pixels with no particle stay dark.
        var litParticles = 0
        for (a, b) in zip(on.lights, off.lights) {
            let sumA = a.x + a.y + a.z
            let sumB = b.x + b.y + b.z
            if sumA - sumB > 0.5 { litParticles += 1 }
        }
        #expect(litParticles > 20, "\(litParticles) particles flashed")
        let brighter = zip(on.pixels, off.pixels).filter { $0 - $1 > 0.1 }.count / 3
        #expect(brighter > 10, "\(brighter) pixels brighter")
        // Verify no empty pixel outside particles was drawn over: any pixel that was black in
        // `off` stays near black unless a moving particle landed on it.
        var emptyLit = 0
        for index in stride(from: 0, to: off.pixels.count, by: 4) {
            let wasBlack = off.pixels[index] + off.pixels[index + 1] + off.pixels[index + 2] < 1e-4
            let nowLit = on.pixels[index] + on.pixels[index + 1] + on.pixels[index + 2] > 0.05
            if wasBlack && nowLit { emptyLit += 1 }
        }
        #expect(emptyLit < 320 * 180 / 10, "\(emptyLit) empty pixels lit")
    }

    /// The lights after one more step, from the same particles, with the palette easing
    /// `from` to `to` at `share` (`FlockUniforms.palette`).
    static func easedLights(_ from: Palette, _ to: Palette, share: Float) throws -> [SIMD4<Float>] {
        let made = try Self.renderer(frames: 60)
        made.steerUniforms = { $0.palette = SIMD4(from.index, to.index, share, $0.palette.w) }
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        return try made.readLights()
    }

    /// The largest difference between two sets of lights, in half-float ulps of the larger.
    static func ulpsApart(_ a: [SIMD4<Float>], _ b: [SIMD4<Float>]) -> Float {
        zip(a, b).map { pair in
            (0..<3).map { channel in
                let (x, y) = (pair.0[channel], pair.1[channel])
                return abs(x - y) / max(Float(Float16(max(x, y)).ulp), .leastNormalMagnitude)
            }.max()!
        }.max()!
    }

    /// The light takes the orbs' hues wherever the palette eased to is the hues, whatever it
    /// eased from: a palette of its own skips the orbs' loop (ADR 0251), and the hues' light
    /// stays within a half-float ulp of the hues' alone.
    @Test func aPaletteOfHuesLightsAsBefore() throws {
        let hues = try Self.easedLights(.hues, .hues, share: 1)
        for from in [Palette.mono, .ember] {
            let apart = Self.ulpsApart(try Self.easedLights(from, .hues, share: 1), hues)
            #expect(apart <= 1, "from \(from): \(apart) ulps")
        }
    }

    /// An ease between the hues and a palette of its own keeps the orbs' hues for the whole
    /// ease, either way: each particle's light is its two palettes' lights mixed at the share.
    /// The orbs' loop bounded by the palette eased to alone left the hues black easing to
    /// mono.
    @Test func anEaseWithTheHuesKeepsTheOrbsHues() throws {
        let hues = try Self.easedLights(.hues, .hues, share: 1)
        let mono = try Self.easedLights(.mono, .mono, share: 1)
        for share: Float in [0.1, 0.5, 0.9] {
            for (from, to) in [(Palette.hues, Palette.mono), (.mono, .hues)] {
                let eased = try Self.easedLights(from, to, share: share)
                let (start, end) = from == .hues ? (hues, mono) : (mono, hues)
                var off: Float = 0
                var total: Float = 0
                for index in eased.indices {
                    let mixed =
                        Self.rgb(start[index]) + (Self.rgb(end[index]) - Self.rgb(start[index]))
                        * share
                    off += simd_length(Self.rgb(eased[index]) - mixed)
                    total += simd_length(mixed)
                }
                #expect(off / total < 0.01, "\(from) to \(to) at \(share): \(off / total)")
            }
        }
    }

    @Test func theHarmoniesAreAmongTheLooksTheDirectorPicks() {
        for palette in [Palette.complement, .triad, .shadows] {
            #expect(Palette.picks.contains(palette))
            #expect(LookDirector.weight(palette, .neutral) > 0)
            #expect(
                LookDirector.weight(
                    palette,
                    TrackCharacter.Traits(
                        hardness: 0, pace: 0, drops: 0, calm: 1)) > 0)
        }
    }
}
