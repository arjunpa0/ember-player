#!/bin/zsh
# Builds "Ember.app" in dist/, or in another folder: ./build.sh <folder>
set -euo pipefail
cd "$(dirname "$0")"
[[ -d /Applications/Xcode.app/Contents/Developer ]] && export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build -c release --product Ember
BUILT="$(swift build -c release --show-bin-path)"
APP="${1:-dist}/Ember.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Bundle/Info.plist "$APP/Contents/"
cp Bundle/AppIcon.icns "$APP/Contents/Resources/"
cp "$BUILT/Ember" "$APP/Contents/MacOS/"
cp -R "$BUILT/Ember_Ember.bundle" "$APP/Contents/Resources/"
# Signed for this Mac only, which is enough to run it here.
codesign --force --deep --sign - "$APP"
# Otherwise the Dock and Finder may keep showing the old icon.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true
echo "Built $APP"
