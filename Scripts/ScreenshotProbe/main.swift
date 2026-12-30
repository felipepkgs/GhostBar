import AppKit

if CommandLine.arguments.contains("--view") {
    _ = NSApplication.shared
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 680, height: 82))
    let template = NSView(frame: root.bounds)
    root.addSubview(template)
    let mirror = MirrorView(frame: root.bounds)
    mirror.start(over: template)
    mirror.touch(x: 0.5, active: true)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
    precondition(template.isHidden)
    let rep = mirror.bitmapImageRepForCachingDisplay(in: mirror.bounds)!
    mirror.cacheDisplay(in: mirror.bounds, to: rep)
    precondition(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)!.alphaComponent > 0)
    mirror.touch(x: 0, active: false)
    mirror.stop()
    precondition(!template.isHidden && mirror.superview == nil)
    print("view OK")
    exit(0)
}

let start = CACurrentMediaTime()
for index in 0..<20 {
    let before = CACurrentMediaTime()
    try autoreleasepool {
        let image = try ScreenshotCapture.frame()
        precondition(image.width == 2008 && image.height == 60)
    }
    print("ms", (CACurrentMediaTime() - before) * 1000)
    if index < 19 { Thread.sleep(forTimeInterval: 0.2) }
}
print("fps", 20 / (CACurrentMediaTime() - start))
