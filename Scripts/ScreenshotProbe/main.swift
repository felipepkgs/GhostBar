import AppKit

if CommandLine.arguments.contains("--view") {
    _ = NSApplication.shared
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 680, height: 82))
    let template = NSView(frame: root.bounds)
    root.addSubview(template)
    let mirror = MirrorView(frame: root.bounds)
    mirror.start(over: template)
    func snapshot() -> NSBitmapImageRep {
        let rep = mirror.bitmapImageRepForCachingDisplay(in: mirror.bounds)!
        mirror.cacheDisplay(in: mirror.bounds, to: rep)
        return rep
    }
    mirror.touch(x: 0.5, active: true)
    mirror.touch(x: 0, active: false)
    let tap = snapshot()
    let ring = tap.colorAt(x: tap.pixelsWide / 2 + 8 * tap.pixelsWide / 680, y: tap.pixelsHigh / 2)!
    precondition(ring.alphaComponent > 0 && !template.isHidden, "tap missing before first frame")
    mirror.touch(x: 0.25, active: true)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
    precondition(template.isHidden)
    let rep = snapshot()
    precondition(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)!.alphaComponent > 0)
    mirror.touch(x: 0, active: false)
    mirror.stop()
    precondition(!template.isHidden && mirror.superview == nil)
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
