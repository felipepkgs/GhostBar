// Run with swift tools/TouchBarTestBench.swift
import AppKit

// Separate raw responder events from NSButton and NSSlider target-actions.
final class ContactPad: NSView {
    var report: ((String, Int) -> Void)?

    override func touchesBegan(with event: NSEvent) { record(event, .began, "began") }
    override func touchesMoved(with event: NSEvent) { record(event, .moved, "moved") }
    override func touchesEnded(with event: NSEvent) { record(event, .ended, "ended") }
    override func touchesCancelled(with event: NSEvent) { record(event, .cancelled, "cancelled") }

    private func record(_ event: NSEvent, _ phase: NSTouch.Phase, _ name: String) {
        let count = event.touches(matching: phase, in: self).filter { $0.type == .direct }.count
        report?(name, count)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemIndigo.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        let text = NSAttributedString(string: "HOLD", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.white
        ])
        text.draw(at: NSPoint(x: bounds.midX - text.size().width / 2, y: bounds.midY - text.size().height / 2))
    }
}

final class ItemRow: NSStackView {
    var attached: (() -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { attached?() }
    }
}

final class Bench: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTouchBarDelegate {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 405),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    let layouts = ["A · Controls", "B · Motion", "C · Touch"]
    let frequencies = [1, 2, 4, 8, 15, 30, 60]
    let colors: [(String, NSColor)] = [("Red", .systemRed), ("Green", .systemGreen),
                                       ("Blue", .systemBlue), ("Orange", .systemOrange)]
    let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
    let picker = NSSegmentedControl()
    let rate = NSPopUpButton()
    let pause = NSButton()
    let header = NSTextField(labelWithString: "")
    let expected = NSTextField(labelWithString: "")
    let last = NSTextField(labelWithString: "")
    let logView = NSTextView()
    var timer: Timer?
    var layout = 0
    var frame = 0
    var color = 0
    var value = 50
    var enabled = false
    var interactions = 0
    var phase = "Ready"
    var stamp = ""
    var counter: NSTextField?
    var timestamp: NSTextField?
    var motion: NSTextField?
    var progress: NSProgressIndicator?
    var colorButton: NSButton?
    var toggle: NSButton?
    var number: NSTextField?
    var status: NSTextField?
    var slider: NSSlider?
    var observation: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Test Bench", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let rootItem = NSMenuItem()
        rootItem.submenu = appMenu
        menu.addItem(rootItem)
        NSApp.mainMenu = menu
        window.title = "GhostBar Touch Bar Test Bench"
        window.isReleasedWhenClosed = false
        window.delegate = self
        picker.segmentCount = layouts.count
        for i in layouts.indices { picker.setLabel(layouts[i], forSegment: i) }
        picker.trackingMode = .selectOne
        picker.target = self
        picker.action = #selector(selectLayout)
        rate.addItems(withTitles: frequencies.map { "\($0) Hz" })
        rate.selectItem(at: 2)
        rate.target = self
        rate.action = #selector(start)
        pause.title = "Pause"
        pause.bezelStyle = .rounded
        pause.target = self
        pause.action = #selector(playPause)
        let reset = NSButton(title: "Reset", target: self, action: #selector(resetState))
        let controls = NSStackView(views: [rate, pause, reset])
        header.font = .monospacedDigitSystemFont(ofSize: 21, weight: .semibold)
        last.stringValue = "0 interactions"
        let hint = NSTextField(wrappingLabelWithString:
            "If the bar is hidden, open System Settings → Keyboard → Touch Bar Settings and set Touch Bar shows to App Controls. Keep this window active.")
        hint.textColor = .secondaryLabelColor
        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.isVerticallyResizable = true
        logView.autoresizingMask = .width
        logView.textContainer?.widthTracksTextView = true
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.documentView = logView
        let stack = NSStackView(views: [picker, header, expected, last, controls, hint, scroll])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        let root = window.contentView!
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            hint.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            picker.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        log(ProcessInfo.processInfo.operatingSystemVersionString)
        for name in ["NSTouchBar", "NSCustomTouchBarItem", "NSTouch"] {
            log("\(name) " + (NSClassFromString(name) == nil ? "unavailable" : "available"))
        }
        log("HOLD logs responder phases. Buttons and slider log actions.")
        log("Interaction count includes each Touch Bar callback.")
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        stamp = clock.string(from: Date())
        show(0)
        start()
    }

    func log(_ text: String) {
        let entry = "\(clock.string(from: Date()))  \(text)"
        if !text.hasPrefix("HOLD moved") { print(entry) }
        let storage = logView.textStorage!
        if storage.length > 32000 {
            let range = (storage.string as NSString).lineRange(for: NSRange(location: 0, length: 8000))
            storage.deleteCharacters(in: range)
        }
        storage.append(NSAttributedString(string: entry + "\n", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.labelColor
        ]))
        logView.scrollToEndOfDocument(nil)
    }

    func applicationDidBecomeActive(_ notification: Notification) { log("Foreground") }
    func applicationDidResignActive(_ notification: Notification) { log("Background") }
    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        observation?.invalidate()
    }

    @objc func start() {
        timer?.invalidate()
        let hz = frequencies[rate.indexOfSelectedItem]
        log("Frequency \(hz) Hz")
        if pause.title == "Start" { return }
        let t = Timer(timeInterval: 1 / Double(hz), repeats: true) { [weak self] _ in
            guard let self else { return }
            self.frame += 1
            self.stamp = self.clock.string(from: Date())
            self.render()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc func playPause() {
        if timer?.isValid == true {
            timer?.invalidate()
            pause.title = "Start"
            log("Paused")
        } else {
            pause.title = "Pause"
            start()
        }
    }

    @objc func resetState() {
        frame = 0
        color = 0
        enabled = false
        value = 50
        slider?.integerValue = value
        interactions = 0
        phase = "Ready"
        last.stringValue = "0 interactions"
        stamp = clock.string(from: Date())
        render()
        log("State reset")
    }

    @objc func selectLayout() { show(picker.selectedSegment) }
    @objc func next() {
        interaction("Next layout")
        show((layout + 1) % layouts.count)
    }

    func show(_ index: Int) {
        layout = index
        picker.selectedSegment = index
        observation?.invalidate()
        let bar = NSTouchBar()
        bar.delegate = self
        let id = NSTouchBarItem.Identifier("local.ghostbar.bench.\(index)")
        bar.defaultItemIdentifiers = [id]
        log("Creating \(layouts[index])")
        observation = bar.observe(\.isVisible, options: [.new]) { [weak self] bar, _ in
            self?.log("AppKit bar eligible = \(bar.isVisible)")
        }
        window.touchBar = bar
        if bar.item(forIdentifier: id) == nil { log("ERROR missing item \(id.rawValue)") }
        render()
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: id)
        let row = ItemRow()
        row.attached = { [weak self] in self?.log("Item attached to AppKit window  \(id.rawValue)") }
        row.spacing = 6
        func add(_ view: NSView, _ width: CGFloat) {
            row.addArrangedSubview(view)
            view.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        func label(_ width: CGFloat) -> NSTextField {
            let field = NSTextField(labelWithString: "")
            field.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
            field.alignment = .center
            add(field, width)
            return field
        }
        func button(_ title: String, _ width: CGFloat, _ action: Selector) -> NSButton {
            let b = NSButton(title: title, target: self, action: action)
            add(b, width)
            return b
        }
        counter = nil
        timestamp = nil
        motion = nil
        progress = nil
        colorButton = nil
        toggle = nil
        number = nil
        status = nil
        slider = nil
        if layout != 2 { counter = label(94) }
        if layout == 1 {
            let p = NSProgressIndicator()
            p.isIndeterminate = false
            p.maxValue = 100
            add(p, 135)
            progress = p
            motion = label(119)
            timestamp = label(125)
        } else {
            colorButton = button("", layout == 2 ? 105 : 88, #selector(cycle))
            toggle = button("", layout == 2 ? 100 : 72, #selector(flip))
            let s = NSSlider(value: Double(value), minValue: 0, maxValue: 100, target: self, action: #selector(slide))
            s.isContinuous = true
            add(s, layout == 2 ? 102 : 155)
            slider = s
            number = label(36)
            if layout == 2 {
                let pad = ContactPad()
                pad.allowedTouchTypes = [.direct]
                pad.heightAnchor.constraint(equalToConstant: 28).isActive = true
                pad.report = { [weak self] name, count in
                    self?.phase = name
                    self?.interaction("HOLD \(name), direct touches \(count)")
                }
                add(pad, 85)
                status = label(85)
            }
        }
        _ = button("Next", 62, #selector(next))
        item.view = row
        render()
        log("Built \(id.rawValue), fitting width \(Int(row.fittingSize.width)) pt")
        return item
    }

    func interaction(_ message: String) {
        interactions += 1
        last.stringValue = "\(interactions) interactions · Last  \(message)"
        log(message)
        render()
    }

    @objc func cycle() {
        color = (color + 1) % colors.count
        interaction("Color action → \(colors[color].0)")
    }
    @objc func flip() {
        enabled.toggle()
        interaction("Toggle action → \(enabled ? "ON" : "OFF")")
    }
    @objc func slide(_ sender: NSSlider) {
        value = sender.integerValue
        interaction("Slider action → \(value)")
    }

    func render() {
        let name = colors[color].0
        let state = enabled ? "ON" : "OFF"
        let current = colors[frame % colors.count]
        let percent = frame % 101
        header.stringValue = "Frame \(frame)      \(stamp)"
        expected.stringValue = layout == 1
            ? "Expected   \(current.0)   ·   \(percent)%"
            : "Expected   \(name)   ·   Slider \(value)   ·   \(state)" + (layout == 2 ? "   ·   HOLD \(phase)" : "")
        counter?.stringValue = "#\(frame)"
        timestamp?.stringValue = stamp
        progress?.doubleValue = Double(percent)
        motion?.stringValue = "\(current.0) \(percent)%"
        motion?.textColor = current.1
        colorButton?.title = name
        colorButton?.bezelColor = colors[color].1
        toggle?.title = state
        toggle?.bezelColor = enabled ? .systemGreen : .systemGray
        number?.stringValue = String(value)
        status?.stringValue = phase
    }
}

let app = NSApplication.shared
let bench = Bench()
app.setActivationPolicy(.regular)
app.delegate = bench
app.run()
