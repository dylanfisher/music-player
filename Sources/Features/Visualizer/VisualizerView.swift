import AppKit
import MetalKit
import QuartzCore

/// The flock's view: an `MTKView` at the screen's top frame rate whose drawable is half float
/// in extended linear Display P3, so light past SDR white reaches an EDR screen (ADR 0244).
/// It draws only while the model says so; the I key shows and hides the stats line.
@MainActor
final class VisualizerView: MTKView, MTKViewDelegate {
    private let renderer: FlockRenderer
    private let audio: FlockAudio
    private(set) var model: VisualizerModel
    private let stats = NSTextField(labelWithString: "")
    /// The brightest value the screen shows now, 1 on SDR.
    private(set) var headroom: CGFloat = 1
    /// The frame the snapshot shows, over the Metal layer a window snapshot can't read.
    private var still: NSImageView?

    init(renderer: FlockRenderer, audio: FlockAudio) {
        self.renderer = renderer
        self.audio = audio
        model = VisualizerModel(particles: renderer.capacity)
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 500), device: renderer.device)
        delegate = self
        colorPixelFormat = FlockRenderer.pixelFormat
        colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        (layer as? CAMetalLayer)?.wantsExtendedDynamicRangeContent = true
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        isPaused = true
        enableSetNeedsDisplay = false
        stats.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        stats.textColor = .white
        stats.isHidden = true
        stats.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stats)
        NSLayoutConstraint.activate([
            stats.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stats.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        ])
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("built in code, not from a nib") }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard event.charactersIgnoringModifiers?.lowercased() == "i",
            event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
        else { return super.keyDown(with: event) }
        toggleStats()
    }

    func toggleStats() {
        model.toggleStats()
        stats.isHidden = !model.showsStats
        showStats(now: CACurrentMediaTime())
    }

    /// Tells the model what the window shows, and starts or stops drawing and tapping to match.
    func update(open: Bool, visible: Bool, miniaturized: Bool) {
        model.isOpen = open
        model.isVisible = visible
        model.isMiniaturized = miniaturized
        audio.isTapping = model.isTapping
        isPaused = !model.isDrawing
    }

    /// Reads the screen's frame rate and headroom again, after the window moved to another
    /// screen or a screen's settings changed.
    func screenChanged() {
        guard let screen = window?.screen else { return }
        preferredFramesPerSecond = screen.maximumFramesPerSecond
        headroom = screen.maximumExtendedDynamicRangeColorComponentValue
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        // The headroom follows the screen's brightness, so it's read each frame; it's a
        // property read.
        if let screen = window?.screen {
            headroom = screen.maximumExtendedDynamicRangeColorComponentValue
        }
        let nominal = 1 / Double(max(preferredFramesPerSecond, 1))
        let dt = model.step(now: now, nominal: nominal)
        if model.particles != renderer.particleCount { renderer.reduce(to: model.particles) }
        let features = audio.features(now: now)
        guard let drawable = currentDrawable, let commands = renderer.makeCommandBuffer() else {
            return
        }
        renderer.encodeFrame(
            into: drawable.texture, features: features, dt: dt, headroom: Float(headroom),
            on: commands)
        commands.present(drawable)
        commands.commit()
        showStats(now: now)
    }

    private func showStats(now: Double) {
        guard
            let line = model.statsLine(now: now, headroom: Double(headroom))
        else { return }
        stats.stringValue = line
    }

    /// Steps the flock `steps` frames at 60 a second without drawing, then shows one frame,
    /// mapped for SDR, as a still over the view, for `--snapshot-of visualizer`.
    func showStill(afterSteps steps: Int) throws {
        guard let commands = renderer.makeCommandBuffer() else {
            throw VisualizerError(description: "The GPU couldn't step the flock.")
        }
        for _ in 0..<steps {
            renderer.encodeStep(
                features: audio.features(now: CACurrentMediaTime()), dt: 1.0 / 60, on: commands)
        }
        let size = convertToBacking(bounds).size
        let width = max(Int(size.width), 1)
        let height = max(Int(size.height), 1)
        let target = try renderer.makeTarget(width: width, height: height)
        renderer.encodeFrame(
            into: target, features: audio.features(now: CACurrentMediaTime()), dt: 1.0 / 60,
            headroom: 1, on: commands)
        commands.commit()
        var pixels = try renderer.pixels(of: target)
        let image = try pixels.withUnsafeMutableBytes { bytes -> CGImage in
            guard
                let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3),
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                    bytesPerRow: width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue),
                let made = context.makeImage()
            else { throw VisualizerError(description: "Couldn't make the still.") }
            return made
        }
        let view = still ?? NSImageView()
        view.image = NSImage(cgImage: image, size: bounds.size)
        view.imageScaling = .scaleAxesIndependently
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        if still == nil { addSubview(view, positioned: .below, relativeTo: stats) }
        still = view
    }
}
