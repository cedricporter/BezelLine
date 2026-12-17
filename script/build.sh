#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
APP="BezelLine"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
BUNDLE_ID="com.cedricporter.BezelLine"
BUNDLE="$PWD/dist/$APP.app"
VERIFY_RESULT="$HOME/Library/Caches/$BUNDLE_ID/last-verify.txt"

MODE="${1:---run}"
CONFIG="debug"
if [[ "$MODE" == "--release" || "$MODE" == "--package" ]]; then
  CONFIG="release"
fi

if [[ ! -f "Resources/AppIcon.icns" ]]; then
  swift script/generate_icon.swift "$PWD"
fi

swift build -c "$CONFIG" --product "$APP"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/$APP"

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
install -m 755 "$BIN" "$BUNDLE/Contents/MacOS/$APP"
cp "Resources/AppIcon.icns" "$BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$APP</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP</string>
  <key>CFBundleDisplayName</key><string>$APP</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>Copyright © 2026 Cedric Porter. MIT License.</string>
</dict>
</plist>
PLIST

plutil -lint "$BUNDLE/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$BUNDLE"
codesign --verify --strict "$BUNDLE"

case "$MODE" in
  --run|run)
    pkill -x "$APP" 2>/dev/null || true
    for _ in {1..20}; do
      pgrep -x "$APP" >/dev/null || break
      sleep 0.1
    done
    /usr/bin/open -n "$BUNDLE"
    ;;
  --verify)
    old_id="$(stat -f %i "$VERIFY_RESULT" 2>/dev/null || true)"
    /usr/bin/open -W -n "$BUNDLE" --args --verify --result-path "$VERIFY_RESULT"
    new_id="$(stat -f %i "$VERIFY_RESULT" 2>/dev/null || true)"
    test -n "$new_id" && test "$new_id" != "$old_id"
    cat "$VERIFY_RESULT"
    grep -q "^verified-ok " "$VERIFY_RESULT"
    ;;
  --build|--release)
    echo "$BUNDLE"
    ;;
  --package)
    ARCH="$(uname -m)"
    ZIP_PATH="$PWD/dist/${APP}-v${VERSION}-macos-${ARCH}.zip"
    rm -f "$ZIP_PATH" "$ZIP_PATH.sha256"
    ditto -c -k --sequesterRsrc --keepParent "$BUNDLE" "$ZIP_PATH"
    (cd "$PWD/dist" && shasum -a 256 "$(basename "$ZIP_PATH")" > "$(basename "$ZIP_PATH").sha256")
    echo "$ZIP_PATH"
    cat "$ZIP_PATH.sha256"
    ;;
  *)
    echo "usage: $0 [--run|--verify|--build|--release|--package]" >&2
    exit 2
    ;;
esac
