#!/bin/bash
# Baut Flüsterpost auf diesem Mac und legt Fluesterpost.dmg auf den Schreibtisch.
set -uo pipefail
cd "$(dirname "$0")/.."
echo "▶ Flüsterpost wird gebaut – das dauert beim ersten Mal ca. 10 Minuten."

# 1) XcodeGen besorgen (ohne Homebrew)
if ! command -v xcodegen >/dev/null && [ ! -x tools/xcodegen/bin/xcodegen ]; then
  echo "▶ Lade XcodeGen …"
  mkdir -p tools && curl -sL https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip -o tools/xcodegen.zip \
    && unzip -oq tools/xcodegen.zip -d tools && rm tools/xcodegen.zip
fi
XCODEGEN=$(command -v xcodegen || echo tools/xcodegen/bin/xcodegen)

# 2) Metal-Compiler (gehört zu Xcode 26, wird ggf. nachgeladen)
xcodebuild -downloadComponent MetalToolchain >/dev/null 2>&1 || true

# 3) Projekt erzeugen und bauen
"$XCODEGEN" generate --quiet || exit 1
echo "▶ Baue (Fortschritt in build.log) …"
xcodebuild -project Fluesterpost.xcodeproj -scheme Fluesterpost -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build \
  -skipMacroValidation -skipPackagePluginValidation \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  build > build.log 2>&1

APP=build/Build/Products/Release/Fluesterpost.app
if [ ! -f "$APP/Contents/MacOS/Fluesterpost" ]; then
  echo ""
  echo "✖ Build fehlgeschlagen. Bitte diese Zeilen an Claude schicken:"
  echo "--------------------------------------------------------------"
  grep -E "error:|BUILD FAILED" build.log | sort -u | head -40
  [ -s build.log ] && [ -z "$(grep -E 'error:' build.log)" ] && tail -30 build.log
  exit 1
fi

# 4) Optional Modelle einbauen, signieren (ad hoc) und DMG bauen
DMGNAME=Fluesterpost.dmg
if [ "${1:-}" = "--mit-modellen" ]; then
  echo "▶ Baue Modelle in die App ein …"
  M="$APP/Contents/Resources/Models"
  rm -rf "$M" && mkdir -p "$M/FluidAudio" "$M/huggingface-hub"
  FA="$HOME/Library/Application Support/FluidAudio/Models"
  if ls "$FA"/parakeet* >/dev/null 2>&1; then cp -R "$FA"/parakeet* "$M/FluidAudio/"; else echo "⚠ Spracherkennung noch nicht heruntergeladen – erst die App einmal starten."; exit 1; fi
  MODEL=$(defaults read de.fluesterpost.app llmModelID 2>/dev/null || echo "mlx-community/Qwen3-8B-4bit")
  HF="$HOME/.cache/huggingface/hub/models--${MODEL//\//--}"
  if [ -d "$HF" ]; then cp -R "$HF" "$M/huggingface-hub/"; else echo "⚠ Sprachmodell $MODEL noch nicht vollständig geladen – erst fertig laden lassen."; exit 1; fi
  du -sh "$M"
  DMGNAME=Fluesterpost-komplett.dmg
fi
codesign --force --deep --options runtime --entitlements Fluesterpost/Fluesterpost.entitlements -s - "$APP"
rm -rf build/dmg && mkdir -p build/dmg && cp -R "$APP" build/dmg/ && ln -s /Applications build/dmg/Applications
hdiutil create -volname "Flüsterpost" -srcfolder build/dmg -ov -format UDZO ~/Desktop/$DMGNAME >/dev/null
echo ""
echo "✔ Fertig: $DMGNAME liegt auf deinem Schreibtisch (zum Weitergeben)."

# 5) Bei dir direkt installieren und starten, Protokoll live anzeigen
pkill -x Fluesterpost 2>/dev/null; sleep 1
rm -rf /Applications/Fluesterpost.app && cp -R "$APP" /Applications/
: > ~/Library/Logs/Fluesterpost.log 2>/dev/null
open /Applications/Fluesterpost.app
echo "▶ Flüsterpost ist gestartet. Protokoll (Beenden mit ctrl+C, die App läuft weiter):"
tail -f ~/Library/Logs/Fluesterpost.log
