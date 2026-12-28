#!/bin/zsh
# Builds the silent "Ember" output and its installer, dist/Ember Driver.pkg.
# It is BlackHole 0.7.1 (https://github.com/ExistentialAudio/BlackHole, GPL-3.0), unchanged except
# for the names, which its authors ask modified versions to change.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -d /Applications/Xcode.app/Contents/Developer ]] && export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
VERSION=0.7.1
CHECKSUM=e9de179da54ed55ff27876990f3a2dcfefa66e6bd6cfcba448a8564eabdf3e89
WORK=.build/driver
SOURCE="$WORK/BlackHole-$VERSION"
mkdir -p "$WORK" dist

[[ -f "$SOURCE.tar.gz" ]] || curl -fL -o "$SOURCE.tar.gz" "https://github.com/ExistentialAudio/BlackHole/archive/refs/tags/v$VERSION.tar.gz"
echo "$CHECKSUM  $SOURCE.tar.gz" | shasum -a 256 -c -
rm -rf "$SOURCE" "$WORK/root"
tar xzf "$SOURCE.tar.gz" -C "$WORK"

BUNDLE="$WORK/root/Ember.driver"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp Driver/Info.plist "$BUNDLE/Contents/"
cp "$SOURCE/LICENSE" "$BUNDLE/Contents/Resources/"
xcrun clang -bundle -Os -arch arm64 -arch x86_64 -mmacosx-version-min=15.0 -w \
  -D'kDriver_Name="Ember"' -DkHas_Driver_Name_Format=false \
  -D'kDevice_Name="Ember"' -D'kDevice2_Name="Ember Mirror"' \
  -D'kPlugIn_BundleID="local.ember.driver"' -D'kPlugIn_Icon="None.icns"' \
  -D'kManufacturer_Name="Ember, from BlackHole by Existential Audio"' \
  -DkNumber_Of_Channels=16 \
  -framework CoreAudio -framework CoreFoundation -framework Accelerate \
  -o "$BUNDLE/Contents/MacOS/Ember" "$SOURCE/BlackHole/BlackHole.c"
# Signed for this Mac only, like the app.
codesign --force --sign - "$BUNDLE"

COPYFILE_DISABLE=1 pkgbuild --quiet --root "$WORK/root" --scripts Driver/Installer --component-plist Driver/Installer.plist \
  --identifier local.ember.driver --version "$VERSION" --ownership recommended \
  --install-location /Library/Audio/Plug-Ins/HAL "dist/Ember Driver.pkg"
echo "Built dist/Ember Driver.pkg"
