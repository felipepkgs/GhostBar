# Native Touch Bar mirroring

## Current experimental build

Run `swift run` after quitting other instances. This supersedes the original
template and opt-in instructions below. The panel now displays only captured
frames, a finger marker and temporary system action names. Failed capture
clears stale pixels and retries once per second while visible. The 1004 pt
default width corresponds to 2008 pixels at 2×. Action names come from
recognized system-defined key-down events, independent of frame pixels.
Unknown keys are ignored. Optional touch sound no longer uses template hit zones.

## Original baseline and reuse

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

## Compatibility on 26D5036l

| Route | Evidence | Decision |
|---|---|---|
| Dynamic Function Row | Local DFRFoundation exports DFRTouchBarGetMain, DFRTouchBarCreateDisplayStream and DFRPlacementIsVisible. Main bar returned, stream started, 0 callbacks in 5 s. | Diagnostic only. Visibility was not remeasured. |
| SkyLight | Local SLSDFRDisplayStreamCreate resolved, started, 0 callbacks in 5 s. SLSDFRDisplayStreamCreateWithDispatchQueue did not resolve directly. | Separate diagnostic process. No DFRSetStatus. |
| CoreGraphics | CGGetOnlineDisplayList returned one 2048×1280 display. SDK CGDisplayStream.h marks start/stop obsolete at deployment target 15. The project's target 13 compiled and ran. | No independent bar ID for [display streaming](https://developer.apple.com/documentation/coregraphics/cgdisplaystreamcreatewithdispatchqueue). |
| [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/scshareablecontent) | Screen capture preflight passed here. SCShareableContent listed the same single display. Public filters target displays, apps or windows. | No documented bar source found. No desktop capture attempted. |
| [IOSurface callback](https://developer.apple.com/documentation/coregraphics/cgdisplaystreamframeavailablehandler) | SDK describes pixel buffer, timestamp and update metadata. No surface received locally. | Transport only. No contacts. Retain use count across asynchronous display and decrement on replacement per CGDisplayStream.h. |
| screencapture -x -b | Locally decoded 20/20 real 2008×60 PNGs. | Working opt-in visual fallback. Expensive and sampled. |
| MultitouchSupport | MTRegisterContactFrameCallback resolved. Reader recognized family 176 (60 columns × 2 rows). | Reuse for observation. Physical transitions pending. |

### Why the command differs

Local inspection of /usr/sbin/screencapture with nm -m, otool -arch arm64e
-tvV and codesign -d --entitlements - --xml found the following.

- At 0x100018910 it calls DFRTouchBarGetMain. At 0x100018a10 it passes
  the returned object, zero properties, queue and copied block to
  DFRTouchBarCreateDisplayStream, then starts the CG stream. It imports
  IOSurface lock and pixel access functions. The probe uses a real Objective-C
  block on the main queue. The tool also sets up a semaphore.
- Apple signs the tool with com.apple.private.touchbar.display.stream=true.
  Missing private authorization is the leading explanation. Successful public
  capture preflight did not yield frames. Short static runs cannot exclude
  change-only delivery, queue differences or private ABI drift. Repeat with
  changing controls before closing this question. Never claim the entitlement.
- /dev/stdout failed and a private FIFO was replaced with a regular file.
  Clipboard output would overwrite user data. No verified in-memory CLI path.
  Video recording was not tested as a live transport.

Historical [Touch Bar Simulator source](https://github.com/sindresorhus/touch-bar-simulator/blob/main/Touch%20Bar%20Simulator/TouchBarView.swift)
uses SkyLight, assigns surfaces to a layer, changes DFR state and posts mouse
events. Its [archived README](https://github.com/sindresorhus/touch-bar-simulator)
attributes discontinuation to macOS changes without naming a specific gate.
[TouchBarDemoApp](https://github.com/bikkelbroeders/TouchBarDemoApp/blob/master/TouchBarServer/AppDelegate.m)
also used SLSDFRDisplayStreamCreate for local/iPad display. No verified
discontinuation cause for that project. Neither validates current access.

## Input and activation

- First positive count, successive first-contact x values and zero count
  are candidates for down, motion and release. Multiple records may be
  reported. The probe measures peak count without indexing undocumented
  additional records. Contact identity, lift states, endpoint calibration,
  two-finger behavior and ordering relative to actions remain unverified.
  Render changes can occur without contact and vice versa. Screenshots only
  reveal state at sample times. There is no change notification in this path.
- Local ioreg listed TouchBarUserDevice as page 1 usage 6 (keyboard).
  This does not establish raw digitizer access. No HID keyboard reports,
  device seizure, broad key monitors or AX content scraping. AppKit
  [NSTouch](https://developer.apple.com/documentation/appkit/nstouch)
  supports view-routed touches. No documented global raw bar feed found.
  [Passive taps](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions/listenonly)
  observe events. Filtering downstream key events cannot reliably defer
  arbitrary app buttons, sliders or already dispatched actions.
- **No safe exactly-once release activation demonstrated.** The reader
  cannot cancel native dispatch. Replaying a tap risks double activation.
  Keep native handling intact. [Apple Touch Bar Zoom](https://support.apple.com/en-mt/guide/mac-help/mchl090bb3ee/mac)
  documents hold to show, slide and dwell or split-tap to activate, unavailable
  with VoiceOver. This is the closest system-owned alternative. No documented
  API found to take over its activation. Settings were left untouched.
- Existing first-contact reveal and pinned hotkey both work by design with
  the new provider. Prefer pinning before reaching for an unknown button.
  A modifier-held preview could use flagsChanged alone. Showing on visual
  changes while hidden would require continuous capture or a working stream.
  Neither extra trigger was added.

## Reproduction

Run from repo root in a logged-in session. Probes are separate from the app.

```sh
swift build
swiftc -target arm64-apple-macos13.0 Scripts/MirrorProbe/*.swift -o .build/mirror-probe
.build/mirror-probe
.build/mirror-probe --sky
swiftc -target arm64-apple-macos13.0 Sources/GhostBar/{ActionKeyReader,ScreenshotCapture,MirrorView}.swift Scripts/ScreenshotProbe/main.swift -o .build/shot-probe
/usr/bin/time -l .build/shot-probe
.build/shot-probe --view
swiftc -target arm64-apple-macos13.0 Sources/GhostBar/TouchPositionReader.swift Scripts/ContactProbe/main.swift -o .build/contact-probe
.build/contact-probe
```

Quit the installed instance before testing the app because of the lock.
The DFR and SkyLight probes remain separate from the app. One in-flight
capture may finish after hiding. Only 2008×60 frames are accepted.

No new grants requested. Screen & System Audio Recording access may depend
on the launching identity. Denied access and packaged TCC were not tested.
No root, SIP change, persistent helper or new Accessibility/Input Monitoring
request. Captures may include private content visible to screen sharing.
One mode-0700 temporary directory per sample, deleted after decoding.
No archive. A crash or cleanup failure could leave a PNG behind.

## Measurements and validation

Local arm64 Swift 6.4.4 debug build passed with CLT linker search path
warnings. No test target. Offscreen --view passed live capture, center pixel
opacity, simulated contact/release calls and template restoration. Existing
running app left alone. These are isolated /usr/bin/time -l measurements.

| Run | Wall | User + system CPU | Maximum RSS |
|---|---:|---:|---:|
| Earlier DFR-only idle probe | 5.77 s | 0.01 + 0.07 s | 24,494,080 B |
| Idle contact probe, zero contacts | 10.19 s | 0.00 + 0.00 s at timer precision | 5,554,176 B |
| 20 screenshot samples including waits | 5.59 s | 0.55 + 0.42 s | 11,239,424 B |

Screenshot request through decode/cleanup took 203.5 ms first, then
35.4–98.0 ms. Loop throughput 3.75 samples/s, about 17% of one core
by CPU time over process wall time. RSS is not summed across children.
These figures exclude the full UI. They do not measure unique frames,
finger-to-photon latency or energy. Repeated process launches and writes
make this unsuitable for permanent always-on use.

## Next experiments and production recommendation

1. Pin in a non-sensitive app. Switch apps, hold/release Fn, expand/collapse
   Control Strip, move volume and brightness sliders and compare app-specific
   controls. Repeat during both native probes. Verify full-screen placement,
   sleep/wake freshness, timeout, and recovery after capture failure.
2. With known safe controls only, run contact probe for a slide and lift,
   then two fingers. Check counts, dot alignment at both ends and immediate
   release. Compare Zoom separately. Native actions remain live throughout.
3. Measure hidden, pinned and interacting app plus children in Activity
   Monitor CPU, memory and Energy over matched intervals. Use external
   high-speed video for end-to-end timing. All three steps remain manual.
4. Keep templates as production default. Prefer a verified event-driven
   source feeding a single latest surface into a native layer, independent
   contact overlay and existing visibility controller. Require first-frame
   timeout, stop on hide, restart after wake and fallback on stream failure.
   Recheck on OS updates. Keep CLI capture experimental until cost, privacy
   and latency are acceptable.

## Follow-up — first contact and sampling

The 200 ms post-capture wait above describes the original prototype.
The revised loop targets 100 ms between starts, serially, only while shown.
A down edge cancels the wait or requests one follow-up if a capture is
already running. The ring can draw before the first image and remains for
at least 120 ms from down for short taps. Both edges bypass JS throttling.
This cannot guarantee a pre-activation screenshot or recover missing HID
events. Native actions still fire normally.

A 20-frame isolated run including pacing measured 9.62 samples/s,
35–63 ms request times, 2.08 s wall, 0.42 user + 0.26 system seconds
(~33% of one core), 11,485,184 B maximum RSS. These are capture costs,
not screen refresh or input latency. The offscreen test exercises a
down/up pair before first delivery. Verify physical taps and re-touch
during fade manually.

## Developer fixture

Run `swift tools/TouchBarTestBench.swift` in a separate terminal with
GhostBar pinned. Choose App Controls in Keyboard settings and keep the
bench in front. The timer defaults to 4 Hz. Change it to compare the
expected frame number and time with the sampled bar. The log counts
callbacks, not completed gestures. Native actions remain enabled.

### Controls

![Counter, color, switch and slider](screenshots/controls.png)

### Motion

![Changing progress, color and timestamp](screenshots/motion.png)

### Touch phases

![Hold target and reported phase](screenshots/interaction.png)
