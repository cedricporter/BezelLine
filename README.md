<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="BezelLine App Icon" />
</p>

<h1 align="center">BezelLine</h1>

<p align="center">
  <strong>Align multi-monitor setups on macOS right across the physical bezel — zero permissions, zero guesswork.</strong>
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-0b1320?style=flat-square&logo=apple" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/swift-5.10%2B-f05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/permissions-none-24d3ee?style=flat-square" alt="Zero Permissions" />
  <img src="https://img.shields.io/badge/license-MIT-2ea043?style=flat-square" alt="MIT License" />
</p>

<p align="center">
  <img src="docs/preview.svg" alt="BezelLine dual-display alignment overview" width="900" />
</p>

---

## Why BezelLine?

Arranging monitors of different heights, orientations (such as landscape + portrait), or desk stands in **System Settings → Displays → Arrange** is pure trial and error: drag a tiny rectangle blindly, swipe your cursor across the physical bezel, notice it jumps 2 cm up or down, repeat ten times.

**BezelLine** draws a razor-sharp optical guide line right under your cursor across all displays and highlights the shared seam between screens. Grab the cyan **`↕` / `↔`** handle directly on your monitor edge and slide until the two half-lines snap into one unbroken straight line across the physical bezel — release to save permanently to macOS.

## Features

- **Cross-Screen Optical Guide Line**: Follows your pointer across all connected displays at 60+ fps using lightweight 14 pt strip overlays (dark contrast casing + luminous ice-white/cyan core + opposing bezel alignment chevrons). Clear on both light and dark themes, 100% click-through.
- **Direct On-Bezel Dragging (Zero-Flicker Preview)**: Automatically detects touching seams (both side-by-side and top-bottom, including 3+ monitor setups) and highlights crossable seams in cyan vs. blocked overhang walls in subtle crimson. Drag either side of the cyan seam handle to align smoothly in real time, with a live `pt / mm` offset badge; release to persist once via `CGConfigureDisplayOrigin` with automatic cursor coordinate compensation (no cursor jump).
- **Pixel-Precise HUD Controls**: Includes a live offset slider, instant-apply `±1 pt` / `±10 pt` buttons, scroll-wheel micro-adjust, keyboard arrow nudging (`Shift` = `10 pt`, `Option` = `50 pt`), and one-click **Reset** (`⌘Z`) back to your pre-session layout. Hovering the HUD pins the reference line to the vertical/horizontal midpoint of the shared seam so your eyes stay on the bezel.
- **Two Modes & Four Presets**: Switch between **Align** mode and **Line Only** mode (pure click-through mouse line, great alongside macOS System Settings), with Optical Cyan, Neon Cyan, Crimson, and Crosshair styles.
- **Zero Permissions & Zero Dependencies**: Pure Swift / AppKit / CoreGraphics. No Accessibility, Input Monitoring, or Screen Recording permissions required. Automatically adapts UI language between English and Simplified Chinese based on macOS locale.
- **Menu Bar App (`LSUIElement`)**: Stays out of your Dock. Once aligned, your display arrangement is saved natively in macOS — quit BezelLine anytime and your alignment persists across reboots.

## Installation & Usage

### Build from Source

Requires macOS 13.0+ and Xcode Command Line Tools (`swift`).

```bash
git clone https://github.com/cedricporter/BezelLine.git
cd BezelLine

# Run unit tests
swift test

# Build, ad-hoc sign, and launch dist/BezelLine.app
./script/build.sh --run
```

### Quick Start

1. Launch `BezelLine.app` — the cross-screen guide line, cyan seam handles, and top HUD appear immediately.
2. **Fastest alignment**: Grab the cyan **`↕`** (or **`↔`**) handle on the touching monitor edge and drag until the two lines align across the physical bezel, then release.
3. **1 px fine-tuning**: Use the top HUD slider, click `↑1 / ↓1`, scroll over the HUD, or press `↑` / `↓` (`Shift` for `10 pt`, `Option` for `50 pt`).
4. Swipe your mouse across the bezel to verify smooth movement, then click **Quit** — your new arrangement is already permanently saved in macOS.

### Keyboard Shortcuts (when HUD is focused)

| Shortcut | Action |
|---|---|
| `↑` / `↓` (side-by-side) or `←` / `→` (stacked) | Nudge secondary display by `1 pt` |
| `Shift` + Arrow | Nudge by `10 pt` |
| `Option` + Arrow | Nudge by `50 pt` |
| `⌘Z` | Reset displays to their initial positions before launch |
| `Esc` | Cancel active drag, or hide overlay to menu bar |

### Tips for Mixed-DPI Setups (e.g., MacBook + External Monitor)

When two monitors share the same logical pixel density (`mm/pt`, such as two identical 27" monitors at the same scaling), aligning a single point aligns the entire edge 1:1 from top to bottom.

When mixing displays with different logical densities — for example, a 27" 4K/5K external monitor at `2560 × 1440` (approx. `0.236 mm/pt`) next to a 16" MacBook Pro at `1728 × 1117` (approx. `0.199 mm/pt`) — macOS display arrangement only translates logical `pt` origins and does not rescale pointer crossing across different physical densities. As a result, physical alignment can match exactly at one chosen height and drift linearly toward the far top and bottom edges:

- **Align at your everyday crossing height**: Position the horizontal guide line near the middle of the smaller display (where your cursor crosses most often) and drag the cyan seam handle to align there.
- **Match logical scaling if you want near-1:1 full-edge alignment**: Switching a 16" MacBook Pro to the next larger-text macOS scaling step (`1496 × 967`, `0.230 mm/pt`) brings it within 3% of a 27" `2560 × 1440` display across the full screen height.

## How It Works

1. **Native CoreGraphics API**: Uses `CGBeginDisplayConfiguration`, `CGConfigureDisplayOrigin`, and `CGCompleteDisplayConfiguration(..., .permanently)` — the same underlying display arrangement API used by macOS System Settings, requiring zero special permissions.
2. **Zero-Flicker In-Memory Dragging**: While dragging the seam handle or HUD slider, BezelLine never triggers display reconfigurations mid-gesture. Instead, it shifts an in-memory `AlignmentDraft` preview and translates lightweight per-display `NSPanel` guide strips at 60 fps.
3. **Dual-Side Drag Symmetry & Cursor Compensation**: Dragging on the secondary display side pins the main display's line while moving the secondary line with your pointer; dragging on the main display side pins the secondary line while moving the main line. On release, BezelLine commits the single CoreGraphics transaction and compensates cursor coordinates via `CGWarpMouseCursorPosition` so the cursor stays anchored to the exact physical pixel.

## Development & Packaging

```bash
# Run CoreGeometry unit tests
swift test

# Build debug bundle and run non-interactive self-check (does not move displays)
./script/build.sh --verify

# Build release .app bundle
./script/build.sh --release

# Package release .zip with SHA-256 checksum
VERSION=1.0.0 ./script/build.sh --package
```

## Contributing

Contributions, bug reports, and feature ideas are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## License

[MIT License](LICENSE) © 2026 Cedric Porter
