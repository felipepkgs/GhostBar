import AppKit

/// Catches system-defined "media key" events (brightness, volume, mute,
/// playback, keyboard illumination). Physical F-keys and their Touch Bar
/// equivalents both synthesize these same events — this is public API
/// (NSEvent + the standard NX_KEYTYPE_* constants from IOKit/hidsystem),
/// unlike the rest of this app. It only covers the standard Fn-row/media
/// actions, not custom per-app Touch Bar buttons (those never leave the
/// owning app's process, so no system-wide event exists for them).
final class ActionKeyReader {
    var onAction: ((_ label: String) -> Void)?

    private var monitor: Any?

    // NX_KEYTYPE_* values from IOKit/hidsystem/ev_keymap.h
    private static let labels: [Int: String] = [
        0: "Volume Up",
        1: "Volume Down",
        2: "Brightness Up",
        3: "Brightness Down",
        7: "Mute",
        11: "Contrast Up",
        12: "Contrast Down",
        14: "Eject",
        15: "Display Mirroring",
        16: "Play / Pause",
        17: "Next",
        18: "Previous",
        19: "Fast Forward",
        20: "Rewind",
        21: "Keyboard Brightness Up",
        22: "Keyboard Brightness Down",
        23: "Keyboard Brightness Toggle",
    ]

    func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { [weak self] event in
            self?.handle(event)
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    private func handle(_ event: NSEvent) {
        guard let label = Self.label(subtype: event.subtype.rawValue, data: event.data1) else { return }
        onAction?(label)
    }

    static func label(subtype: Int16, data: Int) -> String? {
        guard subtype == 8, (data >> 8) & 0xff == 0x0a else { return nil }
        return labels[(data >> 16) & 0xffff]
    }
}
