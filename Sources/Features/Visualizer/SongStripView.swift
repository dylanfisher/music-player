import Analysis
import AppKit
import Choreography

/// The song strip under the panel's charts (ADR 0280): the whole track from the director's
/// plan, `SongStrip`'s layout drawn once a plan into an image it keeps, and over it, each
/// refresh, only the lead window before the next event and the playhead. Under the track, in
/// the same image, a lane each for the voice, the drums and the bass on its time axis.
@MainActor
final class SongStripView: NSView {
    /// The strip above its lanes.
    static let stripHeight: CGFloat = 84
    static let laneHeight: CGFloat = 12
    static let height = stripHeight + CGFloat(SongStrip.Part.allCases.count) * laneHeight
    /// The marker labels' two rows, above the track.
    static let labelRowHeight: CGFloat = 13
    static let tickHeight: CGFloat = 5
    static let font = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    static let smallFont = NSFont.systemFont(ofSize: 9)
    static let dropColor = NSColor.systemYellow
    static let arrivalColor = NSColor.systemTeal
    /// The look's arrival and its band, apart from the lead window's white and yellow.
    static let lookColor = NSColor(srgbRed: 1, green: 0.3, blue: 1, alpha: 1)
    /// The look band's height, in the tick row under the track.
    static let lookBandHeight: CGFloat = 4
    /// The strip's words, on its black in either appearance.
    static let quietColor = NSColor.white.withAlphaComponent(0.6)

    private(set) var strip = SongStrip()
    private var now = SongStrip.Now()
    /// The static part at the scale it was drawn, nil once stale.
    private(set) var image: CGImage?

    override var isFlipped: Bool { true }

    /// `plan`, with the position the director plans from at `seconds`, preparing `leadBeats`
    /// before each event, the lanes of `layers`, the map the app has, and the arrival of
    /// `look`. The same plan and map again only move the playhead, the lead window and the
    /// look's mark.
    func show(
        plan: SongPlan?, layers: SongMap?, seconds: Double?, leadBeats: Float,
        look: LookStatus? = nil
    ) {
        if strip.show(plan, layers: layers, width: Double(bounds.width)) { image = nil }
        let next = strip.now(at: seconds, leadBeats: leadBeats, look: look)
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
            x: 0, y: top, width: bounds.width, height: Self.stripHeight - top - Self.tickHeight)
    }

    /// The band of the lane `index` sits in, a point's gap above the next.
    private func lane(_ index: Int) -> CGRect {
        CGRect(
            x: 0, y: Self.stripHeight + CGFloat(index) * Self.laneHeight, width: bounds.width,
            height: Self.laneHeight - 1)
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
        drawLanes(layout, in: context)
        if let message = layout.message {
            text(
                message,
                centeredIn: CGRect(x: 0, y: 0, width: bounds.width, height: Self.stripHeight),
                font: TuningPanel.labelFont, color: Self.quietColor)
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

    /// A part's color in its lane.
    static func laneColor(_ part: SongStrip.Part) -> NSColor {
        switch part {
        case .voice: NSColor(srgbRed: 1, green: 0.45, blue: 0.7, alpha: 1)
        case .drums: NSColor(srgbRed: 0.95, green: 0.62, blue: 0.2, alpha: 1)
        case .bass: NSColor(srgbRed: 0.55, green: 0.55, blue: 1, alpha: 1)
        }
    }

    /// Each lane: the reader's strength over the stretches it calls present, the part's
    /// changes as ticks, an arrival's head at the top and a departure's at the foot, and the
    /// reader's tag at the right. A part no reader gives is hatched and says so; one the reader
    /// heard nothing in keeps its zero line. Without lanes, why, across them.
    private func drawLanes(_ layout: SongStrip.Layout, in context: CGContext) {
        let parts = SongStrip.Part.allCases
        if let message = layout.lanesMessage {
            for index in parts.indices {
                context.setFillColor(NSColor.white.withAlphaComponent(0.04).cgColor)
                context.fill(lane(index))
            }
            text(
                message,
                centeredIn: CGRect(
                    x: 0, y: Self.stripHeight, width: bounds.width,
                    height: CGFloat(parts.count) * Self.laneHeight),
                font: TuningPanel.labelFont, color: Self.quietColor)
            return
        }
        for (index, lane) in layout.lanes.enumerated() {
            let band = self.lane(index)
            let color = Self.laneColor(lane.part)
            guard let reading = lane.reading else {
                hatch(band, in: context)
                label(
                    "\(lane.part.rawValue)  absent: no reader on this Mac gives it", at: band.minX,
                    in: band, color: Self.quietColor)
                continue
            }
            context.setFillColor(color.withAlphaComponent(0.2).cgColor)
            for stretch in reading.present {
                context.fill(
                    CGRect(
                        x: stretch.from, y: band.minY, width: max(stretch.to - stretch.from, 1),
                        height: band.height))
            }
            // The strength from the lane's foot, and its zero line, so a part heard nowhere
            // still shows a lane read.
            context.setFillColor(color.withAlphaComponent(0.85).cgColor)
            context.fill(CGRect(x: 0, y: band.maxY - 0.5, width: bounds.width, height: 0.5))
            if reading.strength.count > 1 {
                context.move(to: CGPoint(x: 0, y: band.maxY))
                for (step, value) in reading.strength.enumerated() {
                    context.addLine(
                        to: CGPoint(
                            x: Double(step) * SongStrip.curveStep,
                            y: band.maxY - CGFloat(value) * band.height))
                }
                context.addLine(
                    to: CGPoint(
                        x: Double(reading.strength.count - 1) * SongStrip.curveStep,
                        y: band.maxY))
                context.closePath()
                context.fillPath()
            }
            context.setFillColor(NSColor.white.cgColor)
            for tick in reading.ticks {
                context.fill(CGRect(x: tick.x - 0.5, y: band.minY, width: 1, height: band.height))
                let tip = tick.arrives ? band.minY : band.maxY
                let base = tick.arrives ? band.minY + 4 : band.maxY - 4
                context.move(to: CGPoint(x: tick.x - 3, y: tip))
                context.addLine(to: CGPoint(x: tick.x + 3, y: tip))
                context.addLine(to: CGPoint(x: tick.x, y: base))
                context.closePath()
                context.fillPath()
            }
            label(
                reading.present.isEmpty ? "\(lane.part.rawValue)  none heard" : lane.part.rawValue,
                at: band.minX, in: band, color: color)
            let tag = reading.reader.tag
            let width = (tag as NSString).size(withAttributes: [.font: Self.smallFont]).width + 4
            label(tag, at: band.maxX - width, in: band, color: color)
        }
    }

    /// Thin diagonal lines across `band`.
    private func hatch(_ band: CGRect, in context: CGContext) {
        context.saveGState()
        context.clip(to: band)
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        context.setLineWidth(1)
        var x = band.minX - band.height
        while x < band.maxX {
            context.move(to: CGPoint(x: x, y: band.maxY))
            context.addLine(to: CGPoint(x: x + band.height, y: band.minY))
            x += 6
        }
        context.strokePath()
        context.restoreGState()
    }

    /// `string` in the small font at `x` in `band`, on a dark backing so the lane's drawing
    /// under it doesn't hide it.
    private func label(_ string: String, at x: CGFloat, in band: CGRect, color: NSColor) {
        let size = (string as NSString).size(withAttributes: [.font: Self.smallFont])
        let backing = CGRect(x: x, y: band.minY, width: size.width + 4, height: band.height)
        NSColor.black.withAlphaComponent(0.65).setFill()
        backing.fill(using: .sourceOver)
        text(
            string, at: CGPoint(x: x + 2, y: band.midY - size.height / 2), font: Self.smallFont,
            color: color)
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
        // The look's arrival as a line through the track, edged in black so it reads on any
        // section's color, with a head in the tick row under it; while the look comes in, a
        // band in that row from there to the playhead.
        if let look = now.look {
            let foot = track.maxY
            context.setFillColor(NSColor.black.cgColor)
            context.fill(CGRect(x: look.x - 2, y: track.minY, width: 4, height: track.height))
            context.setFillColor(Self.lookColor.cgColor)
            context.fill(CGRect(x: look.x - 1, y: track.minY, width: 2, height: track.height))
            context.move(to: CGPoint(x: look.x - 4, y: foot + Self.tickHeight))
            context.addLine(to: CGPoint(x: look.x + 4, y: foot + Self.tickHeight))
            context.addLine(to: CGPoint(x: look.x, y: foot))
            context.closePath()
            context.fillPath()
            if let to = look.bandTo {
                context.fill(
                    CGRect(
                        x: look.x, y: foot, width: max(to - look.x, 2),
                        height: Self.lookBandHeight))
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
