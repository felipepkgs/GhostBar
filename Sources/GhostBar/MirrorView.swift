import AppKit

final class MirrorView: NSView {
    private static let queue = DispatchQueue(label: "GhostBar.capture", qos: .utility)
    private var pending: DispatchWorkItem?
    private var refreshAfterCapture = false
    private var clearTap: DispatchWorkItem?
    private var downAt: DispatchTime?
    private let strip = StripView()
    static let captionHeight: CGFloat = 24
    private let caption = NSTextField(labelWithString: "")
    private var clearAction: DispatchWorkItem?
    private var failed = false
    var hasAction: Bool { clearAction != nil }

    func start() {
        strip.frame = CGRect(x: 0, y: Self.captionHeight, width: bounds.width, height: bounds.height - Self.captionHeight)
        strip.autoresizingMask = [.width, .height]
        strip.wantsLayer = true
        strip.layer?.cornerCurve = .continuous
        strip.layer?.masksToBounds = true
        addSubview(strip)
        caption.font = .systemFont(ofSize: 14, weight: .medium)
        caption.textColor = .white
        caption.backgroundColor = .black
        caption.drawsBackground = true
        caption.isHidden = true
        caption.translatesAutoresizingMaskIntoConstraints = false
        addSubview(caption)
        NSLayoutConstraint.activate([
            caption.centerXAnchor.constraint(equalTo: centerXAnchor),
            caption.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        sample()
    }

    private func showCaptureStatus() {
        caption.isHidden = !failed
        caption.stringValue = failed ? "Touch Bar capture unavailable" : ""
    }

    func showAction(_ name: String, duration: TimeInterval) {
        clearAction?.cancel()
        caption.stringValue = name
        caption.isHidden = false
        let work = DispatchWorkItem { [weak self] in
            self?.showCaptureStatus()
            self?.clearAction = nil
        }
        clearAction = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func stop() {
        pending?.cancel()
        pending = nil
        clearTap?.cancel()
        clearAction?.cancel()
        strip.image = nil
    }

    private func sample() {
        guard window != nil else { return }
        pending = nil
        let next = DispatchTime.now() + ScreenshotCapture.interval
        Self.queue.async { [weak self] in
            guard self != nil else { return }
            let frame = try? ScreenshotCapture.frame()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil else { return }
                self.strip.image = frame
                if self.failed != (frame == nil) {
                    self.failed = frame == nil
                    if !self.hasAction { self.showCaptureStatus() }
                }
                if frame != nil && self.refreshAfterCapture {
                    self.refreshAfterCapture = false
                    self.sample()
                    return
                }
                let work = DispatchWorkItem { [weak self] in self?.sample() }
                self.pending = work
                DispatchQueue.main.asyncAfter(deadline: frame == nil ? .now() + 1 : next, execute: work)
            }
        }
    }

    func touch(x: Float, active: Bool) {
        if active && x.isFinite {
            if downAt == nil {
                downAt = .now()
                clearTap?.cancel()
                // A nil pending item means a capture is already in flight.
                if let pending {
                    pending.cancel()
                    sample()
                } else {
                    refreshAfterCapture = true
                }
            }
            strip.finger = CGFloat(min(1, max(0, x)))
        } else if let downAt {
            self.downAt = nil
            // Keep a brief tap visible even if both edges arrived before draw().
            let clear = DispatchWorkItem { [weak self] in
                self?.strip.finger = nil
            }
            clearTap = clear
            DispatchQueue.main.asyncAfter(deadline: downAt + 0.12, execute: clear)
        }
    }
}

private final class StripView: NSView {
    var image: CGImage? { didSet { needsDisplay = true } }
    var finger: CGFloat? { didSet { needsDisplay = true } }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 4
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        if let image { context.draw(image, in: bounds) }
        if let finger {
            let x = min(max(9, bounds.width * finger), bounds.width - 9)
            context.setStrokeColor(NSColor.cyan.cgColor)
            context.setLineWidth(2)
            context.strokeEllipse(in: CGRect(x: x - 8, y: bounds.midY - 8, width: 16, height: 16))
        }
    }
}
