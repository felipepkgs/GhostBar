import AppKit

enum ScreenshotCapture {
    static let pixels = CGSize(width: 2008, height: 60)
    static let interval: TimeInterval = 0.1
    // shortcut: one child and temporary PNG per sample, replace when a stream delivers frames.
    static func frame() throws -> CGImage {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: directory, withIntermediateDirectories: false,
                                  attributes: [.posixPermissions: 0o700])
        defer {
            do { try files.removeItem(at: directory) }
            catch { NSLog("GhostBar: temporary capture cleanup failed") }
        }
        let url = directory.appendingPathComponent("bar.png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-b", url.path]
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        if done.wait(timeout: .now() + 2) == .timedOut {
            if process.isRunning { process.terminate() }
            throw CocoaError(.fileReadUnknown)
        }
        guard process.terminationStatus == 0,
              let source = CGImageSourceCreateWithData(try Data(contentsOf: url) as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              image.width == Int(pixels.width), image.height == Int(pixels.height) else { throw CocoaError(.fileReadCorruptFile) }
        return image
    }
}
