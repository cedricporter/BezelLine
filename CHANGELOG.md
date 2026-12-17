# Changelog

All notable changes to **BezelLine** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-17

### Added
- Cross-screen optical dual-backing guide lines following the mouse across all connected macOS displays (`14 pt` click-through strips with bezel alignment chevrons).
- Automatic seam detection for side-by-side, top-bottom, and 3+ display arrangements, highlighting crossable seams in cyan and blocked overhang edges in subtle crimson.
- Direct on-bezel dragging with zero-flicker 60 fps live preview, floating `pt / mm` delta badge, permanent persistence via `CGConfigureDisplayOrigin`, and cursor position compensation.
- Floating translucent HUD with dual-state mode switcher (Align / Line Only), live offset slider, instant `±1 pt` / `±10 pt` nudging, scroll wheel & keyboard arrow support, multi-seam cycling, and one-click Reset (`⌘Z`).
- Four visual styles: Optical Cyan, Neon Cyan, Crimson, and Crosshair.
- Automatic English / Simplified Chinese localization, native macOS `AppIcon.icns`, unit test suite (`BezelLineCoreTests`), build/package scripts, and GitHub Actions CI & release workflows.
