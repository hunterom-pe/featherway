#!/bin/bash
# Make a standalone, locally signed Mac app. No Xcode project or iOS target changes.
set -euo pipefail
cd "$(dirname "$0")/.."
dest="${1:-$PWD/build}"
mkdir -p "$dest"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/Featherway Review.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"
swiftc -target "$(uname -m)-apple-macosx14.0" -module-cache-path "${TMPDIR:-/tmp}/featherway-test-modules" \
    Moderation/*.swift -o "$app/Contents/MacOS/Review"
cp Featherway/{BirdSpeciesLabels,CourseScorecards}.json Featherway/Assets.xcassets/HeronMark.imageset/mark.png "$resources"
icons="$work/AppIcon.iconset"
mkdir "$icons"
for size in 16 32 128 256 512; do
    sips -Z "$size" Featherway/Assets.xcassets/AppIcon.appiconset/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -Z "$((2*size))" Featherway/Assets.xcassets/AppIcon.appiconset/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns -o "$resources/AppIcon.icns" "$icons"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleIdentifier</key><string>com.huntermade.featherway.review</string>
    <key>CFBundleName</key><string>Featherway Review</string>
    <key>CFBundleExecutable</key><string>Review</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --sign - "$app"
codesign --verify --strict "$app"
# File Provider can add Finder metadata to an app in Documents. Keep the
# strictly verified bundle in a ZIP as well as verifying the installed code.
ditto -c -k --keepParent "$app" "$dest/Featherway Review.zip"
ditto "$app" "$dest/Featherway Review.app"
codesign --verify "$dest/Featherway Review.app"
echo "$dest/Featherway Review.app"
