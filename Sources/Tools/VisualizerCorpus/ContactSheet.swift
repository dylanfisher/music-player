import CoreGraphics
import Foundation

/// Which frames the sheets run draws for a flagged moment (ADR 0273): the still, and its motion
/// strip, 8 frames an eighth of a second apart from the still, and 8 consecutive frames from it.
/// Frame `n` is at `n` over the frame rate, as in a timeline run.
enum StripPlan {
    static let frames = 8
    static let spacing = 0.125
    /// A look or a shape is drawn this long after it starts, once it has mostly eased in; a
    /// burst a moment after, once its light has spread.
    static let lookDelay = 3.0
    static let burstDelay = 0.3
    /// A window is drawn at its middle: the manifest's windows are 8 s.
    static let windowDelay = 4.0
    /// The frames drawn before a still, so the trails and the scene's average are built.
    static let leadSeconds = 2.0

    /// The seconds the still of `moment` shows, within a track `trackSeconds` long.
    static func stillSeconds(_ moment: FlaggedMoment, trackSeconds: Double) -> Double {
        let delay: Double =
            switch moment.kind {
            case .look, .shape: lookDelay
            case .burst: burstDelay
            case .window: windowDelay
            case .quiet, .loud: 0
            }
        let last = trackSeconds - Double(frames) * spacing - 0.1
        return max(min(moment.seconds + delay, last), 0)
    }

    static func frame(_ seconds: Double, framesPerSecond: Double) -> Int {
        max(Int((seconds * framesPerSecond).rounded()), 1)
    }

    /// The spaced row's frames from the still at `seconds`.
    static func spaced(from seconds: Double, framesPerSecond: Double) -> [Int] {
        (0..<frames).map { frame(seconds + Double($0) * spacing, framesPerSecond: framesPerSecond) }
    }

    /// The consecutive row's frames from the still at `seconds`.
    static func consecutive(from seconds: Double, framesPerSecond: Double) -> [Int] {
        let first = frame(seconds, framesPerSecond: framesPerSecond)
        return (0..<frames).map { first + $0 }
    }

    /// The frames to draw for a still at `seconds`: from `leadSeconds` before through the strip.
    static func drawn(from seconds: Double, framesPerSecond: Double) -> ClosedRange<Int> {
        let last = spaced(from: seconds, framesPerSecond: framesPerSecond).last!
        return frame(seconds - leadSeconds, framesPerSecond: framesPerSecond)...last
    }
}

/// A track's contact sheet and its moments' strips (ADR 0273), as images.
enum ContactSheet {
    static let columns = 5
    static let thumbWidth = 320
    static let thumbHeight = 180
    static let labelHeight = 62
    static let titleHeight = 34
    /// The stills on one page, so a page reads in one image.
    static let perPage = 30

    struct Still {
        var moment: FlaggedMoment
        var seconds: Double
        var image: CGImage
    }

    static func clock(_ seconds: Double) -> String {
        String(format: "%d:%04.1f", Int(seconds) / 60, seconds.truncatingRemainder(dividingBy: 60))
    }

    /// The sheet's pages: a still per moment, labelled with the time, the moment, the look, the
    /// section and the leads.
    static func pages(_ stills: [Still], title: String) throws -> [CGImage] {
        let chunks = stride(from: 0, to: max(stills.count, 1), by: perPage).map {
            Array(stills[$0..<min($0 + perPage, stills.count)])
        }
        return try chunks.enumerated().map { page, chunk in
            let rows = max((chunk.count + columns - 1) / columns, 1)
            let width = columns * thumbWidth + (columns + 1) * 6
            let height = titleHeight + rows * (thumbHeight + labelHeight)
            let context = try StillImage.context(width: width, height: height)
            context.setFillColor(CGColor(gray: 0.1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let pages = chunks.count > 1 ? " (page \(page + 1) of \(chunks.count))" : ""
            StillImage.label(
                title + pages, in: context, x: 8, y: CGFloat(height - 24), size: 18)
            for (index, still) in chunk.enumerated() {
                let x = 6 + (index % columns) * (thumbWidth + 6)
                let top = titleHeight + (index / columns) * (thumbHeight + labelHeight)
                let y = height - top - thumbHeight
                context.draw(
                    still.image,
                    in: CGRect(x: x, y: y, width: thumbWidth, height: thumbHeight))
                let lines = [
                    "\(clock(still.seconds))  \(still.moment.kind.rawValue): \(still.moment.label)",
                    "\(still.moment.look)  ·  \(still.moment.section)",
                    still.moment.leads,
                ]
                // Clipped to the column, so a long label doesn't run under the next one's.
                context.saveGState()
                context.clip(
                    to: CGRect(x: x, y: y - labelHeight, width: thumbWidth, height: labelHeight))
                for (line, text) in lines.enumerated() {
                    StillImage.label(
                        text, in: context, x: CGFloat(x + 2), y: CGFloat(y - 16 - 17 * line),
                        size: 12, gray: line == 0 ? 0.95 : 0.7)
                }
                context.restoreGState()
            }
            guard let image = context.makeImage() else {
                throw CorpusError.badImage("a sheet page")
            }
            return image
        }
    }

    static let stripThumbWidth = 240
    static let stripThumbHeight = 135
    static let chartHeight = 110

    /// A moment's strip: the spaced row, the consecutive row, and m(t) around them, with each
    /// row's frames marked. `motion` is (seconds, m) of the frames drawn; `figures` is printed
    /// under the chart.
    static func strip(
        spaced: [CGImage], consecutive: [CGImage], motion: [(Double, Float)], figures: String,
        spacedSeconds: [Double], consecutiveSeconds: [Double], title: String
    ) throws -> CGImage {
        let width = StripPlan.frames * stripThumbWidth
        let rowLabel = 18
        let height = titleHeight + 2 * (stripThumbHeight + rowLabel) + chartHeight + 24
        let context = try StillImage.context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        StillImage.label(title, in: context, x: 8, y: CGFloat(height - 24), size: 16)
        for (row, (images, label)) in [
            (spaced, "an eighth of a second apart"), (consecutive, "consecutive frames"),
        ].enumerated() {
            let y = height - titleHeight - (row + 1) * (stripThumbHeight + rowLabel)
            StillImage.label(
                label, in: context, x: 8, y: CGFloat(y + stripThumbHeight + 4), size: 12,
                gray: 0.7)
            for (index, image) in images.enumerated() {
                context.draw(
                    image,
                    in: CGRect(
                        x: index * stripThumbWidth, y: y, width: stripThumbWidth - 2,
                        height: stripThumbHeight))
            }
        }
        // The chart, from the first drawn frame's time to the last's.
        guard let first = motion.first?.0, let last = motion.last?.0, last > first else {
            guard let image = context.makeImage() else { throw CorpusError.badImage("a strip") }
            return image
        }
        let top = motion.map(\.1).max() ?? 0
        let bottom: CGFloat = 20
        func x(_ seconds: Double) -> CGFloat {
            CGFloat((seconds - first) / (last - first)) * CGFloat(width - 16) + 8
        }
        func y(_ m: Float) -> CGFloat {
            bottom + CGFloat(top > 0 ? m / top : 0) * CGFloat(chartHeight - 10)
        }
        for (seconds, color) in [
            (spacedSeconds, CGColor(red: 0.3, green: 0.6, blue: 1, alpha: 1)),
            (consecutiveSeconds, CGColor(red: 1, green: 0.6, blue: 0.2, alpha: 1)),
        ] {
            context.setStrokeColor(color)
            for at in seconds {
                context.move(to: CGPoint(x: x(at), y: bottom))
                context.addLine(to: CGPoint(x: x(at), y: bottom + CGFloat(chartHeight - 10)))
            }
            context.strokePath()
        }
        context.setStrokeColor(CGColor(gray: 0.95, alpha: 1))
        context.setLineWidth(1.5)
        for (index, point) in motion.enumerated() {
            let p = CGPoint(x: x(point.0), y: y(point.1))
            if index == 0 { context.move(to: p) } else { context.addLine(to: p) }
        }
        context.strokePath()
        StillImage.label(
            String(
                format: "m(t), top %.4f; blue: the spaced frames, orange: the consecutive; %@",
                top, figures),
            in: context, x: 8, y: 4, size: 11, gray: 0.7)
        guard let image = context.makeImage() else { throw CorpusError.badImage("a strip") }
        return image
    }
}
