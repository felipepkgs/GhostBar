import ScreenCaptureKit
import AppKit
import IOSurface

_ = NSApplication.shared
for name in ["DFRFoundation", "SkyLight", "MultitouchSupport"] {
    if let lib = dlopen("/System/Library/PrivateFrameworks/\(name).framework/\(name)", RTLD_NOW | RTLD_FIRST) {
        for symbol in ["DFRTouchBarGetMain", "DFRTouchBarCreateDisplayStream", "DFRPlacementIsVisible", "SLSDFRDisplayStreamCreate", "SLSDFRDisplayStreamCreateWithDispatchQueue", "MTRegisterContactFrameCallback"] {
            if dlsym(lib, symbol) != nil { print(name, symbol) }
        }
    }
}
var ids = [CGDirectDisplayID](repeating: 0, count: 32)
var count: UInt32 = 0
if CGGetOnlineDisplayList(32, &ids, &count) == .success {
    for id in ids.prefix(Int(count)) { print("CG", CGDisplayPixelsWide(id), CGDisplayPixelsHigh(id)) }
}
if CGPreflightScreenCaptureAccess() {
    SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { content, error in
        if let error { print("SC error", (error as NSError).code) }
        for display in content?.displays ?? [] { print("SC", display.width, display.height) }
    }
} else { print("SC skipped, no preflight access") }
let start = CACurrentMediaTime()
var frames = 0
let capture = NativeStream(legacy: CommandLine.arguments.contains("--sky")) { surface in
    frames += 1
    if frames == 1 {
        print("first ms", (CACurrentMediaTime() - start) * 1000, IOSurfaceGetWidth(surface), IOSurfaceGetHeight(surface), IOSurfaceGetPixelFormat(surface))
    }
}
print("started", capture != nil)
RunLoop.main.run(until: Date(timeIntervalSinceNow: 5))
print("callbacks", capture?.callbacks ?? 0, "frames", frames)
