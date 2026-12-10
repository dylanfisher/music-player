import Analysis
import AppKit
import Choreography

/// The last frames' intervals as a strip chart against the screen's interval, so a hitch or a
/// 60/120 alternation shows at a glance (ADR 0245). It copies the intervals into a buffer it
/// made once and draws with Core Graphics, so a redraw allocates nothing.
@MainActor
final class FrameChartView: NSView {
    /// The chart's top, in screen intervals.
    static let topIntervals = 3.0

    private var intervals = [Double](repeating: 0, count: FrameStats.capacity)
    private var count = 0
    private var nominal = 1.0 / 60

    override var isFlipped: Bool { true }

    func show(_ stats: FrameStats, nominal: Double) {
        count = 0
        stats.eachInterval { interval, _ in
            intervals[count] = interval
            count += 1
        }
        self.nominal = nominal
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let width = bounds.width
        let height = bounds.height
        context.setFillColor(NSColor.black.withAlphaComponent(0.85).cgColor)
        context.fill(bounds)
        func y(_ seconds: Double) -> CGFloat {
            height - CGFloat(min(seconds / (nominal * Self.topIntervals), 1)) * height
        }
        // One and two screen intervals.
        context.setLineWidth(1)
        for (frames, color) in [(1.0, NSColor.systemGreen), (2.0, NSColor.systemOrange)] {
            context.setStrokeColor(color.withAlphaComponent(0.6).cgColor)
            context.move(to: CGPoint(x: 0, y: y(frames * nominal)))
            context.addLine(to: CGPoint(x: width, y: y(frames * nominal)))
            context.strokePath()
        }
        guard count > 0 else { return }
        let step = width / CGFloat(FrameStats.capacity)
        let start = CGFloat(FrameStats.capacity - count) * step
        for index in 0..<count {
            let interval = intervals[index]
            let late = interval > nominal * 1.5
            context.setFillColor((late ? NSColor.systemRed : NSColor.white).cgColor)
            let top = y(interval)
            context.fill(
                CGRect(
                    x: start + CGFloat(index) * step, y: top, width: max(step - 0.5, 0.5),
                    height: height - top))
        }
    }
}

/// The 16 bands, the level and the three onsets the last frame followed, as bars, dimmed when
/// nothing is tapped, so the owner can see whether the features themselves jump.
@MainActor
final class AudioMeterView: NSView {
    private var features = LiveFeatures.untapped

    override var isFlipped: Bool { true }

    func show(_ features: LiveFeatures) {
        self.features = features
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(NSColor.black.withAlphaComponent(0.85).cgColor)
        context.fill(bounds)
        // 16 bands, a gap, the level, a gap, three onsets.
        let slots: CGFloat = 16 + 1 + 1 + 1 + 3
        let slot = bounds.width / slots
        let height = bounds.height
        let alpha: CGFloat = features.isTapped ? 1 : 0.35
        func bar(_ index: CGFloat, _ value: Float, _ color: NSColor) {
            let filled = CGFloat(min(max(value, 0), 1)) * height
            context.setFillColor(color.withAlphaComponent(alpha).cgColor)
            context.fill(
                CGRect(x: index * slot + 1, y: height - filled, width: slot - 2, height: filled))
        }
        for band in 0..<16 { bar(CGFloat(band), features.bands[band], .systemTeal) }
        bar(17, features.level, .white)
        for onset in 0..<3 { bar(19 + CGFloat(onset), features.onsets[onset], .systemPink) }
    }
}
