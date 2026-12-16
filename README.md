# GhostBar

<img width="750" alt="GhostBar liquid glass Control Strip on macOS" src="docs/ghostbar-window.png" />

> The Touch Bar, on the screen you're already looking at.

**[felipepkgs.github.io/GhostBar →](https://felipepkgs.github.io/GhostBar/)**

GhostBar shows your Touch Bar's live touch position, real Control Strip
layout, and action feedback right on your screen — so you never have to
glance down to know what's under your finger.

It can't show the *actual* pixels your apps draw on the Touch Bar — see
[Investigated dead ends](docs/dead-ends.md) for why. What it gives you
instead: raw touch position, named system actions, and your real Control
Strip layout + active mode, read straight from macOS's own preferences.

## What it does

- **Live finger-position dot**, tracked via the same low-level digitizer API
  trackpad-visualizer tools use, rendered as a glowing dot on a floating
  glass panel (a genuine `NSVisualEffectView`, not a painted rectangle).
- **Touch feedback on the strip itself** — the segment under the dot lights
  up as it crosses.
- **Asserts your real mode** (Function Keys or Control Strip) from macOS's
  own preferences — not a guess — and refreshes live as you switch apps.
- **Three placement modes** — center on the built-in display, center on the cursor's display, or follow the mouse.
- **Small key hints** for the touched button and recognized system actions.
- **Auto show/hide** — appears on touch and fades ~1.5s after you lift your finger.
- **Liquid glass surface** with a subtle press effect on the touched button.
- **Three placement modes**: center on the built-in display, center on the
  cursor's display, or follow the mouse within screen boundaries.
- **Global hotkey** (`⌃⌥⌘T` by default, rebindable) to pin the panel open.
- **Preferences** for hide delays, panel size/opacity, placement,
  and the hotkey — all applied live, no relaunch needed.
- **Checks for updates** against the latest GitHub release (throttled daily),
  no Sparkle, no self-replacing binary.
- **First-launch welcome window** and **Launch at Login**.
- **Lives in the menu bar** — no Dock icon, no window chrome.

## Why I built this

My MacBook's Touch Bar OLED panel is dead, but the digitizer underneath it
isn't. The display and the touch sensor are separate hardware paths that
failed independently, so every tap still registers, I just can't see it
happen. I built GhostBar to get that feedback back onto my screen — and
realized the same overlay is worth having even with a working display,
since either way you're looking away from your screen to see what's on
the bar.

## Install

```sh
brew tap felipepkgs/ghostbar
brew trust --tap felipepkgs/ghostbar
brew install --cask ghostbar
```

Ad-hoc signed, not Developer-ID notarized — the cask clears the Gatekeeper
quarantine flag for you, so no manual right-click → Open step is needed.

On Homebrew 7.0.5+, `brew trust` is required once per new third-party tap —
without it, `brew install` refuses to even load the cask.

For building from source, dev iteration, and architecture details, see
[docs/architecture.md](docs/architecture.md).

## Docs

- [Liquid glass preview](docs/glass-preview.html) — interactive placement simulation
- [GhostBar screenshot](docs/ghostbar-window.png) — actual app window

- [Architecture](docs/architecture.md) — file-by-file breakdown, building from source
- [Investigated dead ends](docs/dead-ends.md) — Touch Bar content mirroring, Now Playing info
- [Releasing](docs/releasing.md) — how the auto-release + Homebrew tap pipeline works

## Credits

Control Strip icons (`Resources/overlay/icons/`), the menu bar glyph
(`Resources/statusbar/`), and the app icon (`Scripts/assets/ghost-source.png`,
composited into `AppIcon.icns`) are by [Icons8](https://icons8.com), used
under their free license.

## License

[MIT](LICENSE)
