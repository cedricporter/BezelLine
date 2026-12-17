# Contributing to BezelLine

Thanks for your interest in contributing to **BezelLine**!

## Development Setup

- macOS 13.0 or newer
- Xcode Command Line Tools (`swift` 5.10+)

```bash
swift test
./script/build.sh --verify
./script/build.sh --run
```

## Architecture

- `Sources/BezelLineCore/`: Pure geometry, coordinate conversion (CoreGraphics ↔ Cocoa), seam detection, clamping, and drag math. Keep this module AppKit-free so it remains fast and straightforward to unit-test.
- `Sources/BezelLine/`: AppKit menu bar host, lightweight `NSPanel` guide strips, interactive seam handles, HUD controller, and CoreGraphics hardware wrapper.
- `Tests/BezelLineCoreTests/`: Unit tests covering asymmetric dual-screen, stacked, and multi-monitor arrangements.

## Pull Request Checklist

1. Keep geometry logic in `BezelLineCore` with corresponding unit tests.
2. Ensure `swift test` passes with zero warnings.
3. Run `./script/build.sh --verify` if you touched app lifecycle, bundle metadata, or build scripts.
4. Keep UI strings localized in `Sources/BezelLine/L10n.swift` (English + Simplified Chinese).
5. Avoid adding third-party dependencies or requiring Accessibility / Screen Recording permissions unless strictly justified.
