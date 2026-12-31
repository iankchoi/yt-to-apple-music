#!/bin/bash
# Makes build/Lucy-<version>.dmg: Lucy next to a shortcut to Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' packaging/Info.plist)"
DISK="build/Lucy-$VERSION.dmg"

# Not on the Desktop: iCloud's hidden labels would break the signature.
WORK="$(mktemp -d /tmp/lucy-dmg.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/Lucy"
scripts/build-app.sh "$WORK/Lucy"
codesign --verify --deep --strict "$WORK/Lucy/Lucy.app"
ln -s /Applications "$WORK/Lucy/Applications"

rm -f "$DISK"
hdiutil create -quiet -volname Lucy -srcfolder "$WORK/Lucy" -format ULFO -fs APFS "$DISK"
hdiutil verify -quiet "$DISK"
echo "Made $DISK ($(du -h "$DISK" | cut -f1))"
shasum -a 256 "$DISK"
