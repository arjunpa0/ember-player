#!/bin/zsh
# Makes the download, dist/Ember-<version>.pkg: one installer with the app for every Mac and the surround output.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Bundle/Info.plist)"
WORK=.build/package
rm -rf "$WORK"
mkdir -p "$WORK/root" "$WORK/parts" dist
EVERY_MAC=1 ./build.sh "$WORK/root"
Driver/build.sh
cp "dist/Ember Driver.pkg" "$WORK/parts/Surround.pkg"
COPYFILE_DISABLE=1 pkgbuild --quiet --root "$WORK/root" --component-plist Installer/App.plist \
  --identifier local.ember.app --version "$VERSION" --ownership recommended \
  --install-location /Applications "$WORK/parts/App.pkg"
productbuild --quiet --distribution Installer/Distribution.xml --package-path "$WORK/parts" "dist/Ember-$VERSION.pkg"
echo "Built dist/Ember-$VERSION.pkg"
