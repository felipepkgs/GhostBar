# Native Touch Bar mirroring

## Baseline and reuse

GhostBar is a dependency-free Swift 5.9 executable targeting macOS 13+.
No test target. Keep AppDelegate wiring, single-instance lock and Carbon
toggle. OverlayPanelController owns the floating glass NSPanel, cursor /
built-in display positioning, 30 Hz visible placement checks, pinning,
preview, fades and cancellable Settings.idleHideDelay. WKWebView draws
the template, sound hit zones, dot and system action toasts. ControlStripReader
reads FullCustomized and per-app then global presentation preferences on
show/app activation. Only functionKeys gets a separate mode. This cannot
describe transient Fn, sliders, or arbitrary app items. ActionKeyReader
observes system-defined events after actions. TouchPositionReader observes
MultitouchSupport contact frames from the selected device family and sends
first normalized x or zero-count release to main. JS throttling can drop a
release. Keep live finger drawing independent of that throttle.

History starts with mocks (d03c446), documents a failed DFR attempt
(a085e4d), adds preference layout (a56c991) and fresh gesture placement
(b0c714b). [Prior notes](../dead-ends.md) report no frames and visibility
zero. Entitlement gating was a hypothesis. No previous stream source found
by git log -SDFRTouchBarCreateDisplayStream outside documentation.
Preserve [existing architecture](../architecture.md) as the default.

Operator baseline on Mac14,7 M2, 8 GB, black OLED with working input:
screencapture -b succeeded. Locally confirmed /tmp/ghostbar-test.png is
2008×60 RGB PNG and sw_vers reports 27.4 (26D5036l), arm64.
