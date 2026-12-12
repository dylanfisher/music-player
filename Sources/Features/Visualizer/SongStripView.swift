import AppKit
import Choreography

/// The song strip under the panel's charts (ADR 0280): the whole track from the director's
/// plan, `SongStrip`'s layout drawn once a plan into an image it keeps, and over it, each
/// refresh, only the lead window before the next event and the playhead.
@MainActor
final class SongStripView: NSView {
    static let height: CGFloat = 84
    /// The marker labels' two rows, above the track.
    static let labelRowHeight: CGFloat = 13
    static let tickHeight: CGFloat = 5
    static let font = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    static let smallFont = NSFont.systemFont(ofSize: 9)
    static let dropColor = NSColor.systemYellow
    static let arrivalColor = NSColor.systemTeal
    /// The strip's words, on its black in either appearance.
    static let quietColor = NSColor.white.withAlphaComponent(0.6)

    private(set) var strip = SongStrip()
    private var now = SongStrip.Now()
    /// The static part at the scale it was drawn, nil once stale.
    private var image: CGImage?

    override var isFlipped: Bool { true }

    /// `plan`, with the position the director plans from at `seconds`, preparing `leadBeats`
    /// before each event. The same plan again only moves the playhead and the lead window.
    func show(plan: SongPlan?, seconds: Double?, leadBeats: Float) {
        if strip.show(plan, width: Double(bounds.width)) { image = nil }
        let next = strip.now(at: seconds, leadBeats: leadBeats)
        guard next != now || image == nil else { return }
        now = next
        needsDisplay = true
    }

    /// A screen of another scale needs the image drawn again.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        image = nil
        needsDisplay = true
    }

    /// The band the sections, curve and markers sit in.
    private var track: CGRect {
        let top = 2 * Self.labelRowHeight
        return CGRect(
            x: 0, y: top, width: bounds.width, height: bounds.height - top - Self.tickHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        if strip.resize(to: Double(bounds.width)) { image = nil }
        let scale = window?.backingScaleFactor ?? 2
        if image == nil { image = staticImage(scale: scale) }
        if let image {
            // The image is drawn upright in a flipped view.
            context.saveGState()
            context.translateBy(x: 0, y: bounds.height)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(origin: .zero, size: bounds.size))
            context.restoreGState()
        }
        drawNow(in: context)
    }

    /// The layout drawn into an image of the view's size at `scale`.
    private func staticImage(scale: CGFloat) -> CGImage? {
        let size = bounds.size
        guard size.width > 0, size.height > 0,
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        defer { NSGraphicsContext.current = previous }
        drawLayout(in: context)
        return context.makeImage()
    }

    private func drawLayout(in context: CGContext) {
        let layout = strip.layout
        context.setFillColor(NSColor.black.withAlphaComponent(0.85).cgColor)
        context.fill(bounds)
        if let message = layout.message {
            text(message, centeredIn: bounds, font: TuningPanel.labelFont, color: Self.quietColor)
            return
        }
        let track = track
        for span in layout.spans {
            let color = SongStrip.sectionColor(span.kind)
            context.setFillColor(
                CGColor(
                    srgbRed: color.red, green: color.green, blue: color.blue,
                    alpha: 0.25 + 0.65 * CGFloat(span.intensity)))
            // A point's gap between sections.
            context.fill(
                CGRect(
                    x: span.from, y: track.minY, width: max(span.to - span.from - 1, 0.5),
                    height: track.height))
        }
        if let fade = layout.fadeFrom {
            let colors = [NSColor.black.withAlphaComponent(0).cgColor, NSColor.black.cgColor]
            if let gradient = CGGradient(
                colorsSpace: nil, colors: colors as CFArray, locations: [0, 1])
            {
                context.saveGState()
                context.clip(
                    to: CGRect(
                        x: fade, y: track.minY, width: track.maxX - fade, height: track.height))
                context.drawLinearGradient(
                    gradient, start: CGPoint(x: fade, y: 0), end: CGPoint(x: track.maxX, y: 0),
                    options: [])
                context.restoreGState()
            }
            // Against the track's end, as a fade is often too short for its word.
            let word = ("fade" as NSString).size(withAttributes: [.font: Self.smallFont])
            text(
                "fade", at: CGPoint(x: track.maxX - word.width - 2, y: track.maxY - 12),
                font: Self.smallFont, color: Self.quietColor)
        }
        // What built up to each drop: a rest darkens the track, a breakdown or build rises
        // to the drop.
        for marker in layout.markers {
            guard let build = marker.build else { continue }
            if build.isRest {
                context.setFillColor(NSColor.black.withAlphaComponent(0.7).cgColor)
                context.fill(
                    CGRect(
                        x: build.from, y: track.minY, width: max(marker.x - build.from, 1),
                        height: track.height))
            } else {
                context.setFillColor(Self.dropColor.withAlphaComponent(0.3).cgColor)
                context.move(to: CGPoint(x: build.from, y: track.maxY))
                context.addLine(to: CGPoint(x: marker.x, y: track.minY))
                context.addLine(to: CGPoint(x: marker.x, y: track.maxY))
                context.closePath()
                context.fillPath()
            }
        }
        // The intensity curve over the sections.
        if layout.curve.count > 1 {
            context.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
            context.setLineWidth(1)
            for (index, value) in layout.curve.enumerated() {
                let point = CGPoint(
                    x: Double(index) * SongStrip.curveStep,
                    y: track.maxY - CGFloat(value) * (track.height - 2) - 1)
                if index == 0 { context.move(to: point) } else { context.addLine(to: point) }
            }
            context.strokePath()
        }
        context.setFillColor(NSColor.white.withAlphaComponent(0.7).cgColor)
        for tick in layout.ticks {
            context.fill(
                CGRect(x: tick - 0.5, y: track.maxY + 1, width: 1, height: Self.tickHeight - 1))
        }
        for marker in layout.markers {
            let color =
                marker.isFake
                ? Self.quietColor : marker.isDrop ? Self.dropColor : Self.arrivalColor
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(1.5)
            // A fake drop's line is dashed and has no head: nothing fires there.
            context.setLineDash(phase: 0, lengths: marker.isFake ? [3, 3] : [])
            let labelBottom = CGFloat(marker.row + 1) * Self.labelRowHeight
            context.move(to: CGPoint(x: marker.x, y: labelBottom))
            context.addLine(to: CGPoint(x: marker.x, y: track.maxY))
            context.strokePath()
            context.setLineDash(phase: 0, lengths: [])
            let size = (marker.label as NSString).size(withAttributes: [.font: Self.font])
            let x = min(max(marker.x - size.width / 2, 0), bounds.width - size.width)
            text(
                marker.label, at: CGPoint(x: x, y: CGFloat(marker.row) * Self.labelRowHeight),
                font: Self.font, color: color)
            guard !marker.isFake else { continue }
            // A filled head for a drop that takes the picture over, an open one for one that
            // doesn't.
            let head = CGMutablePath()
            head.move(to: CGPoint(x: marker.x - 4, y: track.minY))
            head.addLine(to: CGPoint(x: marker.x + 4, y: track.minY))
            head.addLine(to: CGPoint(x: marker.x, y: track.minY + 6))
            head.closeSubpath()
            context.addPath(head)
            if marker.takesOver {
                context.setFillColor(color.cgColor)
                context.fillPath()
            } else {
                context.setLineWidth(1)
                context.strokePath()
            }
        }
        if let note = layout.note {
            text(
                note, at: CGPoint(x: 3, y: track.maxY - 12), font: Self.smallFont,
                color: Self.quietColor)
        }
    }

    private func drawNow(in context: CGContext) {
        let track = track
        if let lead = now.lead {
            context.setFillColor(
                NSColor.white.withAlphaComponent(lead.preparing ? 0.3 : 0.12).cgColor)
            context.fill(
                CGRect(
                    x: lead.from, y: track.minY, width: lead.to - lead.from, height: track.height))
            if lead.preparing {
                context.setFillColor(Self.dropColor.cgColor)
                context.fill(
                    CGRect(x: lead.from, y: track.minY - 2, width: lead.to - lead.from, height: 2))
            }
        }
        if let playhead = now.playhead {
            context.setFillColor(NSColor.white.cgColor)
            context.fill(
                CGRect(
                    x: playhead - 1, y: 2 * Self.labelRowHeight - 4, width: 2,
                    height: bounds.height - 2 * Self.labelRowHeight + 4))
        }
    }

    private func text(_ string: String, at point: CGPoint, font: NSFont, color: NSColor) {
        (string as NSString).draw(
            at: point, withAttributes: [.font: font, .foregroundColor: color])
    }

    private func text(_ string: String, centeredIn rect: CGRect, font: NSFont, color: NSColor) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (string as NSString).size(withAttributes: attributes)
        (string as NSString).draw(
            at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2),
            withAttributes: attributes)
    }
}
