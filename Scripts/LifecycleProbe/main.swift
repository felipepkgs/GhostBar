import AppKit

// Link this stand-in instead of ScreenshotCapture.swift. No device or screen capture permission needed.
enum ScreenshotCapture {
    static let pixels = CGSize(width: 2008, height: 60)
    static let interval: TimeInterval = 0.1
    private static var first = true

    static func frame() throws -> CGImage {
        if first {
            first = false
            throw CocoaError(.fileReadUnknown)
        }
        let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return context.makeImage()!
    }
}

func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 2) {
    let deadline = Date(timeIntervalSinceNow: timeout)
    while !condition() {
        precondition(Date() < deadline, "Timed out waiting for panel state")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
    }
}

_ = NSApplication.shared
UserDefaults.standard.register(defaults: [SettingsKey.idleHideDelay: 0.1, SettingsKey.actionHideDelay: 0.1,
                                         SettingsKey.panelPlacement: Settings.PanelPlacement.builtIn.rawValue])
let overlay = OverlayPanelController()
overlay.toggle()
let panel = NSApp.windows.first { $0.contentView is MirrorView }!
let caption = panel.contentView!.subviews.compactMap { $0 as? NSTextField }.first!
waitUntil { !caption.isHidden }
waitUntil { caption.isHidden }
precondition(overlay.isPinned && panel.isVisible)
overlay.endPreview()
precondition(!overlay.isPinned && !panel.isVisible)

let workspace = NSWorkspace.shared.notificationCenter
overlay.sendTouch(x: 0.3, active: true)
workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
precondition(!panel.isVisible)
workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
precondition(!panel.isVisible)
overlay.sendAction("Mute")
waitUntil { !panel.isVisible }

overlay.preview()
workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
precondition(!panel.isVisible)
workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
precondition(overlay.isPinned && panel.isVisible)
overlay.endPreview()

overlay.sendTouch(x: 0.2, active: true)
overlay.sendTouch(x: 0, active: false)
overlay.sendTouch(x: 0.4, active: true)
RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
precondition(panel.isVisible)
overlay.sendTouch(x: 0.6, active: true)
RunLoop.main.run(until: Date(timeIntervalSinceNow: 2.8))
precondition(panel.isVisible, "fresh contact must extend the timeout")
waitUntil({ !panel.isVisible }, timeout: 1)
print("Lifecycle OK")
