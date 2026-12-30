import AppKit

final class MirrorView: NSView {
    private static let queue = DispatchQueue(label: "GhostBar.capture", qos: .utility)
    private var pending: DispatchWorkItem?
    private var refreshAfterCapture = false
    private var clearTap: DispatchWorkItem?
    private var downAt: DispatchTime?
    private var image: CGImage?
    private var finger: CGFloat?
    private weak var template: NSView?

    func start(over template: NSView) {
        self.template = template
        autoresizingMask = [.width, .height]
        template.superview?.addSubview(self)
        sample()
    }

    func stop() {
        pending?.cancel()
        pending = nil
        clearTap?.cancel()
        template?.isHidden = false
        removeFromSuperview()
        image = nil
    }

    private func sample() {
        guard superview != nil else { return }
        pending = nil
        let next = DispatchTime.now() + ScreenshotCapture.interval
        Self.queue.async { [weak self] in
            guard self != nil else { return }
            let frame = try? ScreenshotCapture.frame()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.superview != nil else { return }
                guard let frame else {
                    self.stop()
                    return
                }
                self.image = frame
                self.template?.isHidden = true
                self.needsDisplay = true
                if self.refreshAfterCapture {
                    self.refreshAfterCapture = false
                    self.sample()
                    return
                }
                let work = DispatchWorkItem { [weak self] in self?.sample() }
                self.pending = work
                DispatchQueue.main.asyncAfter(deadline: next, execute: work)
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
            finger = CGFloat(min(1, max(0, x)))
            needsDisplay = true
        } else if let downAt {
            self.downAt = nil
            // Keep a brief tap visible even if both edges arrived before draw().
            let clear = DispatchWorkItem { [weak self] in
                self?.finger = nil
                self?.needsDisplay = true
            }
            clearTap = clear
            DispatchQueue.main.asyncAfter(deadline: downAt + 0.12, execute: clear)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let width = bounds.width * 0.96
        if let image {
            let height = width * CGFloat(image.height) / CGFloat(image.width)
            let bar = CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
            context.draw(image, in: bar)
        }
        if let finger {
            context.setStrokeColor(NSColor.cyan.cgColor)
            context.setLineWidth(2)
            context.strokeEllipse(in: CGRect(x: bounds.midX + width * (finger - 0.5) - 8, y: bounds.midY - 8, width: 16, height: 16))
        }
    }
}
