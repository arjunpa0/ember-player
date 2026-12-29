#!/bin/zsh
# Builds "Ember.app" in dist/, or in another folder: ./build.sh <folder>
set -euo pipefail
cd "$(dirname "$0")"
[[ -d /Applications/Xcode.app/Contents/Developer ]] && export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
# For this Mac's processor. package.sh sets EVERY_MAC=1, for Apple silicon and Intel in one app.
OPTIONS=(-c release)
[[ -n "${EVERY_MAC:-}" ]] && OPTIONS+=(--arch arm64 --arch x86_64)
swift build "${OPTIONS[@]}" --product Ember
BUILT="$(swift build "${OPTIONS[@]}" --show-bin-path)"
APP="${1:-dist}/Ember.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Bundle/Info.plist "$APP/Contents/"
cp Bundle/AppIcon.icns LICENSE "$APP/Contents/Resources/"
# The DTS decoder comes from FFmpeg, whose licence has to travel with it.
mkdir "$APP/Contents/Resources/FFmpeg"
cp Sources/DTS/README.md Sources/DTS/COPYING.LGPLv2.1 "$APP/Contents/Resources/FFmpeg/"
cp "$BUILT/Ember" "$APP/Contents/MacOS/"
cp -R "$BUILT/Ember_Ember.bundle" "$APP/Contents/Resources/"
# Signed for this Mac only, which is enough to run it here.
codesign --force --deep --sign - "$APP"
# Otherwise the Dock and Finder may keep showing the old icon.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true
echo "Built $APP"
