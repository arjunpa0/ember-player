#!/bin/zsh
# Makes the download, dist/Ember-<version>.dmg: the app for every Mac, and the silent output's installer.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Bundle/Info.plist)"
WORK=.build/dmg
DMG="dist/Ember-$VERSION.dmg"
rm -rf "$WORK"
mkdir -p "$WORK" dist
EVERY_MAC=1 ./build.sh "$WORK"
Driver/build.sh
cp "dist/Ember Driver.pkg" "$WORK/Surround Output (optional).pkg"
cp LICENSE "$WORK/Licence.txt"
ln -s /Applications "$WORK/Applications"
hdiutil create -quiet -ov -volname Ember -srcfolder "$WORK" -format UDZO "$DMG"
echo "Built $DMG"
