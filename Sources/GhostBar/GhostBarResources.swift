import Foundation

/// SwiftPM can package resources flat or under Contents/Resources.
/// Check both layouts because Bundle.module traps if its expected path is missing.
enum GhostBarResources {
    static func url(forResource name: String, withExtension ext: String, subdirectory: String) -> URL? {
        let bundleName = "GhostBar_GhostBar.bundle"
        let bases = [Bundle.main.resourceURL, Bundle.main.bundleURL].compactMap { $0 }
        let layouts = [bundleName, "\(bundleName)/Contents/Resources"]

        for base in bases {
            for layout in layouts {
                let candidate = base
                    .appendingPathComponent(layout)
                    .appendingPathComponent(subdirectory)
                    .appendingPathComponent(name)
                    .appendingPathExtension(ext)
                if FileManager.default.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }
        return nil
    }
}
