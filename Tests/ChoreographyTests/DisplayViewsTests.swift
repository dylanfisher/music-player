import CoreGraphics
import Testing
import simd

@testable import Choreography

/// Which display drives, what part each shows and which frames it draws (ADR 0533).
@Suite struct DisplayViewsTests {
    static func place(_ id: UInt32, _ frame: CGRect, scale: Double = 2, fps: Int = 60)
        -> DisplayPlace
    {
        DisplayPlace(id: id, frame: frame, scale: scale, framesPerSecond: fps)
    }

    static let laptop = place(1, CGRect(x: 0, y: 0, width: 1500, height: 1000), fps: 120)
    /// To the right of the laptop, its bottom 200 points below the laptop's.
    static let screen = place(2, CGRect(x: 1500, y: -200, width: 2500, height: 1400))
    /// Above the laptop, at one pixel a point.
    static let television = place(
        3, CGRect(x: 0, y: 1000, width: 1920, height: 1080), scale: 1)

    /// The fastest drives; of equals the window's own; a covered one only when all are.
    @Test func theFastestDisplaySeenDrives() {
        let all = [Self.screen, Self.laptop, Self.television]
        func driver(_ covered: Set<UInt32> = [], usual: UInt32? = nil) -> UInt32? {
            DisplayPlace.driver(of: all, covered: covered, usual: usual)?.id
        }
        #expect(driver() == 1 && driver(usual: 3) == 1)
        #expect(driver([1]) == 2 && driver([1], usual: 3) == 3)
        #expect(driver([1, 2, 3]) == 1)
        #expect(DisplayPlace.driver(of: [], usual: 1) == nil)
    }

    /// Each part is its display's own pixels, and a point on the whole picture lands on the same
    /// spot of the desk whichever display shows it.
    @Test func thePartsMakeOnePictureAcrossTheUnion() {
        let all = [Self.laptop, Self.screen, Self.television]
        let union = CGRect(x: 0, y: -200, width: 4000, height: 2280)
        for place in all {
            let part = ViewPart(of: place, across: all)
            #expect(
                part.fits(
                    width: Int(place.frame.width * place.scale),
                    height: Int(place.frame.height * place.scale)))
            for corner in [SIMD2<Float>(-1, -1), SIMD2(1, 1), SIMD2(0.25, -0.5)] {
                // Where the corner of the display's own frame lies in the union's clip space.
                let x = place.frame.midX + CGFloat(corner.x) * place.frame.width / 2
                let y = place.frame.midY + CGFloat(corner.y) * place.frame.height / 2
                let whole = SIMD4(
                    Float((x - union.midX) / union.width * 2),
                    Float((y - union.midY) / union.height * 2), 0.5, 1)
                let shown = part.crop * whole
                #expect(simd_distance(shown, SIMD4(corner.x, corner.y, 0.5, 1)) < 1e-4)
            }
        }
        #expect(ViewPart(of: Self.screen, across: [Self.screen]).crop == matrix_identity_float4x4)
    }

    /// Over ten seconds of the driver's frames each display draws its own rate of them, or all
    /// where the driver, held back, is the slower; and one that paused doesn't catch up.
    @Test func eachDisplayDrawsAtItsOwnRefresh() {
        func drawn(_ rate: Double, driver: Double) -> Int {
            var pace = ViewPace(refresh: 1 / rate)
            return (0..<Int(driver * 10)).count {
                pace.isDue(now: Double($0) / driver, tick: 1 / driver)
            }
        }
        for (rate, driver) in [(60.0, 120.0), (60, 60), (50, 120), (60, 144), (24, 60)] {
            #expect(abs(drawn(rate, driver: driver) - Int(rate * 10)) <= 2, "\(rate) of \(driver)")
        }
        #expect(drawn(60, driver: 40) == 400)
        var pace = ViewPace(refresh: 1.0 / 60)
        let due = [0, 5, 5 + 1.0 / 240, 5 + 1.0 / 60].map { pace.isDue(now: $0, tick: 1.0 / 240) }
        #expect(due == [true, true, false, true])
    }
}
