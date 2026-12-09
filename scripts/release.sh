#!/bin/bash
# Baut eine signierte, notarisierte DMG zum Weitergeben.
# Voraussetzungen: Apple Developer Program, "Developer ID Application"-Zertifikat in Xcode,
# einmalig: xcrun notarytool store-credentials fluesterpost --apple-id DEINE@MAIL --team-id TEAMID
set -euo pipefail
cd "$(dirname "$0")/.."

APP=Fluesterpost
BUILD=build
rm -rf "$BUILD"
xcodegen generate

xcodebuild -project "$APP.xcodeproj" -scheme "$APP" -configuration Release \
  -archivePath "$BUILD/$APP.xcarchive" archive

xcodebuild -exportArchive -archivePath "$BUILD/$APP.xcarchive" \
  -exportOptionsPlist scripts/ExportOptions.plist -exportPath "$BUILD/export"

DMG="$BUILD/Fluesterpost.dmg"
mkdir -p "$BUILD/dmg"
cp -R "$BUILD/export/$APP.app" "$BUILD/dmg/"
ln -s /Applications "$BUILD/dmg/Applications"
hdiutil create -volname "Flüsterpost" -srcfolder "$BUILD/dmg" -ov -format UDZO "$DMG"

xcrun notarytool submit "$DMG" --keychain-profile fluesterpost --wait
xcrun stapler staple "$DMG"
echo "Fertig: $DMG"
