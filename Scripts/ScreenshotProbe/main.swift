import AppKit

if CommandLine.arguments.contains("--view") {
    _ = NSApplication.shared
    let rect = NSRect(x: 0, y: 0, width: 1004, height: 30 + MirrorView.captionHeight)
    let panel = NSPanel(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
    let mirror = MirrorView(frame: rect)
    panel.contentView = mirror
    mirror.start()
    func snapshot() -> NSBitmapImageRep {
        let rep = mirror.bitmapImageRepForCachingDisplay(in: mirror.bounds)!
        mirror.cacheDisplay(in: mirror.bounds, to: rep)
        return rep
    }
    mirror.touch(x: 0.5, active: true)
    mirror.touch(x: 0, active: false)
    let tap = snapshot()
    let ring = tap.colorAt(x: tap.pixelsWide / 2 + 8 * tap.pixelsWide / 1004, y: 15 * tap.pixelsHigh / 54)!
    precondition(ring.alphaComponent > 0, "tap missing before first frame")
    mirror.touch(x: 0.25, active: true)
    mirror.showAction("Mute", duration: 0.05)
    let volumeUp = ActionKeyReader.label(subtype: 8, data: 0x0a00)
    precondition(volumeUp == "Volume Up")
    precondition(ActionKeyReader.label(subtype: 8, data: 0x0b00) == nil)
    precondition(ActionKeyReader.label(subtype: 8, data: 0xffff0a00) == nil)
    precondition(ActionKeyReader.label(subtype: 1, data: 0x0a00) == nil)
    mirror.showAction(volumeUp!, duration: 1)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
    let caption = mirror.subviews.compactMap { $0 as? NSTextField }.first!
    precondition(!caption.isHidden && caption.stringValue == "Volume Up")
    precondition(caption.frame.maxY <= MirrorView.captionHeight)
    let strip = mirror.subviews.first { $0.layer?.cornerCurve == .continuous }!
    precondition(strip.layer?.masksToBounds == true && strip.layer?.cornerRadius == 7.5)
    precondition(strip.frame.minY >= caption.frame.maxY)
    let rep = snapshot()
    precondition(rep.colorAt(x: rep.pixelsWide / 2, y: 15 * rep.pixelsHigh / 54)!.alphaComponent > 0)
    mirror.touch(x: 0, active: false)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
    precondition(!mirror.hasAction && caption.isHidden)
    mirror.stop()
    panel.contentView = nil
    print("view OK")
    exit(0)
}

let start = CACurrentMediaTime()
for _ in 0..<20 {
    let before = CACurrentMediaTime()
    try autoreleasepool {
        let image = try ScreenshotCapture.frame()
        precondition(image.width == 2008 && image.height == 60)
    }
    print("ms", (CACurrentMediaTime() - before) * 1000)
    let remaining = ScreenshotCapture.interval - (CACurrentMediaTime() - before)
    if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
}
print("fps", 20 / (CACurrentMediaTime() - start))
