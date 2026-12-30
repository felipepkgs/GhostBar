import AppKit
import AudioToolbox

final class OverlayPanelController: NSObject {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                                backing: .buffered, defer: false)
    private var mirror: MirrorView? { panel.contentView as? MirrorView }
    private var hideWorkItem: DispatchWorkItem?
    private var displayTrackingTimer: Timer?
    private(set) var isPinned = false
    private var contactTimeout: Timer?
    private var sleeping = false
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
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func willSleep() {
        sleeping = true
        stopCapture()
    }

    @objc private func didWake() {
        sleeping = false
        if isPinned { show() }
    }

    @objc private func defaultsChanged() {
        guard panel.isVisible else { return }
        panel.alphaValue = CGFloat(Settings.panelOpacity)
        updatePlacement()
    }

    private func updatePlacement() {
        displayTrackingTimer?.invalidate()
        displayTrackingTimer = nil
        positionPanel()
        guard Settings.panelPlacement != .builtIn else { return }
        displayTrackingTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            self?.positionPanel()
        }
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
        let pixels = ScreenshotCapture.pixels
        let width = min(frame.width, (pixels.width / 2 * CGFloat(Settings.panelScale)).rounded())
        let height = (width * pixels.height / pixels.width).rounded() + MirrorView.captionHeight
        let x = placement == .followMouse ? pointer.x - width / 2 : frame.midX - width / 2
        let y = placement == .followMouse ? pointer.y + 24 : frame.midY - height / 2
        let target = NSRect(x: min(max(x, frame.minX), frame.maxX - width).rounded(),
                            y: min(max(y, frame.minY), frame.maxY - height).rounded(),
                            width: width, height: height)
        if panel.frame != target { panel.setFrame(target, display: true) }
    }

    private func show() {
        hideWorkItem?.cancel()
        guard !sleeping, !panel.isVisible else { return }
        updatePlacement()
        panel.alphaValue = CGFloat(Settings.panelOpacity)
        let view = MirrorView(frame: NSRect(origin: .zero, size: panel.frame.size))
        panel.contentView = view
        panel.orderFrontRegardless()
        view.start()
    }

    private func hide() {
        isPinned = false
        stopCapture()
    }

    private func stopCapture() {
        hideWorkItem?.cancel()
        contactTimeout?.invalidate()
        contactTimeout = nil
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
        guard !sleeping else { return }
        if active {
            show()
            // A lost zero-contact frame must not keep capture alive indefinitely.
            let timeout: TimeInterval = 3
            if let contactTimeout {
                contactTimeout.fireDate = Date(timeIntervalSinceNow: timeout)
            } else {
                contactTimeout = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
                    self?.sendTouch(x: 0, active: false)
                }
                let now = ProcessInfo.processInfo.systemUptime
                if Settings.playTouchSound, now - lastSound >= 0.12 {
                    lastSound = now
                    AudioServicesPlaySystemSound(Self.tinkSoundID)
                }
            }
        } else {
            guard contactTimeout != nil else { return }
            contactTimeout?.invalidate()
            contactTimeout = nil
            hideAfter(mirror?.hasAction == true ? Settings.actionHideDelay : Settings.idleHideDelay)
        }
        mirror?.touch(x: x, active: active)
    }

    func sendAction(_ label: String) {
        guard !sleeping else { return }
        show()
        mirror?.showAction(label, duration: Settings.actionHideDelay)
        if contactTimeout == nil { hideAfter(Settings.actionHideDelay) }
    }
}
