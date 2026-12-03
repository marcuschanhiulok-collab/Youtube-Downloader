#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="YouTubeDownloader"
APP_BUNDLE="$ROOT_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
BUILD_TMP="$ROOT_DIR/.build"

rm -rf "$APP_BUNDLE" "$BUILD_TMP"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$BUILD_TMP/AppIcon.iconset"

echo "Generating app icon..."
swift "$ROOT_DIR/scripts/generate_icon.swift" "$BUILD_TMP/icon_1024.png"

sips -z 16 16     "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_16x16.png" >/dev/null
sips -z 32 32     "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_32x32.png" >/dev/null
sips -z 64 64     "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_128x128.png" >/dev/null
sips -z 256 256   "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_256x256.png" >/dev/null
sips -z 512 512   "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$BUILD_TMP/icon_1024.png" --out "$BUILD_TMP/AppIcon.iconset/icon_512x512.png" >/dev/null
cp "$BUILD_TMP/icon_1024.png" "$BUILD_TMP/AppIcon.iconset/icon_512x512@2x.png"

python3 "$ROOT_DIR/scripts/make_icns.py" "$BUILD_TMP/AppIcon.iconset" "$RESOURCES_DIR/AppIcon.icns"

echo "Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>YouTubeDownloader</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.YouTubeDownloader</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>YouTube Downloader</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Compiling Swift sources..."
swiftc \
    -O \
    -disable-sandbox \
    -parse-as-library \
    -target arm64-apple-macosx13.0 \
    "$ROOT_DIR/Sources/Models.swift" \
    "$ROOT_DIR/Sources/DownloadManager.swift" \
    "$ROOT_DIR/Sources/ContentView.swift" \
    "$ROOT_DIR/Sources/YouTubeDownloaderApp.swift" \
    -framework SwiftUI \
    -framework AppKit \
    -framework AVKit \
    -framework AVFoundation \
    -o "$MACOS_DIR/$APP_NAME"

echo "Signing app bundle (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"

rm -rf "$BUILD_TMP"
echo "Built $APP_BUNDLE"
