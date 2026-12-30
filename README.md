# GhostBar

This experimental branch mirrors the actual Touch Bar using macOS
`screencapture -b`. Run `swift run` with any other GhostBar instance closed.
Homebrew installs the published release.

- Touch to show the bar and track your finger. Native controls activate normally.
- Press ⌃⌥⌘T to pin or hide it. Change the shortcut, size, opacity,
  placement and hide delays in Preferences.
- Recognized system actions appear below the bar. Physical media keys can
  also trigger these labels. App-specific actions have no names in the
  capture feed.
- The optional touch sound applies to all controls, including volume and mute.

Capture targets 10 samples per second while visible. Each sample runs a
child process and briefly stores a private temporary PNG. The bar may show
sensitive app content. Check the [research notes](docs/research/native-touchbar-mirroring.md)
for measurements, permissions and limitations.

## Why I built this

My MacBook's Touch Bar OLED panel is dead, but the digitizer underneath it
isn't. The display and the touch sensor are separate hardware paths that
failed independently, so every tap still registers, I just can't see it
happen. I built GhostBar to get that feedback back onto my screen — and
realized the same overlay is worth having even with a working display,
since either way you're looking away from your screen to see what's on
the bar.

## Install the published release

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

- [Architecture](docs/architecture.md) — file-by-file breakdown, building from source
- [Investigated dead ends](docs/dead-ends.md) — Touch Bar content mirroring, Now Playing info
- [Releasing](docs/releasing.md) — how the auto-release + Homebrew tap pipeline works

## Credits

The menu bar glyph
(`Resources/statusbar/`) and the app icon (`Scripts/assets/ghost-source.png`,
composited into `AppIcon.icns`) are by [Icons8](https://icons8.com), used
under their free license.

## License

[MIT](LICENSE)
