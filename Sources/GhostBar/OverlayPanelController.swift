import AppKit
import AudioToolbox
import WebKit

final class OverlayPanelController: NSObject {
    private let panel: NSPanel
    private let glass: NSVisualEffectView
    private let webView: WKWebView
    private weak var mirror: MirrorView?
    private var lastSend: TimeInterval = 0
    private let minInterval: TimeInterval = 1.0 / 60.0 // caps evaluateJavaScript rate
    private var fadingOut = false
    private var wasTouchActive = false
    // Debounced at schedule time, not play time: a burst of fast taps each
    // hit the touch-down edge, and scheduling a delayed play for every one
    // of them stacked up overlapping/trailing sounds well after the burst
    // ended. Ignoring touch-downs that land within this window of the last
    // SCHEDULED one means only the first tap of a burst ever queues a
    // sound — nothing left to fire late.
    private var lastTouchSoundScheduledTime: TimeInterval = 0
    private let touchSoundDebounceInterval: TimeInterval = 0.12
    // NSSound(named: "Tink") routes through AppKit's shared, alert-oriented
    // named-sound playback path, which serializes: a second call while the
    // first is still finishing gets silently dropped/queued rather than
    // overlapping — confirmed the hard way (a ~1s gap between plays no
    // matter how short the debounce window above was). AudioServicesPlay-
    // SystemSound is the actual API macOS itself uses for rapid, repeated
    // UI feedback (keyboard clicks and the like) — fire-and-forget, no
    // shared lock. Loaded from the same system Tink.aiff once and reused
    // via a lazily-created static SystemSoundID.
    private static let tinkSoundID: SystemSoundID = {
        var soundID: SystemSoundID = 0
        let url = URL(fileURLWithPath: "/System/Library/Sounds/Tink.aiff")
        AudioServicesCreateSystemSoundID(url as CFURL, &soundID)
        return soundID
    }()

    // Hotkey toggle "pins" the panel open, overriding the idle auto-hide below.
    // private(set), not fully private — AppDelegate's menu checkmark needs
    // to read whether the panel is currently pinned open.
    private(set) var isPinned = false
    private var hideWorkItem: DispatchWorkItem?
    // Read live from Settings (Preferences) rather than cached at init, so a
    // change takes effect on the very next touch/action without a relaunch.
    private var idleHideDelay: TimeInterval { Settings.idleHideDelay }
    private var actionHideDelay: TimeInterval { Settings.actionHideDelay }

    private let showAnimDuration: TimeInterval = 0.22
    private let hideAnimDuration: TimeInterval = 0.28


    // NSWindow.didMoveNotification fires for both a real user drag AND our
    // own positionPanel() calling setFrameOrigin — without this flag,
    // positionPanel()'s very first auto-placement got immediately saved as
    // if the user had dragged it there, and every subsequent call took the
    // "saved position" early-return path forever, freezing the panel on
    // whatever screen it first happened to appear on (cursorScreen()/
    // builtInScreen() never ran again after that).
    private var isRepositioningProgrammatically = false

    private var displayTrackingTimer: Timer?

    private let stripReader = ControlStripReader()

    // Sized for one row (only one is ever shown now — see setMode in app.js)
    // plus #stack's padding; was 118 back when both rows stacked visibly at
    // once. Preferences' "Panel size" scales this — see applyPanelSize().
    private static let baseSize = NSSize(width: 680, height: 82)

    override init() {
        let barSize = NSRect(origin: .zero, size: Self.baseSize)

        // A real NSVisualEffectView gives the panel genuine macOS frosted
        // glass reading the desktop behind it — CSS backdrop-filter alone
        // can't do this over a fully transparent window, since there's no
        // rendered content behind the page for the compositor to blur.
        let glass = NSVisualEffectView(frame: barSize)
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 26
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
        self.glass = glass

        let webView = WKWebView(frame: glass.bounds)
        webView.autoresizingMask = [.width, .height]
        webView.setValue(false, forKey: "drawsBackground") // let the glass show through the page
        self.webView = webView
        glass.addSubview(webView)

        let panel = NSPanel(
            contentRect: barSize,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = false
        panel.ignoresMouseEvents = true
        panel.contentView = glass
        self.panel = panel

        super.init()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontmostAppChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        // Preferences' sliders write straight to UserDefaults
        // via @AppStorage — without this, a change while Preview is open
        // only took effect on the next click of the Preview button itself,
        // since applyPanelSize()/the theme push otherwise only ran from
        // preview()/positionPanel(). Guarded to isPinned in the handler, so
        // this is a no-op the rest of the time (including for unrelated
        // defaults changes, e.g. the hotkey recorder — cheap enough not to
        // bother filtering by key).
        NotificationCenter.default.addObserver(
            self, selector: #selector(defaultsChanged),
            name: UserDefaults.didChangeNotification, object: nil
        )

        loadOverlay()
        positionPanel()
    }

    private func setPanelOrigin(_ origin: NSPoint) {
        isRepositioningProgrammatically = true
        panel.setFrameOrigin(origin)
        isRepositioningProgrammatically = false
    }

    /// Without this, switching apps while the panel is already visible (or
    /// mid idle-hide countdown — still `isVisible` until it fully fades)
    /// left the stale mode/layout on screen until the panel closed and
    /// reopened. refreshLiveLayout is also called in fadeIn(), so this only
    /// needs to cover the "already showing" case.
    @objc private func frontmostAppChanged() {
        guard panel.isVisible else { return }
        refreshLiveLayout()
    }

    @objc private func defaultsChanged() {
        guard panel.isVisible else { return }
        applyPanelSize()
        panel.alphaValue = CGFloat(Settings.panelOpacity)
        positionPanel()
    }

    private func loadOverlay() {
        guard let url = GhostBarResources.url(forResource: "index", withExtension: "html", subdirectory: "overlay") else {
            NSLog("GhostBar: overlay resources missing from bundle")
            return
        }
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    /// Centers on the selected display, or stays near the pointer when following the mouse.
    private func positionPanel() {
        applyPanelSize()
        repositionIfNeeded()
    }

    /// Applies Preferences' panel-size scale, resized around the panel's
    /// current center — positionPanel() re-derives the real origin right
    /// after this runs anyway, so keeping the center is just a reasonable
    /// starting point, not the final placement. contentView (the glass) and
    /// the web view both auto-resize to match via their autoresizing masks.
    private func applyPanelSize() {
        let scale = CGFloat(Settings.panelScale)

        // Resizing just the native frame stretches empty space around the
        // page's fixed-pixel CSS content (icons, fonts, padding) instead of
        // growing it — pageZoom scales the actual rendered content
        // uniformly, the same way Safari's Cmd-+/- zoom does, so "Panel
        // size" resizes the whole thing, not just the window around it.
        // Cheap and idempotent, so it's fine to set unconditionally.
        webView.pageZoom = scale

        // Native AppKit layer properties, not page content — pageZoom
        // doesn't touch these, so they'd stay visually fixed-size while
        // everything else scales unless set here too. Corner radius and
        // border color define the native glass silhouette. The WebView's CSS can round its inner elements,
        // but this outer clip is what actually defines the panel's
        // silhouette, and the page can't reach it.
        glass.layer?.cornerRadius = 26 * scale
        glass.layer?.borderWidth = 1 * scale
        glass.layer?.borderColor = NSColor(white: 1, alpha: 0.28).cgColor

        let newSize = NSSize(width: Self.baseSize.width * scale, height: Self.baseSize.height * scale)
        guard panel.frame.size != newSize else { return }

        let old = panel.frame
        let newOrigin = NSPoint(x: old.midX - newSize.width / 2, y: old.midY - newSize.height / 2)
        isRepositioningProgrammatically = true
        panel.setFrame(NSRect(origin: newOrigin, size: newSize), display: true)
        isRepositioningProgrammatically = false
    }

    private func repositionIfNeeded() {
        let placement = Settings.panelPlacement
        let cursorBased = placement != .builtIn
        guard let screen = (cursorBased ? cursorScreen() : builtInScreen()) ?? NSScreen.main else { return }
        let frame = screen.visibleFrame
        let pointer = NSEvent.mouseLocation
        let x = placement == .followMouse ? pointer.x - panel.frame.width / 2 : frame.midX - panel.frame.width / 2
        let y = placement == .followMouse ? pointer.y + 24 : frame.midY - panel.frame.height / 2
        let origin = NSPoint(
            x: min(max(x, frame.minX), frame.maxX - panel.frame.width),
            y: min(max(y, frame.minY), frame.maxY - panel.frame.height)
        )
        guard abs(panel.frame.minX - origin.x) > 1 || abs(panel.frame.minY - origin.y) > 1 else { return }
        setPanelOrigin(origin)
    }

    private func cursorScreen() -> NSScreen? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(location) }
    }

    private func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
        }
    }

    /// Hotkey-driven: pins the panel open regardless of touch activity, or closes it.
    func toggle() {
        hideWorkItem?.cancel()
        if panel.isVisible {
            isPinned = false
            fadeOut()
        } else {
            isPinned = true
            positionPanel()
            fadeIn()
        }
    }

    private func fadeIn() {
        guard !panel.isVisible else { return }
        fadingOut = false
        refreshLiveLayout()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        if ProcessInfo.processInfo.environment["GHOSTBAR_CAPTURE"] == "screenshot" {
            let view = MirrorView(frame: webView.frame)
            view.start(over: webView)
            mirror = view
        }
        if displayTrackingTimer == nil {
            displayTrackingTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                self?.repositionIfNeeded()
            }
        }
        let restingAlpha = CGFloat(Settings.panelOpacity)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = showAnimDuration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = restingAlpha
        }
    }

    private func fadeOut() {
        fadingOut = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = hideAnimDuration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.fadingOut, self.panel.alphaValue == 0 else { return }
            self.mirror?.stop()
            self.panel.orderOut(nil)
            self.panel.alphaValue = 1
            self.displayTrackingTimer?.invalidate()
            self.displayTrackingTimer = nil
        })
    }

    /// Preferences' "Preview" — shows the panel with whatever draft
    /// size/opacity/hide-delay is currently set, without needing the
    /// physical Touch Bar. Forces a fresh fadeIn even if already visible, so
    /// a changed setting is actually reflected rather than silently no-op'd
    /// by fadeIn's `!panel.isVisible` guard. Pins the panel open (like the
    /// hotkey toggle) instead of auto-hiding after a few seconds — you're
    /// actively comparing settings while Preferences stays open, not
    /// glancing at it — and stays until endPreview() un-pins it when
    /// Preferences closes.
    func preview() {
        if panel.isVisible {
            mirror?.stop()
            panel.orderOut(nil)
            panel.alphaValue = 1
        }
        isPinned = true
        hideWorkItem?.cancel()
        positionPanel()
        fadeIn()
    }

    /// Called when the Preferences window closes — undoes preview()'s pin.
    /// A no-op if Preview was never clicked (isPinned already false, e.g.
    /// set by the hotkey toggle instead).
    func endPreview() {
        guard isPinned else { return }
        isPinned = false
        fadeOut()
    }

    /// Must be called on the main thread.
    func sendTouch(x: Float, active: Bool) {
        let edge = active != wasTouchActive
        if active {
            repositionIfNeeded()
            revealPanel(hideAfter: idleHideDelay)
            // Edge-triggered (fires once per touch-down, not every tick a
            // finger stays down) — Settings.playTouchSound is off by
            // default, see its own comment for why. See
            // maybeScheduleTouchSound for how it decides whether this
            // position is a volume/mute control that already has its own
            // system sound.
            if edge {
                if mirror != nil || fadingOut {
                    fadingOut = false
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = 0
                        panel.animator().alphaValue = CGFloat(Settings.panelOpacity)
                    }
                }
                maybeScheduleTouchSound(x: x)
            }
        }
        mirror?.touch(x: x, active: active)
        wasTouchActive = active

        let now = ProcessInfo.processInfo.systemUptime
        guard edge || now - lastSend >= minInterval else { return }
        lastSend = now
        let js = "window.onTouchPosition && window.onTouchPosition({x: \(x), active: \(active)});"
        webView.evaluateJavaScript(js)
    }

    /// Debounced (see lastTouchSoundScheduledTime's comment) so a burst of
    /// fast taps plays one sound, not one per tap piling up. Whether to
    /// suppress for landing on Volume Up/Down/Mute (which have their own
    /// system sound) is answered by app.js's isTouchOverOwnSoundControl —
    /// a position-based hit-test against the actual rendered Control Strip,
    /// not a guess from event timing. Three different timing-race attempts
    /// (racing sendAction's arrival against a fixed delay from touch-down,
    /// then from touch-up) never reliably worked; this doesn't race
    /// anything; the delay here is only WKWebView's own JS round-trip.
    private func maybeScheduleTouchSound(x: Float) {
        guard Settings.playTouchSound else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastTouchSoundScheduledTime >= touchSoundDebounceInterval else { return }
        lastTouchSoundScheduledTime = now
        webView.evaluateJavaScript("window.isTouchOverOwnSoundControl && window.isTouchOverOwnSoundControl(\(x));") { result, _ in
            guard (result as? Bool) != true else { return }
            AudioServicesPlaySystemSound(Self.tinkSoundID)
        }
    }

    /// A recognized brightness/volume/media-style action was pressed. Shown
    /// as a text label, held a bit longer than a plain touch since it's meant
    /// to be read, not just glanced at.
    func sendAction(_ label: String) {
        repositionIfNeeded()
        revealPanel(hideAfter: actionHideDelay)
        let escaped = label.replacingOccurrences(of: "\"", with: "\\\"")
        webView.evaluateJavaScript("window.onAction && window.onAction(\"\(escaped)\");")
    }

    /// Shows the panel (if hidden) and (re)schedules the idle auto-hide,
    /// unless pinned open via the hotkey. Screen tracking itself now happens
    /// in repositionIfNeeded(), called on every touch tick regardless
    /// of visibility — this just handles the fade and the hide timer.
    private func revealPanel(hideAfter delay: TimeInterval) {
        if !panel.isVisible {
            fadeIn()
        }

        hideWorkItem?.cancel()
        guard !isPinned else { return }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, !self.isPinned else { return }
            self.fadeOut()
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    /// Re-reads the user's real Control Strip layout and current
    /// presentation mode and pushes both to the page. Called right before
    /// every show rather than continuously — see ControlStripReader's
    /// header comment for why that's sufficient.
    private func refreshLiveLayout() {
        let items = stripReader.currentStripItems()
        let mode = stripReader.currentMode(frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)

        if let itemsJSON = Self.encode(items) {
            webView.evaluateJavaScript("window.setControlStrip && window.setControlStrip(\(itemsJSON));")
        }
        let modeLiteral = mode == .functionKeys ? "functionKeys" : "controlStrip"
        webView.evaluateJavaScript("window.setMode && window.setMode(\"\(modeLiteral)\");")

    }

    private struct JSONIcon: Encodable {
        let type: String // "emoji" | "image" | "image-small"
        let value: String
    }

    private struct JSONStripItem: Encodable {
        let kind: String
        let icons: [JSONIcon]
    }

    private static func encodeIcon(_ icon: ControlStripReader.Icon) -> JSONIcon {
        switch icon {
        case .emoji(let value): return JSONIcon(type: "emoji", value: value)
        case .image(let filename): return JSONIcon(type: "image", value: filename)
        case .imageSmall(let filename): return JSONIcon(type: "image-small", value: filename)
        }
    }

    private static func encode(_ items: [ControlStripReader.ItemKind]) -> String? {
        let encodable: [JSONStripItem] = items.map { item in
            switch item {
            case .single(let icon):
                return JSONStripItem(kind: "single", icons: [encodeIcon(icon)])
            case .group(let icons):
                return JSONStripItem(kind: "group", icons: icons.map(encodeIcon))
            case .flexibleSpace:
                return JSONStripItem(kind: "space", icons: [])
            }
        }
        guard let data = try? JSONEncoder().encode(encodable) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
