import AppKit

final class MirrorView: NSView {
    private static let queue = DispatchQueue(label: "GhostBar.capture", qos: .utility)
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
        template?.isHidden = false
        removeFromSuperview()
        image = nil
    }

    private func sample() {
        guard superview != nil else { return }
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    self?.sample()
                }
            }
        }
    }

    func touch(x: Float, active: Bool) {
        finger = active && x.isFinite ? CGFloat(min(1, max(0, x))) : nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
        let width = bounds.width * 0.96
        let height = width * CGFloat(image.height) / CGFloat(image.width)
        let bar = CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
        context.draw(image, in: bar)
        if let finger {
            context.setStrokeColor(NSColor.cyan.cgColor)
            context.setLineWidth(2)
            context.strokeEllipse(in: CGRect(x: bar.minX + width * finger - 8, y: bar.midY - 8, width: 16, height: 16))
        }
    }
}
