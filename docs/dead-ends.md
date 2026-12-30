# Investigated dead ends

- **Direct Touch Bar streams** — DFRFoundation and SkyLight started but
  delivered no callbacks in five-second tests on macOS 27.4. GhostBar
  mirrors the bar using `screencapture -b`. See the [capture research](research/native-touchbar-mirroring.md).
- **System-wide Now Playing info** (`MediaRemote.framework`) — the call
  itself is confirmed correct, but returns `nil` even when Control Center's
  own widget shows the data live. Tracked in
  [#9](https://github.com/felipepkgs/GhostBar/issues/9).

Private entitlement checks may explain these results. Neither cause is confirmed.
