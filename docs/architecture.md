# Architecture

Swift and AppKit handle capture, input and the native overlay. SwiftUI
provides the settings and onboarding windows.

| File | Responsibility |
|---|---|
| `AppDelegate.swift` | Menu bar item, wiring, onboarding/Preferences/update-check triggers |
| `HotkeyManager.swift` / `HotkeyRecorderButton.swift` | Global toggle hotkey (Carbon), rebindable in Preferences |
| `TouchPositionReader.swift` | Live touch position (`MultitouchSupport.framework`) |
| `ActionKeyReader.swift` | Named system actions (`NSEvent.systemDefined`) |
| `OverlayPanelController.swift` | Panel visibility, positioning, size, pinning and touch sound |
| `MirrorView.swift` | Capture scheduling, native image drawing, finger position and action labels |
| `ScreenshotCapture.swift` | Touch Bar-only capture, decoding, size validation and temporary file cleanup |
| `Settings.swift` | `UserDefaults`-backed Preferences values |
| `PreferencesView.swift` / `OnboardingView.swift` / `SwiftUIWindowController.swift` | Preferences + first-launch windows (SwiftUI) |
| `SingleInstanceLock.swift` | Atomic `flock`-based single-instance guard |
| `LoginItem.swift` | `SMAppService` wrapper |
| `UpdateChecker.swift` / `Version.swift` | GitHub Releases version check |
| `Packaging/` | `Info.plist` + `AppIcon.icns` |
| `Scripts/` | `build_app.sh`, icon generation |
| `.github/workflows/release.yml` | Build, tag, release, Homebrew tap update — see [Releasing](releasing.md) |

Private framework symbols are resolved via `dlopen`/`dlsym` at runtime,
never linked at build time.

## Panel lifecycle

Touch frames refresh a three-second timeout. If a release never arrives,
the controller clears the contact and applies the usual hide delay.
A pinned panel stays open until toggled off or Preferences closes. Sleep
stops capture and clears contact state. Only pinned panels reopen on wake.
Fixed built-in placement responds to screen and settings notifications.
Cursor-based placement tracks movement at 30 Hz while visible.

## Building from source

```sh
swift run                    # quick iteration
./Scripts/build_app.sh && open GhostBar.app   # real .app bundle
```

Ad-hoc signed, not notarized — Gatekeeper will warn on first launch
(right-click → Open once). No Xcode project, no external dependencies.
