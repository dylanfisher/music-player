import Testing

@testable import Choreography

@Suite struct TuningValuesTests {
    @Test func everyParameterHasAUniqueIdentifierAndLabel() {
        let identifiers = Tune.allCases.map { $0.rawValue.lowercased() }
        #expect(Set(identifiers).count == identifiers.count)
        for group in Tune.Group.allCases {
            let labels = Tune.allCases.filter { $0.group == group }.map(\.label)
            #expect(Set(labels).count == labels.count, "\(group)")
            #expect(!labels.isEmpty, "\(group) has no parameters")
        }
    }

    @Test func everyDefaultIsInItsRangeAtItsResolution() {
        for tune in Tune.allCases {
            #expect(tune.range.contains(tune.defaultValue), "\(tune)")
            #expect(tune.range.lowerBound < tune.range.upperBound, "\(tune)")
            #expect(
                TuningValues.snapped(tune.defaultValue, for: tune) == tune.defaultValue, "\(tune)")
        }
    }

    @Test func aFreshSetIsTheDefaultsAndChangesNothing() {
        let values = TuningValues()
        #expect(values.changes.isEmpty)
        for tune in Tune.allCases { #expect(values[tune] == tune.defaultValue) }
    }

    /// A frame reads hundreds of values: a choice's made its options anew each time, text and all,
    /// and took many times a switch's.
    @Test func aChoiceIsReadAsFastAsASwitch() {
        let values = TuningValues()
        var sum = 0.0
        func fastest(_ tune: Tune) -> Duration {
            (0..<20).map { _ in
                ContinuousClock().measure {
                    for _ in 0..<500 { sum += values[tune] }
                }
            }.min()!
        }
        #expect(fastest(.upscale) < fastest(.trails) * 3)
        #expect(sum.isFinite)
    }

    /// Setting a value it already has leaves two sets the same, and one set away and back is a
    /// fresh one again.
    @Test func aValueSetBackIsNoChange() {
        var values = TuningValues()
        values[.alignment] = Tune.alignment.range.upperBound
        #expect(values != TuningValues())
        values[.alignment] = Tune.alignment.defaultValue
        #expect(values == TuningValues())
    }

    @Test func valuesAreClampedAndSnapped() {
        var values = TuningValues()
        values[.alignment] = 1000
        #expect(values[.alignment] == Tune.alignment.range.upperBound)
        values[.alignment] = -5
        #expect(values[.alignment] == 0)
        values[.alignment] = 12.34567
        #expect(values[.alignment] == 12.35)
        values[.streaks] = 7
        #expect(values.choice(.streaks, as: StreakMode.self) == .sprites)
        values[.trails] = 0.2
        #expect(!values.isOn(.trails))
        // Back at the default, it's no longer a change.
        values[.alignment] = Tune.alignment.defaultValue
        #expect(!values.changes.contains(.alignment))
    }

    @Test func theTextCarriesEveryKindBothWays() {
        var values = TuningValues()
        values[.alignment] = 12.35
        values[.sceneMegapixels] = 4.1
        values[.streaks] = Double(StreakMode.allCases.firstIndex(of: .sprites)!)
        values[.trails] = 1
        values[.trailBias] = -0.5
        #expect(
            values.lines == [
                "streaks = sprites", "trails = on", "alignment = 12.35", "trailBias = -0.5",
                "sceneMegapixels = 4.1",
            ])
        let (parsed, problems) = TuningValues.parse(values.lines.joined(separator: "\n"))
        #expect(problems.isEmpty)
        #expect(parsed == values)
    }

    @Test func everyValueAtEitherEndSurvivesTheText() {
        for tune in Tune.allCases {
            for end in [tune.range.lowerBound, tune.range.upperBound] {
                var values = TuningValues()
                values[tune] = end
                let (parsed, problems) = TuningValues.parse(values.lines.joined(separator: "\n"))
                #expect(problems.isEmpty, "\(tune) \(problems)")
                #expect(parsed == values, "\(tune) at \(end)")
            }
        }
    }

    @Test func eachBadLineIsReportedAndTheRestStillApply() {
        let text = """
            # a comment, then a blank line

            alignment = 20
            nonsense = 1
            cohesion = 99
            streaks = blobs
            trails = maybe
            topSpeed = fast
            just words
            alignment = 3
            """
        let (values, problems) = TuningValues.parse(text)
        #expect(values[.alignment] == 20)
        #expect(values.changes == [.alignment])
        let messages = problems.map(\.description)
        #expect(messages.count == 7, "\(messages)")
        #expect(messages.contains { $0.contains("nonsense") })
        #expect(messages.contains { $0.contains("cohesion: 99 is outside 0 to 3") })
        #expect(messages.contains { $0.contains("lines, joined, sprites") })
        #expect(messages.contains { $0.contains("isn't on or off") })
        #expect(messages.contains { $0.contains("isn't a number") })
        #expect(messages.contains { $0.contains("no = in") })
        #expect(messages.contains { $0.contains("given twice") })
        #expect(throws: TuningProblem.self) { try TuningValues.strict(text) }
    }

    @Test func aSpriteIsAtLeastOnePixelWide() {
        // Below that, a particle at a pixel's corner adds no light and at its center all of it.
        #expect(Tune.spriteWidth.range.lowerBound >= 1)
        #expect(Tune.spriteWidth.range.contains(Tune.spriteWidth.defaultValue))
    }
}
