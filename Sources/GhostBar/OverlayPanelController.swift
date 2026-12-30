import AppKit
import AudioToolbox

final class OverlayPanelController: NSObject {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                                backing: .buffered, defer: false)
    private var mirror: MirrorView? { panel.contentView as? MirrorView }
    private var hideWorkItem: DispatchWorkItem?
    private var displayTrackingTimer: Timer?
    private(set) var isPinned = false
    private var wasTouchActive = false
    private var lastSound: TimeInterval = 0

    private static let tinkSoundID: SystemSoundID = {
        var soundID: SystemSoundID = 0
        let url = URL(fileURLWithPath: "/System/Library/Sounds/Tink.aiff")
        AudioServicesCreateSystemSoundID(url as CFURL, &soundID)
        return soundID
    }()

    override init() {
        super.init()
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
            name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc private func defaultsChanged() {
        guard panel.isVisible else { return }
        panel.alphaValue = CGFloat(Settings.panelOpacity)
        positionPanel()
    }

    private func positionPanel() {
        let placement = Settings.panelPlacement
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { screen in
            if placement != .builtIn { return screen.frame.contains(pointer) }
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayIsBuiltin(id.uint32Value) != 0
        }
        guard let frame = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let width = min(frame.width, (1004 * CGFloat(Settings.panelScale)).rounded())
        let height = (width * 60 / 2008).rounded() + MirrorView.captionHeight
        let x = placement == .followMouse ? pointer.x - width / 2 : frame.midX - width / 2
        let y = placement == .followMouse ? pointer.y + 24 : frame.midY - height / 2
        let target = NSRect(x: min(max(x, frame.minX), frame.maxX - width).rounded(),
                            y: min(max(y, frame.minY), frame.maxY - height).rounded(),
                            width: width, height: height)
        if panel.frame != target { panel.setFrame(target, display: true) }
    }

    private func show() {
        hideWorkItem?.cancel()
        guard !panel.isVisible else { return }
        positionPanel()
        panel.alphaValue = CGFloat(Settings.panelOpacity)
        let view = MirrorView(frame: NSRect(origin: .zero, size: panel.frame.size))
        panel.contentView = view
        panel.orderFrontRegardless()
        view.start()
        displayTrackingTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            self?.positionPanel()
        }
    }

    private func hide() {
        hideWorkItem?.cancel()
        isPinned = false
        displayTrackingTimer?.invalidate()
        displayTrackingTimer = nil
        mirror?.stop()
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func hideAfter(_ delay: TimeInterval) {
        guard !isPinned else { return }
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func toggle() {
        if panel.isVisible { hide() } else { preview() }
    }

    func preview() {
        isPinned = true
        show()
    }

    func endPreview() {
        if isPinned { hide() }
    }

    func sendTouch(x: Float, active: Bool) {
        if active {
            show()
            let now = ProcessInfo.processInfo.systemUptime
            if !wasTouchActive, Settings.playTouchSound, now - lastSound >= 0.12 {
                lastSound = now
                AudioServicesPlaySystemSound(Self.tinkSoundID)
            }
        } else if wasTouchActive && panel.isVisible {
            hideAfter(mirror?.hasAction == true ? Settings.actionHideDelay : Settings.idleHideDelay)
        }
        wasTouchActive = active
        mirror?.touch(x: x, active: active)
    }

    func sendAction(_ label: String) {
        show()
        mirror?.showAction(label, duration: Settings.actionHideDelay)
        if !wasTouchActive { hideAfter(Settings.actionHideDelay) }
    }
}
