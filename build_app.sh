#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Screenly"
EXECUTABLE_NAME="Screenly"
APP_BUNDLE="${SCRIPT_DIR}/${APP_NAME}.app"
STAGE_DIR="$(mktemp -d /tmp/ScreenlyBuild.XXXXXX)"
STAGE_BUNDLE="${STAGE_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${STAGE_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

cleanup() {
    rm -rf "${STAGE_DIR}"
}
trap cleanup EXIT

echo "Building ${EXECUTABLE_NAME} (release)..."
cd "${SCRIPT_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

MODULE_CACHE="${SCRIPT_DIR}/.build/module-cache"
mkdir -p "${MODULE_CACHE}"

swiftc \
    -O \
    -swift-version 5 \
    -target arm64-apple-macosx13.0 \
    -module-cache-path "${MODULE_CACHE}" \
    -framework SwiftUI \
    -framework AppKit \
    -framework CoreGraphics \
    -framework ImageIO \
    -framework ServiceManagement \
    Sources/DisplayLayoutSwitcher/Models.swift \
    Sources/DisplayLayoutSwitcher/DisplayManager.swift \
    Sources/DisplayLayoutSwitcher/DisplayPreviewView.swift \
    Sources/DisplayLayoutSwitcher/PopoverContentView.swift \
    Sources/DisplayLayoutSwitcher/DisplayLayoutSwitcherApp.swift \
    -o "${MACOS_DIR}/${EXECUTABLE_NAME}"

chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}"

echo "Assembling ${APP_BUNDLE}..."

cat > "${CONTENTS_DIR}/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>Screenly</string>
    <key>CFBundleExecutable</key>
    <string>Screenly</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.screenly</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Screenly</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "Ad-hoc signing ${APP_NAME}.app..."
xattr -cr "${STAGE_BUNDLE}"
codesign --force --deep --sign - "${STAGE_BUNDLE}"

rm -rf "${APP_BUNDLE}"
cp -R "${STAGE_BUNDLE}" "${APP_BUNDLE}"

echo "Done! App created at: ${APP_BUNDLE}"
